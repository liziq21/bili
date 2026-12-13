import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/repository/local_library_repository.dart';
import '../../database/app_database.dart';
import '../../design/design.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../l10n/source_name_resolver.dart';
import '../../main.dart';
import '../../providers/media_sources_provider.dart';
import '../../routing/navigation_callbacks.dart';
import 'widgets/bookmarks_tab.dart';
import 'widgets/dialogs/bookmark_selection_dialog.dart';
import 'widgets/dialogs/create_playlist_dialog.dart';
import 'widgets/dialogs/group_dialog.dart';
import 'widgets/dialogs/rename_playlist_dialog.dart';
import 'widgets/playlists_tab.dart';
import 'widgets/subscriptions_tab.dart';
import 'widgets/watch_later_tab.dart';

/// The local-only library shell.
///
/// [history] is supplied by the existing history screen so its pagination and
/// source-aware navigation remain owned by the parent route. The other three
/// tabs read and write the source-scoped local-library repository directly.
class const LocalLibraryScreen({
  super.key,
  required final Widget history,
  final MediaLibraryVideoNavCallback? onVideoTap,
  final CreatorNavCallback? onCreatorTap,
  final PlayPlaylistCallback? onPlayPlaylist,
}) extends StatefulWidget {
  @override
  State<LocalLibraryScreen> createState() => _LocalLibraryScreenState();
}

class _LocalLibraryScreenState() extends State<LocalLibraryScreen> {
  final _log = Logger('LocalLibraryScreen');
  late final LocalLibraryRepository _repository;
  late Stream<List<LocalBookmarkEntity>> _bookmarks;
  late Stream<List<LocalSubscriptionEntity>> _subscriptions;
  late Stream<List<LocalPlaylistEntity>> _playlists;
  late Stream<List<LocalWatchLaterEntity>> _watchLater;

