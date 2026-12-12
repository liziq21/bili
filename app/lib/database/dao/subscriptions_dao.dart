import 'package:drift/drift.dart';

import '../app_database.dart';
import '../table/local_library.dart';
import 'local_library_validation.dart';

part 'subscriptions_dao.g.dart';

@DriftAccessor(tables: [LocalSubscription])
class SubscriptionsDao(super.db)
    extends DatabaseAccessor<AppDatabase>
    with _$SubscriptionsDaoMixin {
  Future<bool> isSubscribed(String sourceId, String originalId) async {
    requireMediaIdentity(sourceId, originalId);
    final row =
        await (select(localSubscription)..where(
              (subscription) =>
                  subscription.sourceId.equals(sourceId) &
                  subscription.originalId.equals(originalId),
            ))
            .getSingleOrNull();
    return row != null;
  }

  Future<void> saveSubscription(LocalSubscriptionCompanion subscription) async {
    requireCompanionIdentity(
      sourceId: subscription.sourceId,
      originalId: subscription.originalId,
    );
    requireNonBlank(requireCompanionValue(subscription.name, 'name'), 'name');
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
  }

  Future<void> removeSubscription(String sourceId, String originalId) async {
    requireMediaIdentity(sourceId, originalId);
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

  Selectable<LocalSubscriptionEntity> _subscriptions() =>
      select(localSubscription)..orderBy([
        (subscription) => OrderingTerm.asc(subscription.name),
        (subscription) => OrderingTerm.asc(subscription.internalId),
      ]);
}
