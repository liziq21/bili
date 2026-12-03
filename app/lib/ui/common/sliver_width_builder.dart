import 'package:material_ui/material_ui.dart';

/// 只在可用宽度变化时重建内容的 sliver 布局构建器。
///
/// 与 [SliverLayoutBuilder] 的唯一区别是缓存构建结果。[SliverLayoutBuilder]
/// 的 builder 在每一帧滚动都会重跑：`SliverConstraints` 里的 `scrollOffset`
/// 与 `remainingPaintExtent` 每帧都在变，框架据此判定布局信息已更新。若在
/// builder 里创建 `SliverChildBuilderDelegate`，它每次都是新实例，
/// `SliverMultiBoxAdaptorElement.update` 会判定 delegate 变了并
/// `performRebuild()`，把整屏可见子项全部重建一遍：一次滚动的卡片 build 次数
/// 随帧数增长，而不是只与新滚进视口的条目数相关，滚动因此明显掉帧。
///
/// 这里按宽度缓存构建出的 sliver：同一宽度下直接返回同一个 widget 实例，帧内
/// `updateChild` 走 identical 快路径，只有真正滚进视口的新子项才会构建。宿主
/// 重建或依赖（主题 / 字号 / 语言）变化时缓存作废，闭包捕获的字段与排版参数
/// 不会过期。
///
/// 回归测试见 `video_feed_section_test.dart` 的
/// 「scrolling does not rebuild the grid every frame」。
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

  @override
  void didUpdateWidget(SliverWidthBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 父级重建意味着区块数据或回调可能变了，缓存里的闭包要换掉。
    _child = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _child = null;
  }

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.crossAxisExtent;
      if (_child == null || _width != width) {
        _width = width;
        _child = widget.builder(context, width);
      }
      return _child!;
    },
  );
}
