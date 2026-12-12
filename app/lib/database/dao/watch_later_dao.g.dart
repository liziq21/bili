// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'watch_later_dao.dart';

// ignore_for_file: type=lint
mixin _$WatchLaterDaoMixin on DatabaseAccessor<AppDatabase> {
  $LocalWatchLaterTable get localWatchLater => attachedDatabase.localWatchLater;
  WatchLaterDaoManager get managers => WatchLaterDaoManager(this);
}

class WatchLaterDaoManager {
  final _$WatchLaterDaoMixin _db;
  WatchLaterDaoManager(this._db);
  $$LocalWatchLaterTableTableManager get localWatchLater =>
      $$LocalWatchLaterTableTableManager(
        _db.attachedDatabase,
        _db.localWatchLater,
      );
}
