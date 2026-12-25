import 'package:app/database/app_database.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:test/test.dart';

void main() {
  test(
    'fresh schema creates the playlist-order index and enables foreign keys',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      expect(db.schemaVersion, 11);
      expect(await _pragmaInt(db, 'user_version'), 11);
      expect(await _pragmaInt(db, 'foreign_keys'), 1);
      await _expectPlaylistItemOrderIndex(db);
      await _expectFeedEntryIndex(db);
    },
  );

  test('adds the feed summary column without losing stored entries', () async {
    final db = _openLegacyMemory(
      schema: _v9Schema,
      version: 9,
      seed: (raw) {
        raw.execute('''
          INSERT INTO local_subscription (
            internal_id, source_id, original_id, name, subscribed_at
          ) VALUES (5, 'source-a', 'creator-1', 'Legacy creator',
            '2025-01-01T00:00:00.000Z')
        ''');
        raw.execute('''
          INSERT INTO feed_entry (
            internal_id, source_id, channel_id, entry_id, entry_type, title,
            url, published_at, is_read, inserted_at
          ) VALUES (1, 'source-a', 'creator-1', 'video-1', 'video',
            'Legacy video', 'https://example.test/video-1',
            '2025-01-02T03:04:05.000Z', 1, '2025-01-03T04:05:06.000Z')
        ''');
      },
    );
    addTearDown(db.close);

    // v10 新增摘要列；v11 补齐订阅首次同步列：老条目本身、发布时间与已读状态
    // 都必须原样保留。
    expect(await _pragmaInt(db, 'user_version'), 11);
    final columns = await db
        .customSelect('PRAGMA table_info(feed_entry)')
        .get();
    expect(columns.map((row) => row.read<String>('name')), contains('summary'));

    final entry = (await db.feedDao.getEntries(sourceId: 'source-a')).single;
    expect(entry.entryId, 'video-1');
    expect(entry.title, 'Legacy video');
    expect(entry.publishedAt, DateTime.parse('2025-01-02T03:04:05.000Z'));
    expect(entry.isRead, isTrue);
    expect(entry.summary, isNull);
  });

  test('migrates v4 playlists and local-library data without loss', () async {
    final db = _openLegacyMemory(
      schema: _v4Schema,
      version: 4,
      seed: _seedV4Data,
    );
    addTearDown(db.close);

    expect(await _pragmaInt(db, 'user_version'), 11);
    expect(await _pragmaInt(db, 'foreign_keys'), 1);
    await _expectPlaylistItemOrderIndex(db);
    await _expectFeedEntryIndex(db);

    // v7 新增的本地稍后观看表要在升级时就建好，用户升级后第一次点「保存」
    // 才不会撞上缺表。
    expect(await db.watchLaterDao.getWatchLater(), isEmpty);
    await db.watchLaterDao.saveWatchLater(
      LocalWatchLaterCompanion.insert(
        sourceId: 'source-a',
        originalId: 'video-1',
        title: 'Migrated video',
        url: 'https://example.com/video-1',
      ),
    );
    expect(
      await db.watchLaterDao.isInWatchLater('source-a', 'video-1'),
      isTrue,
    );

    // v8 的句柄列与 v9 的主页链接列也要在升级时就存在，否则创作者页
    // 读这两列会撞上缺列。
    final creatorColumns = await db
        .customSelect('PRAGMA table_info(creator_profile)')
        .get();
    expect(
      creatorColumns.map((row) => row.read<String>('name')),
      containsAll(<String>['handle', 'profile_url']),
    );

    final playlist = (await db.playlistsDao.getPlaylists()).single;
    expect(playlist.internalId, 10);
    expect(playlist.sourceId, 'source-a');
    expect(playlist.name, 'Saved queue');
    expect(playlist.createdAt, DateTime.parse('2025-01-02T03:04:05.000Z'));
    expect(playlist.updatedAt, DateTime.parse('2025-01-03T04:05:06.000Z'));

    final items = await db.playlistsDao.getPlaylistItems(playlist.internalId);
    expect(items.map((item) => item.internalId), [101, 100, 102]);
    expect(items.map((item) => item.position), [2, 7, 11]);
    expect(items.map((item) => item.sourceId), [
      'source-a',
      'source-a',
      'source-b',
    ]);
    expect(items.map((item) => item.originalId), [
      'video-duplicate',
      'video-duplicate',
      'other-source-video',
    ]);
    expect(items.map((item) => item.title), [
      'Duplicate second',
      'Duplicate first',
      'Other source title',
    ]);
    expect(items.map((item) => item.url), [
      'https://example.test/duplicate-second',
      'https://example.test/duplicate-first',
      'https://example.test/other-source-video',
    ]);
    expect(items.map((item) => item.thumbnailUrl), [
      'https://img.test/second.jpg',
      null,
      'https://img.test/other.jpg',
    ]);
    expect(items.map((item) => item.addedAt), [
      DateTime.parse('2025-01-05T06:07:08.000Z'),
      DateTime.parse('2025-01-04T05:06:07.000Z'),
      DateTime.parse('2025-01-06T07:08:09.000Z'),
    ]);

    final bookmarks = await db.bookmarksDao.getBookmarks();
    expect(bookmarks, hasLength(1));
    expect(bookmarks.single.sourceId, 'source-a');
    expect(bookmarks.single.originalId, 'bookmarked-video');
    expect(bookmarks.single.title, 'Bookmarked title');
    expect(bookmarks.single.url, 'https://example.test/bookmarked-video');
    expect(bookmarks.single.thumbnailUrl, 'https://img.test/bookmark.jpg');
    expect(bookmarks.single.creatorProfileId, 'creator-1');
    expect(bookmarks.single.creatorProfileName, 'Creator One');
    expect(
      bookmarks.single.createdAt,
      DateTime.parse('2025-01-07T08:09:10.000Z'),
    );

    final subscriptions = await db.subscriptionsDao.getSubscriptions();
    expect(subscriptions, hasLength(1));
    expect(subscriptions.single.sourceId, 'source-a');
    expect(subscriptions.single.originalId, 'creator-1');
    expect(subscriptions.single.name, 'Creator One');
    expect(subscriptions.single.thumbnailUrl, 'https://img.test/creator.jpg');
    expect(subscriptions.single.groupName, 'Editors');
    expect(
      subscriptions.single.subscribedAt,
      DateTime.parse('2025-01-08T09:10:11.000Z'),
    );

    final history = await db.mediaHistoryDao.getHistoryWithMedia();
    expect(history, hasLength(1));
    expect(history.single.media.internalId, 1);
    expect(history.single.media.sourceId, 'source-a');
    expect(history.single.media.originalId, 'watched-video');
    expect(history.single.media.title, 'Watched title');
    expect(history.single.media.url, 'https://example.test/watched-video');
    expect(history.single.media.thumbnailUrl, 'https://img.test/watched.jpg');
    expect(history.single.media.creatorProfileId, 'creator-1');
    expect(history.single.media.creatorProfileName, 'Creator One');
    expect(history.single.history.progressSeconds, BigInt.from(73));
    expect(history.single.history.completed, isTrue);
    expect(
      history.single.history.accessedAt,
      DateTime.parse('2025-01-09T10:11:12.000Z'),
    );

    final creator = await db.creatorProfileDao.getCreatorProfile(
      'source-a',
      'creator-1',
    );
    expect(creator?.url, 'https://example.test/creator-1');
    expect(creator?.name, 'Creator One');
    expect(creator?.thumbnailUrl, 'https://img.test/creator.jpg');
    expect(creator?.description, 'A preserved creator description');
    expect(creator?.subscribers, 1234);
    expect(creator?.videos, 56);

    await db.playlistsDao.addPlaylistItem(
      playlistId: playlist.internalId,
      item: LocalPlaylistItemCompanion.insert(
        playlistId: playlist.internalId,
        sourceId: 'source-a',
        originalId: 'appended-video',
        title: 'Appended title',
        url: 'https://example.test/appended-video',
        position: 99,
      ),
    );
    final appended = await db.playlistsDao.getPlaylistItems(
      playlist.internalId,
    );
    expect(appended.map((item) => item.originalId), [
      'video-duplicate',
      'video-duplicate',
      'other-source-video',
      'appended-video',
    ]);
    expect(appended.map((item) => item.position), [2, 7, 11, 12]);

    await db.playlistsDao.movePlaylistItem(
      playlistId: playlist.internalId,
      fromIndex: 0,
      toIndex: 3,
    );
    final reordered = await db.playlistsDao.getPlaylistItems(
      playlist.internalId,
    );
    expect(reordered.map((item) => item.originalId), [
      'video-duplicate',
      'other-source-video',
      'appended-video',
      'video-duplicate',
    ]);
    expect(reordered.map((item) => item.position), [0, 1, 2, 3]);
    expect(
      reordered.map((item) => item.internalId.toString()).toSet(),
      hasLength(4),
    );

    final searchMatches = await db.playlistsDao.getPlaylistItems(
      playlist.internalId,
      query: 'Other source',
    );
    expect(searchMatches.map((item) => item.originalId), [
      'other-source-video',
    ]);

    await db.playlistsDao.deletePlaylist(playlist.internalId);
    expect(
      await db.playlistsDao.getPlaylistItems(playlist.internalId),
      isEmpty,
    );
  });

  test(
    'reopens a migrated database without repeating its index migration',
    () async {
      final raw = sqlite.sqlite3.openInMemory();
      var rawClosed = false;
      addTearDown(() {
        if (!rawClosed) raw.close();
      });
      _installSchema(raw, _v4Schema, version: 4);
      _seedV4Data(raw);

      final first = _open(raw);
      try {
        expect(await _pragmaInt(first, 'user_version'), 11);
        await _expectPlaylistItemOrderIndex(first);
        await _expectFeedEntryIndex(first);
        expect(await first.bookmarksDao.getBookmarks(), hasLength(1));
      } finally {
        await first.close();
      }

      final reopened = _open(raw);
      try {
        expect(await _pragmaInt(reopened, 'user_version'), 11);
        await _expectPlaylistItemOrderIndex(reopened);
        await _expectFeedEntryIndex(reopened);
        expect(await reopened.playlistsDao.getPlaylists(), hasLength(1));
        expect(await reopened.playlistsDao.getPlaylistItems(10), hasLength(3));
      } finally {
        await reopened.close();
        raw.close();
        rawClosed = true;
      }
    },
  );

  test('migrates the authentic v3 schema through v4, v5, and v6', () async {
    final db = _openLegacyMemory(
      schema: _v3Schema,
      version: 3,
      seed: (raw) {
        raw.execute('''
      INSERT INTO creator_profile (
        internal_id, service_id, id, url, name, thumbnail_url
      ) VALUES (1, 'source-a', 'creator-3',
        'https://example.test/creator-3', 'Legacy creator',
        'https://img.test/creator-3.jpg')
    ''');
        raw.execute('''
      INSERT INTO local_playlist (
        internal_id, source_id, name, created_at, updated_at
      ) VALUES (20, 'source-a', 'v3 queue',
        '2024-03-02T03:04:05.000Z', '2024-03-03T04:05:06.000Z')
    ''');
        raw.execute('''
      INSERT INTO local_playlist_item (
        internal_id, playlist_id, source_id, original_id, title, url,
        thumbnail_url, position, added_at
      ) VALUES (200, 20, 'source-a', 'v3-video', 'V3 title',
        'https://example.test/v3-video', 'https://img.test/v3.jpg', 4,
        '2024-03-04T05:06:07.000Z')
    ''');
      },
    );
    addTearDown(db.close);

    expect(await _pragmaInt(db, 'user_version'), 11);
    await _expectPlaylistItemOrderIndex(db);
    await _expectFeedEntryIndex(db);
    expect((await db.playlistsDao.getPlaylists()).single.name, 'v3 queue');
    final item = (await db.playlistsDao.getPlaylistItems(20)).single;
    expect(item.originalId, 'v3-video');
    expect(item.position, 4);
    expect(item.addedAt, DateTime.parse('2024-03-04T05:06:07.000Z'));

    final creator = await db.creatorProfileDao.getCreatorProfile(
      'source-a',
      'creator-3',
    );
    expect(creator?.name, 'Legacy creator');
    expect(creator?.description, isNull);
    expect(creator?.subscribers, isNull);
    expect(creator?.videos, isNull);
  });

  test(
    'migrates v10 subscriptions and feed state without a data reset',
    () async {
      final db = _openLegacyMemory(
        schema: _v10Schema,
        version: 10,
        seed: (raw) {
          raw.execute('''
          INSERT INTO local_subscription (
            internal_id, source_id, original_id, name, thumbnail_url,
            group_name, subscribed_at
          ) VALUES (7, 'source-a', 'creator-1', 'Legacy creator', NULL,
            'Group A', '2025-06-01T00:00:00.000Z')
        ''');
          raw.execute('''
          INSERT INTO feed_entry (
            internal_id, source_id, channel_id, entry_id, entry_type, title,
            summary, url, thumbnail_url, creator_profile_id,
            creator_profile_name, published_at, is_read, inserted_at
          ) VALUES (1, 'source-a', 'creator-1', 'video-read', 'video',
            'Read video', NULL, 'https://example.test/video-read', NULL, NULL,
            NULL, '2025-05-01T00:00:00.000Z', 1,
            '2025-05-02T00:00:00.000Z')
        ''');
          raw.execute('''
          INSERT INTO feed_entry (
            internal_id, source_id, channel_id, entry_id, entry_type, title,
            summary, url, thumbnail_url, creator_profile_id,
            creator_profile_name, published_at, is_read, inserted_at
          ) VALUES (2, 'source-a', 'creator-1', 'video-unread', 'video',
            'Unread video', NULL, 'https://example.test/video-unread', NULL,
            NULL, NULL, '2025-07-01T00:00:00.000Z', 0,
            '2025-07-02T00:00:00.000Z')
        ''');
        },
      );
      addTearDown(db.close);

      // v11 只补订阅首次同步列：旧订阅保持未完成，按新规则再跑一次有限首轮；
      // 已读状态、入库时间与订阅时间都不被猜测性重置（ADR-0005 D7）。
      expect(await _pragmaInt(db, 'user_version'), 11);
      final subscription =
          (await db.subscriptionsDao.getSubscriptions()).single;
      expect(subscription.internalId, 7);
      expect(subscription.subscribedAt, DateTime.parse('2025-06-01T00:00:00Z'));
      expect(subscription.initialSyncCompletedAt, isNull);
      expect(subscription.groupName, 'Group A');

      final entries = await db.feedDao.getEntries(sourceId: 'source-a');
      expect(
        {for (final entry in entries) entry.entryId: entry.isRead},
        {'video-read': true, 'video-unread': false},
      );
      expect(
        entries
            .where((entry) => entry.entryId == 'video-unread')
            .single
            .insertedAt,
        DateTime.parse('2025-07-02T00:00:00Z'),
      );

      // 迁移后的订阅可以正常写入首次同步完成时间。
      await db.subscriptionsDao.markInitialSyncCompleted(7);
      expect(
        (await db.subscriptionsDao.getSubscriptions())
            .single
            .initialSyncCompletedAt,
        isNotNull,
      );
    },
  );

  test('migrates a real v2 sqlite fixture without losing history', () async {
    final migrated = _openLegacyMemory(
      schema: _v2Schema,
      version: 2,
      seed: (raw) {
        raw.execute('''
          INSERT INTO media (
            internal_id, source_id, original_id, title, url, type
          ) VALUES (1, 'source-a', 'legacy-video', 'Legacy',
            'https://example.test/legacy-video', 'video')
        ''');
        raw.execute('''
          INSERT INTO media_history (
            media_id, progress_seconds, completed
          ) VALUES (1, 42, 0)
        ''');
      },
    );

    addTearDown(migrated.close);

    final history = await migrated.mediaHistoryDao.getHistoryWithMedia();
    expect(history, hasLength(1));
    expect(history.single.media.originalId, 'legacy-video');
    expect(history.single.history.progressSeconds, BigInt.from(42));
    expect(migrated.schemaVersion, 11);
    expect(
      (await migrated.customSelect('PRAGMA user_version').getSingle())
          .read<int>('user_version'),
      11,
    );

    final playlistId = await migrated.playlistsDao.createPlaylist(
      'source-a',
      'Migrated queue',
    );
    await migrated.playlistsDao.addPlaylistItem(
      playlistId: playlistId,
      item: _playlistItem(playlistId, 'source-a', 'legacy-video'),
    );
    await migrated.playlistsDao.deletePlaylist(playlistId);
    expect(await migrated.playlistsDao.getPlaylistItems(playlistId), isEmpty);

    await (migrated.delete(
      migrated.media,
    )..where((media) => media.internalId.equals(1))).go();
    expect(await migrated.mediaHistoryDao.getHistoryWithMedia(), isEmpty);
  });
}

