import 'package:app/feature/video/video_queue_request.dart';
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
  String get name => 'Queue route';
}

/// 钉住播放队列穿过路由的方式。
///
/// `navigateToPlaylistQueue` 只 push 一个 location，目的页是路由按 location
/// 重新构造的 `VideoRouteData`，所以队列必须随 `extra` 一起 push：留在 route
/// data 字段里而不写进 location 会静默丢失（曾如此），写进 location 又会让
/// 刷新把整队重新解流一遍。
void main() {
  GoRouterState stateWith(Object? extra) => GoRouterState(
    GoRouter(routes: const []).configuration,
    uri: Uri.parse('/video/third'),
    matchedLocation: '/video/third',
    fullPath: '/video/:id',
    pathParameters: const {'id': 'third'},
    pageKey: const ValueKey('page'),
    extra: extra,
  );

  group('playlist queue routing', () {
    test('queueOf reads the pushed request out of extra', () {
      final request = VideoQueueRequest(
        videoIds: ['first', 'second', 'third'],
        startIndex: 2,
      );

      expect(VideoRouteData.queueOf(stateWith(request)), request);
    });

    test('queueOf ignores a missing or foreign extra', () {
      expect(VideoRouteData.queueOf(stateWith(null)), isNull);
      expect(
        VideoRouteData.queueOf(stateWith(Uri.parse('/elsewhere'))),
        isNull,
      );
    });

    test('a queue request stays out of the route location', () {
      final uri = Uri.parse(VideoRouteData(id: 'third').location);

      expect(uri.path, '/video/third');
      expect(uri.queryParametersAll.containsKey('queue-video-ids'), isFalse);
      expect(uri.queryParameters.containsKey('queue-start-index'), isFalse);
    });

    testWidgets('navigateToPlaylistQueue pushes the whole queue as extra', (
      tester,
    ) async {
      Uri? pushed;
      Object? pushedExtra;
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const SizedBox()),
          GoRoute(
            path: '/video/:id',
            builder: (_, state) {
              pushed = state.uri;
              pushedExtra = state.extra;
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
              name: 'Queue route',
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
      expect(
        pushed?.queryParametersAll.containsKey('queue-video-ids'),
        isFalse,
      );
      expect(
        pushedExtra,
        VideoQueueRequest(
          videoIds: const ['first', 'second', 'third'],
          startIndex: 2,
        ),
      );
      // 目的页读到的就是推送时的 extra：这条链路决定「播放全部」是否成队。
      expect(VideoRouteData.queueOf(stateWith(pushedExtra)), pushedExtra);
    });
  });
}
