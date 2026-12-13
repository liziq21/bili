import 'package:material_ui/material_ui.dart';

import '../../../../l10n/localization_file/app_localizations.dart';
import '../../../../ui/common/name_input_dialog.dart';

class const _RenamePlaylistDialog({required final String initialName})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return NameInputDialog(
      title: l10n.renamePlaylistConfirm,
      label: l10n.name,
      initialValue: initialName,
      maxLength: 60,
      confirmLabel: l10n.save,
      cancelLabel: l10n.cancel,
    );
  }
}

Future<String?> showRenamePlaylistDialog(
  BuildContext context, {
  required String initialName,
}) => showDialog<String>(
  context: context,
  builder: (_) => _RenamePlaylistDialog(initialName: initialName),
);