AppDatabase _open(sqlite.Database raw) => AppDatabase(
  DatabaseConnection(
    NativeDatabase.opened(raw, closeUnderlyingOnClose: false),
    closeStreamsSynchronously: true,
  ),
);

AppDatabase _openLegacyMemory({
  required String schema,
  required int version,
  void Function(sqlite.Database raw)? seed,
}) => AppDatabase(
  NativeDatabase.memory(
    setup: (raw) {
      _installSchema(raw, schema, version: version);
      seed?.call(raw);
    },
  ),
);

void _installSchema(
  sqlite.Database raw,
  String schema, {
  required int version,
}) {
  raw.execute('PRAGMA foreign_keys = ON');
  raw.execute(schema);
  raw.execute('PRAGMA user_version = $version');
}

Future<int> _pragmaInt(AppDatabase db, String pragma) async =>
    (await db.customSelect('PRAGMA $pragma').getSingle()).read<int>(pragma);

Future<void> _expectPlaylistItemOrderIndex(AppDatabase db) async {
  final index = await db.customSelect('''
    SELECT name
    FROM sqlite_master
    WHERE type = 'index' AND name = 'local_playlist_item_order'
  ''').get();
  expect(index, hasLength(1));

  final columns = await db
      .customSelect("PRAGMA index_info('local_playlist_item_order')")
      .get();
  expect(columns.map((row) => row.read<String>('name')), [
    'playlist_id',
    'position',
    'internal_id',
  ]);
}

