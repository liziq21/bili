import 'package:material_ui/material_ui.dart';

import '../../../../l10n/localization_file/app_localizations.dart';
import '../../../../ui/common/name_input_dialog.dart';

class const _GroupDialog({required final String initialValue})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return NameInputDialog(
      title: l10n.setGroup,
      label: l10n.groupName,
      hintText: l10n.groupNameHint,
      initialValue: initialValue,
      maxLength: 40,
      confirmLabel: l10n.save,
      cancelLabel: l10n.cancel,
      allowEmpty: true,
    );
  }
}

Future<String?> showGroupDialog(
  BuildContext context, {
  required String initialValue,
}) => showDialog<String>(
  context: context,
  builder: (_) => _GroupDialog(initialValue: initialValue),
);
