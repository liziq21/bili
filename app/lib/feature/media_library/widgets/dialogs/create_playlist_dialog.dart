import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/localization_file/app_localizations.dart';
import '../../../../l10n/source_name_resolver.dart';
import '../../../../providers/media_sources_provider.dart';
import '../../../../ui/common/name_input_dialog.dart';

typedef PlaylistRequest = ({String sourceId, String name});

class const _CreatePlaylistDialog({
  required final List<MediaSourceDefinition> definitions,
  required final String? initialSourceId,
}) extends StatefulWidget {
  @override
  State<_CreatePlaylistDialog> createState() => _CreatePlaylistDialogState();
}

class _CreatePlaylistDialogState() extends State<_CreatePlaylistDialog> {
  late final ValueNotifier<String?> _sourceId;

  @override
  void initState() {
    super.initState();
    _sourceId = ValueNotifier(
      widget.definitions.any(
            (definition) => definition.id == widget.initialSourceId,
          )
          ? widget.initialSourceId
          : widget.definitions.first.id,
    );
  }

  @override
  void dispose() {
    _sourceId.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return NameInputDialog(
      title: l10n.newPlaylist,
      label: l10n.name,
      hintText: l10n.playlistNameRequired,
      maxLength: 60,
      confirmLabel: l10n.create,
      cancelLabel: l10n.cancel,
      requiredMessage: l10n.playlistNameRequired,
      leading: ValueListenableBuilder<String?>(
        valueListenable: _sourceId,
        builder: (context, value, _) => InputDecorator(
          decoration: InputDecoration(labelText: l10n.source),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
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
              onChanged: (value) => _sourceId.value = value,
            ),
          ),
        ),
      ),
      onConfirm: (name) {
        final sourceId = _sourceId.value;
        if (sourceId == null) return;
        Navigator.of(context).pop((sourceId: sourceId, name: name));
      },
    );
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
    builder: (_) => _CreatePlaylistDialog(
      definitions: definitions,
      initialSourceId: initialSourceId,
    ),
  );
}