Future<void> _expectFeedEntryIndex(AppDatabase db) async {
  final table = await db.customSelect('''
    SELECT name
    FROM sqlite_master
    WHERE type = 'table' AND name = 'feed_entry'
  ''').get();
  expect(table, hasLength(1));

  final index = await db.customSelect('''
    SELECT name
    FROM sqlite_master
    WHERE type = 'index' AND name = 'feed_entry_channel_time'
  ''').get();
  expect(index, hasLength(1));

  final columns = await db
      .customSelect("PRAGMA index_info('feed_entry_channel_time')")
      .get();
  expect(columns.map((row) => row.read<String>('name')), [
    'source_id',
    'channel_id',
    'published_at',
  ]);
}

void _seedV4Data(sqlite.Database raw) {
  raw.execute('''
    INSERT INTO media (
      internal_id, source_id, original_id, title, url, thumbnail_url,
      creator_profile_name, creator_profile_id, upload_date, type
    ) VALUES (1, 'source-a', 'watched-video', 'Watched title',
      'https://example.test/watched-video', 'https://img.test/watched.jpg',
      'Creator One', 'creator-1', '2025-01-01T00:00:00.000Z', 'video'),
      (2, 'source-b', 'other-video', 'Other title',
      'https://example.test/other-video', NULL, NULL, NULL, NULL, 'video')
  ''');
  raw.execute('''
    INSERT INTO media_history (
      internal_id, media_id, accessed_at, progress_seconds, completed
    ) VALUES (1, 1, '2025-01-09T10:11:12.000Z', 73, 1)
  ''');
  raw.execute('''
    INSERT INTO creator_profile (
      internal_id, service_id, id, url, name, thumbnail_url,
      description, subscribers, videos
    ) VALUES (1, 'source-a', 'creator-1',
      'https://example.test/creator-1', 'Creator One',
      'https://img.test/creator.jpg', 'A preserved creator description',
      1234, 56)
  ''');
  raw.execute('''
    INSERT INTO local_bookmark (
      internal_id, source_id, original_id, title, url, thumbnail_url,
      creator_profile_id, creator_profile_name, created_at
    ) VALUES (1, 'source-a', 'bookmarked-video', 'Bookmarked title',
      'https://example.test/bookmarked-video', 'https://img.test/bookmark.jpg',
      'creator-1', 'Creator One', '2025-01-07T08:09:10.000Z')
  ''');
  raw.execute('''
    INSERT INTO local_subscription (
      internal_id, source_id, original_id, name, thumbnail_url,
      group_name, subscribed_at
    ) VALUES (1, 'source-a', 'creator-1', 'Creator One',
      'https://img.test/creator.jpg', 'Editors', '2025-01-08T09:10:11.000Z')
  ''');
  raw.execute('''
    INSERT INTO local_playlist (
      internal_id, source_id, name, created_at, updated_at
    ) VALUES (10, 'source-a', 'Saved queue',
      '2025-01-02T03:04:05.000Z', '2025-01-03T04:05:06.000Z')
  ''');
  raw.execute('''
    INSERT INTO local_playlist_item (
      internal_id, playlist_id, source_id, original_id, title, url,
      thumbnail_url, position, added_at
    ) VALUES
      (100, 10, 'source-a', 'video-duplicate', 'Duplicate first',
        'https://example.test/duplicate-first', NULL, 7,
        '2025-01-04T05:06:07.000Z'),
      (101, 10, 'source-a', 'video-duplicate', 'Duplicate second',
        'https://example.test/duplicate-second', 'https://img.test/second.jpg',
        2, '2025-01-05T06:07:08.000Z'),
      (102, 10, 'source-b', 'other-source-video', 'Other source title',
        'https://example.test/other-source-video', 'https://img.test/other.jpg',
        11, '2025-01-06T07:08:09.000Z')
  ''');
}

