import 'dart:async';

import 'package:app/data/repository/channel_videos_repository.dart';
import 'package:app/data/repository/creator_profile_repository.dart';
import 'package:app/design/app_icons.dart';
import 'package:app/feature/playlist/playlist_screen.dart';
import 'package:app/feature/space/space_screen.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/routing/router.dart';
import 'package:app/routing/routes.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide Page;
import 'package:model/model.dart';
import 'package:provider/provider.dart';

/// 无能力的来源：根级推入页的栈底兜底不依赖任何来源能力。
class FakeMediaSource(final String _id) extends MediaSource {
  @override
  String get id => _id;

  @override
  SourceCapabilities get capabilities => const SourceCapabilities();
}

final _catalog = MediaSourceCatalog([
  MediaSourceDefinition(
    id: 'source_a',
    fallbackName: 'A',
    create: () => FakeMediaSource('source_a'),
  ),
]);

/// 镜像生产的分支：home / feed / search_entry 各自渲染可区分的文字。
const _branchLabels = <String, String>{
  Routes.home: 'home page',
  Routes.feed: 'feed page',
  Routes.searchEntry: 'search entry page',
};

/// 一个受影响的根级推入路由：路径模板、冷启动 location、页面标签、栈底兜底目标。
typedef _PushedRoute = ({
  String path,
  String location,
  String label,
  String fallback,
});

const _pushedRoutes = <_PushedRoute>[
  (
    path: '/video/:id',
    location: '/video/1',
    label: 'video',
    fallback: Routes.home,
  ),
  (
    path: '/live/:roomId',
    location: '/live/2',
    label: 'live',
    fallback: Routes.home,
  ),
  (
    path: '/space/:mid',
    location: '/space/3',
    label: 'space',
    fallback: Routes.home,
  ),
  (
    path: '/playlist/:playlistId',
    location: '/playlist/4',
    label: 'playlist',
    fallback: Routes.home,
  ),
  (
    path: Routes.settings,
    location: Routes.settings,
    label: 'settings',
    fallback: Routes.home,
  ),
  (
    path: Routes.feedEntryDetail,
    location: Routes.feedEntryDetail,
    label: 'feed entry',
    fallback: Routes.feed,
  ),
  (
    path: Routes.search,
    location: Routes.search,
    label: 'search result',
    fallback: Routes.searchEntry,
  ),
];

/// 镜像生产 `router.dart` 的结构：一个带 home/feed/search_entry 分支的
/// StatefulShellRoute + 一个承载根级推入路由的 ShellRoute。
///
/// [withOrigin] 时额外挂一个 `/origin` 顶层路由，供栈内返回用例作为「非首页
/// 来源」——这样 `pop`（回到 origin）与退化成无条件 `go(fallback)` 才能区分。
GoRouter _shellRouter({
  required String initialLocation,
  required List<RouteBase> pushedRoutes,
  bool withOrigin = false,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      if (withOrigin)
        GoRoute(
          path: '/origin',
          builder: (_, _) => const Scaffold(body: Text('origin page')),
        ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, navigationShell) => navigationShell,
        branches: [
          for (final branch in _branchLabels.entries)
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: branch.key,
                  builder: (_, _) => Scaffold(body: Text(branch.value)),
                ),
              ],
            ),
        ],
      ),
      ShellRoute(builder: (_, _, navigator) => navigator, routes: pushedRoutes),
    ],
  );
}

/// 用一个带返回按钮的占位屏替代真实页面：本组只验证导航行为，不构建重页面。
class const _PlaceholderScreen(final String label, final String fallback)
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(AppIcons.back),
          tooltip: 'back',
          onPressed: () => popOrGo(context, fallback),
        ),
        title: Text(label),
      ),
      body: Text('$label body'),
    );
  }
}

RouteBase _placeholderRoute(_PushedRoute route) => GoRoute(
  path: route.path,
  builder: (_, _) => _PlaceholderScreen(route.label, route.fallback),
);

