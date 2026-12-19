import 'dart:async';

import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/feature/search/search_screen.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/routing/app_nav_destinations.dart';
import 'package:app/routing/app_navigation_shell.dart';
import 'package:app/routing/routes.dart';
import 'package:app/routing/search_focus_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../helpers/media_source_fakes.dart';
import '../helpers/preferences_fakes.dart';

/// 底部导航搜索目的地的聚焦策略：用真实 go_router + [AppNavigationShell] 驱动
/// [appNavDestinations]，验证「进入」「重复选择」「读取期间离开」三种事件的差异。
///
/// 搜索分支用 [_SearchProbe] 代替真实搜索页：聚焦回调登记与输入框唤起键盘的
/// 行为一致，但不引入搜索页的仓库依赖。真实搜索页的菜单与持久化由
/// `test/feature/search/search_screen_test.dart` 覆盖。
void main() {
  Widget harness({
    required GoRouter router,
    required SearchFocusController controller,
    required FakePreferencesDataSource preferences,
    List<SingleChildWidget> extraProviders = const [],
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SearchFocusController>.value(value: controller),
        Provider<PreferencesDataSource>.value(value: preferences),
        ...extraProviders,
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
      ),
    );
  }

  GoRouter buildRouter(
    SearchFocusController controller, {
    Widget Function()? searchPage,
  }) {
    return GoRouter(
      initialLocation: '/home',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) => AppNavigationShell(
            width: 400,
            navigationShell: navigationShell,
            destinations: appNavDestinations(context),
          ),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/home',
                  builder: (_, _) => const Scaffold(body: Text('home page')),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/feed',
                  builder: (_, _) => const Scaffold(body: Text('feed page')),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: Routes.searchEntry,
                  builder: (_, _) =>
                      searchPage?.call() ??
                      _SearchProbe(controller: controller),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/library',
                  builder: (_, _) => const Scaffold(body: Text('library page')),
                ),
              ],
            ),
          ],
        ),
        GoRoute(
          path: '/detail',
          builder: (_, _) => const Scaffold(body: Text('detail page')),
        ),
      ],
    );
  }

  testWidgets('entering search keeps the keyboard closed by default', (
    tester,
  ) async {
    final controller = SearchFocusController();
    addTearDown(controller.dispose);
    final preferences = FakePreferencesDataSource();
    final router = buildRouter(controller);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      harness(router: router, controller: controller, preferences: preferences),
    );
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    // 默认关闭：进入搜索页只展示页面，不主动唤起键盘。
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(
      preferences.readKeys,
      contains(PreferencesKey.autoExpandSearchKeyboard.name),
    );

    // 离开再回来仍不自动展开。
    await tester.tap(find.text('Discover'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('entering search focuses the field when the setting is on', (
    tester,
  ) async {
    final controller = SearchFocusController();
    addTearDown(controller.dispose);
    final preferences = FakePreferencesDataSource()
      ..seed(PreferencesKey.autoExpandSearchKeyboard, true);
    final router = buildRouter(controller);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      harness(router: router, controller: controller, preferences: preferences),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    expect(tester.testTextInput.isVisible, isTrue);

    // 离开后再次进入仍然自动展开。
    await tester.tap(find.text('Discover'));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('switching source on the real search page does not focus', (
    tester,
  ) async {
    final controller = SearchFocusController();
    addTearDown(controller.dispose);
    final preferences = FakePreferencesDataSource();
    final router = buildRouter(
      controller,
      searchPage: () => SearchScreen(onFocusInputReady: controller.register),
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      harness(
        router: router,
        controller: controller,
        preferences: preferences,
        extraProviders: [
          Provider<MediaSourceCatalog>.value(
            value: MediaSourceCatalog([
              MediaSourceDefinition(
                id: 'bilibili',
                fallbackName: 'Bilibili',
                create: TestMediaSource.new,
              ),
              MediaSourceDefinition(
                id: 'youtube',
                fallbackName: 'YouTube',
                create: () => const TestMediaSource(id: 'youtube'),
              ),
            ]),
          ),
          Provider<MediaSource>.value(value: const TestMediaSource()),
          Provider<UserDataRepository>.value(
            value: RecordingUserDataRepository(),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);

    // 换源会重建搜索页，但重建本身不是进入事件，不应唤起键盘。
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('YouTube').last);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);

    // 在搜索页切换设置只影响后续进入，不能当场唤起键盘。
    await tester.tap(find.byTooltip('Search options'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckedPopupMenuItem<void>));
    await tester.pumpAndSettle();
    // 先证明切换真的落库，再断言键盘状态：开关退化成空操作时这里会先失败。
    expect(preferences.writes, [('AUTO_EXPAND_SEARCH_KEYBOARD', true)]);
    expect(
      preferences.storedValue(PreferencesKey.autoExpandSearchKeyboard.name),
      isTrue,
    );
    expect(tester.testTextInput.isVisible, isFalse);

    // 反证：手动点搜索框会唤起键盘，说明上面的断言不是恒假。
    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('reselection focuses even when auto-expand is off', (
    tester,
  ) async {
    final controller = SearchFocusController();
    addTearDown(controller.dispose);
    final preferences = FakePreferencesDataSource();
    final router = buildRouter(controller);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      harness(router: router, controller: controller, preferences: preferences),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);

    // 重复选择搜索目的地是显式操作，不受自动展开设置影响。
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets(
    'leaving before the setting resolves does not open the keyboard',
    (tester) async {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);
      final delay = Completer<void>();
      final preferences = FakePreferencesDataSource()
        ..seed(PreferencesKey.autoExpandSearchKeyboard, true)
        ..delayedKey = PreferencesKey.autoExpandSearchKeyboard.name
        ..delay = delay;
      final router = buildRouter(controller);
      addTearDown(router.dispose);

      await tester.pumpWidget(
        harness(
          router: router,
          controller: controller,
          preferences: preferences,
        ),
      );
      await tester.pumpAndSettle();

      // 进入搜索页时读取还没返回，用户随即切到别的目的地。
      await tester.tap(find.text('Search'));
      await tester.pump();
      await tester.tap(find.text('Discover'));
      await tester.pumpAndSettle();

      delay.complete();
      await tester.pumpAndSettle();

      // 迟到的结果属于已经离开的那次进入，不能唤起键盘。
      expect(tester.testTextInput.isVisible, isFalse);
    },
  );

  testWidgets('a page pushed over search is not covered by a late focus', (
    tester,
  ) async {
    final controller = SearchFocusController();
    addTearDown(controller.dispose);
    final delay = Completer<void>();
    final preferences = FakePreferencesDataSource()
      ..seed(PreferencesKey.autoExpandSearchKeyboard, true)
      ..delayedKey = PreferencesKey.autoExpandSearchKeyboard.name
      ..delay = delay;
    final router = buildRouter(controller);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      harness(router: router, controller: controller, preferences: preferences),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Search'));
    await tester.pump();
    unawaited(router.push('/detail'));
    await tester.pumpAndSettle();
    expect(find.text('detail page'), findsOneWidget);

    delay.complete();
    await tester.pumpAndSettle();

    // 搜索入口已被推入的页面盖住：迟到的聚焦不能把键盘弹到详情页上。
    expect(tester.testTextInput.isVisible, isFalse);
  });
}

/// 搜索分支的替身：挂载时登记聚焦回调，聚焦即唤起输入框键盘。
class const _SearchProbe({required final SearchFocusController controller})
    extends StatefulWidget {
  @override
  State<_SearchProbe> createState() => _SearchProbeState();
}

class _SearchProbeState() extends State<_SearchProbe> {
  final _focusNode = FocusNode(debugLabel: 'search probe');
  VoidCallback? _unregister;

  @override
  void initState() {
    super.initState();
    _unregister = widget.controller.register(_focusNode.requestFocus);
  }

  @override
  void dispose() {
    _unregister?.call();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Scaffold(body: TextField(focusNode: _focusNode));
}
