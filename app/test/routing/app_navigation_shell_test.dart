import 'dart:async';

import 'package:app/design/design.dart';
import 'package:app/routing/app_navigation_shell.dart';
import 'package:app/routing/search_focus_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// 壳层当前选中的目的地：紧凑宽度读 [NavigationBar]，宽屏读 [NavigationRail]。
///
/// 没有字形对的目的地（活动记录）两个状态同值，选中态只能这样断言。
int selectedIndex(WidgetTester tester) {
  final rail = find.byType(NavigationRail);
  if (rail.evaluate().isNotEmpty) {
    return tester.widget<NavigationRail>(rail).selectedIndex ?? -1;
  }
  return tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;
}

/// 用真实的 go_router 搭一个两分支外壳：分支 0 有根页与子页，
/// 分支 1 有根页。这样「重复点按」发生在子页上，才能验证 CodeRabbit 指出的
/// 缺陷——重复点按时若先导航回分支根，回调就作用在用户已被带离的页面上。
void main() {
  testWidgets('handled reselect does not reset the branch', (tester) async {
    var selected = 0;
    var reselected = 0;
    final branch1Key = GlobalKey<NavigatorState>(debugLabel: 'branch1');

    final router = GoRouter(
      initialLocation: '/home/detail',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) => AppNavigationShell(
            // 紧凑宽度：底部导航栏
            width: 400,
            navigationShell: navigationShell,
            destinations: [
              const AppNavDestination(
                label: '发现',
                icon: AppIcons.discover,
                selectedIcon: AppIcons.discoverSelected,
              ),
              AppNavDestination(
                label: '搜索',
                icon: AppIcons.search,
                selectedIcon: AppIcons.searchSelected,
                onSelected: () => selected++,
                onReselect: () {
                  reselected++;
                  return AppNavReselectResult.handled;
                },
              ),
            ],
          ),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/home',
                  builder: (context, state) =>
                      const Scaffold(body: Text('home root')),
                ),
                GoRoute(
                  path: '/home/detail',
                  builder: (context, state) =>
                      const Scaffold(body: Text('home detail')),
                ),
              ],
            ),
            StatefulShellBranch(
              navigatorKey: branch1Key,
              routes: [
                GoRoute(
                  path: '/search',
                  builder: (context, state) =>
                      const Scaffold(body: Text('search root')),
                ),
                GoRoute(
                  path: '/search/result',
                  builder: (context, state) =>
                      const Scaffold(body: Text('search result')),
                ),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    // 先切到搜索分支，再推进到它的子页。缺陷就发生在这个位置：
    // 重复点按时若先导航回分支根，用户已被带离搜索结果页。
    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();
    // 首次切到搜索分支也要触发 onSelected：点一次就该能直接打字。
    expect(selected, 1);
    router.go('/search/result');
    await tester.pumpAndSettle();
    expect(find.text('search result'), findsOneWidget);

    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();

    // 回调必须执行，且页面不能被重置回分支根。
    expect(selected, 1);
    expect(reselected, 1);
    expect(find.text('search result'), findsOneWidget);
  });

  testWidgets('unhandled reselect runs the handler then resets the branch', (
    tester,
  ) async {
    var reselected = 0;
    final router = GoRouter(
      initialLocation: '/search/result',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) => AppNavigationShell(
            width: 400,
            navigationShell: navigationShell,
            destinations: [
              const AppNavDestination(
                label: '发现',
                icon: AppIcons.discover,
                selectedIcon: AppIcons.discoverSelected,
              ),
              AppNavDestination(
                label: '搜索',
                icon: AppIcons.search,
                selectedIcon: AppIcons.searchSelected,
                onReselect: () {
                  reselected++;
                  // 处理器执行了动作，但没有消费这次事件。
                  return AppNavReselectResult.unhandled;
                },
              ),
            ],
          ),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/home',
                  builder: (context, state) =>
                      const Scaffold(body: Text('home root')),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/search',
                  builder: (context, state) =>
                      const Scaffold(body: Text('search root')),
                ),
                GoRoute(
                  path: '/search/result',
                  builder: (context, state) =>
                      const Scaffold(body: Text('search result')),
                ),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('search result'), findsOneWidget);

    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();

    // 处理器仍会执行，未消费则交回导航层的默认行为：回到分支根。
    expect(reselected, 1);
    expect(find.text('search result'), findsNothing);
    expect(find.text('search root'), findsOneWidget);
  });

  testWidgets('switching destinations preserves each branch stack', (
    tester,
  ) async {
    var searchSelected = 0;
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) => AppNavigationShell(
            width: 400,
            navigationShell: navigationShell,
            destinations: [
              const AppNavDestination(
                label: '发现',
                icon: AppIcons.discover,
                selectedIcon: AppIcons.discoverSelected,
              ),
              AppNavDestination(
                label: '搜索',
                icon: AppIcons.search,
                selectedIcon: AppIcons.searchSelected,
                onSelected: () => searchSelected++,
              ),
            ],
          ),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/home',
                  builder: (context, state) =>
                      const Scaffold(body: Text('home root')),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/search',
                  builder: (context, state) =>
                      const Scaffold(body: Text('search root')),
                ),
                // 与 /search 同级：仅凭 /search/result 地址重建的栈不会包含根页，
                // 因此下面的 push + pop 断言能区分「保留历史」与「按地址重建」。
                GoRoute(
                  path: '/search/result',
                  builder: (context, state) =>
                      const Scaffold(body: Text('search result')),
                ),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('home root'), findsOneWidget);

    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();
    expect(searchSelected, 1);

    // 在搜索根页之上压入结果页，形成可返回的两层栈。
    unawaited(router.push('/search/result'));
    await tester.pumpAndSettle();
    expect(find.text('search result'), findsOneWidget);

    // 切走再切回：每次切换都触发 onSelected，且搜索分支的栈被保留。
    await tester.tap(find.text('发现'));
    await tester.pumpAndSettle();
    expect(find.text('home root'), findsOneWidget);

    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();
    expect(searchSelected, 2);
    expect(find.text('search result'), findsOneWidget);

    // 返回历史仍然保留：退栈回到搜索根页。
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('search result'), findsNothing);
    expect(find.text('search root'), findsOneWidget);
  });

  testWidgets('a reselect handler from a disposed page is not called', (
    tester,
  ) async {
    final controller = SearchFocusController();
    addTearDown(controller.dispose);
    var focusCalls = 0;

    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) => AppNavigationShell(
            width: 400,
            navigationShell: navigationShell,
            destinations: [
              const AppNavDestination(
                label: '发现',
                icon: AppIcons.discover,
                selectedIcon: AppIcons.discoverSelected,
              ),
              AppNavDestination(
                label: '搜索',
                icon: AppIcons.search,
                selectedIcon: AppIcons.searchSelected,
                onReselect: () {
                  controller.requestFocus();
                  return AppNavReselectResult.handled;
                },
              ),
            ],
          ),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/home',
                  builder: (context, state) =>
                      const Scaffold(body: Text('home root')),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/search',
                  builder: (context, state) => _RegisteringPage(
                    controller: controller,
                    onFocus: () => focusCalls++,
                  ),
                ),
                GoRoute(
                  path: '/search/other',
                  builder: (context, state) =>
                      const Scaffold(body: Text('search other')),
                ),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();

    // 页面注册后，重复点按能送达它。
    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();
    expect(focusCalls, 1);

    // 同分支内换页：旧页面销毁并注销自己的注册。
    router.go('/search/other');
    await tester.pumpAndSettle();
    expect(find.text('search other'), findsOneWidget);

    // 再次重复点按不得打到已销毁页面的陈旧回调。
    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();
    expect(focusCalls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reselect without a callback returns to the branch root', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/home/detail',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) => AppNavigationShell(
            width: 400,
            navigationShell: navigationShell,
            destinations: const [
              AppNavDestination(
                label: '发现',
                icon: AppIcons.discover,
                selectedIcon: AppIcons.discoverSelected,
              ),
              AppNavDestination(
                label: '搜索',
                icon: AppIcons.search,
                selectedIcon: AppIcons.searchSelected,
              ),
            ],
          ),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/home',
                  builder: (context, state) =>
                      const Scaffold(body: Text('home root')),
                ),
                GoRoute(
                  path: '/home/detail',
                  builder: (context, state) =>
                      const Scaffold(body: Text('home detail')),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/search',
                  builder: (context, state) =>
                      const Scaffold(body: Text('search root')),
                ),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('home detail'), findsOneWidget);

    // 发现没有 onReselect：重复点按应回到分支根。
    await tester.tap(find.text('发现'));
    await tester.pumpAndSettle();

    expect(find.text('home detail'), findsNothing);
    expect(find.text('home root'), findsOneWidget);
  });

  // R10：有字形对的目的地按选中状态切换字形；没有字形对的目的地（活动记录）
  // 两个状态同值，选中态只能由壳层的 selectedIndex 表达。底部导航与侧边导航
  // 都必须遵守——只断言一个壳层会漏掉另一条渲染路径。
  for (final (width, description) in [
    (400.0, 'bottom navigation'),
    (1200.0, 'rail'),
  ]) {
    testWidgets('selected destination uses selectedIcon ($description)', (
      tester,
    ) async {
      final router = GoRouter(
        initialLocation: '/home',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, navigationShell) => AppNavigationShell(
              width: width,
              navigationShell: navigationShell,
              destinations: const [
                AppNavDestination(
                  label: '发现',
                  icon: AppIcons.discover,
                  selectedIcon: AppIcons.discoverSelected,
                ),
                AppNavDestination(
                  label: '活动记录',
                  icon: AppIcons.activityLog,
                  selectedIcon: AppIcons.activityLogSelected,
                ),
              ],
            ),
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/home',
                    builder: (context, state) =>
                        const Scaffold(body: Text('home root')),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/mine',
                    builder: (context, state) =>
                        const Scaffold(body: Text('mine root')),
                  ),
                ],
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      // 有字形对的目的地：未选中渲染空心，选中渲染实心。
      expect(find.byIcon(AppIcons.discoverSelected), findsOneWidget);
      expect(find.byIcon(AppIcons.discover), findsNothing);
      // 活动记录没有空心 / 实心两套字形（Material 的 history 只有一个图形），
      // 两个状态同值，因此这里断言的是「字形始终一致」，选中态交给壳层断言。
      expect(AppIcons.activityLogSelected, AppIcons.activityLog);
      expect(find.byIcon(AppIcons.activityLog), findsOneWidget);
      expect(selectedIndex(tester), 0);

      await tester.tap(find.text('活动记录'));
      await tester.pumpAndSettle();

      expect(selectedIndex(tester), 1);
      expect(find.byIcon(AppIcons.activityLog), findsOneWidget);
      expect(find.byIcon(AppIcons.discover), findsOneWidget);
      expect(find.byIcon(AppIcons.discoverSelected), findsNothing);
    });
  }

  // #1080：底栏必须有独立于页面底的承载面。断言渲染出的 NavigationBar
  // 实际背景色，而不是回读 $styles——回读同一个静态值无论树是否重建都会通过。
  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('bottom navigation bar is raised above the page surface '
        '(${brightness.name})', (tester) async {
      final theme = appThemeData(AppColors(BrandPalette.of(brightness)));
      final router = _shellRouter();
      addTearDown(router.dispose);

      await tester.pumpWidget(
        MaterialApp.router(theme: theme, routerConfig: router),
      );
      await tester.pumpAndSettle();

      final scheme = theme.colorScheme;
      final background = tester
          .widget<NavigationBar>(find.byType(NavigationBar))
          .backgroundColor;
      expect(background, isNotNull);

      // 抬升方向随亮度反转：亮色更深、暗色更浅。
      final raised = background!.computeLuminance();
      final page = scheme.surface.computeLuminance();
      expect(
        raised,
        brightness == Brightness.light ? lessThan(page) : greaterThan(page),
        reason: '$brightness nav bar should sit above the page surface',
      );

      // 可辨识但克制。
      final step = Contrast.ratio(background, scheme.surface);
      expect(
        step,
        greaterThan(1.05),
        reason: 'contrast step too weak: ${step.toStringAsFixed(3)}',
      );
      expect(
        step,
        lessThan(1.35),
        reason: 'contrast step too strong: ${step.toStringAsFixed(3)}',
      );

      // 图标与标签仍达正文对比度。
      for (final (label, foreground) in [
        ('onSurface', scheme.onSurface),
        ('onSurfaceVariant', scheme.onSurfaceVariant),
      ]) {
        expect(
          Contrast.ratio(foreground, background),
          greaterThanOrEqualTo(Contrast.aaText),
          reason: '$brightness $label falls below AA on the nav bar',
        );
      }

      // 选中指示器（secondaryContainer）与新底色仍达非文本对比度。
      expect(
        Contrast.ratio(scheme.secondaryContainer, background),
        greaterThanOrEqualTo(Contrast.aaNonText),
        reason: '$brightness selected indicator falls below non-text contrast',
      );
    });
  }
  testWidgets('navigation bar background follows an in-place theme switch', (
    tester,
  ) async {
    final lightTheme = appThemeData(
      AppColors(BrandPalette.of(Brightness.light)),
    );
    final darkTheme = appThemeData(AppColors(BrandPalette.of(Brightness.dark)));
    final router = _shellRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(
      MaterialApp.router(theme: lightTheme, routerConfig: router),
    );
    await tester.pumpAndSettle();
    final lightBackground = tester
        .widget<NavigationBar>(find.byType(NavigationBar))
        .backgroundColor;
    expect(
      lightBackground,
      AppColors.navigationSurfaceOf(lightTheme.colorScheme),
    );

    // 同一个 router / 同一棵 shell 树，只换主题：背景必须跟着换，不能停在
    // 旧主题（读全局 $styles 时这里会失败）。
    await tester.pumpWidget(
      MaterialApp.router(theme: darkTheme, routerConfig: router),
    );
    await tester.pumpAndSettle();
    final darkBackground = tester
        .widget<NavigationBar>(find.byType(NavigationBar))
        .backgroundColor;
    expect(
      darkBackground,
      AppColors.navigationSurfaceOf(darkTheme.colorScheme),
    );
    expect(darkBackground, isNot(lightBackground));
  });
}

