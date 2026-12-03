import 'package:app/ui/common/sliver_width_builder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 固定的滚动树：两次 pump 之间保持同一个 widget 实例，`updateChild` 因此走
/// identical 快路径，`SliverWidthBuilder` 的 element 收不到 `didUpdateWidget`。
/// 这样能观察到的重建只可能来自缓存键比较本身。
class _Harness() {
  int builds = 0;

  late final List<Widget> _slivers = [
    SliverWidthBuilder(
      builder: (context, width) {
        builds++;
        // 内容比视口高，拖动才会真的改变 scrollOffset 并触发逐帧布局；Text
        // 依赖 MediaQuery 的字号缩放，字号变化时它被标脏，布局回调才会再跑。
        return const SliverToBoxAdapter(
          child: SizedBox(height: 2000, child: Text('item')),
        );
      },
    ),
  ];

  Widget at({double textScale = 1}) => MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: CustomScrollView(slivers: _slivers),
    ),
  );
}

void main() {
  group('SliverWidthBuilder', () {
    testWidgets('does not rebuild while the layout inputs stay the same', (
      WidgetTester tester,
    ) async {
      // given
      final harness = _Harness();
      await tester.pumpWidget(harness.at());
      final afterFirstLayout = harness.builds;
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;

      // when
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pump();

      // then：确实滚动了，但滚动没有带来重建
      expect(afterFirstLayout, 1);
      expect(position.pixels, greaterThan(0));
      expect(harness.builds, afterFirstLayout);
    });

    testWidgets('rebuilds when the text scale changes at the same width', (
      WidgetTester tester,
    ) async {
      // given
      final harness = _Harness();
      await tester.pumpWidget(harness.at());
      final afterFirstLayout = harness.builds;

      // when：宽度不变，只改系统字号缩放
      await tester.pumpWidget(harness.at(textScale: 1.6));

      // then
      expect(afterFirstLayout, 1);
      expect(harness.builds, greaterThan(afterFirstLayout));
    });
  });
}
