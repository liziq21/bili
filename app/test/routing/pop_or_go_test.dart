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

/// 镜像生产的根级推入页：一个 home 分支（StatefulShellRoute）+ 一个承载根级
/// 推入路由的 ShellRoute，与 `router.dart` 的结构一致。
///
/// 冷启动直接落在 [pushedRoutes] 里的某条 location 时它就是栈底；从 home
/// `push` 进入时栈里还有 home，返回应 pop 回 home。
GoRouter _shellRouter({
  required String initialLocation,
  required List<RouteBase> pushedRoutes,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, _, navigationShell) => navigationShell,
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.home,
                builder: (_, _) => const Scaffold(body: Text('home page')),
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
class const _PlaceholderScreen(final String label) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(AppIcons.back),
          tooltip: 'back',
          onPressed: () => popOrGo(context, Routes.home),
        ),
        title: Text(label),
      ),
      body: Text('$label body'),
    );
  }
}

RouteBase _placeholderRoute(String path, String label) =>
    GoRoute(path: path, builder: (_, _) => _PlaceholderScreen(label));

/// 五个受影响的根级推入路由的冷启动 location。
const _coldStartLocations = <String>[
  '/video/1',
  '/live/2',
  '/space/3',
  '/playlist/4',
  '/settings',
];

Future<void> _pumpRouter(WidgetTester tester, GoRouter router) async {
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
  group('popOrGo helper through the production shell router', () {
    final routes = <RouteBase>[
      _placeholderRoute('/video/:id', 'video'),
      _placeholderRoute('/live/:roomId', 'live'),
      _placeholderRoute('/space/:mid', 'space'),
      _placeholderRoute('/playlist/:playlistId', 'playlist'),
      _placeholderRoute('/settings', 'settings'),
    ];

    for (final location in _coldStartLocations) {
      testWidgets(
        'cold start at $location: back lands on home instead of throwing',
        (tester) async {
          final router = _shellRouter(
            initialLocation: location,
            pushedRoutes: routes,
          );
          await _pumpRouter(tester, router);

          expect(find.text('home page'), findsNothing);

          await tester.tap(find.byIcon(AppIcons.back));
          await tester.pumpAndSettle();

          expect(find.text('home page'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }

    for (final location in _coldStartLocations) {
      testWidgets('in-stack push to $location: back pops to the origin page', (
        tester,
      ) async {
        final router = _shellRouter(
          initialLocation: Routes.home,
          pushedRoutes: routes,
        );
        await _pumpRouter(tester, router);
        expect(find.text('home page'), findsOneWidget);

        unawaited(router.push(location));
        await tester.pumpAndSettle();
        expect(find.byIcon(AppIcons.back), findsOneWidget);

        await tester.tap(find.byIcon(AppIcons.back));
        await tester.pumpAndSettle();

        expect(find.text('home page'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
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