  int _tabIndex = 0;
  int _retry = 0;
  String? _sourceId;
  String? _operationError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _repository = context.read<LocalLibraryRepository>();
    _loadStreams();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final catalog = context.read<MediaSourceCatalog>();
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.mine)),
        body: Column(
          children: [
            if (_operationError case final error?) _OperationError(error),
            if (_busy) const LinearProgressIndicator(),
            TabBar(
              // 五个 tab 在窄屏上摊不开，「播放列表」这种四字标签会被挤成两行，
              // 改成可滚动后每项按内容取宽。
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              onTap: (index) {
                HapticFeedback.selectionClick();
                setState(() => _tabIndex = index);
              },
              tabs: [
                Tab(text: l10n.history),
                Tab(text: l10n.favorite),
                Tab(text: l10n.watchLater),
                Tab(text: l10n.playlists),
                Tab(text: l10n.follow),
              ],
            ),
            // 来源筛选属于当前 tab 的内容，挂在 TabBar 之下；放在上面会让
            // TabBar 随 tab 切换上下跳动，层级也颠倒。
            if (_tabIndex != 0) _scopeBar(catalog),
            Expanded(
              child: IndexedStack(
                index: _tabIndex,
                children: [
                  widget.history,
                  BookmarksTab(
                    key: ValueKey('bookmarks-$_retry'),
                    stream: _bookmarks,
                    sourceId: _sourceId,
                    sourceName: _sourceName,
                    onVideoTap: widget.onVideoTap,
                    onCreatorTap: widget.onCreatorTap,
                    onRetry: _retryStreams,
                    busy: _busy,
                    onRemove: (bookmark) => _runOperation(
                      () => _repository.setBookmark(
                        sourceId: bookmark.sourceId,
                        video: _videoFromBookmark(bookmark),
                        bookmarked: false,
                      ),
                    ),
                    onRemoveMany: (bookmarks) => _runOperation(
                      () => _repository.deleteBookmarks(
                        internalIds: bookmarks
                            .map((bookmark) => bookmark.internalId)
                            .toList(growable: false),
                      ),
                    ),
                  ),
                  WatchLaterTab(
                    key: ValueKey('watch-later-$_retry'),
                    stream: _watchLater,
                    sourceId: _sourceId,
                    sourceName: _sourceName,
                    onVideoTap: widget.onVideoTap,
                    onRetry: _retryStreams,
                    busy: _busy,
                    onRemove: (entry) => _runOperation(
                      () => _repository.setWatchLater(
                        sourceId: entry.sourceId,
                        video: _videoFromWatchLater(entry),
                        saved: false,
                      ),
                    ),
                  ),
                  PlaylistsTab(
                    key: ValueKey('playlists-$_retry'),
                    repository: _repository,
                    stream: _playlists,
                    sourceId: _sourceId,
                    sourceName: _sourceName,
                    onVideoTap: widget.onVideoTap,
                    onPlayPlaylist: widget.onPlayPlaylist,
                    onRetry: _retryStreams,
                    busy: _busy,
                    onCreate: _createPlaylist,
                    onDelete: (playlist) =>
                        _deletePlaylist(playlist.internalId),
                    onRename: _renamePlaylist,
                    onAddBookmarks: _addBookmarks,
                    onRemoveItem: (item) => _runOperation(
                      () => _repository.removePlaylistItem(item.internalId),
                    ),
                    onMoveItem: _movePlaylistItem,
                  ),
                  SubscriptionsTab(
                    key: ValueKey('subscriptions-$_retry'),
                    stream: _subscriptions,
                    sourceId: _sourceId,
                    sourceName: _sourceName,
                    onCreatorTap: widget.onCreatorTap,
                    onRetry: _retryStreams,
                    busy: _busy,
                    onUnsubscribe: (subscription) => _runOperation(
                      () => _repository.setSubscription(
                        sourceId: subscription.sourceId,
                        creator: CreatorProfile(
                          id: subscription.originalId,
                          name: subscription.name,
                          thumbnailUrl: subscription.thumbnailUrl,
                        ),
                        subscribed: false,
                      ),
                    ),
                    onSetGroup: _setSubscriptionGroup,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scopeBar(MediaSourceCatalog catalog) {
    final l10n = AppLocalizations.of(context)!;
    final sourceName = _sourceName(_sourceId);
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
              sourceName == null
                  ? l10n.allSources
                  : l10n.sourceLabel(sourceName),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: $styles.text.bodySmall.copyWith(
                color: $styles.colors.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(
            onPressed: catalog.definitions.isEmpty ? null : _chooseSource,
            child: Text(l10n.filter),
          ),
        ],
      ),
    );
  }

  String? _sourceName(String? sourceId) {
    if (sourceId == null) return null;
    final definition = context.read<MediaSourceCatalog>().find(sourceId);
    final fallback =
        definition?.name ?? AppLocalizations.of(context)!.unknownSource;
    return (context.read<SourceNameResolver?>() ?? fallbackSourceNameResolver)
        .sourceName(context, sourceId, fallback: fallback);
  }

  Future<void> _chooseSource() async {
    final catalog = context.read<MediaSourceCatalog>();
    final selected = await showDialog<({String? sourceId})>(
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
                    onPressed: () =>
                        Navigator.of(context).pop((sourceId: null)),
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
    if (!mounted || selected == null) return;
    setState(() {
      _sourceId = selected.sourceId;
    });
  }

  Future<void> _createPlaylist() => _runOperation(() async {
    final request = await showCreatePlaylistDialog(
      context,
      initialSourceId: _sourceId,
    );
    if (!mounted || request == null) return;
    await _repository.createPlaylist(request.sourceId, request.name);
  });

  Future<void> _renamePlaylist(LocalPlaylistEntity playlist) =>
      _runOperation(() async {
        final newName = await showRenamePlaylistDialog(
          context,
          initialName: playlist.name,
        );
        if (!mounted || newName == null) return;
        await _repository.renamePlaylist(playlist.internalId, newName);
      });

  Future<void> _deletePlaylist(int playlistId) => _runOperation(() async {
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
    if (mounted && confirmed == true) {
      await _repository.deletePlaylist(playlistId);
    }
  });

  Future<void> _addBookmarks(LocalPlaylistEntity playlist) =>
      _runOperation(() async {
        final l10n = AppLocalizations.of(context)!;
        final bookmarks = (await _repository.getBookmarks())
            .where((bookmark) => bookmark.sourceId == playlist.sourceId)
            .toList(growable: false);
        if (!mounted) return;
        if (bookmarks.isEmpty) {
          _reportError(l10n.noFavoritesFromSource);
          return;
        }
        final selected = await showDialog<List<LocalBookmarkEntity>>(
          context: context,
          builder: (_) => BookmarkSelectionDialog(bookmarks: bookmarks),
        );
        if (!mounted || selected == null || selected.isEmpty) return;
        await _repository.addVideosToPlaylist(
          playlistId: playlist.internalId,
          sourceId: playlist.sourceId,
          videos: selected.map(_videoFromBookmark).toList(growable: false),
        );
      });

  Future<void> _setSubscriptionGroup(LocalSubscriptionEntity subscription) =>
      _runOperation(() async {
        final groupName = await showGroupDialog(
          context,
          initialValue: subscription.groupName,
        );
        if (!mounted || groupName == null) return;
        await _repository.setSubscriptionGroup(
          subscription.sourceId,
          subscription.originalId,
          groupName,
        );
      });

  Future<void> _movePlaylistItem(
    LocalPlaylistItemEntity item,
    int fromIndex,
    int toIndex,
  ) => _runOperation(
    () => _repository.movePlaylistItem(
      playlistId: item.playlistId,
      fromIndex: fromIndex,
      toIndex: toIndex,
    ),
  );

  Future<void> _runOperation(Future<void> Function() operation) async {
    if (!mounted || _busy) return;
    setState(() {
      _busy = true;
      _operationError = null;
    });
    try {
      await operation();
    } on Object catch (error, stackTrace) {
      _log.warning('Local library operation failed', error, stackTrace);
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        _reportError(l10n.operationFailedRetry);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _reportError(String error) {
    if (!mounted) return;
    setState(() => _operationError = error);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error)));
  }

  void _retryStreams() {
    if (!mounted) return;
    setState(() {
      _retry++;
      _loadStreams();
    });
  }

  void _loadStreams() {
    _bookmarks = _repository.watchBookmarks();
    _subscriptions = _repository.watchSubscriptions();
    _playlists = _repository.watchPlaylists();
    _watchLater = _repository.watchWatchLater();
  }
}

class const _OperationError(final String message) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialBanner(
      content: Text(message),
      leading: Icon(AppIcons.error, color: Theme.of(context).colorScheme.error),
      actions: const [SizedBox.shrink()],
    );
  }
}

VideoModel _videoFromWatchLater(LocalWatchLaterEntity entry) => VideoModel(
  id: entry.originalId,
  title: entry.title,
  url: entry.url,
  thumbnailUrl: entry.thumbnailUrl,
  creatorProfileId: entry.creatorProfileId,
  creatorProfileName: entry.creatorProfileName,
);

VideoModel _videoFromBookmark(LocalBookmarkEntity bookmark) => VideoModel(
  id: bookmark.originalId,
  title: bookmark.title,
  url: bookmark.url,
  thumbnailUrl: bookmark.thumbnailUrl,
  creatorProfileId: bookmark.creatorProfileId,
  creatorProfileName: bookmark.creatorProfileName,
);
