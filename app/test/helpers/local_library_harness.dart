import 'package:app/data/repository/local_library_repository.dart';
import 'package:app/database/app_database.dart';
import 'package:data/data.dart';
import 'package:drift/native.dart';

/// 每个测试独立持有的内存库与资料库装配。
///
/// 只统一「建内存库 + 接四个 DAO」这层稳定前置；每个用例各自持有实例，
/// 不跨文件共享数据库，也不依赖执行顺序。
final class LocalLibraryHarness._(final AppDatabase db) {
  new() : this._(AppDatabase(NativeDatabase.memory()));

  final LocalLibraryRepository library = _buildRepository(db);

  Future<void> close() => db.close();
}

LocalLibraryRepository _buildRepository(AppDatabase db) =>
    LocalLibraryRepository(
      bookmarksDao: db.bookmarksDao,
      watchLaterDao: db.watchLaterDao,
      subscriptionsDao: db.subscriptionsDao,
      playlistsDao: db.playlistsDao,
    );

/// 收藏写入必然失败的资料库：验证写失败只提示、不谎报已保存。
final class FailingBookmarkLibrary(AppDatabase db)
    extends LocalLibraryRepository {
  this
    : super(
        bookmarksDao: db.bookmarksDao,
        watchLaterDao: db.watchLaterDao,
        subscriptionsDao: db.subscriptionsDao,
        playlistsDao: db.playlistsDao,
      );

  @override
  Future<void> setBookmark({
    required String sourceId,
    required VideoModel video,
    required bool bookmarked,
  }) async => throw StateError('bookmark write failed');
}