GoRouter _shellRouter() => GoRouter(
  initialLocation: '/home',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) => AppNavigationShell(
        width: 400,
        navigationShell: navigationShell,
        destinations: const [
          AppNavDestination(
            label: '发现',
            icon: AppIcons.discover,
            selectedIcon: AppIcons.discoverSelected,
          ),
          AppNavDestination(
            label: '活动记录',
            icon: AppIcons.activityLog,
            selectedIcon: AppIcons.activityLogSelected,
          ),
        ],
      ),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/home',
              builder: (context, state) =>
                  const Scaffold(body: Text('home root')),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/mine',
              builder: (context, state) =>
                  const Scaffold(body: Text('mine root')),
            ),
          ],
        ),
      ],
    ),
  ],
);

/// 模拟搜索页：挂载时注册聚焦回调，销毁时注销自己的句柄。
class const _RegisteringPage({
  required final SearchFocusController controller,
  required final VoidCallback onFocus,
}) extends StatefulWidget {
  @override
  State<_RegisteringPage> createState() => _RegisteringPageState();
}

class _RegisteringPageState() extends State<_RegisteringPage> {
  VoidCallback? _cancel;

  @override
  void initState() {
    super.initState();
    _cancel = widget.controller.register(widget.onFocus);
  }

  @override
  void dispose() {
    _cancel?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Text('search root'));
}
