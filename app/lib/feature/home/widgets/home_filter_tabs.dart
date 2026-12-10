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

  /// 横向内容溢出时右侧渐隐提示的 Key，供测试断言「还能继续滚动」的提示存在。
  static const trailingFadeKey = Key('home-filter-tabs-trailing-fade');

  /// 已向右滚动、左侧还有内容时的渐隐提示 Key。
  static const leadingFadeKey = Key('home-filter-tabs-leading-fade');

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return SizedBox(
      height: heightFor(context),
      child: HorizontalWheelScroll(
        builder: (context, controller) => _OverflowFade(
          // 渐隐要融进应用栏底色，否则会露出一块和顶栏不同的色带。
          color: colorScheme.surface,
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
class const _OverflowFade({
  required final Widget child,
  required final Color color,
}) extends StatefulWidget {
  @override
  State<_OverflowFade> createState() => _OverflowFadeState();
}

class _OverflowFadeState() extends State<_OverflowFade> {
  var _hasBefore = false;
  var _hasAfter = false;

  bool _sync(ScrollMetrics metrics) {
    final hasBefore = metrics.extentBefore > 0.5;
    final hasAfter = metrics.extentAfter > 0.5;
    if (hasBefore != _hasBefore || hasAfter != _hasAfter) {
      setState(() {
        _hasBefore = hasBefore;
        _hasAfter = hasAfter;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final fadeWidth = $styles.insets.md;

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) => _sync(notification.metrics),
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) => _sync(notification.metrics),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            widget.child,
            if (_hasBefore)
              Positioned(
                key: HomeFilterTabs.leadingFadeKey,
                top: 0,
                bottom: 0,
                left: 0,
                width: fadeWidth,
                child: IgnorePointer(
                  child: _FadeEdge(color: widget.color, fromLeft: true),
                ),
              ),
            if (_hasAfter)
              Positioned(
                key: HomeFilterTabs.trailingFadeKey,
                top: 0,
                bottom: 0,
                right: 0,
                width: fadeWidth,
                child: IgnorePointer(
                  child: _FadeEdge(color: widget.color, fromLeft: false),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 一侧透明、另一侧为底色的一小块渐变。
class const _FadeEdge({
  required final Color color,
  required final bool fromLeft,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: fromLeft ? Alignment.centerLeft : Alignment.centerRight,
          end: fromLeft ? Alignment.centerRight : Alignment.centerLeft,
          colors: [color, color.withValues(alpha: 0)],
        ),
      ),
    );
  }
}
