import 'package:app/database/app_database.dart';

/// Subscribes [channelId] unless the case already did.
///
/// Timeline pages, unread aggregates and entry counts only include currently
/// subscribed channels (ADR-0005 D6), so a seeded feed row whose channel is not
/// subscribed disappears from the queries under test. An existing subscription
/// is left untouched so a case can still control the channel name and group.
Future<void> ensureFeedSubscription(
  AppDatabase db, {
  required String sourceId,
  required String channelId,
}) async {
  if (await db.subscriptionsDao.isSubscribed(sourceId, channelId)) return;
  await db.subscriptionsDao.saveSubscription(
    LocalSubscriptionCompanion.insert(
      sourceId: sourceId,
      originalId: channelId,
      name: channelId,
    ),
  );
}
