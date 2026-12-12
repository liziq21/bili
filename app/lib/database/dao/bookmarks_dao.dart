import 'package:drift/drift.dart';

import '../app_database.dart';
import '../table/local_library.dart';
import 'local_library_validation.dart';

part 'bookmarks_dao.g.dart';

@DriftAccessor(tables: [LocalBookmark])
class BookmarksDao(super.db)
    extends DatabaseAccessor<AppDatabase>
    with _$BookmarksDaoMixin {
  Future<bool> isBookmarked(String sourceId, String originalId) async {
    requireMediaIdentity(sourceId, originalId);
    final row =
        await (select(localBookmark)..where(
              (bookmark) =>
                  bookmark.sourceId.equals(sourceId) &
                  bookmark.originalId.equals(originalId),
            ))
            .getSingleOrNull();
    return row != null;
  }

  Future<void> saveBookmark(LocalBookmarkCompanion bookmark) async {
    requireCompanionIdentity(
      sourceId: bookmark.sourceId,
      originalId: bookmark.originalId,
    );
    await into(localBookmark).insertReturning(
      bookmark.copyWith(internalId: const Value.absent()),
      onConflict: DoUpdate(
        (_) => LocalBookmarkCompanion(
          title: bookmark.title,
          url: bookmark.url,
          thumbnailUrl: bookmark.thumbnailUrl,
          creatorProfileId: bookmark.creatorProfileId,
          creatorProfileName: bookmark.creatorProfileName,
        ),
        target: [localBookmark.sourceId, localBookmark.originalId],
      ),
    );
  }

  Future<void> removeBookmark(String sourceId, String originalId) async {
    requireMediaIdentity(sourceId, originalId);
    await (delete(localBookmark)..where(
          (bookmark) =>
              bookmark.sourceId.equals(sourceId) &
              bookmark.originalId.equals(originalId),
        ))
        .go();
  }

  Future<void> deleteBookmarks({required List<int> internalIds}) async {
    if (internalIds.isEmpty) return;
    await batch((batch) {
      for (final internalId in internalIds) {
        batch.deleteWhere(
          localBookmark,
          (bookmark) => bookmark.internalId.equals(internalId),
        );
      }
    });
  }

  Future<List<LocalBookmarkEntity>> getBookmarks() => _bookmarks().get();

  Stream<List<LocalBookmarkEntity>> watchBookmarks() => _bookmarks().watch();

  Selectable<LocalBookmarkEntity> _bookmarks() =>
      select(localBookmark)..orderBy([
        (bookmark) => OrderingTerm.desc(bookmark.createdAt),
        (bookmark) => OrderingTerm.desc(bookmark.internalId),
      ]);
}
