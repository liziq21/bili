// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'playlists_dao.dart';

// ignore_for_file: type=lint
mixin _$PlaylistsDaoMixin on DatabaseAccessor<AppDatabase> {
  $LocalPlaylistTable get localPlaylist => attachedDatabase.localPlaylist;
  $LocalPlaylistItemTable get localPlaylistItem =>
      attachedDatabase.localPlaylistItem;
  PlaylistsDaoManager get managers => PlaylistsDaoManager(this);
}

class PlaylistsDaoManager {
  final _$PlaylistsDaoMixin _db;
  PlaylistsDaoManager(this._db);
  $$LocalPlaylistTableTableManager get localPlaylist =>
      $$LocalPlaylistTableTableManager(_db.attachedDatabase, _db.localPlaylist);
  $$LocalPlaylistItemTableTableManager get localPlaylistItem =>
      $$LocalPlaylistItemTableTableManager(
        _db.attachedDatabase,
        _db.localPlaylistItem,
      );
}
