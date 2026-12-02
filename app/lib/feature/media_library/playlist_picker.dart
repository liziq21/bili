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
                              leading: const Icon(AppIcons.queue),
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
    return Padding(
      padding: EdgeInsets.symmetric(vertical: $styles.insets.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: $styles.text.body.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          if (onAction != null) ...[
            SizedBox(height: $styles.insets.xs),
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

Future<String?> _showPlaylistNameDialog(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (_) => const _PlaylistNameDialog(),
  );
}

class const _PlaylistNameDialog() extends StatefulWidget {
  @override
  State<_PlaylistNameDialog> createState() => _PlaylistNameDialogState();
}

class _PlaylistNameDialogState() extends State<_PlaylistNameDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // `$styles` 是全局静态，不订阅主题；下面 StreamBuilder 里的错误文字要在
    // 切主题后换色，这里显式建立依赖，否则它会留着旧色板。
    Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.newPlaylist),
      content: TextField(
        controller: _controller,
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
        onSubmitted: (_) {
          HapticFeedback.lightImpact();
          _submit();
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        // 名称必填：空名称时按钮禁用，而不是点下去静默无反应。
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (context, value, _) => FilledButton(
            onPressed: value.text.trim().isEmpty
                ? null
                : () {
                    HapticFeedback.lightImpact();
                    _submit();
                  },
            child: Text(l10n.create),
          ),
        ),
      ],
    );
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      // 键盘提交绕得过禁用按钮，用同一条校验文案回应，不再静默返回。
      setState(
        () => _error = AppLocalizations.of(context)!.playlistNameRequired,
      );
      return;
    }
    Navigator.of(context).pop(name);
  }
}
