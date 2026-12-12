import 'package:drift/drift.dart';

import '../app_database.dart';
import '../table/local_library.dart';
import 'local_library_validation.dart';

part 'playlists_dao.g.dart';

/// Local playlists and their entries.
///
/// Entries live here rather than in a separate DAO: their positions are kept
/// per playlist, and every entry write also refreshes the owning playlist's
/// `updatedAt`.
@DriftAccessor(tables: [LocalPlaylist, LocalPlaylistItem])
class PlaylistsDao(super.db)
    extends DatabaseAccessor<AppDatabase>
    with _$PlaylistsDaoMixin {
  Future<int> createPlaylist(String sourceId, String name) async {
    requireNonBlank(sourceId, 'sourceId');
    requireNonBlank(name, 'name');
    final inserted = await into(localPlaylist).insertReturning(
      LocalPlaylistCompanion.insert(sourceId: sourceId, name: name),
    );
    return inserted.internalId;
  }

  Future<void> deletePlaylist(int playlistId) async {
    await (delete(
      localPlaylist,
    )..where((playlist) => playlist.internalId.equals(playlistId))).go();
  }

  Future<void> renamePlaylist(int playlistId, String name) async {
    requireNonBlank(name, 'name');
    await _requirePlaylist(playlistId);
    await (update(
      localPlaylist,
    )..where((playlist) => playlist.internalId.equals(playlistId))).write(
      LocalPlaylistCompanion(
        name: Value(name),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<List<LocalPlaylistEntity>> getPlaylists() => _playlists().get();

  Stream<List<LocalPlaylistEntity>> watchPlaylists() => _playlists().watch();

  Future<List<LocalPlaylistItemEntity>> getPlaylistItems(
    int playlistId, {
    String query = '',
  }) => _playlistItems(playlistId, query: query).get();

  Stream<List<LocalPlaylistItemEntity>> watchPlaylistItems(
    int playlistId, {
    String query = '',
  }) => _playlistItems(playlistId, query: query).watch();

  Future<void> addPlaylistItem({
    required int playlistId,
    required LocalPlaylistItemCompanion item,
  }) => addPlaylistItems(playlistId: playlistId, items: [item]);

  Future<void> addPlaylistItems({
    required int playlistId,
    required List<LocalPlaylistItemCompanion> items,
  }) async {
    await transaction(() async {
      final playlist = await _requirePlaylist(playlistId);
      if (items.isEmpty) return;
      final existingItems = await getPlaylistItems(playlistId);
      var nextPosition = existingItems.isEmpty
          ? 0
          : existingItems
                    .map((item) => item.position)
                    .reduce((left, right) => left > right ? left : right) +
                1;
      final insertions = <LocalPlaylistItemCompanion>[];

      for (final item in items) {
        final sourceId = requireCompanionValue(item.sourceId, 'sourceId');
        final originalId = requireCompanionValue(item.originalId, 'originalId');
        requireNonBlank(sourceId, 'sourceId');
        requireNonBlank(originalId, 'originalId');
        if (sourceId != playlist.sourceId) {
          throw ArgumentError.value(
            sourceId,
            'sourceId',
            'must match the playlist sourceId',
          );
        }

        insertions.add(
          item.copyWith(
            internalId: const Value.absent(),
            playlistId: Value(playlistId),
            position: Value(nextPosition++),
          ),
        );
      }
      await batch((batch) {
        batch.insertAll(localPlaylistItem, insertions);
      });
      await _touchPlaylist(playlistId);
    });
  }

  Future<void> removePlaylistItem(int itemId) async {
    await transaction(() async {
      final item = await (select(
        localPlaylistItem,
      )..where((entry) => entry.internalId.equals(itemId))).getSingleOrNull();
      if (item == null) return;
      await (delete(
        localPlaylistItem,
      )..where((entry) => entry.internalId.equals(itemId))).go();
      await _normalizePlaylistPositions(item.playlistId);
      await _touchPlaylist(item.playlistId);
    });
  }

  Future<void> deletePlaylistItems({
    required int playlistId,
    required List<int> itemIds,
  }) async {
    if (itemIds.isEmpty) return;
    await transaction(() async {
      await _requirePlaylist(playlistId);
      await batch((batch) {
        for (final itemId in itemIds) {
          batch.deleteWhere(
            localPlaylistItem,
            (entry) =>
                entry.playlistId.equals(playlistId) &
                entry.internalId.equals(itemId),
          );
        }
      });
      await _normalizePlaylistPositions(playlistId);
      await _touchPlaylist(playlistId);
    });
  }

  Future<void> movePlaylistItem({
    required int playlistId,
    required int fromIndex,
    required int toIndex,
  }) async {
    await transaction(() async {
      final items = await getPlaylistItems(playlistId);
      if (fromIndex < 0 || fromIndex >= items.length) return;
      // toIndex is the final zero-based index (not a ReorderableListView gap).
      final boundedTarget = toIndex.clamp(0, items.length - 1);
      if (fromIndex == boundedTarget) return;
      final reordered = List<LocalPlaylistItemEntity>.of(items);
      final moved = reordered.removeAt(fromIndex);
      reordered.insert(boundedTarget, moved);
      await _writePositions(reordered);
      await _touchPlaylist(playlistId);
    });
  }

  Future<void> _normalizePlaylistPositions(int playlistId) async {
    await _writePositions(await getPlaylistItems(playlistId));
  }

  Future<void> _writePositions(List<LocalPlaylistItemEntity> items) async {
    for (var index = 0; index < items.length; index++) {
      await (update(localPlaylistItem)
            ..where((item) => item.internalId.equals(items[index].internalId)))
          .write(LocalPlaylistItemCompanion(position: Value(index)));
    }
  }

  Future<void> _touchPlaylist(int playlistId) async {
    await (update(localPlaylist)
          ..where((playlist) => playlist.internalId.equals(playlistId)))
        .write(LocalPlaylistCompanion(updatedAt: Value(DateTime.now())));
  }

  Selectable<LocalPlaylistEntity> _playlists() =>
      select(localPlaylist)..orderBy([
        (playlist) => OrderingTerm.desc(playlist.updatedAt),
        (playlist) => OrderingTerm.desc(playlist.internalId),
      ]);

  Selectable<LocalPlaylistItemEntity> _playlistItems(
    int playlistId, {
    String query = '',
  }) {
    final normalizedQuery = query.trim();
    return select(localPlaylistItem)
      ..where((item) {
        final playlistMatch = item.playlistId.equals(playlistId);
        if (normalizedQuery.isEmpty) return playlistMatch;

        final escapedQuery = _escapeLikePattern(normalizedQuery);
        return playlistMatch &
            item.title.like('%$escapedQuery%', escapeChar: '\\');
      })
      ..orderBy([
        (item) => OrderingTerm.asc(item.position),
        (item) => OrderingTerm.asc(item.internalId),
      ]);
  }

  String _escapeLikePattern(String value) => value
      .replaceAll('\\', '\\\\')
      .replaceAll('%', '\\%')
      .replaceAll('_', '\\_');

  Future<LocalPlaylistEntity> _requirePlaylist(int playlistId) async {
    final playlist = await (select(
      localPlaylist,
    )..where((entry) => entry.internalId.equals(playlistId))).getSingleOrNull();
    if (playlist == null) {
      throw StateError('Playlist $playlistId does not exist');
    }
    return playlist;
  }
}
