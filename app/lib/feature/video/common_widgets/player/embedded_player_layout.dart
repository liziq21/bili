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
///
/// 可选的第三个子节点是叠在画面左上角的页面级控件（返回入口）。它由本布局
/// 定位并画在控制栏之后：画面矮到放不下它、或浮层控制栏盖住画面顶部时，
/// 它仍然完整可见、可点（#1144）。
class const _EmbeddedPlayerLayout({
  required final double aspectRatio,
  // 画面的高度上限；null 表示不限（宽度决定画面高度）。
  required final double? maxVideoHeight,
  // 控制栏是否浮在画面底部，而不是占据画面下方的高度。
  final bool overlayControls = false,
  // 叠层相对画面左上角的内边距。
  final double overlayInset = 0,
  // 画面比布局窄时，左右剩余区域填充的底色；null 表示不画。
  final Color? backdropColor,
  required super.children,
}) extends MultiChildRenderObjectWidget {
  @override
  _RenderEmbeddedPlayerLayout createRenderObject(BuildContext context) =>
      _RenderEmbeddedPlayerLayout(
        aspectRatio,
        maxVideoHeight,
        overlayControls,
        overlayInset,
        backdropColor,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderEmbeddedPlayerLayout renderObject,
  ) {
    if (renderObject.aspectRatio != aspectRatio ||
        renderObject.maxVideoHeight != maxVideoHeight ||
        renderObject.overlayControls != overlayControls ||
        renderObject.overlayInset != overlayInset) {
      renderObject
        ..aspectRatio = aspectRatio
        ..maxVideoHeight = maxVideoHeight
        ..overlayControls = overlayControls
        ..overlayInset = overlayInset
        ..markNeedsLayout();
    }
    // 底色只参与绘制：换颜色不该触发一次重新布局。
    if (renderObject.backdropColor != backdropColor) {
      renderObject
        ..backdropColor = backdropColor
        ..markNeedsPaint();
    }
  }
}

