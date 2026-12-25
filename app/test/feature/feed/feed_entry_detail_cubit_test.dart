import 'package:app/data/repository/local_library_repository.dart';
import 'package:app/database/app_database.dart';
import 'package:app/database/dao/feed_dao.dart';
import 'package:app/database/table/local_library.dart';
import 'package:app/feature/feed/feed_entry_detail_cubit.dart';
import 'package:data/data.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// 收藏写入必然失败的资料库：用来验证写失败只提示、不谎报已保存。
final class _FailingLibrary(AppDatabase db) extends LocalLibraryRepository {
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

/// 条目查询必然失败的 DAO：验证首帧失败不会让页面一直停在加载态。
final class _FailingFeedDao(super.db) extends FeedDao {
  @override
  Stream<FeedEntryEntity?> watchEntry(
    String sourceId,
    String channelId,
    String entryId,
  ) => Stream<FeedEntryEntity?>.error(StateError('query failed'));
}

void main() {
  late AppDatabase db;
  late LocalLibraryRepository library;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    library = LocalLibraryRepository(
      bookmarksDao: db.bookmarksDao,
      watchLaterDao: db.watchLaterDao,
      subscriptionsDao: db.subscriptionsDao,
      playlistsDao: db.playlistsDao,
    );
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> addEntry(
    String entryId, {
    String sourceId = 'bilibili',
    String channelId = 'c1',
    String title = 'Entry',
    String? summary,
    String entryType = FeedEntry.typeArticle,
    bool isRead = false,
  }) async {
    // 详情页读取的条目属于当前订阅的频道（ADR-0005 D6）。
    if (!await db.subscriptionsDao.isSubscribed(sourceId, channelId)) {
      await db.subscriptionsDao.saveSubscription(
        LocalSubscriptionCompanion.insert(
          sourceId: sourceId,
          originalId: channelId,
          name: channelId,
        ),
      );
    }
    await db.feedDao.upsertEntries([
      FeedEntryCompanion.insert(
        sourceId: sourceId,
        channelId: channelId,
        entryId: entryId,
        entryType: entryType,
        title: title,
        summary: Value(summary),
        url: 'https://example.com/$entryId',
        publishedAt: Value(DateTime(2026, 5, 1)),
        isRead: Value(isRead),
      ),
    ]);
  }

  FeedEntryDetailCubit build({
    String sourceId = 'bilibili',
    String channelId = 'c1',
    String entryId = 'cv1',
    LocalLibraryRepository? repository,
    FeedDao? feedDao,
  }) => FeedEntryDetailCubit(
    feedDao: feedDao ?? db.feedDao,
    library: repository ?? library,
    sourceId: sourceId,
    channelId: channelId,
    entryId: entryId,
  );

  /// Drift 的查询流是异步的，等它把第一条结果送到 cubit。
  Future<void> waitForEntry(FeedEntryDetailCubit cubit) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (cubit.state.entry == null && !cubit.state.missing) {
      if (DateTime.now().isAfter(deadline)) fail('entry never loaded');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<void> waitFor(bool Function() done) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!done()) {
      if (DateTime.now().isAfter(deadline)) fail('condition never met');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  group(FeedEntryDetailCubit, () {
    test('marks an unread entry read when the detail opens', () async {
      // Given an unread article entry in the local feed.
      await addEntry('cv1', title: 'Read me');

      // When the detail page subscribes to it.
      final cubit = build();
      addTearDown(cubit.close);
      await waitForEntry(cubit);

      // Then the unified read rule applies without a second tap.
      await waitFor(() => cubit.state.entry!.isRead);
      final stored = await db.feedDao.getEntries(
        sourceId: 'bilibili',
        channelId: 'c1',
      );
      expect(stored.single.isRead, isTrue);
    });

    test('reads the entry by source, channel and entry id', () async {
      // Given two sources that reuse the same original id.
      await addEntry('cv1', title: 'Bilibili article');
      await addEntry(
        'cv1',
        sourceId: 'youtube',
        channelId: 'y1',
        title: 'YouTube article',
      );

      // When the detail page is opened for the YouTube entry.
      final cubit = build(sourceId: 'youtube', channelId: 'y1');
      addTearDown(cubit.close);
      await waitForEntry(cubit);

      // Then it shows that source's entry, not the first match.
      expect(cubit.state.entry!.title, 'YouTube article');
    });

    test(
      'treats a first-frame query failure as an unavailable entry',
      () async {
        // Given a local read that fails before any entry arrives.
        final cubit = build(feedDao: _FailingFeedDao(db));
        addTearDown(cubit.close);

        // When the subscription errors.
        await waitFor(() => cubit.state.missing);

        // Then the page leaves the loading state instead of spinning forever.
        expect(cubit.state.loading, isFalse);
        expect(cubit.state.entry, isNull);
      },
    );

    test('reports a missing entry instead of hanging on loading', () async {
      // Given no local entry at all (cleaned up or a stale deep link).
      final cubit = build(entryId: 'gone');
      addTearDown(cubit.close);

      // When the subscription resolves.
      await waitFor(() => cubit.state.missing);

      // Then the page can show an explicit state.
      expect(cubit.state.entry, isNull);
      expect(cubit.state.loading, isFalse);
    });

    test('marks a read entry unread again on demand', () async {
      // Given a read entry.
      await addEntry('cv1', isRead: true);
      final cubit = build();
      addTearDown(cubit.close);
      await waitForEntry(cubit);

      // When the user flips it back.
      await cubit.markUnread();
      await waitFor(() => !cubit.state.entry!.isRead);

      // Then the local store and the state agree.
      final stored = await db.feedDao.getEntries(
        sourceId: 'bilibili',
        channelId: 'c1',
      );
      expect(stored.single.isRead, isFalse);
    });

    test('bookmarks the entry through the local library', () async {
      // Given an article entry.
      await addEntry('cv1', title: 'Bookmark me');
      final cubit = build();
      addTearDown(cubit.close);
      await waitForEntry(cubit);

      // When it is saved and then removed.
      await cubit.setBookmarked(true);
      await waitFor(() => cubit.state.bookmarked);
      final saved = await db.bookmarksDao.getBookmarks();
      expect(saved.single.originalId, 'cv1');
      expect(saved.single.title, 'Bookmark me');

      await cubit.setBookmarked(false);
      await waitFor(() => !cubit.state.bookmarked);

      // Then nothing is left behind.
      expect(await db.bookmarksDao.getBookmarks(), isEmpty);
    });

    test('saves the entry to watch later', () async {
      // Given an article entry.
      await addEntry('cv1');
      final cubit = build();
      addTearDown(cubit.close);
      await waitForEntry(cubit);

      // When it is saved for later.
      await cubit.setWatchLater(true);
      await waitFor(() => cubit.state.watchLater);

      // Then the local library holds it under the same ids.
      final saved = await db.watchLaterDao.getWatchLater();
      expect(saved.single.sourceId, 'bilibili');
      expect(saved.single.originalId, 'cv1');
    });

    test('flags a failed save without pretending it succeeded', () async {
      // Given a library whose writes fail.
      await addEntry('cv1');
      final cubit = build(repository: _FailingLibrary(db));
      addTearDown(cubit.close);
      await waitForEntry(cubit);

      // When the bookmark write throws.
      await cubit.setBookmarked(true);

      // Then the state reports the failure and stays unsaved.
      expect(cubit.state.saveFailed, isTrue);
      expect(cubit.state.bookmarked, isFalse);
      expect(cubit.state.busy, isFalse);
      expect(await db.bookmarksDao.getBookmarks(), isEmpty);
    });

    test('clears the failure flag once the page has shown it', () async {
      // Given a reported save failure.
      await addEntry('cv1');
      final cubit = build(repository: _FailingLibrary(db));
      addTearDown(cubit.close);
      await waitForEntry(cubit);
      await cubit.setBookmarked(true);

      // When the page consumes the failure.
      cubit.clearSaveFailed();

      // Then the snackbar is not repeated on the next state change.
      expect(cubit.state.saveFailed, isFalse);
    });
  });
}
