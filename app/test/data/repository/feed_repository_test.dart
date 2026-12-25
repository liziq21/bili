import 'package:app/data/repository/feed_repository.dart';
import 'package:app/database/app_database.dart';
import 'package:app/database/dao/feed_dao.dart';
import 'package:app/database/table/local_library.dart';
import 'package:data/data.dart' hide Page;
import 'package:data/data.dart' as data show Page;
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:model/model.dart';

/// 订阅之前的固定发布时间：作为历史投稿，永远早于本地订阅时刻。
final _historyDate = DateTime.utc(2025, 1, 1);

/// 订阅之后才可能出现的发布时间。
DateTime _afterSubscription() =>
    DateTime.now().toUtc().add(const Duration(days: 1));

/// 按频道返回固定分页的 fake 数据源，记录每次请求的页号。
final class _FakeUserVideosDataSource({
  required final Map<String, List<List<String>>> pagesByChannel,
  final Map<String, String> summariesById = const {},
  final Map<String, String> titlesById = const {},
  final Map<String, DateTime?> datesById = const {},
  final Map<String, PublishedAtPrecision?> precisionsById = const {},
  final Set<String> failingChannels = const {},
  final Set<String> throwingChannels = const {},
  final Set<int> failingPages = const {},
  final Future<void> Function()? onFetch,
}) implements UserVideosRemoteDataSource {
  final requestedPages = <String, List<int>>{};
  int _inFlight = 0;
  int maxConcurrentRequests = 0;

  @override
  String get sourceId => 'bilibili';

  @override
  Future<Result<data.Page<VideoModel>, Exception>> fetchUserVideos({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  }) async {
    requestedPages.putIfAbsent(channelId, () => []).add(page);
    _inFlight++;
    if (_inFlight > maxConcurrentRequests) maxConcurrentRequests = _inFlight;
    try {
      await onFetch?.call();
      if (throwingChannels.contains(channelId)) {
        throw StateError('channel $channelId exploded');
      }
      if (failingChannels.contains(channelId)) {
        return Result.error(Exception('channel $channelId failed'));
      }
      final pages = pagesByChannel[channelId] ?? const [];
      if (failingPages.contains(page) || page < 1 || page > pages.length) {
        return Result.error(Exception('page $page out of range'));
      }
      return Result.success(
        data.Page<VideoModel>(
          number: page,
          totalPages: pages.length,
          data: [
            for (final id in pages[page - 1])
              VideoModel(
                id: id,
                title: titlesById[id] ?? 'Video $id',
                url: 'https://www.bilibili.com/video/$id',
                uploadDate: datesById.containsKey(id)
                    ? datesById[id]
                    : _historyDate,
                publishedAtPrecision:
                    precisionsById[id] ??
                    (datesById.containsKey(id) && datesById[id] == null
                        ? null
                        : PublishedAtPrecision.exact),
                desc: summariesById[id],
              ),
          ],
        ),
      );
    } finally {
      _inFlight--;
    }
  }
}

/// 记录写入次数与写入行数的 [FeedDao]，用于断言「未变化时不写库」。
final class _CountingFeedDao(super.db) extends FeedDao {
  int upsertCalls = 0;
  int upsertedRows = 0;

  @override
  Future<void> upsertEntries(List<FeedEntryCompanion> entries) {
    upsertCalls++;
    upsertedRows += entries.length;
    return super.upsertEntries(entries);
  }

  @override
  Future<bool> upsertEntriesForSubscription({
    required int subscriptionInternalId,
    required List<FeedEntryCompanion> entries,
  }) {
    upsertCalls++;
    upsertedRows += entries.length;
    return super.upsertEntriesForSubscription(
      subscriptionInternalId: subscriptionInternalId,
      entries: entries,
    );
  }
}

/// 按频道返回固定分页的 fake 专栏数据源，记录每次请求的页号。
final class _FakeUserArticlesDataSource({
  required final Map<String, List<List<String>>> pagesByChannel,
  final Map<String, String> summariesById = const {},
  final Set<String> failingChannels = const {},
}) implements UserArticlesRemoteDataSource {
  final requestedPages = <String, List<int>>{};

  @override
  String get sourceId => 'bilibili';

  @override
  Future<Result<data.Page<ArticleModel>, Exception>> fetchUserArticles({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  }) async {
    requestedPages.putIfAbsent(channelId, () => []).add(page);
    if (failingChannels.contains(channelId)) {
      return Result.error(Exception('channel $channelId failed'));
    }
    final pages = pagesByChannel[channelId] ?? const [];
    if (page < 1 || page > pages.length) {
      return Result.error(Exception('page $page out of range'));
    }
    return Result.success(
      data.Page<ArticleModel>(
        number: page,
        totalPages: pages.length,
        data: [
          for (final id in pages[page - 1])
            ArticleModel(
              id: id,
              title: 'Article $id',
              url: 'https://www.bilibili.com/read/$id',
              summary: summariesById[id],
              publishedAt: _historyDate,
              publishedAtPrecision: PublishedAtPrecision.exact,
            ),
        ],
      ),
    );
  }
}

/// 平台限流的来源错误：仓库只把它归到 packages/data 的中立类别。
final class const _RateLimited() implements RateLimitedFailure;

/// 只回报限流的文章来源，用来核对同步日志的失败类别。
final class _RateLimitedArticlesDataSource()
    implements UserArticlesRemoteDataSource {
  @override
  String get sourceId => 'bilibili';

  @override
  Future<Result<data.Page<ArticleModel>, Exception>> fetchUserArticles({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  }) async => Result.error(const _RateLimited());
}

