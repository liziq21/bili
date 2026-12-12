// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'bookmarks_dao.dart';

// ignore_for_file: type=lint
mixin _$BookmarksDaoMixin on DatabaseAccessor<AppDatabase> {
  $LocalBookmarkTable get localBookmark => attachedDatabase.localBookmark;
  BookmarksDaoManager get managers => BookmarksDaoManager(this);
}

class BookmarksDaoManager {
  final _$BookmarksDaoMixin _db;
  BookmarksDaoManager(this._db);
  $$LocalBookmarkTableTableManager get localBookmark =>
      $$LocalBookmarkTableTableManager(_db.attachedDatabase, _db.localBookmark);
}