const _v3Schema = '''
CREATE TABLE recent_search_query (
  query TEXT NOT NULL PRIMARY KEY,
  queried_date TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE media (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  source_id TEXT NOT NULL,
  original_id TEXT NOT NULL,
  title TEXT NOT NULL,
  url TEXT NOT NULL,
  thumbnail_url TEXT,
  creator_profile_name TEXT,
  creator_profile_id TEXT,
  upload_date TEXT,
  type TEXT NOT NULL CHECK (type IN ('video', 'article', 'post')),
  UNIQUE (source_id, type, original_id)
);
CREATE TABLE media_history (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  media_id INTEGER NOT NULL REFERENCES media (internal_id) ON DELETE CASCADE,
  accessed_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  progress_seconds INTEGER,
  completed INTEGER NOT NULL DEFAULT 0,
  UNIQUE (media_id)
);
CREATE TABLE video (
  media_id INTEGER NOT NULL PRIMARY KEY REFERENCES media (internal_id) ON DELETE CASCADE,
  duration INTEGER NOT NULL,
  view_count INTEGER
);
CREATE TABLE creator_profile (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  service_id TEXT NOT NULL,
  id TEXT NOT NULL,
  url TEXT NOT NULL,
  name TEXT NOT NULL,
  thumbnail_url TEXT,
  UNIQUE (service_id, id)
);
CREATE TABLE article (
  media_id INTEGER NOT NULL PRIMARY KEY REFERENCES media (internal_id) ON DELETE CASCADE,
  content TEXT NOT NULL,
  author TEXT,
  word_count INTEGER
);
CREATE TABLE post (
  media_id INTEGER NOT NULL PRIMARY KEY REFERENCES media (internal_id) ON DELETE CASCADE,
  content TEXT NOT NULL,
  image_urls_json TEXT NOT NULL
);
CREATE TABLE local_bookmark (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  source_id TEXT NOT NULL,
  original_id TEXT NOT NULL,
  title TEXT NOT NULL,
  url TEXT NOT NULL,
  thumbnail_url TEXT,
  creator_profile_id TEXT,
  creator_profile_name TEXT,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (source_id, original_id)
);
CREATE TABLE local_playlist (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  source_id TEXT NOT NULL,
  name TEXT NOT NULL,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (source_id, name)
);
CREATE TABLE local_playlist_item (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  playlist_id INTEGER NOT NULL REFERENCES local_playlist (internal_id) ON DELETE CASCADE,
  source_id TEXT NOT NULL,
  original_id TEXT NOT NULL,
  title TEXT NOT NULL,
  url TEXT NOT NULL,
  thumbnail_url TEXT,
  position INTEGER NOT NULL,
  added_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE local_subscription (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  source_id TEXT NOT NULL,
  original_id TEXT NOT NULL,
  name TEXT NOT NULL,
  thumbnail_url TEXT,
  group_name TEXT NOT NULL DEFAULT '',
  subscribed_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (source_id, original_id)
);
''';

