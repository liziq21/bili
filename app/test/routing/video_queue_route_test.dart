import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/routing/router.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class const _QueueRouteMediaSource() extends MediaSource {
  @override
  String get id => 'queue-route';

  @override
  SourceCapabilities get capabilities => const SourceCapabilities();
}

/// 钉住播放队列穿过路由的方式。
///
/// `navigateToPlaylistQueue` 只 push 一个 location，目的页是路由按 location
/// 重新构造的 `VideoRouteData`，所以队列只有写进 location 才能到达视频页。
/// 生成文件与 route data 字段不同步时（`router.g.dart` 曾漏掉这两个参数），
/// 队列会在 push 后静默丢失，「播放全部」只播第一条。
void main() {
  group('playlist queue routing', () {
    test('a queue request is serialized into the route location', () {
      final route = VideoRouteData(
        id: 'third',
        source: 'queue-route',
        queueVideoIds: const ['first', 'second', 'third'],
        queueStartIndex: 2,
      );

      final uri = Uri.parse(route.location);

      expect(uri.path, '/video/third');
      expect(uri.queryParameters['source'], 'queue-route');
      expect(uri.queryParametersAll['queue-video-ids'], [
        'first',
        'second',
        'third',
      ]);
      expect(uri.queryParameters['queue-start-index'], '2');
    });

    test('a queue whose start item is not the path video is dropped', () {
      // 深链可以写成 /video/a?queue-video-ids=b：播放 b 而详情来自 a，按单条处理。
      expect(
        VideoRouteData.queueRequestFor(
          const ['b'],
          queueStartIndex: 0,
          routeId: 'a',
        ),
        isNull,
      );
      expect(
        VideoRouteData.queueRequestFor(
          const ['a', 'b'],
          queueStartIndex: 5,
          routeId: 'a',
        ),
        isNull,
      );
      expect(
        VideoRouteData.queueRequestFor(null, queueStartIndex: 0, routeId: 'a'),
        isNull,
      );

      final queue = VideoRouteData.queueRequestFor(
        const ['a', 'b'],
        queueStartIndex: 1,
        routeId: 'b',
      );
      expect(queue?.videoIds, ['a', 'b']);
      expect(queue?.startIndex, 1);
    });

    test('a single video location carries no queue parameters', () {
      final uri = Uri.parse(VideoRouteData(id: 'only').location);

      expect(uri.queryParametersAll.containsKey('queue-video-ids'), isFalse);
      expect(uri.queryParameters.containsKey('queue-start-index'), isFalse);
    });

    testWidgets('navigateToPlaylistQueue pushes the whole queue', (
      tester,
    ) async {
      Uri? pushed;
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const SizedBox()),
          GoRoute(
            path: '/video/:id',
            builder: (_, state) {
              pushed = state.uri;
              return const SizedBox();
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        Provider<MediaSourceCatalog>.value(
          value: MediaSourceCatalog([
            MediaSourceDefinition(
              id: 'queue-route',
              fallbackName: 'Queue route',
              create: () => const _QueueRouteMediaSource(),
            ),
          ]),
          child: MaterialApp.router(
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      tester
          .element(find.byType(SizedBox))
          .navigateToPlaylistQueue(
            source: 'queue-route',
            videoIds: const ['first', 'second', 'third'],
            startIndex: 9,
          );
      await tester.pumpAndSettle();

      expect(pushed?.path, '/video/third');
      expect(pushed?.queryParametersAll['queue-video-ids'], [
        'first',
        'second',
        'third',
      ]);
      // 起播位置越界时 clamp 到末条，目的页据此选起播项。
      expect(pushed?.queryParameters['queue-start-index'], '2');
    });
  });
}