Future<void> _pumpRouter(WidgetTester tester, GoRouter router) async {
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [Provider<MediaSourceCatalog>.value(value: _catalog)],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// 路由级空间页测试用的最小创作者资料仓库。
class _StubCreatorProfileRepository() implements CreatorProfileRepository {
  @override
  Future<Result<CreatorProfile, Exception>> getProfile(String id) async =>
      Result.success(CreatorProfile(id: id, name: 'Creator'));
}

/// 路由级空间页测试用的最小频道投稿仓库：固定返回一条视频。
class _StubChannelVideosRepository() implements ChannelVideosRepository {
  @override
  Future<Result<Page<VideoModel>, Exception>> fetchVideos({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  }) async => Result.success(
    Page<VideoModel>(
      number: page,
      totalPages: 1,
      data: [
        VideoModel(id: 'v1', title: 'Video v1', url: 'https://example.com/v1'),
      ],
    ),
  );
}

void main() {
  group('popOrGo through the production shell router', () {
    final routes = [
      for (final route in _pushedRoutes) _placeholderRoute(route),
    ];

    for (final route in _pushedRoutes) {
      testWidgets(
        'cold start at ${route.location}: back lands on the ${route.fallback} '
        'fallback instead of throwing',
        (tester) async {
          final router = _shellRouter(
            initialLocation: route.location,
            pushedRoutes: routes,
          );
          await _pumpRouter(tester, router);

          expect(find.text('${route.label} body'), findsOneWidget);
          expect(find.text(_branchLabels[route.fallback]!), findsNothing);

          await tester.tap(find.byIcon(AppIcons.back));
          await tester.pumpAndSettle();

          expect(find.text(_branchLabels[route.fallback]!), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }

    for (final route in _pushedRoutes) {
      testWidgets(
        'in-stack push to ${route.location}: back pops to the origin page, '
        'not the fallback',
        (tester) async {
          final router = _shellRouter(
            initialLocation: '/origin',
            pushedRoutes: routes,
            withOrigin: true,
          );
          await _pumpRouter(tester, router);
          expect(find.text('origin page'), findsOneWidget);

          unawaited(router.push(route.location));
          await tester.pumpAndSettle();
          expect(find.byIcon(AppIcons.back), findsOneWidget);

          await tester.tap(find.byIcon(AppIcons.back));
          await tester.pumpAndSettle();

          // 返回真实来源页（origin），而不是退化成跳转到兜底目标。
          expect(find.text('origin page'), findsOneWidget);
          expect(find.text(_branchLabels[route.fallback]!), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  testWidgets('raw context.pop() on cold start throws GoError (regression)', (
    tester,
  ) async {
    final router = _shellRouter(
      initialLocation: '/video/1',
      pushedRoutes: [
        GoRoute(
          path: '/video/:id',
          builder: (context, _) => Scaffold(
            appBar: AppBar(
              leading: IconButton(
                icon: const Icon(AppIcons.back),
                tooltip: 'back',
                onPressed: () => context.pop(),
              ),
            ),
          ),
        ),
      ],
    );
    await _pumpRouter(tester, router);

    await tester.tap(find.byIcon(AppIcons.back));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isA<GoError>());
  });

  group('real route data wires the stack-bottom fallback', () {
    testWidgets('playlist cold start back lands on home', (tester) async {
      final router = _shellRouter(
        initialLocation: '/playlist/pl1',
        pushedRoutes: [
          GoRoute(
            path: '/playlist/:playlistId',
            builder: (context, state) => PlaylistRouteData(
              playlistId: state.pathParameters['playlistId']!,
              source: 'source_a',
            ).build(context, state),
          ),
        ],
      );
      await _pumpRouter(tester, router);

      expect(find.byType(PlaylistScreen), findsOneWidget);

      await tester.tap(find.byIcon(AppIcons.back));
      await tester.pumpAndSettle();

      expect(find.byType(PlaylistScreen), findsNothing);
      expect(find.text('home page'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('space cold start back lands on home', (tester) async {
      final router = _shellRouter(
        initialLocation: '/space/creator-1',
        pushedRoutes: [
          GoRoute(
            path: '/space/:mid',
            builder: (context, state) => SpaceRouteData(
              mid: state.pathParameters['mid']!,
              source: 'source_a',
            ).build(context, state),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<CreatorProfileRepository>.value(
              value: _StubCreatorProfileRepository(),
            ),
            RepositoryProvider<ChannelVideosRepository>.value(
              value: _StubChannelVideosRepository(),
            ),
          ],
          child: MultiProvider(
            providers: [Provider<MediaSourceCatalog>.value(value: _catalog)],
            child: MaterialApp.router(
              routerConfig: router,
              localizationsDelegates: const [
                ...AppLocalizations.localizationsDelegates,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('en'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SpaceScreen), findsOneWidget);

      await tester.tap(find.byIcon(AppIcons.back));
      await tester.pumpAndSettle();

      expect(find.byType(SpaceScreen), findsNothing);
      expect(find.text('home page'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
