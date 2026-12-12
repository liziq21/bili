import 'package:drift/drift.dart';

import '../app_database.dart';
import '../table/local_library.dart';
import 'local_library_validation.dart';

part 'watch_later_dao.g.dart';

@DriftAccessor(tables: [LocalWatchLater])
class WatchLaterDao(super.db)
    extends DatabaseAccessor<AppDatabase>
    with _$WatchLaterDaoMixin {
  Future<bool> isInWatchLater(String sourceId, String originalId) async {
    requireMediaIdentity(sourceId, originalId);
    final row =
        await (select(localWatchLater)..where(
              (entry) =>
                  entry.sourceId.equals(sourceId) &
                  entry.originalId.equals(originalId),
            ))
            .getSingleOrNull();
    return row != null;
  }

  Future<void> saveWatchLater(LocalWatchLaterCompanion entry) async {
    requireCompanionIdentity(
      sourceId: entry.sourceId,
      originalId: entry.originalId,
    );
    await into(localWatchLater).insertReturning(
      entry.copyWith(internalId: const Value.absent()),
      onConflict: DoUpdate(
        (_) => LocalWatchLaterCompanion(
          title: entry.title,
          url: entry.url,
          thumbnailUrl: entry.thumbnailUrl,
          creatorProfileId: entry.creatorProfileId,
          creatorProfileName: entry.creatorProfileName,
          savedAt: Value(DateTime.now()),
        ),
        target: [localWatchLater.sourceId, localWatchLater.originalId],
      ),
    );
  }

  Future<void> removeFromWatchLater(String sourceId, String originalId) async {
    requireMediaIdentity(sourceId, originalId);
    await (delete(localWatchLater)..where(
          (entry) =>
              entry.sourceId.equals(sourceId) &
              entry.originalId.equals(originalId),
        ))
        .go();
  }

  Future<List<LocalWatchLaterEntity>> getWatchLater() => _watchLater().get();

  Stream<List<LocalWatchLaterEntity>> watchWatchLater() =>
      _watchLater().watch();

  Selectable<LocalWatchLaterEntity> _watchLater() =>
      select(localWatchLater)..orderBy([
        (entry) => OrderingTerm.desc(entry.savedAt),
        (entry) => OrderingTerm.desc(entry.internalId),
      ]);
}
