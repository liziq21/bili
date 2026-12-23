import 'dart:async';

import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/l10n/localization_file/app_localizations_zh.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/routing/source_link_navigation.dart';
import 'package:bilibili/bilibili.dart';
import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube/youtube.dart';

class const _NoopSource() extends MediaSource {
  @override
  String get id => 'noop';

  @override
  SourceCapabilities get capabilities => const SourceCapabilities();
}

/// 认领一个固定 host 的 resolver，用来构造跨来源歧义。
final class _HostResolver(final String host, final SourceLinkTarget target)
    implements SourceLinkResolver {
  @override
  SourceLinkTarget? resolve(Uri uri) => uri.host == host ? target : null;
}

final class _ThrowingResolver() implements SourceLinkResolver {
  @override
  SourceLinkTarget? resolve(Uri uri) => throw StateError('resolver failure');
}

/// 抛出的错误消息里带原始 URL：日志不能把它带出去。
final class _LeakyResolver() implements SourceLinkResolver {
  @override
  SourceLinkTarget? resolve(Uri uri) => throw StateError('failed for $uri');
}

/// 由测试控制何时完成的 launcher：用来模拟拉起期间页面已退出。
final class _DeferredLauncher(final Future<bool> result)
    implements ExternalLinkLauncher {
  @override
  Future<bool> openExternal(Uri uri) => result;
}

final class _BlankIdResolver() implements SourceLinkResolver {
  @override
  SourceLinkTarget? resolve(Uri uri) =>
      uri.host == 'blank.test' ? const VideoLinkTarget('   ') : null;
}

final class _RecordingLauncher({final bool result = true})
    implements ExternalLinkLauncher {
  final opened = <Uri>[];

  @override
  Future<bool> openExternal(Uri uri) async {
    opened.add(uri);
    return result;
  }
}

MediaSourceDefinition _definition(String id, {SourceLinkResolver? resolver}) =>
    MediaSourceDefinition(
      id: id,
      fallbackName: id,
      create: _NoopSource.new,
      linkResolver: resolver,
    );

/// 生产注册的两个来源，测试直接复用真实 resolver。
final _productionCatalog = MediaSourceCatalog([
  _definition('bilibili', resolver: const BiliLinkResolver()),
  _definition('youtube', resolver: const YoutubeLinkResolver()),
]);