const _v4Schema = '''
CREATE TABLE recent_search_query (
  query TEXT NOT NULL PRIMARY KEY,
  queried_date TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE media (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  source_id TEXT NOT NULL,
  original_id TEXT NOT NULL,
  title TEXT NOT NULL,
  url TEXT NOT NULL,
  thumbnail_url TEXT,
  creator_profile_name TEXT,
  creator_profile_id TEXT,
  upload_date TEXT,
  type TEXT NOT NULL CHECK (type IN ('video', 'article', 'post')),
  UNIQUE (source_id, type, original_id)
);
CREATE TABLE media_history (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  media_id INTEGER NOT NULL REFERENCES media (internal_id) ON DELETE CASCADE,
  accessed_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  progress_seconds INTEGER,
  completed INTEGER NOT NULL DEFAULT 0,
  UNIQUE (media_id)
);
CREATE TABLE video (
  media_id INTEGER NOT NULL PRIMARY KEY REFERENCES media (internal_id) ON DELETE CASCADE,
  duration INTEGER NOT NULL,
  view_count INTEGER
);
CREATE TABLE creator_profile (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  service_id TEXT NOT NULL,
  id TEXT NOT NULL,
  url TEXT NOT NULL,
  name TEXT NOT NULL,
  thumbnail_url TEXT,
  description TEXT,
  subscribers INTEGER,
  videos INTEGER,
  UNIQUE (service_id, id)
);
CREATE TABLE article (
  media_id INTEGER NOT NULL PRIMARY KEY REFERENCES media (internal_id) ON DELETE CASCADE,
  content TEXT NOT NULL,
  author TEXT,
  word_count INTEGER
);
CREATE TABLE post (
  media_id INTEGER NOT NULL PRIMARY KEY REFERENCES media (internal_id) ON DELETE CASCADE,
  content TEXT NOT NULL,
  image_urls_json TEXT NOT NULL
);
CREATE TABLE local_bookmark (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  source_id TEXT NOT NULL,
  original_id TEXT NOT NULL,
  title TEXT NOT NULL,
  url TEXT NOT NULL,
  thumbnail_url TEXT,
  creator_profile_id TEXT,
  creator_profile_name TEXT,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (source_id, original_id)
);
CREATE TABLE local_playlist (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  source_id TEXT NOT NULL,
  name TEXT NOT NULL,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (source_id, name)
);
CREATE TABLE local_playlist_item (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  playlist_id INTEGER NOT NULL REFERENCES local_playlist (internal_id) ON DELETE CASCADE,
  source_id TEXT NOT NULL,
  original_id TEXT NOT NULL,
  title TEXT NOT NULL,
  url TEXT NOT NULL,
  thumbnail_url TEXT,
  position INTEGER NOT NULL,
  added_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE local_subscription (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  source_id TEXT NOT NULL,
  original_id TEXT NOT NULL,
  name TEXT NOT NULL,
  thumbnail_url TEXT,
  group_name TEXT NOT NULL DEFAULT '',
  subscribed_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (source_id, original_id)
);
''';

