import 'package:app/design/design.dart';
import 'package:app/feature/home/widgets/home_filter_tabs.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/ui/media_source_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/home_screen_harness.dart';

/// 首页应用栏的几何契约。
///
/// #834 修过一次「发现页与订阅页右上图标位置不一致」，但那两页仍在各自
/// 微调数值；这里锁住真正要对齐的东西：图标右缘与页面 16px 内容边距重合，
/// 且应用栏自己报出的高度包含状态栏。
///
/// 顶栏里还有一条横向排布契约：左边是 Feed tab，右边是「数据源选择 + 设置」，
/// tab 再多也只能横向滚动，不能把右侧两个动作挤出屏幕。
void main() {
  const statusBarHeight = 24.0;
  const screenWidth = 400.0;

  Future<void> pumpHome(
    WidgetTester tester, {
    int feedCount = 1,
    double width = screenWidth,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 800),
            padding: const EdgeInsets.only(top: statusBarHeight),
          ),
          child: homeScreenUnder(
            videoCount: 0,
            width: width,
            height: 800,
            feedCount: feedCount,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('keeps the settings action on the content margin', (
    WidgetTester tester,
  ) async {
    await pumpHome(tester);

    final action = tester.getRect(find.byIcon(AppIcons.settings));
    final tabs = tester.getRect(find.byType(HomeFilterTabs));

    // tab 从 16 开始；动作图标的右缘也停在距屏幕右缘 16 的位置，两侧对称。
    expect(tabs.left, moreOrLessEquals(16));
    expect(action.right, moreOrLessEquals(screenWidth - 16));
  });

  testWidgets('puts the source selector left of the settings action', (
    WidgetTester tester,
  ) async {
    await pumpHome(tester);

    final tabs = tester.getRect(find.byType(HomeFilterTabs));
    final selector = tester.getRect(find.byType(MediaSourceSelector));
    final action = tester.getRect(find.byIcon(AppIcons.settings));

    // 顺序：tab → 数据源 → 设置，三个都在顶栏同一条水平线上。
    expect(selector.left, greaterThanOrEqualTo(tabs.right));
    expect(action.left, greaterThanOrEqualTo(selector.right));
    expect(
      selector.center.dy,
      moreOrLessEquals(action.center.dy, epsilon: 0.5),
    );
    expect(selector.center.dy, moreOrLessEquals(tabs.center.dy, epsilon: 0.5));
  });

  testWidgets('keeps the source selector tappable at 48dp', (
    WidgetTester tester,
  ) async {
    await pumpHome(tester);

    // #1109：顶栏里的换源入口与设置按钮（48dp）同排，命中高度不能只有 24dp。
    final selector = tester.getRect(find.byType(DropdownButton<String>));
    expect(selector.height, greaterThanOrEqualTo(kMinInteractiveDimension));
  });

  testWidgets('keeps the actions on screen when there are many tabs', (
    WidgetTester tester,
  ) async {
    await pumpHome(tester, feedCount: 10);

    // tab 只横向滚动，不换行、不溢出；右侧两个动作仍停在内容边距上。
    expect(tester.takeException(), isNull);
    final action = tester.getRect(find.byIcon(AppIcons.settings));
    expect(action.right, moreOrLessEquals(screenWidth - 16));
    expect(find.byType(MediaSourceSelector), findsOneWidget);
  });

  testWidgets('signals horizontal scrolling when tabs overflow at 360 width', (
    WidgetTester tester,
  ) async {
    // #922：360 宽下第三条 tab 落在视口外，右侧渐隐提示它还能横向滚动。
    await pumpHome(tester, width: 360, feedCount: 3);
    // ScrollMetricsNotification 在首帧布局后以微任务派发，再泵一帧让提示出现。
    await tester.pump();

    final fade = tester.widget<HomeFilterTabsFade>(
      find.byType(HomeFilterTabsFade),
    );
    expect(fade.hasTrailing, isTrue);
  });

  testWidgets('reports the status bar in its own height', (
    WidgetTester tester,
  ) async {
    // 应用栏外面再包一层 `PreferredSize`（只报 kToolbarHeight）时，
    // Scaffold.appBarMaxHeight 会比真实高度矮一个状态栏；直接给 Scaffold
    // 一个 AppBar 才能拿到正确值。
    await pumpHome(tester);

    final scaffold = tester.state<ScaffoldState>(find.byType(Scaffold));
    expect(scaffold.appBarMaxHeight, kToolbarHeight + statusBarHeight);
  });
}
