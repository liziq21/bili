import 'package:app/routing/app_deep_link.dart';
import 'package:app/routing/router.dart';
import 'package:app/routing/routes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('deepLinkLocation', () {
    test('maps bilibili://video to the bilibili video route', () {
      expect(
        deepLinkLocation(Uri.parse('bilibili://video/BV1xx411c7mD')),
        '/video/BV1xx411c7mD?source=bilibili',
      );
    });

    test('carries the part number as the neutral page index', () {
      expect(
        deepLinkLocation(Uri.parse('bilibili://video/BV1xx411c7mD?p=3')),
        '/video/BV1xx411c7mD?source=bilibili&page-index=3',
      );
    });

    test('ignores unrelated query parameters on a video deep link', () {
      expect(
        deepLinkLocation(
          Uri.parse('bilibili://video/BV1xx411c7mD?vd_source=abc'),
        ),
        '/video/BV1xx411c7mD?source=bilibili',
      );
    });

    test('maps space and live deep links to their typed routes', () {
      expect(
        deepLinkLocation(Uri.parse('bilibili://space/12345')),
        '/space/12345?source=bilibili',
      );
      expect(
        deepLinkLocation(Uri.parse('bilibili://live/67890')),
        '/live/67890?source=bilibili',
      );
    });

    test('accepts a trailing slash like the web link resolver', () {
      expect(
        deepLinkLocation(Uri.parse('bilibili://space/12345/')),
        '/space/12345?source=bilibili',
      );
    });

    test('ignores every non-bilibili uri', () {
      for (final raw in [
        'https://www.bilibili.com/video/BV1xx411c7mD',
        '/video/123',
        'youtube://watch?v=abc',
        '',
      ]) {
        expect(deepLinkLocation(Uri.parse(raw)), isNull, reason: raw);
      }
    });

    test('every declared host has a handler', () {
      // A host added to supportedDeepLinkHosts (and so to the platform
      // declarations) without a branch in deepLinkLocation would otherwise
      // pass the platform contract tests and land on home.
      const samples = <String, String>{
        'video': 'bilibili://video/BV1xx411c7mD',
        'space': 'bilibili://space/12345',
        'live': 'bilibili://live/67890',
      };
      expect(samples.keys.toSet(), supportedDeepLinkHosts);
      for (final entry in samples.entries) {
        expect(
          deepLinkLocation(Uri.parse(entry.value)),
          isNot(Routes.home),
          reason: entry.key,
        );
      }
    });

    test('sends unsupported or invalid bilibili links to home', () {
      for (final raw in [
        'bilibili://login',
        'bilibili://search?q=flutter',
        'bilibili://download',
        'bilibili://video/not-a-bvid',
        'bilibili://video/BV1xx411c7mD/extra',
        'bilibili://video/BV1xx411c7mD?p=0',
        'bilibili://video/BV1xx411c7mD?p=2&p=3',
        'bilibili://video/BV1xx411c7mD?p=99999999999999999999',
        'bilibili://space/99999999999999999999',
        'bilibili://live/99999999999999999999',
        'bilibili://space/0',
        'bilibili://space/123/lists/4',
        'bilibili://live/room',
        'bilibili://user@video/BV1xx411c7mD',
      ]) {
        expect(deepLinkLocation(Uri.parse(raw)), Routes.home, reason: raw);
      }
    });
  });

  group('router deep link redirect', () {
    testWidgets('opens a bilibili video deep link on its typed route', (
      tester,
    ) async {
      final testRouter = GoRouter(
        initialLocation: 'bilibili://video/BV1xx411c7mD?p=2',
        redirect: (_, state) =>
            deepLinkLocation(state.uri) ?? deepLinkFallbackLocation(state.uri),
        routes: [
          GoRoute(
            path: Routes.home,
            builder: (_, _) => const Scaffold(body: Text('home')),
          ),
          GoRoute(
            path: '/video/:id',
            builder: (_, state) => Scaffold(
              body: Text(
                'video:${state.pathParameters['id']}'
                ':page:${state.uri.queryParameters['page-index']}'
                ':source:${state.uri.queryParameters['source']}',
              ),
            ),
          ),
        ],
      );
      addTearDown(testRouter.dispose);

      await tester.pumpWidget(MaterialApp.router(routerConfig: testRouter));
      await tester.pumpAndSettle();

      expect(
        find.text('video:BV1xx411c7mD:page:2:source:bilibili'),
        findsOneWidget,
      );
      expect(testRouter.state.uri.path, '/video/BV1xx411c7mD');
    });

    testWidgets('an unsupported bilibili deep link lands on home', (
      tester,
    ) async {
      final testRouter = GoRouter(
        initialLocation: 'bilibili://login',
        redirect: (_, state) =>
            deepLinkLocation(state.uri) ?? deepLinkFallbackLocation(state.uri),
        routes: [
          GoRoute(
            path: Routes.home,
            builder: (_, _) => const Scaffold(body: Text('home')),
          ),
        ],
      );
      addTearDown(testRouter.dispose);

      await tester.pumpWidget(MaterialApp.router(routerConfig: testRouter));
      await tester.pumpAndSettle();

      expect(find.text('home'), findsOneWidget);
      expect(testRouter.state.uri.path, Routes.home);
    });
  });
}
