import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../design/design.dart';
import '../data/model/media_source_definition.dart';
import '../l10n/localization_file/app_localizations.dart';
import '../l10n/source_name_resolver.dart';
import '../main.dart';

/// 数据源切换下拉按钮。
///
/// 发现页、订阅动态页与搜索页共用：这三页的内容都来自当前选中的来源，
/// 切换入口必须跟着内容走，而不是只在发现页提供。
class const MediaSourceSelector({
  super.key,
  required final List<MediaSourceDefinition> sources,

  /// 当前来源；null 表示没有有效选中值（尚未选择或已选来源不再可用）。
  required final String? activeSourceId,
  required final ValueChanged<String> onSourceChanged,

  /// 选择器整体可占用的最大宽度；null 表示按内容宽度。
  ///
  /// `DropdownButton` 把条目放在 `Row` 的非 flex 槽位里，条目拿到的是无界主轴
  /// 约束，条目文字上的 `TextOverflow.ellipsis` 因此不生效，整行会被最长的来源
  /// 名撑宽。窄屏或大字号下这会把同排内容挤到 0 宽。给出上限后选择器按内容收缩，
  /// 超出上限时在内部省略来源名。
  final double? maxWidth,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    // 没有注册本地化委托时（只在测试树里出现）回退到生成的英文资源，
    // 而不是在源码里再抄一份文案。
    final l10n =
        AppLocalizations.of(context) ??
        lookupAppLocalizations(const Locale('en'));
    final names =
        context.read<SourceNameResolver?>() ?? fallbackSourceNameResolver;

    final semanticLabel = l10n.switchDataSource;
    final maxWidth = this.maxWidth;
    final labelStyle = $styles.text.title2.copyWith(
      fontWeight: FontWeight.bold,
      color: colorScheme.onSurface,
    );
    final labels = [
      for (final source in sources)
        names.sourceName(context, source.id, fallback: source.fallbackName),
    ];

    // 空清单没有可选项，一个没有条目的下拉既显示不了当前值也打不开菜单。
    // 这里只报告「没有可切换的来源」，不读取 `sources.first`。
    if (sources.isEmpty) return const SizedBox.shrink();

    // 持久化的来源可能已被移除：此时把 `value` 置空让按钮显示提示，避免
    // `DropdownButton` 的 value/items 匹配断言。不能在这里调用
    // `onSourceChanged`——换源只能由用户操作触发，静默改写外层状态会让
    // 「已选来源」与用户看到的按钮不一致。
    final activeId = activeSourceId;
    final hasActiveSource =
        activeId != null && sources.any((source) => source.id == activeId);

    final dropdown = DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: hasActiveSource ? activeId : null,
        hint: hasActiveSource
            ? null
            : Text(
                l10n.selectSource,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: labelStyle,
              ),
        isDense: true,
        // 展开让条目拿到有界宽度，省略才会生效；没有宽度上限的调用点保持按
        // 内容定宽，不占用顶栏剩余空间。
        isExpanded: maxWidth != null,
        // 菜单宽度默认取按钮宽度：按钮被预算截断时菜单会跟着截断，长名称在选择
        // 列表里就分不出来。有预算时按最宽的来源名单独定宽（超出屏幕的部分由
        // `DropdownButton` 自己夹住）。
        menuWidth: maxWidth == null
            ? null
            : _menuWidth(context, labels, labelStyle),
        icon: Icon(AppIcons.dropDown, color: colorScheme.onSurfaceVariant),
        items: [
          for (final (index, source) in sources.indexed)
            DropdownMenuItem<String>(
              value: source.id,
              child: Text(
                labels[index],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: labelStyle,
              ),
            ),
        ],
        onChanged: (newSource) {
          if (newSource == null || newSource == activeSourceId) return;
          HapticFeedback.selectionClick();
          onSourceChanged(newSource);
        },
      ),
    );

    return Tooltip(
      message: l10n.switchDataSource,
      // 不排除子语义：`DropdownButton` 自己的选中值与 tap 动作必须保留，否则
      // 读屏用户听得到当前来源却打不开菜单。这里只补 label/hint 作上下文。
      child: Semantics(
        label: semanticLabel,
        hint: l10n.switchVideoMediaSource,
        // `isDense` 把 `DropdownButton` 压到文字行高（默认 24dp），它内部的
        // `InkWell` 就是命中区，所以换源入口比旁边的 48dp 菜单按钮难点中得多。
        // 这里把宽高下限都抬到 48dp；短来源名不会把命中区压窄，大字号下
        // `_denseButtonHeight` 更高时仍按内容增高，不会被裁掉。
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: kMinInteractiveDimension,
            minHeight: kMinInteractiveDimension,
          ),
          // `IntrinsicWidth` 让选择器在上限内按内容收缩：文字放得下时不多占一格，
          // 放不下时把上限当作可用宽度交给 `isExpanded` 的条目去省略。
          child: maxWidth == null
              ? dropdown
              : ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: IntrinsicWidth(child: dropdown),
                ),
        ),
      ),
    );
  }

  /// 下拉菜单的宽度：容下最宽的来源名，再加条目内边距。
  ///
  /// 菜单宽度默认取按钮宽度，按钮被预算截断后菜单会跟着截断。这里按文字实际
  /// 绘制宽度定宽：菜单项在浮层里按 `DropdownButton` 的 `style`（默认
  /// `titleMedium`）渲染，按钮本身按外层 `DefaultTextStyle` 渲染，两者字距可能
  /// 不同，取较宽的那个，避免测量值比实际布局少几十个百分之一 em 而仍然截断。
  static double _menuWidth(
    BuildContext context,
    List<String> labels,
    TextStyle style,
  ) {
    final theme = Theme.of(context);
    final menuStyle = (theme.textTheme.titleMedium ?? style).merge(style);
    final buttonStyle = DefaultTextStyle.of(context).style.merge(style);
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    var widest = 0.0;
    for (final candidate in [menuStyle, buttonStyle]) {
      for (final label in labels) {
        painter.text = TextSpan(text: label, style: candidate);
        painter.layout();
        widest = math.max(widest, painter.width);
      }
    }
    painter.dispose();
    return widest.ceilToDouble() + _menuItemHorizontalPadding;
  }

  /// `DropdownButton` 给每个菜单项的左右内边距之和（其内部 `_kMenuItemPadding`）。
  static const double _menuItemHorizontalPadding = 32;
}
