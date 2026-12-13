import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/localization_file/app_localizations.dart';
import '../../../../l10n/source_name_resolver.dart';
import '../../../../main.dart';
import '../../../../providers/media_sources_provider.dart';

typedef PlaylistRequest = ({String sourceId, String name});

class const CreatePlaylistDialog({
  super.key,
  required final List<MediaSourceDefinition> definitions,
  required final String? initialSourceId,
}) extends StatefulWidget {
  @override
  State<CreatePlaylistDialog> createState() => _CreatePlaylistDialogState();
}

class _CreatePlaylistDialogState() extends State<CreatePlaylistDialog> {
  late final TextEditingController _nameController;
  String? _sourceId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _sourceId =
        widget.definitions.any(
          (definition) => definition.id == widget.initialSourceId,
        )
        ? widget.initialSourceId
        : widget.definitions.first.id;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.newPlaylist),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _sourceId,
            decoration: InputDecoration(labelText: l10n.source),
            items: [
              for (final definition in widget.definitions)
                DropdownMenuItem(
                  value: definition.id,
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
            onChanged: (value) => setState(() => _sourceId = value),
          ),
          SizedBox(height: $styles.insets.sm),
          TextField(
            controller: _nameController,
            autofocus: true,
            maxLength: 60,
            decoration: InputDecoration(
              labelText: l10n.name,
              // 失焦提示与校验错误是同一句，有错误时只留一处。
              hintText: _error == null ? l10n.playlistNameRequired : null,
              errorText: _error,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        // 名称必填：空名称时按钮禁用，而不是点下去静默无反应。
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _nameController,
          builder: (context, value, _) => FilledButton(
            onPressed: value.text.trim().isEmpty ? null : _submit,
            child: Text(l10n.create),
          ),
        ),
      ],
    );
  }

  void _submit() {
    final sourceId = _sourceId;
    final name = _nameController.text.trim();
    if (sourceId == null) return;
    if (name.isEmpty) {
      // 键盘提交绕得过禁用按钮，用同一条校验文案回应，不再静默返回。
      setState(
        () => _error = AppLocalizations.of(context)!.playlistNameRequired,
      );
      return;
    }
    Navigator.of(context).pop((sourceId: sourceId, name: name));
  }
}

Future<PlaylistRequest?> showCreatePlaylistDialog(
  BuildContext context, {
  required String? initialSourceId,
}) {
  final definitions = context.read<MediaSourceCatalog>().definitions;
  if (definitions.isEmpty) return Future.value();
  return showDialog<PlaylistRequest>(
    context: context,
    builder: (_) => CreatePlaylistDialog(
      definitions: definitions,
      initialSourceId: initialSourceId,
    ),
  );
}