const _v2Schema = '''
CREATE TABLE recent_search_query (
  query TEXT NOT NULL PRIMARY KEY,
  queried_date TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE media (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  source_id TEXT NOT NULL,
  original_id TEXT NOT NULL,
  title TEXT NOT NULL,
  url TEXT NOT NULL,
  thumbnail_url TEXT,
  creator_profile_name TEXT,
  creator_profile_id TEXT,
  upload_date TEXT,
  type TEXT NOT NULL CHECK (type IN ('video', 'article', 'post')),
  UNIQUE (source_id, type, original_id)
);
CREATE TABLE media_history (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  media_id INTEGER NOT NULL REFERENCES media (internal_id) ON DELETE CASCADE,
  accessed_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  progress_seconds INTEGER,
  completed INTEGER NOT NULL DEFAULT 0,
  UNIQUE (media_id)
);
CREATE TABLE video (
  media_id INTEGER NOT NULL PRIMARY KEY REFERENCES media (internal_id) ON DELETE CASCADE,
  duration INTEGER NOT NULL,
  view_count INTEGER
);
CREATE TABLE creator_profile (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  service_id TEXT NOT NULL,
  id TEXT NOT NULL,
  url TEXT NOT NULL,
  name TEXT NOT NULL,
  thumbnail_url TEXT,
  UNIQUE (service_id, id)
);
CREATE TABLE article (
  media_id INTEGER NOT NULL PRIMARY KEY REFERENCES media (internal_id) ON DELETE CASCADE,
  content TEXT NOT NULL,
  author TEXT,
  word_count INTEGER
);
CREATE TABLE post (
  media_id INTEGER NOT NULL PRIMARY KEY REFERENCES media (internal_id) ON DELETE CASCADE,
  content TEXT NOT NULL,
  image_urls_json TEXT NOT NULL
);
''';

