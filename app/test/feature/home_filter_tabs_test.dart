import 'dart:math' as math;

import 'package:app/app_scaffold.dart';
import 'package:app/feature/home/bloc/home_bloc.dart';
import 'package:app/feature/home/widgets/home_filter_tabs.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 只列真实存在的 Feed：筛选项即 Feed 本身，没有聚合项也没有本地功能占位项。
const _filters = [
  HomeFilter(
    id: 'video:popular',
    rawId: 'popular',
    label: '热门',
    kind: HomeFilterKind.videoFeed,
  ),
  HomeFilter(
    id: 'live:liveFeed',
    rawId: 'liveFeed',
    label: '直播',
    kind: HomeFilterKind.liveFeed,
  ),
];

/// 与生产环境 360 宽首页相近的三条 tab：前两条会把第三条挤出视口。
const _overflowFilters = [
  HomeFilter(
    id: 'video:popular',
    rawId: 'popular',
    label: '热门视频',
    kind: HomeFilterKind.videoFeed,
  ),
  HomeFilter(
    id: 'video:ranking',
    rawId: 'ranking',
    label: '排行榜',
    kind: HomeFilterKind.videoFeed,
  ),
  HomeFilter(
    id: 'live:live',
    rawId: 'live',
    label: '直播',
    kind: HomeFilterKind.liveFeed,
  ),
];

/// 取当前挂载的渐隐层，用它暴露的 `hasLeading` / `hasTrailing` 断言边缘状态。
HomeFilterTabsFade _fade(WidgetTester tester) =>
    tester.widget<HomeFilterTabsFade>(find.byType(HomeFilterTabsFade));

/// 按生产代码的方式把 tab 行挂进真实 [AppBar]。
///
/// 注意 [AppBar] 会把 title 子树的文字缩放夹在 1.34 倍，所以「2 倍字号」用例
/// 在树里读到的是 1.34——这正是生产环境的样子。
///
/// [width] 把 tab 行收窄到指定宽度，用来复现窄屏下 tab 溢出的场景；为 null 时
/// 沿用 [AppBar] 分配到的剩余宽度。[textDirection] 用来覆盖 RTL 场景。
Widget _host({
  required ValueChanged<HomeFilter> onSelected,
  String activeFilterId = 'video:popular',
  ThemeData? theme,
  TextScaler textScaler = TextScaler.noScaling,
  List<HomeFilter> filters = _filters,
  double? width,
  TextDirection? textDirection,
}) {
  final tabs = HomeFilterTabs(
    filters: filters,
    activeFilterId: activeFilterId,
    onSelected: onSelected,
  );
  final sizedTabs = width == null ? tabs : SizedBox(width: width, child: tabs);
  final title = textDirection == null
      ? sizedTabs
      : Directionality(textDirection: textDirection, child: sizedTabs);

  return MaterialApp(
    theme: theme,
    // 外壳必须注册 fork 的 material 本地化：Flutter 自带的 `MaterialApp`
    // 不提供 fork 的 `MaterialLocalizations`，非英文 locale 下会抛异常。
    localizationsDelegates: const [
      ...AppLocalizations.localizationsDelegates,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('zh'),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: textScaler),
      child: child!,
    ),
    home: Builder(
      // 包一层 [AppScaffold]：`$styles.colors` 由它按当前 Theme 重算，
      // 脱离它时全局样式停在上一次的值，主题用例就测不到任何东西。
      builder: (context) => AppScaffold(
        child: Scaffold(appBar: AppBar(title: title)),
      ),
    ),
  );
}

