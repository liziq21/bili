import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../l10n/source_name_resolver.dart';
import '../../../main.dart';
import '../../../providers/media_sources_provider.dart';

/// 当前 tab 的来源作用域条：左侧显示已选来源，右侧按钮打开来源选择。
///
/// 挂在 `TabBar` 之下而不是页面顶部，否则切 tab 时 `TabBar` 会随它上下跳动。
/// 选择动作由本组件发起，页面只负责保存 `sourceId`。
class const LibraryScopeBar({
  super.key,
  required final String? sourceId,
  required final ValueChanged<String?> onSourceChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final label = _sourceLabel(context, sourceId);
    final catalog = context.read<MediaSourceCatalog>();
    return Padding(
      padding: EdgeInsets.fromLTRB(
        $styles.insets.sm,
        $styles.insets.xs,
        $styles.insets.sm,
        0,
      ),
      child: Row(
        children: [
          Icon(AppIcons.filter, color: $styles.colors.onSurfaceVariant),
          SizedBox(width: $styles.insets.xs),
          Expanded(
            child: Text(
              label == null ? l10n.allSources : l10n.sourceLabel(label),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: $styles.text.bodySmall.copyWith(
                color: $styles.colors.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(
            onPressed: catalog.definitions.isEmpty
                ? null
                : () => _pickSource(context),
            child: Text(l10n.filter),
          ),
        ],
      ),
    );
  }

  static String? _sourceLabel(BuildContext context, String? sourceId) {
    if (sourceId == null) return null;
    final definition = context.read<MediaSourceCatalog>().find(sourceId);
    final fallback =
        definition?.name ?? AppLocalizations.of(context)!.unknownSource;
    return (context.read<SourceNameResolver?>() ?? fallbackSourceNameResolver)
        .sourceName(context, sourceId, fallback: fallback);
  }

  Future<void> _pickSource(BuildContext context) async {
    final selected = await showSourcePickerDialog(context);
    if (selected == null) return;
    onSourceChanged(selected.sourceId);
  }
}

/// 打开来源选择弹窗。
///
/// 返回 `null` 表示用户取消；`(sourceId: null)` 表示用户选了「全部来源」——
/// 两者必须区分，取消不能把筛选重置成全量。
Future<({String? sourceId})?> showSourcePickerDialog(BuildContext context) {
  final catalog = context.read<MediaSourceCatalog>();
  return showDialog<({String? sourceId})>(
    context: context,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      return AlertDialog(
        title: Text(l10n.selectSource),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 360),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SimpleDialogOption(
                  onPressed: () => Navigator.of(context).pop((sourceId: null)),
                  child: Text(l10n.allSources),
                ),
                for (final definition in catalog.definitions)
                  SimpleDialogOption(
                    onPressed: () =>
                        Navigator.of(context).pop((sourceId: definition.id)),
                    child: Text(
                      (context.read<SourceNameResolver?>() ??
                              fallbackSourceNameResolver)
                          .sourceName(
                            context,
                            definition.id,
                            fallback: definition.name,
                          ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
