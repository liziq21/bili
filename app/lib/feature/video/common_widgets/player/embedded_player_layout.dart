part of '../video_player.dart';

/// 内嵌播放器的两段式布局：画面在上、控制栏在下，两者共用同一条宽度线。
///
/// 画面在矮视口里按可用高度收缩后，宽度会小于整个播放器方块；控制栏必须
/// 跟着画面一起变窄，否则进度条会横跨整块区域、时间码落在画面外的留边上。
/// 控制栏宽度又取决于自身换行后的高度，所以宽度只能量出来，不能用固定常量。
///
/// 竖屏 / 方形画面（[overlayControls]）走另一套：控制栏无法收窄到画面宽度
/// （会换行变高），若仍排在画面下方就会把本就窄的画面再挤矮一截（#932）。
/// 此时画面独占整个高度预算，控制栏浮在画面底部。
class const _EmbeddedPlayerLayout({
  required final double aspectRatio,
  // 画面的高度上限；null 表示不限（宽度决定画面高度）。
  required final double? maxVideoHeight,
  // 控制栏是否浮在画面底部，而不是占据画面下方的高度。
  final bool overlayControls = false,
  required super.children,
}) extends MultiChildRenderObjectWidget {
  @override
  _RenderEmbeddedPlayerLayout createRenderObject(BuildContext context) =>
      _RenderEmbeddedPlayerLayout(aspectRatio, maxVideoHeight, overlayControls);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderEmbeddedPlayerLayout renderObject,
  ) {
    if (renderObject.aspectRatio == aspectRatio &&
        renderObject.maxVideoHeight == maxVideoHeight &&
        renderObject.overlayControls == overlayControls) {
      return;
    }
    renderObject
      ..aspectRatio = aspectRatio
      ..maxVideoHeight = maxVideoHeight
      ..overlayControls = overlayControls
      ..markNeedsLayout();
  }
}

class _RenderEmbeddedPlayerLayout(
  var double aspectRatio,
  var double? maxVideoHeight,
  var bool overlayControls,
) extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, MultiChildLayoutParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, MultiChildLayoutParentData> {
  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! MultiChildLayoutParentData) {
      child.parentData = MultiChildLayoutParentData();
    }
  }

  @override
  void performLayout() {
    final surface = firstChild!;
    final controls = childAfter(surface)!;
    final maxWidth = constraints.maxWidth;

    // 控制栏的换行由宽度决定，而画面宽度又取决于控制栏高度。先按整宽排一次
    // 拿到自然高度；只有缩到画面宽度后不会换行变高时，才把控制栏一起收窄。
    // 否则（竖屏画面、极矮的窗口）控制栏保持整宽，画面在它上方居中。
    controls.layout(BoxConstraints(maxWidth: maxWidth), parentUsesSize: true);
    final naturalControlsHeight = controls.size.height;

    late final double videoWidth;
    late final double videoHeight;
    late final double controlsTop;
    late final double totalHeight;

    // 竖屏 / 方形画面：控制栏收不到画面宽度，排在下方只会把画面再挤矮。
    // 画面用满高度上限，控制栏浮在画面底部。控制栏比画面还高时（极窄的
    // 方形播放器）盒子跟着控制栏长高，避免把控制栏裁掉。
    final overlayWidth = _videoWidthForOverlay(maxWidth);
    final overlayHeight = aspectRatio > 0 ? overlayWidth / aspectRatio : 0.0;
    if (overlayControls) {
      videoWidth = overlayWidth;
      videoHeight = overlayHeight;
      controlsTop = math.max(0.0, videoHeight - naturalControlsHeight);
      totalHeight = math.max(videoHeight, naturalControlsHeight);
    } else {
      var stackedWidth = _videoWidthFor(maxWidth, naturalControlsHeight);
      // 收窄后既不能换行变高，也不能窄到塞不下自己的最小宽度：进度条这类
      // 单行内容不会因换行而变高，高度判据拦不住它，只能用最小宽度拦。拦下
      // 时只让控制栏保持整宽，画面宽度不受影响。
      if (stackedWidth < maxWidth &&
          stackedWidth >= controls.getMinIntrinsicWidth(double.infinity)) {
        controls.layout(
          BoxConstraints.tightFor(width: stackedWidth),
          parentUsesSize: true,
        );
        if (controls.size.height > naturalControlsHeight) {
          controls.layout(
            BoxConstraints(maxWidth: maxWidth),
            parentUsesSize: true,
          );
          stackedWidth = _videoWidthFor(maxWidth, naturalControlsHeight);
        }
      }

      videoWidth = stackedWidth;
      videoHeight = aspectRatio > 0 ? videoWidth / aspectRatio : 0.0;
      controlsTop = videoHeight;
      totalHeight = videoHeight + controls.size.height;
    }

    surface.layout(
      BoxConstraints.tight(Size(videoWidth, videoHeight)),
      parentUsesSize: true,
    );

    final videoLeft = math.max(0.0, (maxWidth - videoWidth) / 2);
    final controlsLeft = math.max(0.0, (maxWidth - controls.size.width) / 2);
    (surface.parentData! as MultiChildLayoutParentData).offset = Offset(
      videoLeft,
      0,
    );
    (controls.parentData! as MultiChildLayoutParentData).offset = Offset(
      controlsLeft,
      math.max(0.0, controlsTop),
    );

    size = constraints.constrain(Size(maxWidth, totalHeight));
  }

  /// 高度受限时画面宽度 = （高度上限 - 控制栏高度）× 宽高比，且不超过可用宽度。
  double _videoWidthFor(double maxWidth, double controlsHeight) {
    final cap = maxVideoHeight;
    if (cap == null || !cap.isFinite) return maxWidth;
    final available = math.max(0.0, cap - controlsHeight);
    return math.min(maxWidth, available * aspectRatio);
  }

  /// 控制栏浮在画面上时，画面宽度 = 高度上限 × 宽高比，不再扣控制栏高度。
  double _videoWidthForOverlay(double maxWidth) {
    final cap = maxVideoHeight;
    if (cap == null || !cap.isFinite) return maxWidth;
    return math.min(maxWidth, cap * aspectRatio);
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