void main() {
  late AppDatabase db;
  late FeedRepository repository;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  Future<void> subscribe(String channelId, {String name = 'Creator'}) =>
      db.subscriptionsDao.saveSubscription(
        LocalSubscriptionCompanion.insert(
          sourceId: 'bilibili',
          originalId: channelId,
          name: name,
        ),
      );

  FeedRepository buildRepository(
    UserVideosRemoteDataSource remote, {
    UserArticlesRemoteDataSource? articles,
  }) => FeedRepository(
    feedDao: db.feedDao,
    subscriptionsDao: db.subscriptionsDao,
    videoDataSource: remote,
    articleDataSource: articles,
  );

  Future<LocalSubscriptionEntity> subscriptionOf(String channelId) async =>
      (await db.subscriptionsDao.getSubscriptions()).firstWhere(
        (subscription) => subscription.originalId == channelId,
      );

  /// 直接把订阅标记为已完成首轮同步，用于构造「已经有历史的旧订阅」。
  Future<void> completeInitialSync(String channelId) async {
    final subscription = await subscriptionOf(channelId);
    await db.subscriptionsDao.markInitialSyncCompleted(subscription.internalId);
  }

  test(
    'first sync stores only the newest page and reads it as history',
    () async {
      // Given one subscription whose channel has two pages of history.
      await subscribe('creator-1');
      final remote = _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v3', 'v2'],
            ['v2', 'v1'],
          ],
        },
      );
      repository = buildRepository(remote);

      // When the channel is loaded for the first time.
      final first = await repository.loadIncremental(sourceId: 'bilibili');

      // Then only the newest page is requested and every entry lands read,
      // because all of it was published before the subscription (ADR-0005 D2,
      // D3).
      expect(remote.requestedPages['creator-1'], [1]);
      expect(first.newEntryCount, 2);
      expect(first.unreadCount, 0);
      final stored = await db.feedDao.getEntries(sourceId: 'bilibili');
      expect(
        stored.map((entry) => entry.entryId),
        unorderedEquals(['v3', 'v2']),
      );
      expect(stored.every((entry) => entry.isRead), isTrue);
      expect(
        (await subscriptionOf('creator-1')).initialSyncCompletedAt,
        isNotNull,
      );

      // When the feed is loaded again with a new entry on top.
      repository = buildRepository(
        _FakeUserVideosDataSource(
          pagesByChannel: {
            'creator-1': [
              ['v4', 'v3', 'v2'],
            ],
          },
          datesById: {'v4': _afterSubscription()},
        ),
      );
      final second = await repository.loadIncremental(sourceId: 'bilibili');

      // Then only the unseen entry is appended, and only it is unread.
      expect(second.newEntryCount, 1);
      expect(second.unreadCount, 1);
      final entries = await db.feedDao.getEntries(sourceId: 'bilibili');
      expect(entries.map((entry) => entry.entryId).toSet(), {'v2', 'v3', 'v4'});
      expect(entries, hasLength(3));
    },
  );

  test('a repeated load with unchanged remote adds nothing', () async {
    // Given a channel that is already fully synced.
    await subscribe('creator-1');
    final remote = _FakeUserVideosDataSource(
      pagesByChannel: {
        'creator-1': [
          ['v1', 'v2'],
        ],
      },
    );
    repository = buildRepository(remote);
    await repository.loadIncremental(sourceId: 'bilibili');

    // When the same load runs again.
    final again = await repository.loadIncremental(sourceId: 'bilibili');

    // Then no entry is added and the remote was asked exactly once more.
    expect(again.newEntryCount, 0);
    expect(await db.feedDao.getEntries(sourceId: 'bilibili'), hasLength(2));
    expect(remote.requestedPages['creator-1'], [1, 1]);
  });

  test('writes nothing when a refresh finds only unchanged entries', () async {
    // Given a channel already synced with its current remote metadata.
    await subscribe('creator-1');
    final remote = _FakeUserVideosDataSource(
      pagesByChannel: {
        'creator-1': [
          ['v1', 'v2'],
        ],
      },
      summariesById: {'v1': 'Summary one'},
    );
    final dao = _CountingFeedDao(db);
    repository = FeedRepository(
      feedDao: dao,
      subscriptionsDao: db.subscriptionsDao,
      videoDataSource: remote,
    );
    await repository.loadIncremental(sourceId: 'bilibili');
    dao.upsertCalls = 0;
    dao.upsertedRows = 0;

    // When the same load runs again without any remote change.
    final again = await repository.loadIncremental(sourceId: 'bilibili');

    // Then the known rows are not rewritten at all, so no query stream that
    // depends on the table is invalidated.
    expect(again.newEntryCount, 0);
    expect(dao.upsertCalls, 0);
    expect(dao.upsertedRows, 0);
  });

  test('rewrites a known entry only when its metadata changed', () async {
    // Given a synced channel whose title later changes on the platform.
    await subscribe('creator-1');
    final dao = _CountingFeedDao(db);
    repository = FeedRepository(
      feedDao: dao,
      subscriptionsDao: db.subscriptionsDao,
      videoDataSource: _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1', 'v2'],
          ],
        },
      ),
    );
    await repository.loadIncremental(sourceId: 'bilibili');
    dao.upsertCalls = 0;
    dao.upsertedRows = 0;

    repository = FeedRepository(
      feedDao: dao,
      subscriptionsDao: db.subscriptionsDao,
      videoDataSource: _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1', 'v2'],
          ],
        },
        titlesById: {'v2': 'Renamed video'},
      ),
    );

    // When the refresh sees one changed title.
    await repository.loadIncremental(sourceId: 'bilibili');

    // Then only the changed row is written and the new title is stored.
    expect(dao.upsertedRows, 1);
    final entries = {
      for (final entry in await db.feedDao.getEntries(sourceId: 'bilibili'))
        entry.entryId: entry.title,
    };
    expect(entries['v1'], 'Video v1');
    expect(entries['v2'], 'Renamed video');
  });

  test('an unchanged refresh does not invalidate the feed stream', () async {
    // Given a synced channel with a listener on the feed query stream.
    await subscribe('creator-1');
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
          ],
        },
      ),
    );
    await repository.loadIncremental(sourceId: 'bilibili');
    final snapshots = <List<FeedEntryEntity>>[];
    final subscription = db.feedDao.watchEntries().listen(snapshots.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    expect(snapshots, hasLength(1));

    // When the same load runs again without any remote change.
    await repository.loadIncremental(sourceId: 'bilibili');
    await pumpEventQueue();

    // Then the table never changed, so the stream was not re-read.
    expect(snapshots, hasLength(1));
  });

  test('keeps entries read state when an entry is seen again', () async {
    // Given a synced entry the user already read.
    await subscribe('creator-1');
    final publishedAt = _afterSubscription();
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
          ],
        },
        datesById: {'v1': publishedAt},
      ),
    );
    await repository.loadIncremental(sourceId: 'bilibili');
    await db.feedDao.markAllRead('bilibili', 'creator-1');

    // When the channel is reloaded with the same entry plus a new one.
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v2', 'v1'],
          ],
        },
        datesById: {'v1': publishedAt, 'v2': publishedAt},
      ),
    );
    await repository.loadIncremental(sourceId: 'bilibili');

    // Then only the new entry is unread.
    expect(await db.feedDao.getUnreadCount('bilibili', 'creator-1'), 1);
    expect(await db.feedDao.getUnreadCountForSource('bilibili'), 1);
  });

  test('keeps entries unread when a refresh rewrites their metadata', () async {
    // Given a synced entry nobody has read yet.
    await subscribe('creator-1');
    final publishedAt = _afterSubscription();
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
          ],
        },
        datesById: {'v1': publishedAt},
      ),
    );
    await repository.loadIncremental(sourceId: 'bilibili');

    // When the same entry comes back in a later refresh.
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
          ],
        },
        datesById: {'v1': publishedAt},
        titlesById: {'v1': 'Renamed video'},
      ),
    );
    await repository.loadIncremental(sourceId: 'bilibili');

    // Then the refresh did not clear the unread marker.
    final entry = (await db.feedDao.getEntries(sourceId: 'bilibili')).single;
    expect(entry.isRead, isFalse);
    expect(await db.feedDao.getUnreadCountForSource('bilibili'), 1);
  });

  test('reports failing channels and still loads the healthy ones', () async {
    // Given two subscriptions, one of which the remote rejects.
    await subscribe('creator-1');
    await subscribe('creator-2');
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
          ],
          'creator-2': [
            ['w1'],
          ],
        },
        failingChannels: {'creator-2'},
      ),
    );

    // When the feed is loaded.
    final result = await repository.loadIncremental(sourceId: 'bilibili');

    // Then the healthy channel is stored and the failure is reported.
    expect(result.newEntryCount, 1);
    expect(result.attemptedChannelCount, 2);
    expect(result.succeededChannelCount, 1);
    expect(result.failedChannelIds, ['creator-2']);
    expect(result.isComplete, isFalse);
    expect(
      (await db.feedDao.getEntries(sourceId: 'bilibili'))
          .map((entry) => entry.entryId),
      ['v1'],
    );
  });

  test('ignores subscriptions belonging to another source', () async {
    // Given a subscription recorded under a different source.
    await db.subscriptionsDao.saveSubscription(
      LocalSubscriptionCompanion.insert(
        sourceId: 'youtube',
        originalId: 'channel-yt',
        name: 'YT',
      ),
    );
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'channel-yt': [
            ['x1'],
          ],
        },
      ),
    );

    // When the bilibili feed is loaded.
    final result = await repository.loadIncremental(sourceId: 'bilibili');

    // Then nothing is fetched or stored for it.
    expect(result.newEntryCount, 0);
    expect(await db.feedDao.getEntries(sourceId: 'youtube'), isEmpty);
  });

  test(
    'returns an empty result when the source has no channel support',
    () async {
      // Given a source without the optional user-videos capability.
      await subscribe('creator-1');
      repository = FeedRepository(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
      );

      // When the feed is loaded.
      final result = await repository.loadIncremental(sourceId: 'bilibili');

      // Then it reports no work instead of failing.
      expect(result.newEntryCount, 0);
      expect(result.failedChannelIds, isEmpty);
    },
  );

  test('stops paging at the per-channel page budget', () async {
    // Given a channel that already finished its first sync.
    await subscribe('creator-1');
    await completeInitialSync('creator-1');
    final remote = _FakeUserVideosDataSource(
      pagesByChannel: {
        'creator-1': [
          ['v1'],
          ['v2'],
          ['v3'],
          ['v4'],
        ],
      },
    );
    repository = buildRepository(remote);

    // When the page budget is two.
    final result = await repository.loadIncremental(
      sourceId: 'bilibili',
      maxPagesPerChannel: 2,
    );

    // Then only two pages are requested.
    expect(result.newEntryCount, 2);
    expect(remote.requestedPages['creator-1'], [1, 2]);
  });

  test(
    'a later load never backfills pages older than the first sync',
    () async {
      // Given a channel with several pages of history.
      await subscribe('creator-1');
      final remote = _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
            ['v2'],
            ['v3'],
            ['v4'],
            ['v5'],
          ],
        },
      );
      repository = buildRepository(remote);

      // When the channel is loaded for the first time and then again with the
      // default incremental budget.
      await repository.loadIncremental(sourceId: 'bilibili');
      final refreshed = await repository.loadIncremental(sourceId: 'bilibili');

      // Then the first pass only asked for the newest page, and the second pass
      // stops there too: history older than the subscription is never fetched
      // (ADR-0005 D3).
      expect(remote.requestedPages['creator-1'], [1, 1]);
      expect(refreshed.newEntryCount, 0);
      expect(
        (await db.feedDao.getEntries(sourceId: 'bilibili'))
            .map((entry) => entry.entryId),
        ['v1'],
      );
    },
  );

  test('stores channel identity and upload date on each entry', () async {
    // Given a subscribed channel with a display name.
    await subscribe('creator-1', name: 'Channel One');
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
          ],
        },
      ),
    );

    // When the entry is stored.
    await repository.loadIncremental(sourceId: 'bilibili');

    // Then it carries the feed metadata the UI groups by.
    final entry = (await db.feedDao.getEntries(sourceId: 'bilibili')).single;
    expect(entry.channelId, 'creator-1');
    expect(entry.creatorProfileName, 'Channel One');
    expect(entry.entryType, FeedEntry.typeVideo);
    expect(entry.publishedAt, _historyDate);
    expect(entry.isRead, isTrue);
  });

  test('counts a shared id once across capabilities', () async {
    // Given a video and an article that share an entry id in the same channel.
    await subscribe('creator-1');
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['shared'],
          ],
        },
      ),
      articles: _FakeUserArticlesDataSource(
        pagesByChannel: {
          'creator-1': [
            ['shared', 'cv1'],
          ],
        },
      ),
    );

    // When the channel is loaded.
    final result = await repository.loadIncremental(sourceId: 'bilibili');

    // Then the shared id is counted once: the article load sees the video row
    // already stored instead of treating it as fresh.
    expect(result.newEntryCount, 2);
    expect(
      (await db.feedDao.getEntries(sourceId: 'bilibili'))
          .map((entry) => entry.entryId)
          .toSet(),
      {'shared', 'cv1'},
    );
  });

  test('stores articles alongside videos for the same channel', () async {
    // Given a channel that publishes both videos and articles.
    await subscribe('creator-1', name: 'Channel One');
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
          ],
        },
      ),
      articles: _FakeUserArticlesDataSource(
        pagesByChannel: {
          'creator-1': [
            ['cv1', 'cv2'],
          ],
        },
      ),
    );

    // When the feed is loaded.
    final result = await repository.loadIncremental(sourceId: 'bilibili');

    // Then both kinds are stored and counted, each with its own type and url.
    // Nothing is unread: both kinds were published before the subscription.
    expect(result.newEntryCount, 3);
    expect(result.unreadCount, 0);
    final entries = {
      for (final entry in await db.feedDao.getEntries(sourceId: 'bilibili'))
        entry.entryId: entry,
    };
    expect(entries.keys.toSet(), {'v1', 'cv1', 'cv2'});
    expect(entries['v1']!.entryType, FeedEntry.typeVideo);
    expect(entries['cv1']!.entryType, FeedEntry.typeArticle);
    expect(entries['cv1']!.url, 'https://www.bilibili.com/read/cv1');
    expect(entries['cv1']!.title, 'Article cv1');
    expect(entries['cv1']!.creatorProfileName, 'Channel One');
    expect(entries['cv1']!.publishedAt, _historyDate);
  });

  test('stores the platform summary for videos and articles', () async {
    // Given a channel whose videos and articles both carry an excerpt.
    await subscribe('creator-1', name: 'Channel One');
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
          ],
        },
        summariesById: {'v1': '  Video description  '},
      ),
      articles: _FakeUserArticlesDataSource(
        pagesByChannel: {
          'creator-1': [
            ['cv1'],
          ],
        },
        summariesById: {'cv1': 'Article summary'},
      ),
    );

    // When the feed is loaded.
    await repository.loadIncremental(sourceId: 'bilibili');

    // Then each entry keeps its own excerpt, trimmed of surrounding blanks.
    final entries = {
      for (final entry in await db.feedDao.getEntries(sourceId: 'bilibili'))
        entry.entryId: entry,
    };
    expect(entries['v1']!.summary, 'Video description');
    expect(entries['cv1']!.summary, 'Article summary');
  });

  test('keeps the publication time apart from the local fetch time', () async {
    // Given a channel whose video has a platform publication date.
    await subscribe('creator-1');
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
          ],
        },
      ),
    );
    final beforeLoad = DateTime.now().subtract(const Duration(seconds: 1));

    // When the entry is stored.
    await repository.loadIncremental(sourceId: 'bilibili');

    // Then the publication time comes from the platform and the fetch time is
    // the local insert timestamp, not the same value.
    final entry = (await db.feedDao.getEntries(sourceId: 'bilibili')).single;
    expect(entry.publishedAt, _historyDate);
    expect(entry.insertedAt.isAfter(beforeLoad), isTrue);
    expect(entry.insertedAt, isNot(entry.publishedAt));
  });

  test(
    'backfills the summary of an entry stored before the column existed',
    () async {
      // Given a v9-era row with no summary that the user already read.
      await subscribe('creator-1', name: 'Channel One');
      await db.feedDao.upsertEntries([
        FeedEntryCompanion.insert(
          sourceId: 'bilibili',
          channelId: 'creator-1',
          entryId: 'v1',
          entryType: FeedEntry.typeVideo,
          title: 'Old title',
          url: 'https://www.bilibili.com/video/v1',
          publishedAt: Value(DateTime.utc(2026, 11, 1)),
        ),
      ]);
      await db.feedDao.markAsRead('bilibili', 'creator-1', 'v1');
      final storedAt = (await db.feedDao.getEntries(sourceId: 'bilibili'))
          .single
          .insertedAt;
      repository = buildRepository(
        _FakeUserVideosDataSource(
          pagesByChannel: {
            'creator-1': [
              ['v1'],
            ],
          },
          summariesById: {'v1': 'Backfilled description'},
        ),
      );

      // When the feed refreshes.
      final result = await repository.loadIncremental(sourceId: 'bilibili');

      // Then the known entry gets its metadata refreshed without counting as
      // new, and its read state and first-insert time survive.
      final entry = (await db.feedDao.getEntries(sourceId: 'bilibili')).single;
      expect(result.newEntryCount, 0);
      expect(entry.summary, 'Backfilled description');
      expect(entry.title, 'Video v1');
      expect(entry.isRead, isTrue);
      expect(entry.insertedAt, storedAt);
    },
  );

  test(
    'keeps the stored publication time when a date is re-estimated',
    () async {
      // Given a channel whose video was stored with the first estimate.
      await subscribe('creator-1');
      repository = buildRepository(
        _FakeUserVideosDataSource(
          pagesByChannel: {
            'creator-1': [
              ['v1'],
            ],
          },
          datesById: {'v1': DateTime.utc(2026, 11, 1)},
        ),
      );
      await repository.loadIncremental(sourceId: 'bilibili');

      // When a later refresh re-estimates the relative date, then omits it.
      repository = buildRepository(
        _FakeUserVideosDataSource(
          pagesByChannel: {
            'creator-1': [
              ['v1'],
            ],
          },
          datesById: {'v1': DateTime.utc(2026, 11, 1, 1)},
        ),
      );
      await repository.loadIncremental(sourceId: 'bilibili');
      repository = buildRepository(
        _FakeUserVideosDataSource(
          pagesByChannel: {
            'creator-1': [
              ['v1'],
            ],
          },
          datesById: {'v1': null},
        ),
      );
      final result = await repository.loadIncremental(sourceId: 'bilibili');

      // Then the timeline keeps the first estimate instead of jumping around.
      final entry = (await db.feedDao.getEntries(sourceId: 'bilibili')).single;
      expect(result.newEntryCount, 0);
      expect(entry.publishedAt, DateTime.utc(2026, 11, 1));
    },
  );

  test('backfills a publication time missing from the first load', () async {
    // Given a video stored without a date because the source omitted it.
    await subscribe('creator-1');
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
          ],
        },
        datesById: {'v1': null},
      ),
    );
    await repository.loadIncremental(sourceId: 'bilibili');

    // When a later refresh supplies the date.
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
          ],
        },
        datesById: {'v1': DateTime.utc(2026, 11, 2)},
      ),
    );
    final result = await repository.loadIncremental(sourceId: 'bilibili');

    // Then the missing date is filled without counting a new entry.
    final entry = (await db.feedDao.getEntries(sourceId: 'bilibili')).single;
    expect(result.newEntryCount, 0);
    expect(entry.publishedAt, DateTime.utc(2026, 11, 2));
  });

  test('reports no success when every channel request fails', () async {
    // Given two subscriptions whose remote requests all fail.
    await subscribe('creator-1');
    await subscribe('creator-2');
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: const {},
        failingChannels: const {'creator-1', 'creator-2'},
      ),
    );

    // When the feed is loaded.
    final result = await repository.loadIncremental(sourceId: 'bilibili');

    // Then both channels are counted as attempted but none as succeeded, so
    // the caller can distinguish this from a source without subscriptions.
    expect(result.attemptedChannelCount, 2);
    expect(result.succeededChannelCount, 0);
    expect(
      result.failedChannelIds,
      unorderedEquals(['creator-1', 'creator-2']),
    );
    expect(result.newEntryCount, 0);
  });

  test('an article failure still stores the videos of that channel', () async {
    // Given a channel whose article endpoint fails.
    await subscribe('creator-1');
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
          ],
        },
      ),
      articles: _FakeUserArticlesDataSource(
        pagesByChannel: const {},
        failingChannels: const {'creator-1'},
      ),
    );

    // When the feed is loaded.
    final result = await repository.loadIncremental(sourceId: 'bilibili');

    // Then the videos land and the channel is reported as partially failed.
    expect(result.newEntryCount, 1);
    expect(result.attemptedChannelCount, 1);
    expect(result.succeededChannelCount, 1);
    expect(result.failedChannelIds, ['creator-1']);
    expect(result.isComplete, isFalse);
    expect(
      (await db.feedDao.getEntries(sourceId: 'bilibili')).map((e) => e.entryId),
      ['v1'],
    );
  });

  test('a video failure still stores the articles of that channel', () async {
    // Given a channel whose video endpoint fails.
    await subscribe('creator-1');
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: const {},
        failingChannels: const {'creator-1'},
      ),
      articles: _FakeUserArticlesDataSource(
        pagesByChannel: {
          'creator-1': [
            ['cv1'],
          ],
        },
      ),
    );

    // When the feed is loaded.
    final result = await repository.loadIncremental(sourceId: 'bilibili');

    // Then the articles land and the channel is reported as partially failed.
    expect(result.newEntryCount, 1);
    expect(result.failedChannelIds, ['creator-1']);
    expect(
      (await db.feedDao.getEntries(sourceId: 'bilibili')).map((e) => e.entryId),
      ['cv1'],
    );
  });

  test('loads articles when the source has no video capability', () async {
    // Given a source that only exposes the article endpoint.
    await subscribe('creator-1');
    repository = FeedRepository(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      articleDataSource: _FakeUserArticlesDataSource(
        pagesByChannel: {
          'creator-1': [
            ['cv1'],
          ],
        },
      ),
    );

    // When the feed is loaded.
    final result = await repository.loadIncremental(sourceId: 'bilibili');

    // Then the article is stored and no video request is attempted.
    expect(result.newEntryCount, 1);
    expect(
      (await db.feedDao.getEntries(sourceId: 'bilibili')).single.entryType,
      FeedEntry.typeArticle,
    );
  });

  test(
    'rolls back a partially synced capability so the failed page is retried',
    () async {
      // Given a channel whose second page fails after the first page is stored.
      await subscribe('creator-1');
      await completeInitialSync('creator-1');
      final pages = {
        'creator-1': [
          ['v1'],
          ['v2'],
          ['v3'],
        ],
      };
      repository = buildRepository(
        _FakeUserVideosDataSource(
          pagesByChannel: pages,
          failingPages: const {2},
        ),
      );

      // When the feed is loaded.
      final failed = await repository.loadIncremental(sourceId: 'bilibili');

      // Then nothing from the half-finished walk stays behind as a boundary.
      expect(failed.failedChannelIds, ['creator-1']);
      expect(failed.newEntryCount, 0);
      expect(await db.feedDao.getEntries(sourceId: 'bilibili'), isEmpty);

      // When the page recovers and the channel is loaded again.
      repository = buildRepository(
        _FakeUserVideosDataSource(pagesByChannel: pages),
      );
      final retried = await repository.loadIncremental(sourceId: 'bilibili');

      // Then the failed page and everything after it are fetched.
      expect(retried.newEntryCount, 3);
      expect(
        (await db.feedDao.getEntries(sourceId: 'bilibili'))
            .map((entry) => entry.entryId)
            .toSet(),
        {'v1', 'v2', 'v3'},
      );
    },
  );

  test('logs a failed capability with the channel id', () async {
    // Given a channel whose video endpoint fails.
    await subscribe('creator-1');
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: const {},
        failingChannels: const {'creator-1'},
      ),
    );
    final records = <LogRecord>[];
    final previousLevel = Logger.root.level;
    Logger.root.level = Level.ALL;
    addTearDown(() => Logger.root.level = previousLevel);
    final subscription = Logger.root.onRecord.listen(records.add);
    addTearDown(subscription.cancel);

    // When the feed is loaded.
    await repository.loadIncremental(sourceId: 'bilibili');

    // Then the failure is observable instead of only reflected in the result.
    expect(
      records.map((record) => record.message),
      contains(contains('creator-1')),
    );
  });

  test('shares the per-channel page budget across both capabilities', () async {
    // Given a channel with several pages of videos and articles.
    await subscribe('creator-1');
    await completeInitialSync('creator-1');
    final videos = _FakeUserVideosDataSource(
      pagesByChannel: {
        'creator-1': [
          ['v1'],
          ['v2'],
          ['v3'],
          ['v4'],
        ],
      },
    );
    final articles = _FakeUserArticlesDataSource(
      pagesByChannel: {
        'creator-1': [
          ['cv1'],
          ['cv2'],
          ['cv3'],
          ['cv4'],
        ],
      },
    );
    repository = buildRepository(videos, articles: articles);

    // When the feed is loaded with an explicit budget of three pages.
    await repository.loadIncremental(
      sourceId: 'bilibili',
      maxPagesPerChannel: 3,
    );

    // Then both capabilities get a page and the total stays within the budget.
    expect(videos.requestedPages['creator-1'], [1, 2]);
    expect(articles.requestedPages['creator-1'], [1]);
  });

  group('unread boundary', () {
    test('only exact times strictly after the subscription are unread', () async {
      // Given a subscription and entries published before, at, and after it.
      await subscribe('creator-1');
      final subscribedAt = (await subscriptionOf('creator-1')).subscribedAt;
      repository = buildRepository(
        _FakeUserVideosDataSource(
          pagesByChannel: {
            'creator-1': [
              ['newer', 'same', 'older', 'undated'],
            ],
          },
          datesById: {
            'newer': subscribedAt.add(const Duration(minutes: 1)),
            'same': subscribedAt,
            'older': subscribedAt.subtract(const Duration(minutes: 1)),
            'undated': null,
          },
        ),
      );

      // When the first sync stores the page.
      final result = await repository.loadIncremental(sourceId: 'bilibili');

      // Then only the later entry is unread; the equal timestamp is treated as
      // history, and a missing time proves nothing (ADR-0005 D1).
      final readState = {
        for (final entry in await db.feedDao.getEntries(sourceId: 'bilibili'))
          entry.entryId: entry.isRead,
      };
      expect(readState, {
        'newer': false,
        'same': true,
        'older': true,
        'undated': true,
      });
      expect(result.unreadCount, 1);
      expect(result.totalUnreadCount, 1);
    });

    test('relative publication times are never unread', () async {
      // Given an entry whose time was parsed from relative text.
      await subscribe('creator-1');
      repository = buildRepository(
        _FakeUserVideosDataSource(
          pagesByChannel: {
            'creator-1': [
              ['relative'],
            ],
          },
          datesById: {'relative': _afterSubscription()},
          precisionsById: {'relative': PublishedAtPrecision.relative},
        ),
      );

      // When it is stored.
      final result = await repository.loadIncremental(sourceId: 'bilibili');

      // Then it stays read: an estimate around "now" cannot prove that the
      // entry was published after the subscription (ADR-0005 D1).
      final entry = (await db.feedDao.getEntries(sourceId: 'bilibili')).single;
      expect(entry.publishedAt, isNotNull);
      expect(entry.isRead, isTrue);
      expect(result.unreadCount, 0);
    });

    test(
      're-subscribing keeps history read and only new content unread',
      () async {
        // Given a channel that was subscribed, synced and dropped again.
        await subscribe('creator-1');
        repository = buildRepository(
          _FakeUserVideosDataSource(
            pagesByChannel: {
              'creator-1': [
                ['v1'],
              ],
            },
          ),
        );
        await repository.loadIncremental(sourceId: 'bilibili');
        await db.subscriptionsDao.removeSubscription('bilibili', 'creator-1');
        await subscribe('creator-1');

        // When the new generation sees the old entry plus a new one.
        repository = buildRepository(
          _FakeUserVideosDataSource(
            pagesByChannel: {
              'creator-1': [
                ['v2', 'v1'],
              ],
            },
            datesById: {'v2': _afterSubscription()},
          ),
        );
        final result = await repository.loadIncremental(sourceId: 'bilibili');

        // Then the leftover history is read and only the new post is unread.
        final readState = {
          for (final entry in await db.feedDao.getEntries(sourceId: 'bilibili'))
            entry.entryId: entry.isRead,
        };
        expect(readState, {'v1': true, 'v2': false});
        expect(result.unreadCount, 1);
      },
    );

    test('unsubscribing removes the channel from the unread totals', () async {
      // Given two channels with one unread entry each.
      await subscribe('creator-1');
      await subscribe('creator-2');
      final publishedAt = _afterSubscription();
      repository = buildRepository(
        _FakeUserVideosDataSource(
          pagesByChannel: {
            'creator-1': [
              ['v1'],
            ],
            'creator-2': [
              ['w1'],
            ],
          },
          datesById: {'v1': publishedAt, 'w1': publishedAt},
        ),
      );
      final first = await repository.loadIncremental(sourceId: 'bilibili');
      expect(first.unreadCount, 2);

      // When one channel is unsubscribed and the feed is loaded again.
      await db.subscriptionsDao.removeSubscription('bilibili', 'creator-2');
      final second = await repository.loadIncremental(sourceId: 'bilibili');

      // Then its history stays stored but no longer counts as unread.
      expect(second.unreadCount, 1);
      expect(second.totalUnreadCount, 1);
      expect(
        (await db.feedDao.getEntries(sourceId: 'bilibili'))
            .map((entry) => entry.entryId),
        ['v1'],
      );
    });
  });

  group('first sync', () {
    test('asks for one page per enabled capability', () async {
      // Given a channel with several pages of videos and articles.
      await subscribe('creator-1');
      final videos = _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
            ['v2'],
          ],
        },
      );
      final articles = _FakeUserArticlesDataSource(
        pagesByChannel: {
          'creator-1': [
            ['cv1'],
            ['cv2'],
          ],
        },
      );
      repository = buildRepository(videos, articles: articles);

      // When the first sync runs with the default budget.
      await repository.loadIncremental(sourceId: 'bilibili');

      // Then each capability asked for its newest page only, so a new
      // subscription never backfills the full history (ADR-0005 D3).
      expect(videos.requestedPages['creator-1'], [1]);
      expect(articles.requestedPages['creator-1'], [1]);
    });

    test('completes only after every enabled capability succeeds', () async {
      // Given a channel whose article endpoint fails on the first round.
      await subscribe('creator-1');
      repository = buildRepository(
        _FakeUserVideosDataSource(
          pagesByChannel: {
            'creator-1': [
              ['v1'],
            ],
          },
        ),
        articles: _FakeUserArticlesDataSource(
          pagesByChannel: {
            'creator-1': [
              ['cv1'],
            ],
          },
          failingChannels: const {'creator-1'},
        ),
      );

      // When the first sync runs.
      final failed = await repository.loadIncremental(sourceId: 'bilibili');

      // Then the videos land but the subscription stays in its first sync.
      expect(failed.newEntryCount, 1);
      expect(failed.failedChannelIds, ['creator-1']);
      expect(
        (await subscriptionOf('creator-1')).initialSyncCompletedAt,
        isNull,
      );

      // When the article endpoint recovers on the next load.
      repository = buildRepository(
        _FakeUserVideosDataSource(
          pagesByChannel: {
            'creator-1': [
              ['v1'],
            ],
          },
        ),
        articles: _FakeUserArticlesDataSource(
          pagesByChannel: {
            'creator-1': [
              ['cv1'],
            ],
          },
        ),
      );
      final recovered = await repository.loadIncremental(sourceId: 'bilibili');

      // Then only the missing article is added and the first sync completes.
      expect(recovered.newEntryCount, 1);
      expect(
        (await subscriptionOf('creator-1')).initialSyncCompletedAt,
        isNotNull,
      );
      expect(
        (await db.feedDao.getEntries(sourceId: 'bilibili'))
            .map((entry) => entry.entryId),
        unorderedEquals(['v1', 'cv1']),
      );
    });

    test('a successful empty page also completes the first sync', () async {
      // Given a channel that has not published anything yet.
      await subscribe('creator-1');
      repository = buildRepository(
        _FakeUserVideosDataSource(
          pagesByChannel: {
            'creator-1': [[]],
          },
        ),
      );

      // When the first sync runs.
      await repository.loadIncremental(sourceId: 'bilibili');

      // Then the empty answer still counts as a completed round: otherwise a
      // channel that publishes nothing would stay in first sync forever.
      expect(
        (await subscriptionOf('creator-1')).initialSyncCompletedAt,
        isNotNull,
      );
      expect(await db.feedDao.getEntries(sourceId: 'bilibili'), isEmpty);
    });

    test('a thrown request keeps the first sync incomplete', () async {
      // Given a channel whose transport throws instead of returning an error.
      await subscribe('creator-1');
      repository = buildRepository(
        _FakeUserVideosDataSource(
          pagesByChannel: const {},
          throwingChannels: const {'creator-1'},
        ),
      );

      // When the first sync runs.
      final result = await repository.loadIncremental(sourceId: 'bilibili');

      // Then the channel is reported as failed and stays unsynced, so the
      // next load retries with the first-sync budget.
      expect(result.failedChannelIds, ['creator-1']);
      expect(result.attemptedChannelCount, 1);
      expect(result.succeededChannelCount, 0);
      expect(
        (await subscriptionOf('creator-1')).initialSyncCompletedAt,
        isNull,
      );
    });
  });

  group('subscription generation', () {
    test('drops a response whose subscription disappeared in flight', () async {
      // Given a subscription that is removed while the request is running.
      await subscribe('creator-1');
      var removed = false;
      repository = buildRepository(
        _FakeUserVideosDataSource(
          pagesByChannel: {
            'creator-1': [
              ['v1'],
            ],
          },
          onFetch: () async {
            if (removed) return;
            removed = true;
            await db.subscriptionsDao.removeSubscription(
              'bilibili',
              'creator-1',
            );
          },
        ),
      );

      // When the response arrives.
      final result = await repository.loadIncremental(sourceId: 'bilibili');

      // Then nothing is written and the cancelled channel is not reported as
      // a failure (ADR-0005 D5).
      expect(result.newEntryCount, 0);
      expect(result.attemptedChannelCount, 0);
      expect(result.failedChannelIds, isEmpty);
      expect(await db.feedDao.getEntries(sourceId: 'bilibili'), isEmpty);
    });

    test(
      'a stale response cannot write into a resubscribed generation',
      () async {
        // Given a subscription replaced by a new generation during the request.
        await subscribe('creator-1');
        var replaced = false;
        repository = buildRepository(
          _FakeUserVideosDataSource(
            pagesByChannel: {
              'creator-1': [
                ['v1'],
              ],
            },
            onFetch: () async {
              if (replaced) return;
              replaced = true;
              await db.subscriptionsDao.removeSubscription(
                'bilibili',
                'creator-1',
              );
              await subscribe('creator-1');
            },
          ),
        );

        // When the old generation's response arrives.
        final result = await repository.loadIncremental(sourceId: 'bilibili');

        // Then it is dropped and the new generation still has its own first
        // sync pending.
        expect(result.newEntryCount, 0);
        expect(await db.feedDao.getEntries(sourceId: 'bilibili'), isEmpty);
        expect(
          (await subscriptionOf('creator-1')).initialSyncCompletedAt,
          isNull,
        );
      },
    );
  });

  test('logs one summary per load that names the sync mode', () async {
    // Given a subscriber and a logger listener.
    final logs = <LogRecord>[];
    final listener = Logger.root.onRecord.listen(logs.add);
    addTearDown(listener.cancel);
    await subscribe('creator-1');
    repository = buildRepository(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
          ],
        },
      ),
    );

    // When the channel is synced for the first time and then refreshed.
    await repository.loadIncremental(sourceId: 'bilibili');
    await repository.loadIncremental(sourceId: 'bilibili');

    // Then each load leaves one summary with counts and the mode, and no
    // request URL or credential leaks into the log (ADR-0005 D10).
    final summaries = [
      for (final record in logs)
        if (record.message.startsWith('Loaded subscription feed:'))
          record.message,
    ];
    expect(summaries, hasLength(2));
    expect(summaries.first, contains('initial=true'));
    expect(summaries.first, contains('channels=1'));
    expect(summaries.first, contains('capabilityRequests=1'));
    expect(summaries.first, contains('capabilitiesSucceeded=1'));
    expect(summaries.first, contains('capabilitiesFailed=0'));
    expect(summaries.first, contains('failureKinds=none'));
    expect(summaries.last, contains('initial=false'));
    expect(summaries.last, contains('channelsFailed=0'));
    expect(summaries.last, isNot(contains('http')));
  });

  test('logs the capability requests, failures and failure kind', () async {
    // Given a channel whose videos succeed and whose articles are rate limited.
    final logs = <LogRecord>[];
    final listener = Logger.root.onRecord.listen(logs.add);
    addTearDown(listener.cancel);
    await subscribe('creator-1');
    repository = FeedRepository(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      videoDataSource: _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
          ],
        },
      ),
      articleDataSource: _RateLimitedArticlesDataSource(),
    );

    // When the first sync runs.
    await repository.loadIncremental(sourceId: 'bilibili');

    // Then the summary separates channels from capabilities and names the
    // neutral failure category (ADR-0005 D10).
    final summary = [
      for (final record in logs)
        if (record.message.startsWith('Loaded subscription feed:'))
          record.message,
    ].single;
    expect(summary, contains('capabilityRequests=2'));
    expect(summary, contains('capabilitiesSucceeded=1'));
    expect(summary, contains('capabilitiesFailed=1'));
    expect(summary, contains('failureKinds=rate_limited'));
    expect(summary, contains('channelsFailed=1'));
  });

  test('loads channels one request at a time', () async {
    // Given two subscriptions.
    await subscribe('creator-1');
    await subscribe('creator-2');
    final remote = _FakeUserVideosDataSource(
      pagesByChannel: {
        'creator-1': [
          ['v1'],
        ],
        'creator-2': [
          ['w1'],
        ],
      },
    );
    repository = buildRepository(remote);

    // When the feed is loaded.
    await repository.loadIncremental(sourceId: 'bilibili');

    // Then the loads are sequential, so many subscriptions cannot flood the
    // network at once.
    expect(remote.maxConcurrentRequests, 1);
  });
}
