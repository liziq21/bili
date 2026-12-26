// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subscriptions_dao.dart';

// ignore_for_file: type=lint
mixin _$SubscriptionsDaoMixin on DatabaseAccessor<AppDatabase> {
  $LocalSubscriptionTable get localSubscription =>
      attachedDatabase.localSubscription;
  $FeedEntryTable get feedEntry => attachedDatabase.feedEntry;
  SubscriptionsDaoManager get managers => SubscriptionsDaoManager(this);
}

class SubscriptionsDaoManager {
  final _$SubscriptionsDaoMixin _db;
  SubscriptionsDaoManager(this._db);
  $$LocalSubscriptionTableTableManager get localSubscription =>
      $$LocalSubscriptionTableTableManager(
        _db.attachedDatabase,
        _db.localSubscription,
      );
  $$FeedEntryTableTableManager get feedEntry =>
      $$FeedEntryTableTableManager(_db.attachedDatabase, _db.feedEntry);
}
