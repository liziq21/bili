import 'package:drift/drift.dart';
import 'package:data/data.dart';

import '../../database/app_database.dart';
import '../../database/dao/bookmarks_dao.dart';
import '../../database/dao/playlists_dao.dart';
import '../../database/dao/subscriptions_dao.dart';
import '../../database/dao/watch_later_dao.dart';
import '../../database/local_media_key.dart';

/// Coordinates local-only bookmarks, watch later, playlists, and subscriptions.
///
/// The repository receives the source identity from the route scope. It never
/// imports a concrete service package and therefore keeps local
/// personalization source-neutral.
class LocalLibraryRepository({
  required final BookmarksDao _bookmarksDao,
  required final WatchLaterDao _watchLaterDao,
  required final SubscriptionsDao _subscriptionsDao,
  required final PlaylistsDao _playlistsDao,
}) {
  Future<bool> isBookmarked(String sourceId, String originalId) async {
    final key = _mediaKey(sourceId, originalId);
    return _bookmarksDao.isBookmarked(key.sourceId, key.originalId);
  }

  Future<void> setBookmark({
    required String sourceId,
    required VideoModel video,
    required bool bookmarked,
  }) async {
    final key = _mediaKey(sourceId, video.id);
    if (bookmarked) {
      await _bookmarksDao.saveBookmark(
        LocalBookmarkCompanion.insert(
          sourceId: key.sourceId,
          originalId: key.originalId,
          title: video.title,
          url: video.url,
          thumbnailUrl: Value(video.thumbnailUrl),
          creatorProfileId: Value(video.creatorProfileId),
          creatorProfileName: Value(video.creatorProfileName),
        ),
      );
    } else {
      await _bookmarksDao.removeBookmark(key.sourceId, key.originalId);
    }
  }

  Future<void> deleteBookmarks({required List<int> internalIds}) =>
      _bookmarksDao.deleteBookmarks(internalIds: internalIds);

  Future<List<LocalBookmarkEntity>> getBookmarks() =>
      _bookmarksDao.getBookmarks();

  Future<bool> isInWatchLater(String sourceId, String originalId) async {
    final key = _mediaKey(sourceId, originalId);
    return _watchLaterDao.isInWatchLater(key.sourceId, key.originalId);
  }

  Future<void> setWatchLater({
    required String sourceId,
    required VideoModel video,
    required bool saved,
  }) async {
    final key = _mediaKey(sourceId, video.id);
    if (saved) {
      await _watchLaterDao.saveWatchLater(
        LocalWatchLaterCompanion.insert(
          sourceId: key.sourceId,
          originalId: key.originalId,
          title: video.title,
          url: video.url,
          thumbnailUrl: Value(video.thumbnailUrl),
          creatorProfileId: Value(video.creatorProfileId),
          creatorProfileName: Value(video.creatorProfileName),
        ),
      );
    } else {
      await _watchLaterDao.removeFromWatchLater(key.sourceId, key.originalId);
    }
  }

  Stream<List<LocalWatchLaterEntity>> watchWatchLater() =>
      _watchLaterDao.watchWatchLater();

  /// Whether the video is currently saved to watch later, as a live stream.
  ///
  /// Keeps source matching in the data layer so callers, including shared UI,
  /// never read a Drift entity.
  Stream<bool> watchInWatchLater(String sourceId, String originalId) {
    final key = _mediaKey(sourceId, originalId);
    return watchWatchLater().map(
      (entries) => entries.any(
        (entry) =>
            entry.sourceId == key.sourceId &&
            entry.originalId == key.originalId,
      ),
    );
  }

  /// Whether the video is bookmarked, as a live stream.
  ///
  /// Symmetric with [watchInWatchLater]: keeps source matching in the data layer
  /// so callers never read a Drift entity.
  Stream<bool> watchBookmarked(String sourceId, String originalId) {
    final key = _mediaKey(sourceId, originalId);
    return watchBookmarks().map(
      (entries) => entries.any(
        (entry) =>
            entry.sourceId == key.sourceId &&
            entry.originalId == key.originalId,
      ),
    );
  }

  Future<bool> isSubscribed(String sourceId, String originalId) async {
    final key = _mediaKey(sourceId, originalId);
    return _subscriptionsDao.isSubscribed(key.sourceId, key.originalId);
  }

  Future<void> setSubscription({
    required String sourceId,
    required CreatorProfile creator,
    required bool subscribed,
  }) async {
    final key = _mediaKey(sourceId, creator.id);
    if (subscribed) {
      await _subscriptionsDao.saveSubscription(
        LocalSubscriptionCompanion.insert(
          sourceId: key.sourceId,
          originalId: key.originalId,
          name: creator.name,
          thumbnailUrl: Value(creator.thumbnailUrl),
        ),
      );
    } else {
      await _subscriptionsDao.removeSubscription(key.sourceId, key.originalId);
    }
  }

  Future<List<LocalSubscriptionEntity>> getSubscriptions() =>
      _subscriptionsDao.getSubscriptions();

  Stream<List<LocalBookmarkEntity>> watchBookmarks() =>
      _bookmarksDao.watchBookmarks();

  Stream<List<LocalSubscriptionEntity>> watchSubscriptions() =>
      _subscriptionsDao.watchSubscriptions();

  Future<void> setSubscriptionGroup(
    String sourceId,
    String originalId,
    String groupName,
  ) => _subscriptionsDao.setSubscriptionGroup(sourceId, originalId, groupName);

  Future<int> createPlaylist(String sourceId, String name) =>
      _playlistsDao.createPlaylist(sourceId, name);

  Future<void> deletePlaylist(int playlistId) =>
      _playlistsDao.deletePlaylist(playlistId);

  Future<void> renamePlaylist(int playlistId, String name) =>
      _playlistsDao.renamePlaylist(playlistId, name);

  Future<List<LocalPlaylistEntity>> getPlaylists() =>
      _playlistsDao.getPlaylists();

  Stream<List<LocalPlaylistEntity>> watchPlaylists() =>
      _playlistsDao.watchPlaylists();

  Future<List<LocalPlaylistItemEntity>> getPlaylistItems(
    int playlistId, {
    String query = '',
  }) => _playlistsDao.getPlaylistItems(playlistId, query: query);

  Stream<List<LocalPlaylistItemEntity>> watchPlaylistItems(
    int playlistId, {
    String query = '',
  }) => _playlistsDao.watchPlaylistItems(playlistId, query: query);

  Future<void> addToPlaylist({
    required int playlistId,
    required String sourceId,
    required VideoModel video,
  }) => addVideosToPlaylist(
    playlistId: playlistId,
    sourceId: sourceId,
    videos: [video],
  );

  Future<void> addVideosToPlaylist({
    required int playlistId,
    required String sourceId,
    required List<VideoModel> videos,
  }) async {
    _requireNonBlank(sourceId, 'sourceId');
    return _playlistsDao.addPlaylistItems(
      playlistId: playlistId,
      items: [
        for (final video in videos) _playlistItem(playlistId, sourceId, video),
      ],
    );
  }

  Future<void> removePlaylistItem(int itemId) =>
      _playlistsDao.removePlaylistItem(itemId);

  Future<void> deletePlaylistItems({
    required int playlistId,
    required List<int> itemIds,
  }) => _playlistsDao.deletePlaylistItems(
    playlistId: playlistId,
    itemIds: itemIds,
  );

  Future<void> movePlaylistItem({
    required int playlistId,
    required int fromIndex,
    required int toIndex,
  }) => _playlistsDao.movePlaylistItem(
    playlistId: playlistId,
    fromIndex: fromIndex,
    toIndex: toIndex,
  );

  LocalMediaKey _mediaKey(String sourceId, String originalId) {
    _requireNonBlank(sourceId, 'sourceId');
    _requireNonBlank(originalId, 'originalId');
    return LocalMediaKey(sourceId, originalId);
  }

  void _requireNonBlank(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'must not be blank');
    }
  }

  LocalPlaylistItemCompanion _playlistItem(
    int playlistId,
    String sourceId,
    VideoModel video,
  ) {
    final key = _mediaKey(sourceId, video.id);
    return LocalPlaylistItemCompanion.insert(
      playlistId: playlistId,
      sourceId: key.sourceId,
      originalId: key.originalId,
      title: video.title,
      url: video.url,
      thumbnailUrl: Value(video.thumbnailUrl),
      position: 0,
    );
  }
}