class _RenderEmbeddedPlayerLayout(
  var double aspectRatio,
  var double? maxVideoHeight,
  var bool overlayControls,
  var double overlayInset,
  var Color? backdropColor,
) extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, MultiChildLayoutParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, MultiChildLayoutParentData> {
  /// 画面矩形相对本盒子的左上角偏移与尺寸，供 [paint] 画两侧底带。
  Rect? _surfaceRect;

  /// 底色画笔与它当前的颜色：换色板时只改写颜色，paint 里不新建对象。
  Paint? _backdropPaint;
  Color? _backdropPaintColor;

  /// 没有底色或还不该画时返回 null。
  Paint? get _bandPaint {
    final color = backdropColor;
    if (color == null) return null;
    if (_backdropPaintColor != color) {
      _backdropPaintColor = color;
      final paint = _backdropPaint ??= Paint();
      paint.color = color;
    }
    return _backdropPaint;
  }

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
    final overlay = childAfter(controls);
    final maxWidth = constraints.maxWidth;

    // 控制栏的换行由宽度决定，而画面宽度又取决于控制栏高度。先按整宽排一次
    // 拿到自然高度；只有缩到画面宽度后不会换行变高时，才把控制栏一起收窄。
    // 否则（竖屏画面、极矮的窗口）控制栏保持整宽，画面在它上方居中。
    controls.layout(BoxConstraints(maxWidth: maxWidth), parentUsesSize: true);
    final naturalControlsHeight = controls.size.height;
    // 叠层与其它子节点无关，先量出来：控制栏要让开它占的高度，否则画面一矮
    // 浮层控制栏就顶到画面上沿，把返回入口盖住并抢走下面按钮的点击。
    overlay?.layout(constraints.loosen(), parentUsesSize: true);
    final overlayExtent = overlay == null
        ? 0.0
        : overlay.size.height + overlayInset * 2;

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
      controlsTop = _controlsTop(
        math.max(
          math.max(0.0, videoHeight - naturalControlsHeight),
          overlayExtent,
        ),
        naturalControlsHeight,
      );
      totalHeight = math.max(videoHeight, controlsTop + naturalControlsHeight);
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
      // 画面矮到放不下叠层时也要让开：按钮宁可压在画面上，也不能被控制栏盖住。
      controlsTop = _controlsTop(
        math.max(videoHeight, overlayExtent),
        controls.size.height,
      );
      totalHeight = controlsTop + controls.size.height;
    }

    // 画面矮到放不下叠层时（横屏极矮窗口）叠层退回盒子左上角：宁可偏离画面，
    // 也不能让页面唯一的返回入口被裁掉或落到画面外。
    var overlayAtCorner = videoHeight < overlayExtent;

    // 叠层与控制栏纵向重叠时，给叠层让出左侧一条：叠层最后绘制，压住首行左侧
    // 按钮时点击会落到返回入口，点播放反而退出页面（#1177）。让出的宽度不超过
    // 控制栏的最小固有宽度，否则传输行这类不换行的 Row 会横向溢出被裁掉；收窄
    // 后控制栏变高也退回整宽，否则会把它重新顶出盒子。
    var controlsLane = 0.0;
    if (overlay != null && controlsTop < overlayExtent) {
      final minWidth = controls.getMinIntrinsicWidth(double.infinity);
      final lane = math.min(overlayExtent, math.max(0.0, maxWidth - minWidth));
      if (lane > 0) {
        final fullWidthHeight = controls.size.height;
        controls.layout(
          BoxConstraints(maxWidth: maxWidth - lane),
          parentUsesSize: true,
        );
        if (controls.size.height <= fullWidthHeight) {
          controlsLane = lane;
          overlayAtCorner = true;
        } else {
          controls.layout(
            BoxConstraints(maxWidth: maxWidth),
            parentUsesSize: true,
          );
        }
      }
    }

    surface.layout(
      BoxConstraints.tight(Size(videoWidth, videoHeight)),
      parentUsesSize: true,
    );

    final videoLeft = math.max(0.0, (maxWidth - videoWidth) / 2);
    final controlsLeft =
        controlsLane +
        math.max(0.0, (maxWidth - controlsLane - controls.size.width) / 2);
    (surface.parentData! as MultiChildLayoutParentData).offset = Offset(
      videoLeft,
      0,
    );
    _surfaceRect = Rect.fromLTWH(videoLeft, 0, videoWidth, videoHeight);
    (controls.parentData! as MultiChildLayoutParentData).offset = Offset(
      controlsLeft,
      math.max(0.0, controlsTop),
    );

    final boxSize = constraints.constrain(Size(maxWidth, totalHeight));
    if (overlay != null) {
      final left = overlayAtCorner ? overlayInset : videoLeft + overlayInset;
      (overlay.parentData! as MultiChildLayoutParentData).offset = Offset(
        left.clamp(0.0, math.max(0.0, maxWidth - overlay.size.width)),
        overlayInset.clamp(
          0.0,
          math.max(0.0, boxSize.height - overlay.size.height),
        ),
      );
    }

    size = boxSize;
  }

  /// 控制栏顶端的位置：让开叠层的同时必须整条留在盒子内。
  ///
  /// 高度不够时优先保住控制栏：它被裁掉的下半截既看不见也点不到。极矮窗口里
  /// 给叠层预留整条高度会把控制行顶出盒子（#1160）；叠层改由 [performLayout]
  /// 里的左侧让位避开首行按钮（#1177）。
  double _controlsTop(double preferred, double controlsHeight) {
    if (!constraints.hasBoundedHeight) return math.max(0.0, preferred);
    final cap = math.max(0.0, constraints.maxHeight - controlsHeight);
    return math.max(0.0, math.min(preferred, cap));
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

  /// 先画画面左右两侧的底带，再让子节点覆盖中间的画面与控制栏。
  ///
  /// 画面按高度收缩后比盒子窄时会居中，两侧露出父级背景：浅色主题下与深色
  /// 画面交界处形成一条突兀的亮带（#1318 目标五）。底带只铺在画面自身的
  /// 竖向范围内、不进入画面矩形，因此不遮画面、不改变命中测试。
  @override
  void paint(PaintingContext context, Offset offset) {
    final rect = _surfaceRect;
    final paint = _bandPaint;
    if (paint != null && rect != null) {
      final leftBand = rect.left;
      if (leftBand > 0) {
        context.canvas.drawRect(
          Rect.fromLTRB(
            offset.dx,
            offset.dy + rect.top,
            offset.dx + leftBand,
            offset.dy + rect.bottom,
          ),
          paint,
        );
      }
      final rightBand = size.width - rect.right;
      if (rightBand > 0) {
        context.canvas.drawRect(
          Rect.fromLTRB(
            offset.dx + rect.right,
            offset.dy + rect.top,
            offset.dx + size.width,
            offset.dy + rect.bottom,
          ),
          paint,
        );
      }
    }
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
