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
        builder: (context, controller) => ListView.separated(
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
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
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
    );
  }
}
