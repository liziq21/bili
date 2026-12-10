import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../main.dart';
import '../../../ui/common/horizontal_wheel_scroll.dart';
import '../bloc/home_bloc.dart';

/// 首页顶栏里的筛选项（即首页 tab）。
///
/// 它是导航而不是内容：放进 [AppBar.title] 而不是列表顶部常驻的
/// `SliverPersistentHeader`，顶栏因此只占一行，tab 也不会随内容滚出屏幕。
/// tab 很多时横向滚动，不换行、也不挤压右侧的数据源与设置按钮。
class const HomeFilterTabs({
  super.key,
  required final List<HomeFilter> filters,
  required final String activeFilterId,
  required final ValueChanged<HomeFilter> onSelected,
}) extends StatelessWidget {
  /// 一行 tab 需要的高度：文字行高 + chip 自身的上下内边距，且不低于 48 的
  /// 可点尺寸。
  ///
  /// 行高必须按 `fontSize * TextStyle.height` 算，不能只按字号估：bodySmall
  /// 的行高是 23（`23 / 14`），只按 14 号字算出来的槽位比内容矮，chip 会被压
  /// 到贴边——「tab 文字没有上下居中」就是这么来的。
  ///
  /// 这个值永远不超过默认顶栏的 56：[AppBar] 把 title 子树的文字缩放夹在
  /// 1.34 倍（`_kMaxTitleTextScaleFactor`），2 倍字号下这里读到的也只是 1.34，
  /// 算出来是 47 以内。所以顶栏不需要为它加高。
  ///
  /// 缩放作用在字号上而不是整行上：非线性缩放（Android 14+ 的大字号）下
  /// `scale(fontSize * height)` 与 `scale(fontSize) * height` 不相等，前者会让
  /// 行高与标签实际占的高度脱节。
  static double heightFor(BuildContext context) {
    final style = $styles.text.bodySmall;
    final lineHeight =
        MediaQuery.textScalerOf(context).scale(style.fontSize ?? 14) *
        (style.height ?? 1.4);
    return math.max(kMinInteractiveDimension, lineHeight + _chipPadding * 2);
  }

  /// `FilterChip` 在 Material 3 下的默认纵向内边距，不随布局尺度缩放。
  static const double _chipPadding = 8;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return SizedBox(
      height: heightFor(context),
      child: HorizontalWheelScroll(
        builder: (context, controller) => _OverflowFade(
          child: ListView.separated(
            controller: controller,
            scrollDirection: Axis.horizontal,
            itemCount: filters.length,
            separatorBuilder: (context, index) =>
                SizedBox(width: $styles.insets.xs),
            itemBuilder: (context, index) {
              final filter = filters[index];
              final isSelected = filter.id == activeFilterId;

              return Center(
                child: FilterChip(
                  selected: isSelected,
                  showCheckmark: false,
                  tooltip: filter.label,
                  label: Text(filter.label, textAlign: TextAlign.center),
                  labelStyle: $styles.text.bodySmall.copyWith(
                    fontWeight: isSelected
                        ? FontWeight.bold
                        : FontWeight.normal,
                    // 选中态是「accentFill 之上的文字」，取 R2.1 的配对角色
                    // onAccentFill；它不是压在 surface 上的强调文字，不能用
                    // accentText（亮色下只有 4.00:1，够图形不够文字）。
                    color: isSelected
                        ? $styles.colors.onAccentFill
                        : colorScheme.onSurface,
                  ),
                  selectedColor: $styles.colors.accentFill,
                  backgroundColor: colorScheme.surfaceContainerHighest,
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular($styles.corners.lg),
                  ),
                  onSelected: (_) {
                    HapticFeedback.selectionClick();
                    onSelected(filter);
                  },
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 横向内容溢出时在可继续滚动的边缘绘制渐隐，提示还有未显示的 chip。
///
/// 360 宽下第三个 tab 会完全落在视口外，且没有任何可滚动迹象。渐隐只在
/// 「该方向确实还有内容」时出现，因此宽屏上不会盖住最后一个 chip。
///
/// 只按「边缘是否还有可滚动距离」切换显隐：滚动位置每帧都变，但布尔状态只在
/// 越过两端时变化，避免滚动时每帧重建整棵 chip 树。
class const _OverflowFade({required final Widget child})
    extends StatefulWidget {
  @override
  State<_OverflowFade> createState() => _OverflowFadeState();
}

class _OverflowFadeState() extends State<_OverflowFade> {
  var _hasLeading = false;
  var _hasTrailing = false;

  bool _sync(ScrollMetrics metrics) {
    final hasLeading = metrics.extentBefore > 0.5;
    final hasTrailing = metrics.extentAfter > 0.5;
    if (hasLeading != _hasLeading || hasTrailing != _hasTrailing) {
      setState(() {
        _hasLeading = hasLeading;
        _hasTrailing = hasTrailing;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) => _sync(notification.metrics),
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) => _sync(notification.metrics),
        child: HomeFilterTabsFade(
          hasLeading: _hasLeading,
          hasTrailing: _hasTrailing,
          child: widget.child,
        ),
      ),
    );
  }
}

/// 在横向列表仍可继续滚动的边缘把内容渐隐到透明。
///
/// 用 [ShaderMask] 的 [BlendMode.dstIn] 降低内容自身的 alpha，而不是叠一块
/// 固定颜色的遮罩：应用栏在页面滚动前后会在 `surface` 与 `surfaceContainer`
/// 之间切换，写死任何一种都会在另一种状态下露出色带。
///
/// 渐隐边缘用 [AlignmentDirectional]，跟随列表自身的文字方向，RTL 下自动
/// 落到正确一侧，不需要额外的 `left`/`right` 分支。
class const HomeFilterTabsFade({
  super.key,
  required final bool hasLeading,
  required final bool hasTrailing,
  required final Widget child,
}) extends StatelessWidget {
  /// 渐隐最多占行宽的比例；极窄的行仍保留中间可见内容。
  static const double _maxFadeFraction = 0.4;

  @override
  Widget build(BuildContext context) {
    if (!hasLeading && !hasTrailing) return child;
    final textDirection = Directionality.of(context);
    // `dstIn` 只读取 shader 的 alpha，颜色本身不参与合成；从 ColorScheme 取一个
    // 前景色再清零 alpha，既避免硬编码色值，也让渐变两端 RGB 一致。
    final fadeColor = Theme.of(context).colorScheme.onSurface;

    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        final fade = bounds.width <= 0
            ? _maxFadeFraction
            : math.min($styles.insets.md / bounds.width, _maxFadeFraction);
        return _gradient(
          fade,
          fadeColor,
        ).createShader(bounds, textDirection: textDirection);
      },
      child: child,
    );
  }

  /// 暴露渐变构造，供测试锁定「边缘跟随文字方向」这一契约。
  @visibleForTesting
  LinearGradient gradientFor(double fade, Color color) =>
      _gradient(fade, color);

  LinearGradient _gradient(double fade, Color color) {
    final opaque = color;
    final clear = color.withValues(alpha: 0);
    final (colors, stops) = switch ((hasLeading, hasTrailing)) {
      (true, true) => (
        [clear, opaque, opaque, clear],
        [0.0, fade, 1 - fade, 1.0],
      ),
      (true, false) => ([clear, opaque], [0.0, fade]),
      (false, true) => ([opaque, clear], [1 - fade, 1.0]),
      (false, false) => ([opaque], const [0.0]),
    };

    return LinearGradient(
      begin: AlignmentDirectional.centerStart,
      end: AlignmentDirectional.centerEnd,
      colors: colors,
      stops: stops,
    );
  }
}