void main() {
  group('SourceLinkRouter', () {
    final router = SourceLinkRouter(_productionCatalog);

    test('routes a Bilibili video url to the bilibili source', () {
      final decision = router.resolve(
        'https://www.bilibili.com/video/BV1xx411c7mD',
      );

      expect(
        decision,
        isA<InAppSourceLinkDecision>()
            .having((value) => value.sourceId, 'sourceId', 'bilibili')
            .having(
              (value) => value.target,
              'target',
              const VideoLinkTarget('BV1xx411c7mD'),
            ),
      );
    });

    test('routes a YouTube url to the youtube source', () {
      final decision = router.resolve(
        'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
      );

      expect(
        decision,
        isA<InAppSourceLinkDecision>()
            .having((value) => value.sourceId, 'sourceId', 'youtube')
            .having(
              (value) => value.target,
              'target',
              const VideoLinkTarget('dQw4w9WgXcQ'),
            ),
      );
    });

    test('keeps a link no source claims external', () {
      final decision = router.resolve(
        'https://example.com/article/1?from=feed',
      );

      expect(
        decision,
        isA<ExternalSourceLinkDecision>().having(
          (value) => value.uri.toString(),
          'uri',
          'https://example.com/article/1?from=feed',
        ),
      );
    });

    test('rejects input that is not an absolute http url', () {
      for (final raw in ['', 'not a link', '/relative/path']) {
        expect(
          router.resolve(raw),
          isA<RejectedSourceLinkDecision>().having(
            (value) => value.reason,
            'reason',
            SourceLinkRejection.invalidUri,
          ),
          reason: 'input: "$raw"',
        );
      }
    });

    test('rejects non-http schemes and user-info urls', () {
      for (final raw in [
        'javascript:alert(1)',
        'file:///etc/passwd',
        'data:text/plain,hello',
        'https://user:pass@www.bilibili.com/video/BV1xx411c7mD',
      ]) {
        expect(
          router.resolve(raw),
          isA<RejectedSourceLinkDecision>().having(
            (value) => value.reason,
            'reason',
            SourceLinkRejection.unsupportedScheme,
          ),
          reason: 'input: "$raw"',
        );
      }
    });

    test('rejects a link claimed by several sources without a hint', () {
      final ambiguous = SourceLinkRouter(
        MediaSourceCatalog([
          _definition(
            'alpha',
            resolver: _HostResolver('both.test', const VideoLinkTarget('1')),
          ),
          _definition(
            'beta',
            resolver: _HostResolver('both.test', const VideoLinkTarget('2')),
          ),
        ]),
      );

      expect(
        ambiguous.resolve('https://both.test/v/1'),
        isA<RejectedSourceLinkDecision>().having(
          (value) => value.reason,
          'reason',
          SourceLinkRejection.ambiguous,
        ),
      );
    });

    test('uses the current source to break an ambiguous link', () {
      final ambiguous = SourceLinkRouter(
        MediaSourceCatalog([
          _definition(
            'alpha',
            resolver: _HostResolver('both.test', const VideoLinkTarget('1')),
          ),
          _definition(
            'beta',
            resolver: _HostResolver('both.test', const VideoLinkTarget('2')),
          ),
        ]),
      );

      expect(
        ambiguous.resolve('https://both.test/v/1', currentSourceId: 'beta'),
        isA<InAppSourceLinkDecision>()
            .having((value) => value.sourceId, 'sourceId', 'beta')
            .having(
              (value) => value.target,
              'target',
              const VideoLinkTarget('2'),
            ),
      );
      expect(
        ambiguous.resolve('https://both.test/v/1', currentSourceId: 'gamma'),
        isA<RejectedSourceLinkDecision>(),
      );
    });

    test(
      'isolates a throwing resolver instead of failing the whole lookup',
      () {
        final catalog = MediaSourceCatalog([
          _definition('broken', resolver: _ThrowingResolver()),
          _definition('bilibili', resolver: const BiliLinkResolver()),
        ]);
        final router = SourceLinkRouter(catalog);

        expect(
          router.resolve('https://www.bilibili.com/video/BV1xx411c7mD'),
          isA<InAppSourceLinkDecision>().having(
            (value) => value.sourceId,
            'sourceId',
            'bilibili',
          ),
        );
        expect(
          router.resolve('https://example.com/a'),
          isA<ExternalSourceLinkDecision>(),
        );
      },
    );

    test('logs the source id without the failing link', () {
      final records = <LogRecord>[];
      final subscription = Logger.root.onRecord.listen(records.add);
      addTearDown(subscription.cancel);
      final leakyRouter = SourceLinkRouter(
        MediaSourceCatalog([_definition('leaky', resolver: _LeakyResolver())]),
      );

      final decision = leakyRouter.resolve(
        'https://example.com/watch?token=super-secret',
      );

      expect(decision, isA<ExternalSourceLinkDecision>());
      final logged = records.map((r) => '${r.message} ${r.error}').join('\n');
      expect(logged, contains('leaky'));
      expect(logged, contains('StateError'));
      // 异常消息里带着原始 URL，日志不能把它（连同查询参数）写出去。
      expect(logged, isNot(contains('super-secret')));
    });

    test('ignores a target whose id is blank after trimming', () {
      final router = SourceLinkRouter(
        MediaSourceCatalog([
          _definition('blank', resolver: _BlankIdResolver()),
        ]),
      );

      expect(
        router.resolve('https://blank.test/v/1'),
        isA<ExternalSourceLinkDecision>(),
      );
    });

    test('ignores definitions without a resolver', () {
      final router = SourceLinkRouter(
        MediaSourceCatalog([_definition('plain')]),
      );

      expect(
        router.resolve('https://www.bilibili.com/video/BV1xx411c7mD'),
        isA<ExternalSourceLinkDecision>(),
      );
    });
  });

  group('UrlLauncherExternalLinkLauncher', () {
    test('reports a platform exception as a failed launch', () async {
      final launcher = UrlLauncherExternalLinkLauncher(
        open: (uri, {LaunchMode mode = LaunchMode.platformDefault}) async =>
            throw PlatformException(code: 'ACTIVITY_NOT_FOUND'),
      );

      expect(
        await launcher.openExternal(Uri.parse('https://example.com')),
        isFalse,
      );
    });

    test('reports any other error as a failed launch', () async {
      final launcher = UrlLauncherExternalLinkLauncher(
        open: (uri, {LaunchMode mode = LaunchMode.platformDefault}) async =>
            throw StateError('boom'),
      );

      expect(
        await launcher.openExternal(Uri.parse('https://example.com')),
        isFalse,
      );
    });

    test('launches in the external application mode', () async {
      LaunchMode? requestedMode;
      final launcher = UrlLauncherExternalLinkLauncher(
        open: (uri, {LaunchMode mode = LaunchMode.platformDefault}) async {
          requestedMode = mode;
          return true;
        },
      );

      expect(
        await launcher.openExternal(Uri.parse('https://example.com')),
        isTrue,
      );
      expect(requestedMode, LaunchMode.externalApplication);
    });
  });

  group('BuildContext.openSourceLink', () {
    late LinkOpenResult? result;
    late GoRouter router;
    late _RecordingLauncher launcher;

    Widget harness({
      required String link,
      String? currentSourceId,
      bool launcherResult = true,
      MediaSourceCatalog? catalog,
      ExternalLinkLauncher? externalLauncher,
    }) {
      result = null;
      launcher = _RecordingLauncher(result: launcherResult);
      router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => MultiProvider(
              providers: [
                Provider<MediaSourceCatalog>.value(
                  value: catalog ?? _productionCatalog,
                ),
                Provider<ExternalLinkLauncher>.value(
                  value: externalLauncher ?? launcher,
                ),
              ],
              child: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () async {
                      result = await context.openSourceLink(
                        link,
                        currentSourceId: currentSourceId,
                      );
                    },
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/video/:id',
            builder: (context, state) {
              final pageIndex = state.uri.queryParameters['page-index'];
              final startAt = state.uri.queryParameters['start-at-seconds'];
              return Scaffold(
                body: Column(
                  children: [
                    Text('video:${state.pathParameters['id']}'),
                    if (pageIndex != null) Text('page-index:$pageIndex'),
                    if (startAt != null) Text('start-at-seconds:$startAt'),
                  ],
                ),
              );
            },
          ),
          GoRoute(
            path: '/space/:mid',
            builder: (context, state) =>
                Scaffold(body: Text('space:${state.pathParameters['mid']}')),
          ),
          GoRoute(
            path: '/live/:roomId',
            builder: (context, state) =>
                Scaffold(body: Text('live:${state.pathParameters['roomId']}')),
          ),
          GoRoute(
            path: '/playlist/:playlistId',
            builder: (context, state) => Scaffold(
              body: Text('playlist:${state.pathParameters['playlistId']}'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      return MaterialApp.router(
        routerConfig: router,
        locale: const Locale('zh'),
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
      );
    }

    testWidgets('navigates a source video link in-app', (tester) async {
      await tester.pumpWidget(
        harness(link: 'https://www.bilibili.com/video/BV1xx411c7mD'),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('video:BV1xx411c7mD'), findsOneWidget);
      expect(result, LinkOpenResult.inApp);
      expect(launcher.opened, isEmpty);
    });

    testWidgets('navigates a bilibili link even on another source page', (
      tester,
    ) async {
      await tester.pumpWidget(
        harness(
          link: 'https://www.bilibili.com/video/BV1xx411c7mD',
          currentSourceId: 'youtube',
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('video:BV1xx411c7mD'), findsOneWidget);
    });

    testWidgets('carries the bilibili part number into the video route', (
      tester,
    ) async {
      await tester.pumpWidget(
        harness(link: 'https://www.bilibili.com/video/BV1xx411c7mD?p=3'),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('video:BV1xx411c7mD'), findsOneWidget);
      expect(find.text('page-index:3'), findsOneWidget);
    });

    testWidgets('carries the youtube start position into the video route', (
      tester,
    ) async {
      await tester.pumpWidget(
        harness(link: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=1m30s'),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('video:dQw4w9WgXcQ'), findsOneWidget);
      expect(find.text('start-at-seconds:90'), findsOneWidget);
    });

    testWidgets('a link without positioning intent adds no query parameters', (
      tester,
    ) async {
      await tester.pumpWidget(
        harness(link: 'https://www.bilibili.com/video/BV1xx411c7mD'),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('video:BV1xx411c7mD'), findsOneWidget);
      expect(find.textContaining('page-index:'), findsNothing);
      expect(find.textContaining('start-at-seconds:'), findsNothing);
    });

    testWidgets('navigates every registered target type', (tester) async {
      final cases = {
        'https://space.bilibili.com/12345': 'space:12345',
        'https://live.bilibili.com/67890': 'live:67890',
        'https://space.bilibili.com/12345/lists/99': 'playlist:12345:99',
        'https://www.youtube.com/playlist?list=PL1234567890abcdef':
            'playlist:PL1234567890abcdef',
      };

      for (final entry in cases.entries) {
        await tester.pumpWidget(harness(link: entry.key));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        expect(find.text(entry.value), findsOneWidget, reason: entry.key);
      }
    });

    testWidgets('hands an unclaimed link to the external launcher', (
      tester,
    ) async {
      await tester.pumpWidget(harness(link: 'https://example.com/article/1'));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(result, LinkOpenResult.external);
      expect(
        launcher.opened.single.toString(),
        'https://example.com/article/1',
      );
      expect(find.text('video:'), findsNothing);
    });

    testWidgets('reports a failed launch and tells the user', (tester) async {
      await tester.pumpWidget(
        harness(link: 'https://example.com/article/1', launcherResult: false),
      );

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump();

      expect(result, LinkOpenResult.failed);
      expect(find.text(AppLocalizationsZh().linkOpenFailed), findsOneWidget);
    });

    testWidgets('rejects an unsupported link without launching', (
      tester,
    ) async {
      await tester.pumpWidget(harness(link: 'javascript:alert(1)'));

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump();

      expect(result, LinkOpenResult.rejected);
      expect(launcher.opened, isEmpty);
      expect(find.text(AppLocalizationsZh().linkInvalid), findsOneWidget);
    });

    testWidgets('a launch that fails after the page is gone stays silent', (
      tester,
    ) async {
      final pending = Completer<bool>();
      await tester.pumpWidget(
        harness(
          link: 'https://example.com/article/1',
          externalLauncher: _DeferredLauncher(pending.future),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pump();

      // 拉起期间整棵树连同 ScaffoldMessenger 一起销毁。
      await tester.pumpWidget(const SizedBox.shrink());
      pending.complete(false);
      await tester.pump();

      expect(result, LinkOpenResult.failed);
      expect(tester.takeException(), isNull);
    });
  });
}
