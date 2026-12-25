import 'package:drift/drift.dart';

import '../app_database.dart';
import '../table/local_library.dart';
import 'local_library_validation.dart';

part 'subscriptions_dao.g.dart';

@DriftAccessor(tables: [LocalSubscription, FeedEntry])
class SubscriptionsDao(super.db)
    extends DatabaseAccessor<AppDatabase>
    with _$SubscriptionsDaoMixin {
  Future<bool> isSubscribed(String sourceId, String originalId) async {
    requireMediaIdentity(sourceId, originalId);
    final row = await _find(sourceId, originalId);
    return row != null;
  }

  /// Saves a subscription, creating a new generation when the creator is not
  /// followed yet.
  ///
  /// A new row gets an explicit UTC `subscribedAt` and a null initial-sync
  /// marker; in the same transaction every feed entry that already exists for
  /// the channel is marked read, because all of it was produced before this
  /// generation started. A metadata upsert for an existing row only refreshes
  /// the cached creator snapshot: the subscription time, initial-sync marker,
  /// group and feed read state must not change.
  Future<void> saveSubscription(LocalSubscriptionCompanion subscription) async {
    requireCompanionIdentity(
      sourceId: subscription.sourceId,
      originalId: subscription.originalId,
    );
    requireNonBlank(requireCompanionValue(subscription.name, 'name'), 'name');
    final sourceId = subscription.sourceId.value;
    final originalId = subscription.originalId.value;

    await transaction(() async {
      if (await _find(sourceId, originalId) != null) {
        await into(localSubscription).insertReturning(
          subscription.copyWith(internalId: const Value.absent()),
          onConflict: DoUpdate(
            // Group membership is user-managed metadata. A creator refresh
            // must not clear it when updating the cached creator snapshot.
            (_) => LocalSubscriptionCompanion(
              name: subscription.name,
              thumbnailUrl: subscription.thumbnailUrl,
            ),
            target: [localSubscription.sourceId, localSubscription.originalId],
          ),
        );
        return;
      }

      await into(localSubscription).insert(
        subscription.copyWith(
          internalId: const Value.absent(),
          subscribedAt: Value(DateTime.now().toUtc()),
          initialSyncCompletedAt: const Value(null),
        ),
      );
      await _markChannelEntriesRead(sourceId, originalId);
    });
  }

  /// Marks the first bounded sync of the current generation as complete.
  ///
  /// Keyed on [internalId], so a response that outlives an
  /// unsubscribe/resubscribe cycle cannot mark the new generation as synced.
  Future<void> markInitialSyncCompleted(int internalId) async {
    await (update(localSubscription)
          ..where((subscription) => subscription.internalId.equals(internalId)))
        .write(
          LocalSubscriptionCompanion(
            initialSyncCompletedAt: Value(DateTime.now().toUtc()),
          ),
        );
  }

  Future<void> removeSubscription(String sourceId, String originalId) async {
    requireMediaIdentity(sourceId, originalId);
    // Unsubscribing keeps the feed history; it only stops the channel from
    // appearing in the timeline and unread aggregates.
    await (delete(localSubscription)..where(
          (subscription) =>
              subscription.sourceId.equals(sourceId) &
              subscription.originalId.equals(originalId),
        ))
        .go();
  }

  Future<List<LocalSubscriptionEntity>> getSubscriptions() =>
      _subscriptions().get();

  Stream<List<LocalSubscriptionEntity>> watchSubscriptions() =>
      _subscriptions().watch();

  Future<void> setSubscriptionGroup(
    String sourceId,
    String originalId,
    String groupName,
  ) async {
    requireMediaIdentity(sourceId, originalId);
    await (update(localSubscription)..where(
          (subscription) =>
              subscription.sourceId.equals(sourceId) &
              subscription.originalId.equals(originalId),
        ))
        .write(LocalSubscriptionCompanion(groupName: Value(groupName)));
  }

  Future<LocalSubscriptionEntity?> _find(String sourceId, String originalId) =>
      (select(localSubscription)..where(
            (subscription) =>
                subscription.sourceId.equals(sourceId) &
                subscription.originalId.equals(originalId),
          ))
          .getSingleOrNull();

  Future<void> _markChannelEntriesRead(String sourceId, String channelId) =>
      (update(feedEntry)..where(
            (entry) =>
                entry.sourceId.equals(sourceId) &
                entry.channelId.equals(channelId),
          ))
          .write(const FeedEntryCompanion(isRead: Value(true)));

  Selectable<LocalSubscriptionEntity> _subscriptions() =>
      select(localSubscription)..orderBy([
        (subscription) => OrderingTerm.asc(subscription.name),
        (subscription) => OrderingTerm.asc(subscription.internalId),
      ]);
}