LocalPlaylistItemCompanion _playlistItem(
  int playlistId,
  String sourceId,
  String originalId,
) => LocalPlaylistItemCompanion.insert(
  playlistId: playlistId,
  sourceId: sourceId,
  originalId: originalId,
  title: originalId,
  url: 'https://example.test/$originalId',
  position: 0,
);

const _v9Schema = '''
CREATE TABLE local_subscription (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  source_id TEXT NOT NULL,
  original_id TEXT NOT NULL,
  name TEXT NOT NULL,
  thumbnail_url TEXT,
  group_name TEXT NOT NULL DEFAULT '',
  subscribed_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (source_id, original_id)
);
CREATE TABLE feed_entry (
  internal_id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  source_id TEXT NOT NULL,
  channel_id TEXT NOT NULL,
  entry_id TEXT NOT NULL,
  entry_type TEXT NOT NULL,
  title TEXT NOT NULL,
  url TEXT NOT NULL,
  thumbnail_url TEXT,
  creator_profile_id TEXT,
  creator_profile_name TEXT,
  published_at TEXT,
  is_read INTEGER NOT NULL DEFAULT 0 CHECK (is_read IN (0, 1)),
  inserted_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CHECK (entry_type IN ('video', 'article', 'post')),
  UNIQUE (source_id, channel_id, entry_id)
);
CREATE INDEX feed_entry_channel_time
  ON feed_entry (source_id, channel_id, published_at);
''';

