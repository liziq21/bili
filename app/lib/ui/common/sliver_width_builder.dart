import 'package:material_ui/material_ui.dart';

/// 只在宽度或排版输入变化时重建内容的 sliver 布局构建器。
///
/// 与 [SliverLayoutBuilder] 的唯一区别是缓存构建结果。[SliverLayoutBuilder]
/// 的 builder 在每一帧滚动都会重跑：`SliverConstraints` 里的 `scrollOffset`
/// 与 `remainingPaintExtent` 每帧都在变，框架据此判定布局信息已更新。若在
/// builder 里创建 `SliverChildBuilderDelegate`，它每次都是新实例，
/// `SliverMultiBoxAdaptorElement.update` 会判定 delegate 变了并
/// `performRebuild()`，把整屏可见子项全部重建一遍：一次滚动的卡片 build 次数
/// 随帧数增长，而不是只与新滚进视口的条目数相关，滚动因此明显掉帧。
///
/// 这里按构建结果依赖的输入缓存：[builder] 拿到的宽度，以及它从 context 读到的
/// 字号缩放、主题与文字方向。这些值不变时直接返回同一个 widget 实例，帧内
/// `updateChild` 走 identical 快路径，只有真正滚进视口的新子项才会构建；任何
/// 一项变化都作废缓存，闭包算出的排版参数（卡片高度、分隔线粗细与颜色）不会
/// 停在旧值上。宿主重建时同样作废，闭包捕获的字段随之更新。
///
/// 回归测试见 `video_feed_section_test.dart` 的
/// 「scrolling does not rebuild the grid every frame」与
/// `sliver_width_builder_test.dart`。
class const SliverWidthBuilder({
  super.key,
  required final Widget Function(BuildContext context, double width) builder,
}) extends StatefulWidget {
  @override
  State<SliverWidthBuilder> createState() => _SliverWidthBuilderState();
}

class _SliverWidthBuilderState() extends State<SliverWidthBuilder> {
  Widget? _child;
  double? _width;
  TextScaler? _textScaler;
  ThemeData? _theme;
  TextDirection? _direction;

  @override
  void didUpdateWidget(SliverWidthBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 父级重建意味着区块数据或回调可能变了，缓存里的闭包要换掉。
    _child = null;
  }

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) {
      // 布局回调每帧都跑，但 context 上的继承值是最新的：只比较宽度会让
      // 系统字号、主题、文字方向变化后继续复用旧排版（例如直播卡片高度按
      // 旧字号算，文字被裁掉）。
      final width = constraints.crossAxisExtent;
      final textScaler = MediaQuery.textScalerOf(context);
      final theme = Theme.of(context);
      final direction = Directionality.of(context);
      if (_child == null ||
          _width != width ||
          _textScaler != textScaler ||
          _theme != theme ||
          _direction != direction) {
        _width = width;
        _textScaler = textScaler;
        _theme = theme;
        _direction = direction;
        _child = widget.builder(context, width);
      }
      return _child!;
    },
  );
}
