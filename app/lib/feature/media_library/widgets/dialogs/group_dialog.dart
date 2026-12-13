import 'package:material_ui/material_ui.dart';

import '../../../../l10n/localization_file/app_localizations.dart';

class const GroupDialog({super.key, required final String initialValue})
    extends StatefulWidget {
  @override
  State<GroupDialog> createState() => _GroupDialogState();
}

class _GroupDialogState() extends State<GroupDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.setGroup),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 40,
        decoration: InputDecoration(
          labelText: l10n.groupName,
          hintText: l10n.groupNameHint,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.save)),
      ],
    );
  }

  void _submit() => Navigator.of(context).pop(_controller.text.trim());
}

Future<String?> showGroupDialog(
  BuildContext context, {
  required String initialValue,
}) => showDialog<String>(
  context: context,
  builder: (_) => GroupDialog(initialValue: initialValue),
);
