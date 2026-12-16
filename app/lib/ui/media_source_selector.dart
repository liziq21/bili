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
  required final String activeSourceId,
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
    final l10n = AppLocalizations.of(context);
    final names =
        context.read<SourceNameResolver?>() ?? fallbackSourceNameResolver;

    final semanticLabel = l10n?.switchDataSource ?? 'Switch source';
    final maxWidth = this.maxWidth;

    final dropdown = DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: activeSourceId,
        isDense: true,
        // 展开让条目拿到有界宽度，省略才会生效；没有宽度上限的调用点保持按
        // 内容定宽，不占用顶栏剩余空间。
        isExpanded: maxWidth != null,
        icon: Icon(AppIcons.dropDown, color: colorScheme.onSurfaceVariant),
        items: [
          for (final source in sources)
            DropdownMenuItem<String>(
              value: source.id,
              child: Text(
                names.sourceName(
                  context,
                  source.id,
                  fallback: source.fallbackName,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: $styles.text.title2.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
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
      message: l10n?.switchDataSource ?? 'Switch source',
      // 不排除子语义：`DropdownButton` 自己的选中值与 tap 动作必须保留，否则
      // 读屏用户听得到当前来源却打不开菜单。这里只补 label/hint 作上下文。
      child: Semantics(
        label: semanticLabel,
        hint: l10n?.switchVideoMediaSource ?? 'Switch video and media source',
        // `isDense` 把 `DropdownButton` 压到文字行高（默认 24dp），它内部的
        // `InkWell` 就是命中区，所以换源入口比旁边的 48dp 菜单按钮难点中得多。
        // 这里把高度下限抬到 48dp；大字号下 `_denseButtonHeight` 更高时仍按内容
        // 增高，不会被裁掉。
        child: ConstrainedBox(
          constraints: const BoxConstraints(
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
}
