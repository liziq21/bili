import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/repository/local_library_repository.dart';
import '../../database/app_database.dart';
import '../../design/design.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import '../../ui/common/empty_state.dart';
import '../../ui/common/name_input_dialog.dart';

/// Shows the local playlists that belong to [sourceId] and appends [video] to
/// the selected playlist. A new playlist can be created from the same dialog.
///
/// The dialog only closes after the repository confirms the append. Database
/// failures remain visible in the dialog so a failed write cannot look like a
/// successful playlist action.
Future<void> showLocalPlaylistPicker(
  BuildContext context, {
  required String sourceId,
  required VideoModel video,
}) async {
  if (!context.mounted) return;
  final repository = context.read<LocalLibraryRepository>();
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => _LocalPlaylistPickerDialog(
      repository: repository,
      sourceId: sourceId,
      video: video,
    ),
  );
}

class const _LocalPlaylistPickerDialog({
  required final LocalLibraryRepository repository,
  required final String sourceId,
  required final VideoModel video,
}) extends StatefulWidget {
  @override
  State<_LocalPlaylistPickerDialog> createState() =>
      _LocalPlaylistPickerDialogState();
}

class _LocalPlaylistPickerDialogState()
    extends State<_LocalPlaylistPickerDialog> {
  final _log = Logger('PlaylistPicker');
  late Stream<List<LocalPlaylistEntity>> _playlists;
  String? _error;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _playlists = widget.repository.watchPlaylists();
  }

  @override
  Widget build(BuildContext context) {
    // `$styles` 是全局静态，不订阅主题；下面 StreamBuilder 里的错误文字要在
    // 切主题后换色，这里显式建立依赖，否则它会留着旧色板。
    Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.addToPlaylistTitle),
      content: SizedBox(
        width: 420,
        child: StreamBuilder<List<LocalPlaylistEntity>>(
          stream: _playlists,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const SizedBox(
                height: 120,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError) {
              return _PickerMessage(
                message: l10n.playlistLoadFailed,
                actionLabel: l10n.retry,
                onAction: _retry,
              );
            }

            final playlists = (snapshot.data ?? const <LocalPlaylistEntity>[])
                .where((playlist) => playlist.sourceId == widget.sourceId)
                .toList(growable: false);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error case final error?) ...[
                  Text(
                    error,
                    style: $styles.text.bodySmall.copyWith(
                      color: $styles.colors.errorText,
                    ),
                  ),
                  SizedBox(height: $styles.insets.xs),
                ],
                if (playlists.isEmpty)
                  _PickerMessage(message: l10n.noPlaylistsYet)
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 360),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: playlists.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final playlist = playlists[index];
                        final addToPlaylist = _isSaving
                            ? null
                            : () {
                                HapticFeedback.lightImpact();
                                _appendTo(playlist);
                              };
                        return Tooltip(
                          message: l10n.addToNamedPlaylist(playlist.name),
                          child: Semantics(
                            button: true,
                            enabled: !_isSaving,
                            label: l10n.addToNamedPlaylistLong(playlist.name),
                            onTap: addToPlaylist,
                            excludeSemantics: true,
                            child: ListTile(
                              enabled: !_isSaving,
                              leading: const Icon(AppIcons.videoLibrary),
                              title: Text(playlist.name),
                              onTap: addToPlaylist,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                SizedBox(height: $styles.insets.xs),
                OutlinedButton.icon(
                  onPressed: _isSaving
                      ? null
                      : () {
                          HapticFeedback.lightImpact();
                          _createPlaylist();
                        },
                  icon: const Icon(AppIcons.add),
                  label: Text(l10n.newPlaylist),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
      ],
    );
  }

  void _retry() {
    if (!mounted) return;
    setState(() {
      _playlists = widget.repository.watchPlaylists();
      _error = null;
    });
  }

  Future<void> _appendTo(LocalPlaylistEntity playlist) async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await widget.repository.addToPlaylist(
        playlistId: playlist.internalId,
        sourceId: widget.sourceId,
        video: widget.video,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
    } on Object catch (error, stackTrace) {
      _log.warning('Failed to append video to playlist', error, stackTrace);
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      setState(() {
        _isSaving = false;
        _error = l10n.operationFailedRetry;
      });
    }
  }

  Future<void> _createPlaylist() async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });
    final name = await _showPlaylistNameDialog(context);
    if (!mounted) return;
    if (name == null) {
      setState(() => _isSaving = false);
      return;
    }
    try {
      final playlistId = await widget.repository.createPlaylist(
        widget.sourceId,
        name,
      );
      await widget.repository.addToPlaylist(
        playlistId: playlistId,
        sourceId: widget.sourceId,
        video: widget.video,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
    } on Object catch (error, stackTrace) {
      _log.warning(
        'Failed to create playlist or append video',
        error,
        stackTrace,
      );
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      setState(() {
        _isSaving = false;
        _error = l10n.operationFailedRetry;
      });
    }
  }
}

class const _PickerMessage({
  required final String message,
  final String? actionLabel,
  final VoidCallback? onAction,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final action = onAction;
    return EmptyState(
      message: message,
      padding: EdgeInsets.symmetric(vertical: $styles.insets.md),
      action: action == null
          ? null
          : TextButton(onPressed: action, child: Text(actionLabel!)),
    );
  }
}

Future<String?> _showPlaylistNameDialog(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (_) => const _PlaylistNameDialog(),
  );
}

class const _PlaylistNameDialog() extends StatelessWidget {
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
      submitHaptic: true,
    );
  }
}