const _v10Schema = '''
CREATE TABLE "article" ("media_id" INTEGER NOT NULL REFERENCES media (internal_id) ON DELETE CASCADE, "content" TEXT NOT NULL, "author" TEXT NULL, "word_count" INTEGER NULL, PRIMARY KEY ("media_id"));
CREATE TABLE "creator_profile" ("internal_id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "service_id" TEXT NOT NULL, "id" TEXT NOT NULL, "url" TEXT NOT NULL, "name" TEXT NOT NULL, "thumbnail_url" TEXT NULL, "description" TEXT NULL, "subscribers" INTEGER NULL, "videos" INTEGER NULL, "handle" TEXT NULL, "profile_url" TEXT NULL, UNIQUE ("service_id", "id"));
CREATE TABLE "feed_entry" ("internal_id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "source_id" TEXT NOT NULL, "channel_id" TEXT NOT NULL, "entry_id" TEXT NOT NULL, "entry_type" TEXT NOT NULL, "title" TEXT NOT NULL, "summary" TEXT NULL, "url" TEXT NOT NULL, "thumbnail_url" TEXT NULL, "creator_profile_id" TEXT NULL, "creator_profile_name" TEXT NULL, "published_at" TEXT NULL, "is_read" INTEGER NOT NULL DEFAULT 0 CHECK ("is_read" IN (0, 1)), "inserted_at" TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP), UNIQUE ("source_id", "channel_id", "entry_id"), CHECK (entry_type IN ('video', 'article', 'post')));
CREATE TABLE "local_bookmark" ("internal_id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "source_id" TEXT NOT NULL, "original_id" TEXT NOT NULL, "title" TEXT NOT NULL, "url" TEXT NOT NULL, "thumbnail_url" TEXT NULL, "creator_profile_id" TEXT NULL, "creator_profile_name" TEXT NULL, "created_at" TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP), UNIQUE ("source_id", "original_id"));
CREATE TABLE "local_playlist" ("internal_id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "source_id" TEXT NOT NULL, "name" TEXT NOT NULL, "created_at" TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP), "updated_at" TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP), UNIQUE ("source_id", "name"));
CREATE TABLE "local_playlist_item" ("internal_id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "playlist_id" INTEGER NOT NULL REFERENCES local_playlist (internal_id) ON DELETE CASCADE, "source_id" TEXT NOT NULL, "original_id" TEXT NOT NULL, "title" TEXT NOT NULL, "url" TEXT NOT NULL, "thumbnail_url" TEXT NULL, "position" INTEGER NOT NULL, "added_at" TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP));
CREATE TABLE "local_subscription" ("internal_id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "source_id" TEXT NOT NULL, "original_id" TEXT NOT NULL, "name" TEXT NOT NULL, "thumbnail_url" TEXT NULL, "group_name" TEXT NOT NULL DEFAULT '', "subscribed_at" TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP), UNIQUE ("source_id", "original_id"));
CREATE TABLE "local_watch_later" ("internal_id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "source_id" TEXT NOT NULL, "original_id" TEXT NOT NULL, "title" TEXT NOT NULL, "url" TEXT NOT NULL, "thumbnail_url" TEXT NULL, "creator_profile_id" TEXT NULL, "creator_profile_name" TEXT NULL, "saved_at" TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP), UNIQUE ("source_id", "original_id"));
CREATE TABLE "media" ("internal_id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "source_id" TEXT NOT NULL, "original_id" TEXT NOT NULL, "title" TEXT NOT NULL, "url" TEXT NOT NULL, "thumbnail_url" TEXT NULL, "creator_profile_name" TEXT NULL, "creator_profile_id" TEXT NULL, "upload_date" TEXT NULL, "type" TEXT NOT NULL, UNIQUE ("source_id", "type", "original_id"), CHECK (type IN ('video', 'article', 'post')));
CREATE TABLE "media_history" ("internal_id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "media_id" INTEGER NOT NULL REFERENCES media (internal_id) ON DELETE CASCADE, "accessed_at" TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP), "progress_seconds" INTEGER NULL, "completed" INTEGER NOT NULL DEFAULT 0 CHECK ("completed" IN (0, 1)), UNIQUE ("media_id"));
CREATE TABLE "post" ("media_id" INTEGER NOT NULL REFERENCES media (internal_id) ON DELETE CASCADE, "content" TEXT NOT NULL, "image_urls_json" TEXT NOT NULL, PRIMARY KEY ("media_id"));
CREATE TABLE "recent_search_query" ("query" TEXT NOT NULL, "queried_date" TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP), PRIMARY KEY ("query"));
CREATE TABLE "video" ("media_id" INTEGER NOT NULL REFERENCES media (internal_id) ON DELETE CASCADE, "duration" INTEGER NOT NULL, "view_count" INTEGER NULL, PRIMARY KEY ("media_id"));
CREATE INDEX feed_entry_channel_time ON feed_entry (source_id, channel_id, published_at);
CREATE INDEX local_playlist_item_order ON local_playlist_item (playlist_id, position, internal_id);
''';
