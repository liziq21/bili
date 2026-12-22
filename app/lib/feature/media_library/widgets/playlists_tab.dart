import 'package:material_ui/material_ui.dart';

import '../../../data/repository/local_library_repository.dart';
import '../../../database/app_database.dart';
import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../routing/navigation_callbacks.dart';
import 'library_message.dart';
import 'playlist_items_view.dart';

class const PlaylistsTab({
  super.key,
  required final LocalLibraryRepository repository,
  required final Stream<List<LocalPlaylistEntity>> stream,
  required final String? sourceId,
  required final String? Function(String?) sourceName,
  final MediaLibraryVideoNavCallback? onVideoTap,
  final PlayPlaylistCallback? onPlayPlaylist,
  required final VoidCallback onRetry,
  required final bool busy,
  required final Future<void> Function() onCreate,
  required final Future<void> Function(LocalPlaylistEntity playlist) onDelete,
  required final Future<void> Function(LocalPlaylistEntity playlist) onRename,
  required final Future<void> Function(LocalPlaylistEntity playlist)
  onAddBookmarks,
  required final Future<void> Function(LocalPlaylistItemEntity item)
  onRemoveItem,
  required final Future<void> Function(
    LocalPlaylistItemEntity item,
    int fromIndex,
    int toIndex,
  )
  onMoveItem,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return StreamBuilder<List<LocalPlaylistEntity>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return LibraryMessage(
            icon: AppIcons.videoLibrary,
            message: l10n.loadingPlaylists,
            loading: true,
          );
        }
        if (snapshot.hasError) {
          return LibraryMessage(
            icon: AppIcons.error,
            message: l10n.playlistLoadFailed,
            action: (label: l10n.retry, onPressed: onRetry),
          );
        }
        final playlists = (snapshot.data ?? const <LocalPlaylistEntity>[])
            .where(
              (playlist) => sourceId == null || playlist.sourceId == sourceId,
            )
            .toList(growable: false);
        if (playlists.isEmpty) {
          return LibraryMessage(
            icon: AppIcons.videoLibrary,
            message: l10n.noPlaylistsYet,
            action: (label: l10n.newPlaylist, onPressed: onCreate),
          );
        }
        // 卡片本身也懒挂载：播放列表很多时，视口外的卡片不会创建
        // PlaylistItemsView，也就不会订阅各自的条目流。
        return ListView.builder(
          padding: EdgeInsets.only(bottom: $styles.insets.md),
          itemCount: playlists.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: EdgeInsets.fromLTRB(
                  $styles.insets.sm,
                  $styles.insets.xs,
                  $styles.insets.sm,
                  0,
                ),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : onCreate,
                    icon: const Icon(AppIcons.add),
                    label: Text(l10n.newPlaylist),
                  ),
                ),
              );
            }
            final playlist = playlists[index - 1];
            return _PlaylistCard(
              key: ValueKey(playlist.internalId),
              repository: repository,
              playlist: playlist,
              sourceName: sourceName(playlist.sourceId),
              sourceId: playlist.sourceId,
              onVideoTap: onVideoTap,
              onPlayPlaylist: onPlayPlaylist,
              onRetry: onRetry,
              busy: busy,
              onDelete: () => onDelete(playlist),
              onRename: () => onRename(playlist),
              onAddBookmarks: () => onAddBookmarks(playlist),
              onRemoveItem: onRemoveItem,
              onMoveItem: onMoveItem,
            );
          },
        );
      },
    );
  }
}

class const _PlaylistCard({
  super.key,
  required final LocalLibraryRepository repository,
  required final LocalPlaylistEntity playlist,
  required final String? sourceName,
  required final String sourceId,
  final MediaLibraryVideoNavCallback? onVideoTap,
  final PlayPlaylistCallback? onPlayPlaylist,
  required final VoidCallback onRetry,
  required final bool busy,
  required final VoidCallback onDelete,
  required final VoidCallback onAddBookmarks,
  required final VoidCallback onRename,
  required final Future<void> Function(LocalPlaylistItemEntity item)
  onRemoveItem,
  required final Future<void> Function(
    LocalPlaylistItemEntity item,
    int fromIndex,
    int toIndex,
  )
  onMoveItem,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Card(
      margin: EdgeInsets.fromLTRB(
        $styles.insets.sm,
        $styles.insets.xs,
        $styles.insets.sm,
        0,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              $styles.insets.sm,
              $styles.insets.xs,
              $styles.insets.xxs,
              $styles.insets.xxs,
            ),
            child: Row(
              children: [
                Icon(AppIcons.videoLibrary, color: $styles.colors.accentText),
                SizedBox(width: $styles.insets.xs),
                Expanded(
                  child: Text(
                    playlist.name,
                    style: $styles.text.bodyBold.copyWith(
                      color: $styles.colors.onSurfaceStrong,
                    ),
                  ),
                ),
                PopupMenuButton<_PlaylistAction>(
                  tooltip: l10n.playlistActions,
                  onSelected: (action) {
                    switch (action) {
                      case _PlaylistAction.addBookmarks:
                        if (!busy) onAddBookmarks();
                      case _PlaylistAction.delete:
                        if (!busy) onDelete();
                      case _PlaylistAction.rename:
                        if (!busy) onRename();
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: _PlaylistAction.addBookmarks,
                      enabled: !busy,
                      child: Text(l10n.addFromFavorites),
                    ),
                    PopupMenuItem(
                      value: _PlaylistAction.rename,
                      enabled: !busy,
                      child: Text(l10n.renamePlaylist),
                    ),
                    PopupMenuItem(
                      value: _PlaylistAction.delete,
                      enabled: !busy,
                      child: Text(l10n.deletePlaylist),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: $styles.insets.sm),
            child: Text(
              sourceName == null
                  ? playlist.sourceId
                  : l10n.sourceLabel(sourceName!),
              style: $styles.text.bodySmall.copyWith(
                color: $styles.colors.onSurfaceVariant,
              ),
            ),
          ),
          PlaylistItemsView(
            key: ValueKey('items-${playlist.internalId}'),
            repository: repository,
            playlistId: playlist.internalId,
            sourceId: sourceId,
            onVideoTap: onVideoTap,
            onPlayPlaylist: onPlayPlaylist,
            onRetry: onRetry,
            busy: busy,
            onRemoveItem: onRemoveItem,
            onMoveItem: onMoveItem,
          ),
        ],
      ),
    );
  }
}

enum _PlaylistAction() {
  addBookmarks,
  delete,
  rename,
}
