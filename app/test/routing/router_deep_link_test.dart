import 'package:app/feature/not_found/no_media_source_screen.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/routing/router.dart';
import 'package:app/routing/routes.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

/// #1196 深链容错：缺参链接与未知路径都必须落到明确的兜底页面，且不产生
/// 未捕获异常、不形成重定向循环。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('deepLinkFallbackLocation', () {
    String? fallbackFor(String location) =>
        deepLinkFallbackLocation(Uri.parse(location));

    test('passes a complete feed entry link through', () {
      expect(fallbackFor('/feed/entry?source=a&channel=b&entry=c'), isNull);
    });

    test(
      'sends a feed entry link missing any required parameter to the feed',
      () {
        for (final location in <String>[
          '/feed/entry?channel=b&entry=c',
          '/feed/entry?source=a&entry=c',
          '/feed/entry?source=a&channel=b',
          '/feed/entry',
        ]) {
          expect(fallbackFor(location), Routes.feed, reason: location);
        }
      },
    );

    test(
      'sends a feed entry link with a blank required parameter to the feed',
      () {
        for (final location in <String>[
          '/feed/entry?source=&channel=b&entry=c',
          '/feed/entry?source=a&channel=&entry=c',
          '/feed/entry?source=a&channel=b&entry=%20',
        ]) {
          expect(fallbackFor(location), Routes.feed, reason: location);
        }
      },
    );

    test('sends a search link without a keyword to the search entry', () {
      expect(fallbackFor('/search'), Routes.searchEntry);
      expect(fallbackFor('/search?source=a'), Routes.searchEntry);
    });

    test('sends a search link with a blank keyword to the search entry', () {
      expect(fallbackFor('/search?keyword='), Routes.searchEntry);
      expect(fallbackFor('/search?keyword=%20%20'), Routes.searchEntry);
    });

    test('passes a search link with a keyword through', () {
      expect(fallbackFor('/search?keyword=bob&source=a'), isNull);
    });

    test('drops an empty source so the route uses the persisted one', () {
      expect(fallbackFor('/video/123?source='), '/video/123');
      expect(fallbackFor('/search?keyword=bob&source='), '/search?keyword=bob');
    });

    test('drops a whitespace-only source as well', () {
      // 纯空白会被目录查找判为未知来源，与「没有 source」等价处理。
      expect(fallbackFor('/video/123?source=%20'), '/video/123');
      expect(
        fallbackFor('/search?keyword=bob&source=%20%20'),
        '/search?keyword=bob',
      );
    });

    test('keeps repeated query parameters when dropping an empty source', () {
      // 播放队列把多条视频 id 编码成重复键，重建 location 时不能把它们折叠成一条。
      expect(
        fallbackFor('/video/123?source=&queue-video-ids=a&queue-video-ids=b'),
        '/video/123?queue-video-ids=a&queue-video-ids=b',
      );
    });

    test('keeps the fragment when dropping an empty source', () {
      expect(fallbackFor('/video/123?source=#t=42'), '/video/123#t=42');
    });

    test('leaves unrelated routes alone', () {
      for (final location in <String>[
        '/',
        '/feed',
        '/search_entry',
        '/video/123',
        '/video/123?source=a',
        '/space/42?source=a',
        '/404',
      ]) {
        expect(fallbackFor(location), isNull, reason: location);
      }
    });

    test('every fallback target passes through unchanged', () {
      // 不循环的判据：兜底目标自身必须返回 null，否则重定向会一直转下去。
      for (final target in <String>[Routes.feed, Routes.searchEntry]) {
        expect(fallbackFor(target), isNull, reason: target);
      }
      // 去掉空 source 之后的新 location 也必须放行。
      final stripped = fallbackFor('/video/123?source=')!;
      expect(fallbackFor(stripped), isNull, reason: stripped);
    });
  });

  group('router error fallback', () {
    testWidgets('an unknown location renders the 404 screen and logs once', (
      tester,
    ) async {
      final records = <LogRecord>[];
      final subscription = Logger('Router').onRecord.listen(records.add);
      addTearDown(subscription.cancel);

      final testRouter = GoRouter(
        initialLocation: '/no-such-page?token=secret#private-fragment',
        redirect: (_, state) => deepLinkFallbackLocation(state.uri),
        errorBuilder: (_, state) => RouteErrorScreen(state: state),
        routes: [
          GoRoute(
            path: Routes.home,
            builder: (_, _) => const Scaffold(body: Text('home')),
          ),
        ],
      );
      addTearDown(testRouter.dispose);

      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: testRouter,
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      // 兜底页是项目自己的 404 屏，而不是 go_router 的默认错误屏。
      expect(find.text('Page Not Found'), findsOneWidget);
      // 脱敏：query 值、fragment 与 user-info 都不得出现在页面上。
      expect(find.textContaining('secret'), findsNothing);
      // 诊断日志保留，且只记一次（重建不会重复刷）。
      expect(records, hasLength(1));
      expect(
        records.single.message,
        'Routing exception for path: /no-such-page',
      );

      expect(find.textContaining('private-fragment'), findsNothing);

      await tester.pump();
      expect(records, hasLength(1));

      // 冷启动到未知 location 时兜底屏是栈底，AppBar 没有返回箭头；主操作是
      // 用户唯一的出口，必须真的落到首页分支（#1233）。
      await tester.tap(find.widgetWithText(FilledButton, 'Go home'));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      expect(testRouter.state.uri.path, Routes.home);
    });

    testWidgets('the 404 home action is reachable from the keyboard', (
      tester,
    ) async {
      final testRouter = GoRouter(
        initialLocation: '/no-such-page',
        errorBuilder: (_, state) => RouteErrorScreen(state: state),
        routes: [
          GoRoute(
            path: Routes.home,
            builder: (_, _) => const Scaffold(body: Text('home')),
          ),
        ],
      );
      addTearDown(testRouter.dispose);

      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: testRouter,
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      // 桌面 / Web 上 Tab 应能聚焦主操作，回车触发。
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      // 按钮的 Focus 节点在按钮内部，从按钮里的文字向上取最近祖先即是它。
      expect(Focus.of(tester.element(find.text('Go home'))).hasFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('the no-source fallback also offers a way home', (
      tester,
    ) async {
      final testRouter = GoRouter(
        initialLocation: '/unavailable',
        routes: [
          GoRoute(
            path: '/unavailable',
            builder: (_, _) => const NoMediaSourceScreen(),
          ),
          GoRoute(
            path: Routes.home,
            builder: (_, _) => const Scaffold(body: Text('home')),
          ),
        ],
      );
      addTearDown(testRouter.dispose);

      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: testRouter,
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No media source available'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Go home'));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      expect(testRouter.state.uri.path, Routes.home);
    });

    testWidgets('a trailing slash with an empty source still opens the video', (
      tester,
    ) async {
      // go_router 在匹配前用 normalizeUri 去掉末尾斜杠，重定向目标不需要自己
      // 规范化；这条用例把该行为钉住。
      final testRouter = GoRouter(
        initialLocation: '/video/123/?source=',
        redirect: (_, state) => deepLinkFallbackLocation(state.uri),
        errorBuilder: (_, state) => RouteErrorScreen(state: state),
        routes: [
          GoRoute(
            path: '/video/:id',
            builder: (_, state) =>
                Scaffold(body: Text('video ${state.pathParameters['id']}')),
          ),
        ],
      );
      addTearDown(testRouter.dispose);

      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: testRouter,
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('video 123'), findsOneWidget);
      expect(find.text('Page Not Found'), findsNothing);
    });

    testWidgets('a route constructor exception renders the fallback screen', (
      tester,
    ) async {
      // 生成的 `_fromState` 通过 `GoRouteData.$route(factory:)` 注册，构造期抛出的
      // 异常由 go_router 转成 GoException 并交给 errorBuilder。
      final testRouter = GoRouter(
        initialLocation: '/explodes',
        errorBuilder: (_, state) => RouteErrorScreen(state: state),
        routes: [
          GoRouteData.$route<GoRouteData>(
            path: '/explodes',
            factory: (state) => throw StateError('boom'),
          ),
        ],
      );
      addTearDown(testRouter.dispose);

      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: testRouter,
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Page Not Found'), findsOneWidget);
      // 异常原文不得出现在页面上。
      expect(find.textContaining('boom'), findsNothing);
    });

    testWidgets(
      'a feed entry deep link without its parameters lands on the feed',
      (tester) async {
        final testRouter = GoRouter(
          initialLocation: '/feed/entry?source=a',
          redirect: (_, state) => deepLinkFallbackLocation(state.uri),
          errorBuilder: (_, state) => RouteErrorScreen(state: state),
          routes: [
            GoRoute(
              path: Routes.home,
              builder: (_, _) => const Scaffold(body: Text('home')),
            ),
            GoRoute(
              path: Routes.feed,
              builder: (_, _) => const Scaffold(body: Text('feed')),
            ),
          ],
        );
        addTearDown(testRouter.dispose);

        await tester.pumpWidget(
          MaterialApp.router(
            routerConfig: testRouter,
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('feed'), findsOneWidget);
        expect(find.text('Page Not Found'), findsNothing);
      },
    );
  });
}
