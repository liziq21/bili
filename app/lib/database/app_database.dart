import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart';

import 'dao/article_dao.dart';
import 'dao/bookmarks_dao.dart';
import 'dao/creator_profile_dao.dart';
import 'dao/feed_dao.dart';
import 'dao/media_history_dao.dart';
import 'dao/playlists_dao.dart';
import 'dao/post_dao.dart';
import 'dao/recent_search_query_dao.dart';
import 'dao/subscriptions_dao.dart';
import 'dao/video_dao.dart';
import 'dao/watch_later_dao.dart';
import 'table/article.dart';
import 'table/creator_profile.dart';
import 'table/media.dart';
import 'table/post.dart';
import 'table/recent_search_query.dart';
import 'table/video.dart';
import 'table/media_history.dart';
import 'table/local_library.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    RecentSearchQuery,
    Media,
    MediaHistory,
    Video,
    CreatorProfile,
    Article,
    Post,
    LocalBookmark,
    LocalPlaylist,
    LocalPlaylistItem,
    LocalSubscription,
    LocalWatchLater,
    FeedEntry,
  ],
  daos: [
    RecentSearchQueryDao,
    MediaHistoryDao,
    VideoDao,
    CreatorProfileDao,
    ArticleDao,
    PostDao,
    BookmarksDao,
    WatchLaterDao,
    SubscriptionsDao,
    PlaylistsDao,
    FeedDao,
  ],
)
class AppDatabase([QueryExecutor? queryExecutor]) extends _$AppDatabase {
  this : super(queryExecutor ?? _openConnection());

  @override
  int get schemaVersion => 11;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
    onUpgrade: (m, from, _) async {
      if (from < 2) {
        // Older databases allowed more than one history row per media. Keep
        // the newest row before adding the unique key required by progress
        // upserts; otherwise an existing user's first upgrade would fail.
        await customStatement('''
          DELETE FROM media_history
          WHERE internal_id != (
            SELECT newest.internal_id
            FROM media_history AS newest
            WHERE newest.media_id = media_history.media_id
            ORDER BY newest.accessed_at DESC, newest.internal_id DESC
            LIMIT 1
          )
        ''');
        await customStatement(
          'CREATE UNIQUE INDEX IF NOT EXISTS '
          'media_history_media_id_unique ON media_history(media_id)',
        );
      }
      if (from < 3) {
        await m.createTable(localBookmark);
        await m.createTable(localPlaylist);
        await m.createTable(localPlaylistItem);
        await m.createTable(localSubscription);
      }
      if (from < 4) {
        await m.addColumn(creatorProfile, creatorProfile.description);
        await m.addColumn(creatorProfile, creatorProfile.subscribers);
        await m.addColumn(creatorProfile, creatorProfile.videos);
      }
      if (from < 5) {
        await m.createIndex(localPlaylistItemOrder);
      }
      if (from < 6) {
        await m.createTable(feedEntry);
        await m.createIndex(feedEntryChannelTime);
      }
      if (from < 7) {
        await m.createTable(localWatchLater);
      }
      if (from < 8) {
        await m.addColumn(creatorProfile, creatorProfile.handle);
      }
      if (from < 9) {
        await m.addColumn(creatorProfile, creatorProfile.profileUrl);
      }
      if (from >= 3 && from < 11) {
        // 订阅首次同步状态：旧订阅保持 null，按新规则再跑一次有限首轮同步；
        // 既有 Feed 行与已读状态不动。v3 之前建表时已含该列，再补一次会
        // 撞上 duplicate column。
        await m.addColumn(
          localSubscription,
          localSubscription.initialSyncCompletedAt,
        );
      }
      if (from >= 6 && from < 10) {
        // 统一 Feed 的摘要列：v6 已存在的表要补空列，已有条目与已读状态不变。
        // v6 之前的库由上面的 createTable 建表，建的就是当前定义（已含该列），
        // 再补一次会撞上 duplicate column。
        await m.addColumn(feedEntry, feedEntry.summary);
      }
    },
  );

  static QueryExecutor _openConnection() {
    if (kIsWeb) {
      return driftDatabase(
        name: 'app_database',
        web: DriftWebOptions(
          sqlite3Wasm: Uri.parse('sqlite3.wasm'),
          driftWorker: Uri.parse('drift_worker.js'),
        ),
      );
    }

    return driftDatabase(
      name: 'app_database',
      native: const DriftNativeOptions(
        databaseDirectory: getApplicationSupportDirectory,
      ),
    );
  }
}
