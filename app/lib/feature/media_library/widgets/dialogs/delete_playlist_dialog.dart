import 'package:material_ui/material_ui.dart';

import '../../../../l10n/localization_file/app_localizations.dart';

/// 删除播放列表前的确认。返回 `true` 才允许删除。
Future<bool> confirmDeletePlaylist(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      return AlertDialog(
        title: Text(l10n.deletePlaylistConfirm),
        content: Text(l10n.deletePlaylistNote),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      );
    },
  );
  return confirmed ?? false;
}