void main() {
  testWidgets('renders one chip per filter and reports selection', (
    tester,
  ) async {
    HomeFilter? selected;
    await tester.pumpWidget(
      _host(
        onSelected: (filter) {
          selected = filter;
        },
      ),
    );

    expect(find.byType(FilterChip), findsNWidgets(2));

    final chipFinder = find.widgetWithText(FilterChip, '直播');
    final chip = tester.widget<FilterChip>(chipFinder);
    expect(chip.tooltip, '直播');
    // 标签本身要居中；带前置图标时文字会被推到右侧。
    expect(chip.avatar, isNull);

    await tester.tap(chipFinder);
    await tester.pump();

    expect(selected, _filters[1]);
  });

  testWidgets('centres the label inside the chip and the chip in the row', (
    tester,
  ) async {
    // 回归：行高曾按字号估（14 * 1.4 = 19.6），比 bodySmall 的真实行高
    // （23）矮，chip 被压到行高以内、文字贴边，看起来没有上下居中。
    await tester.pumpWidget(_host(onSelected: (_) {}));

    final rowRect = tester.getRect(find.byType(HomeFilterTabs));
    final chipRect = tester.getRect(find.widgetWithText(FilterChip, '热门'));
    final labelRect = tester.getRect(find.text('热门'));

    expect(
      chipRect.center.dy,
      moreOrLessEquals(rowRect.center.dy, epsilon: 0.5),
    );
    expect(
      labelRect.center.dy,
      moreOrLessEquals(chipRect.center.dy, epsilon: 0.5),
    );
    // chip 不能被行高压矮：触控区就是 48，压下去文字就贴边了。
    expect(chipRect.height, greaterThanOrEqualTo(kMinInteractiveDimension));
    expect(chipRect.top, greaterThanOrEqualTo(rowRect.top));
    expect(chipRect.bottom, lessThanOrEqualTo(rowRect.bottom));
  });

  testWidgets('grows the row and keeps the chip intact at 2x text scale', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(onSelected: (_) {}, textScaler: const TextScaler.linear(2)),
    );

    final context = tester.element(find.byType(HomeFilterTabs));
    final rowHeight = HomeFilterTabs.heightFor(context);
    // AppBar 把 title 的文字缩放夹在 1.34 倍：行高按 1.34 算，chip 仍要完整。
    expect(MediaQuery.textScalerOf(context).scale(1), lessThanOrEqualTo(1.34));
    expect(rowHeight, kMinInteractiveDimension);

    final rowRect = tester.getRect(find.byType(HomeFilterTabs));
    final chipRect = tester.getRect(find.widgetWithText(FilterChip, '热门'));
    expect(rowRect.height, moreOrLessEquals(rowHeight, epsilon: 0.5));
    expect(chipRect.top, greaterThanOrEqualTo(rowRect.top));
    expect(chipRect.bottom, lessThanOrEqualTo(rowRect.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('follows theme changes', (tester) async {
    final light = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1E88E5)),
    );
    final dark = ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF1E88E5),
        brightness: Brightness.dark,
      ),
    );

    await tester.pumpWidget(_host(onSelected: (_) {}, theme: light));
    final lightChip = tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, '热门'),
    );
    expect(lightChip.selectedColor, light.colorScheme.primary);

    await tester.pumpWidget(_host(onSelected: (_) {}, theme: dark));
    await tester.pumpAndSettle();

    final darkChip = tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, '热门'),
    );
    expect(darkChip.selectedColor, dark.colorScheme.primary);
    expect(darkChip.selectedColor, isNot(light.colorScheme.primary));
  });

  testWidgets('heightFor scales the font size, not the whole line box', (
    tester,
  ) async {
    // Android 14+ 的大字号是非线性的：小字号放得多、大字号放得少。
    // 行高必须按 `scale(fontSize) * height` 算，按 `scale(fontSize * height)`
    // 算会把标签挤进比它实际高度更矮的槽位。
    const scaler = _StepTextScaler();
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: scaler),
          child: Builder(
            builder: (inner) {
              context = inner;
              return const SizedBox();
            },
          ),
        ),
      ),
    );

    final style = $styles.text.bodySmall;
    final expected = math.max(
      kMinInteractiveDimension,
      scaler.scale(style.fontSize ?? 14) * (style.height ?? 1.4) + 16,
    );

    expect(HomeFilterTabs.heightFor(context), moreOrLessEquals(expected));
  });

  group('overflow affordance', () {
    testWidgets('shows a trailing fade when the chips overflow the row', (
      tester,
    ) async {
      // #922：360 宽下第三条 tab 完全落在视口外，没有任何可滚动迹象。
      await tester.pumpWidget(
        _host(onSelected: (_) {}, filters: _overflowFilters, width: 180),
      );
      // ScrollMetricsNotification 在首帧布局后以微任务派发，再泵一帧让提示出现。
      await tester.pump();

      final fade = _fade(tester);
      expect(fade.hasTrailing, isTrue);
      expect(fade.hasLeading, isFalse);
    });

    testWidgets('shows no fade when every chip fits', (tester) async {
      await tester.pumpWidget(
        _host(onSelected: (_) {}, filters: _overflowFilters, width: 600),
      );
      await tester.pump();

      final fade = _fade(tester);
      expect(fade.hasLeading, isFalse);
      expect(fade.hasTrailing, isFalse);
    });

    testWidgets('moves the fade to the leading edge at the end of the scroll', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(onSelected: (_) {}, filters: _overflowFilters, width: 180),
      );
      await tester.pump();
      expect(_fade(tester).hasTrailing, isTrue);

      await tester.drag(find.byType(ListView), const Offset(-400, 0));
      await tester.pumpAndSettle();

      // 滚到最右后右侧不再有内容，提示必须让开，不能盖住最后一个 chip。
      final fade = _fade(tester);
      expect(fade.hasTrailing, isFalse);
      expect(fade.hasLeading, isTrue);
    });

    testWidgets('keeps the overflow fade on the visual left in RTL', (
      tester,
    ) async {
      // 渐隐边缘由 AlignmentDirectional 解析，跟随列表自身的文字方向；
      // 物理 left/right 在 RTL 下会落到错误的一侧。
      await tester.pumpWidget(
        _host(
          onSelected: (_) {},
          filters: _overflowFilters,
          width: 180,
          textDirection: TextDirection.rtl,
        ),
      );
      await tester.pump();

      expect(
        Directionality.of(tester.element(find.byType(HomeFilterTabs))),
        TextDirection.rtl,
      );
      final fade = _fade(tester);
      expect(fade.hasTrailing, isTrue);
      expect(fade.hasLeading, isFalse);
      // 尾部渐隐在 RTL 下由 centerEnd 解析到视觉左侧：同时锁定渐变方向与
      // 颜色顺序，只断言 begin 无法发现「方向对、颜色反」的实现。
      final gradient = fade.gradientFor(0.2, const Color(0xFF000000));
      expect(gradient.begin.resolve(TextDirection.ltr), Alignment.centerLeft);
      expect(gradient.end.resolve(TextDirection.ltr), Alignment.centerRight);
      expect(gradient.begin.resolve(TextDirection.rtl), Alignment.centerRight);
      expect(gradient.end.resolve(TextDirection.rtl), Alignment.centerLeft);
      expect(gradient.colors.first.a, 1.0);
      expect(gradient.colors.last.a, 0.0);
      expect(gradient.stops!.first, closeTo(0.8, 1e-9));
      expect(gradient.stops!.last, 1.0);
    });
  });
}

/// 模拟非线性字体缩放的 [TextScaler]：小字号放 2 倍，大字号只放 1.1 倍。
final class const _StepTextScaler() extends TextScaler {
  @override
  double scale(double fontSize) =>
      fontSize <= 20 ? fontSize * 2 : fontSize * 1.1;

  @override
  double get textScaleFactor => 1;
}
