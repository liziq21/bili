import 'dart:async';

import 'package:app/data/repository/feed_repository.dart';
import 'package:app/database/app_database.dart';
import 'package:app/database/table/local_library.dart';
import 'package:app/domain/feed_load_manager.dart';
import 'package:app/domain/feed_refresh_report.dart';
import 'package:app/domain/feed_refresh_trigger.dart';
import 'package:app/feature/feed/feed_cubit.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/feed_fixtures.dart';

void main() {
  late AppDatabase db;
  late FeedCubit cubit;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
    );
  });

  tearDown(() async {
    await cubit.close();
    await db.close();
  });

  Future<void> addSubscription(
    String channelId,
    String name, {
    String sourceId = 'bilibili',
  }) => db.subscriptionsDao.saveSubscription(
    LocalSubscriptionCompanion.insert(
      sourceId: sourceId,
      originalId: channelId,
      name: name,
    ),
  );

  Future<void> addEntry(
    String channelId,
    String entryId, {
    required DateTime? publishedAt,
    bool isRead = false,
    String? creatorProfileName,
    String sourceId = 'bilibili',
  }) async {
    // 时间线只包含当前订阅的频道（ADR-0005 D6）：夹具在频道还没有订阅时补
    // 一条，已有订阅则保持原样，避免覆盖用例自己设置的频道名。
    await ensureFeedSubscription(db, sourceId: sourceId, channelId: channelId);
    await db.feedDao.upsertEntries([
      FeedEntryCompanion.insert(
        sourceId: sourceId,
        channelId: channelId,
        entryId: entryId,
        entryType: FeedEntry.typeVideo,
        title: 'Entry $entryId',
        url: 'https://example.com/$entryId',
        creatorProfileName: Value(creatorProfileName),
        publishedAt: Value(publishedAt),
        isRead: Value(isRead),
      ),
    ]);
  }

  /// Drift 的查询流在真实异步 I/O 上跑，且每次写入都会推一帧。等第一帧
  /// 「不 loading」不够——那时后面几次写入可能还没落库，所以每个用例都等到
  /// 自己关心的那个状态出现。
  Future<void> waitForState(
    FeedCubit target,
    bool Function(FeedState state) predicate, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (predicate(target.state)) return;
    await target.stream.firstWhere(predicate).timeout(timeout);
  }

  Future<void> waitFor(
    bool Function(FeedState state) predicate, {
    Duration timeout = const Duration(seconds: 10),
  }) => waitForState(cubit, predicate, timeout: timeout);

  /// 冷却用例共用的订阅 Feed cubit：注入可控时钟与可编排刷新器。
  FeedCubit cooldownCubit({
    required FeedRefresher refresher,
    required DateTime Function() now,
  }) {
    final feedCubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      refresher: refresher,
      now: now,
    );
    addTearDown(feedCubit.close);
    return feedCubit;
  }

  test('pulls an incremental load when the feed cubit is created', () async {
    final manager = _RecordingFeedLoadManager();
    final feedCubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      sourceId: 'bilibili',
      feedLoadManager: manager,
    );
    addTearDown(feedCubit.close);

    await pumpEventQueue();

    expect(manager.loadedSourceIds, ['bilibili']);
  });

  test('groups entries by channel and counts unread per channel', () async {
    await addSubscription('c1', 'Channel One');
    await addSubscription('c2', 'Channel Two');
    await addEntry('c1', 'v1', publishedAt: DateTime(2026, 5, 2));
    await addEntry('c1', 'v2', publishedAt: DateTime(2026, 5, 1), isRead: true);
    await addEntry('c2', 'v3', publishedAt: DateTime(2026, 5, 3));

    await waitFor(
      (state) =>
          state.groups.length == 2 &&
          state.groups.every((group) => group.unreadCount == 1),
    );

    final groups = cubit.state.groups;
    expect(groups.map((group) => group.channelId), ['c2', 'c1']);
    expect(groups.map((group) => group.channelName), [
      'Channel Two',
      'Channel One',
    ]);
    expect(groups[1].entries.map((entry) => entry.entryId), ['v1', 'v2']);
    expect(groups[1].unreadCount, 1);
    expect(groups[0].unreadCount, 1);
    expect(cubit.state.unreadCount, 2);
  });

  test('unsubscribing drops the channel history from the timeline', () async {
    // Given a channel whose entries were loaded while it was subscribed.
    await addSubscription('c1', 'Channel One');
    await addEntry(
      'c1',
      'v1',
      publishedAt: DateTime(2026, 5, 1),
      creatorProfileName: 'Channel One',
    );
    await waitFor((state) => state.groups.isNotEmpty);

    // When the user unsubscribes.
    await db.subscriptionsDao.removeSubscription('bilibili', 'c1');
    await waitFor((state) => state.groups.isEmpty);

    // Then the history is out of the timeline but still stored locally.
    expect(cubit.state.groups, isEmpty);
    expect(
      (await db.feedDao.getEntriesByIds(
        sourceId: 'bilibili',
        channelId: 'c1',
        entryIds: ['v1'],
      )).keys,
      ['v1'],
    );
  });

  test(
    'all channels start expanded and toggle flips only the target',
    () async {
      await addSubscription('c1', 'One');
      await addSubscription('c2', 'Two');
      await addEntry('c1', 'v1', publishedAt: DateTime(2026, 5, 1));
      await addEntry('c2', 'v2', publishedAt: DateTime(2026, 5, 2));
      await waitFor((state) => state.groups.length == 2);

      expect(cubit.state.isExpanded('bilibili/c1'), isTrue);
      expect(cubit.state.isExpanded('bilibili/c2'), isTrue);

      cubit.toggleChannel('bilibili/c1');
      expect(cubit.state.isExpanded('bilibili/c1'), isFalse);
      expect(cubit.state.isExpanded('bilibili/c2'), isTrue);

      cubit.toggleChannel('bilibili/c1');
      expect(cubit.state.isExpanded('bilibili/c1'), isTrue);
    },
  );

  test('marking a channel read keeps the collapse state', () async {
    await addSubscription('c1', 'One');
    await addEntry('c1', 'v1', publishedAt: DateTime(2026, 5, 1));
    await waitFor((state) => state.groups.isNotEmpty);
    cubit.toggleChannel('bilibili/c1');

    final updated = waitFor(
      (state) => state.groups.singleOrNull?.unreadCount == 0,
    );
    await cubit.markChannelRead(cubit.state.groups.single);
    await updated;

    expect(cubit.state.isExpanded('bilibili/c1'), isFalse);
  });

  test('emits an empty state when nothing is stored', () async {
    await waitFor((state) => !state.isLoading);

    expect(cubit.state.groups, isEmpty);
    expect(cubit.state.isEmpty, isTrue);
    expect(cubit.state.hasError, isFalse);
  });

  test('keeps loading while an empty feed refresh is in flight', () async {
    final completer = Completer<FeedLoadResult>();
    final feedCubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      sourceId: 'bilibili',
      feedLoadManager: _PendingFeedLoadManager(completer),
    );
    addTearDown(feedCubit.close);

    // Let the local query emit its empty snapshot while the remote load hangs.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(feedCubit.state.groups, isEmpty);
    expect(feedCubit.state.isLoading, isTrue);

    completer.complete(const FeedLoadResult());
    if (feedCubit.state.isLoading) {
      await feedCubit.stream
          .firstWhere((state) => !state.isLoading)
          .timeout(const Duration(seconds: 10));
    }
    expect(feedCubit.state.hasError, isFalse);
  });

  test('surfaces a refresh failure while the feed is empty', () async {
    final feedCubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      sourceId: 'bilibili',
      feedLoadManager: _FailingFeedLoadManager(),
    );
    addTearDown(feedCubit.close);

    if (!feedCubit.state.hasError) {
      await feedCubit.stream
          .firstWhere((state) => state.hasError)
          .timeout(const Duration(seconds: 10));
    }

    expect(feedCubit.state.isLoading, isFalse);
    expect(feedCubit.state.groups, isEmpty);
  });

  test('keeps cached groups when a refresh fails', () async {
    await addSubscription('c1', 'One');
    await addEntry('c1', 'v1', publishedAt: DateTime(2026, 5, 1));
    final completer = Completer<FeedLoadResult>();
    final feedCubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      sourceId: 'bilibili',
      feedLoadManager: _PendingFeedLoadManager(completer),
    );
    addTearDown(feedCubit.close);

    await feedCubit.stream
        .firstWhere((state) => state.groups.isNotEmpty)
        .timeout(const Duration(seconds: 10));
    completer.completeError(StateError('offline'));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(feedCubit.state.groups, isNotEmpty);
    expect(feedCubit.state.hasError, isFalse);
  });

  test('merges entries from several sources into one timeline', () async {
    await addSubscription('c1', 'Bilibili Channel');
    await addSubscription('c2', 'YouTube Channel', sourceId: 'youtube');
    await addEntry('c1', 'b1', publishedAt: DateTime(2026, 5, 1));
    await addEntry(
      'c2',
      'y1',
      publishedAt: DateTime(2026, 5, 3),
      sourceId: 'youtube',
    );

    await waitFor(
      (state) =>
          state.groups.length == 2 &&
          state.totalUnreadCount == 2 &&
          state.unreadCount == 2,
    );

    expect(cubit.state.groups.map((group) => group.sourceId), [
      'youtube',
      'bilibili',
    ]);
    expect(cubit.state.unreadCount, 2);
  });

  test('keeps equal channel ids from different sources apart', () async {
    await addEntry('c1', 'b1', publishedAt: DateTime(2026, 5, 1));
    await addEntry(
      'c1',
      'y1',
      publishedAt: DateTime(2026, 5, 2),
      sourceId: 'youtube',
    );

    await waitFor((state) => state.groups.length == 2);

    expect(cubit.state.groups.map((group) => group.key), [
      'youtube/c1',
      'bilibili/c1',
    ]);
  });

  test('filters to one source and returns to the full timeline', () async {
    await addSubscription('c1', 'Bili Channel');
    await addSubscription('c1', 'YouTube Channel', sourceId: 'youtube');
    await addEntry('c1', 'b1', publishedAt: DateTime(2026, 5, 1));
    await addEntry(
      'c1',
      'y1',
      publishedAt: DateTime(2026, 5, 2),
      sourceId: 'youtube',
    );
    await waitFor((state) => state.groups.length == 2);

    cubit.setSourceFilter('youtube');

    expect(cubit.state.sourceFilter, 'youtube');
    // 筛选下推到 SQL，等新一页读回来再断言内容。
    await waitFor(
      (state) =>
          state.sourceFilter == 'youtube' &&
          state.groups.length == 1 &&
          state.groups.single.sourceId == 'youtube',
    );
    expect(cubit.state.groups.single.entries.map((entry) => entry.entryId), [
      'y1',
    ]);
    // 筛选不改订阅关系，也不清掉其它来源的可选入口。
    expect(cubit.state.availableSourceIds, ['bilibili', 'youtube']);

    cubit.setSourceFilter(null);

    expect(cubit.state.sourceFilter, isNull);
    await waitFor(
      (state) => state.sourceFilter == null && state.groups.length == 2,
    );
  });

  test('sorts entries without a publish time after dated ones', () async {
    await addEntry('c1', 'dated', publishedAt: DateTime(2026, 5, 1));
    await addEntry('c2', 'undated', publishedAt: null);

    await waitFor((state) => state.groups.length == 2);

    expect(cubit.state.groups.map((group) => group.channelId), ['c1', 'c2']);
  });

  test('orders groups by newest entry and entries newest first', () async {
    await addEntry('c1', 'c1-old', publishedAt: DateTime(2026, 5, 1));
    await addEntry('c1', 'c1-new', publishedAt: DateTime(2026, 5, 3));
    await addEntry('c2', 'c2-mid', publishedAt: DateTime(2026, 5, 2));

    await waitFor((state) => state.groups.length == 2);

    expect(cubit.state.groups.map((group) => group.channelId), ['c1', 'c2']);
    expect(cubit.state.groups.first.entries.map((entry) => entry.entryId), [
      'c1-new',
      'c1-old',
    ]);
  });

  test('marks a read entry by its own source', () async {
    await addEntry('c1', 'shared', publishedAt: DateTime(2026, 5, 1));
    await addEntry(
      'c1',
      'shared',
      publishedAt: DateTime(2026, 5, 1),
      sourceId: 'youtube',
    );
    await waitFor((state) => state.groups.length == 2);

    final youtube = cubit.state.groups.firstWhere(
      (group) => group.sourceId == 'youtube',
    );
    final updated = waitFor(
      (state) =>
          state.groups
              .firstWhere((group) => group.sourceId == 'youtube')
              .unreadCount ==
          0,
    );
    await cubit.markEntryRead(youtube.entries.single);
    await updated;

    await waitFor(
      (state) => state.totalUnreadCount == 1 && state.unreadCount == 1,
    );
    final bilibili = cubit.state.groups.firstWhere(
      (group) => group.sourceId == 'bilibili',
    );
    expect(bilibili.unreadCount, 1);
    expect(cubit.state.unreadCount, 1);
  });

  test('filters to unread entries without changing the unread count', () async {
    await addEntry('c1', 'unread', publishedAt: DateTime(2026, 5, 2));
    await addEntry(
      'c1',
      'read',
      publishedAt: DateTime(2026, 5, 1),
      isRead: true,
    );
    await waitFor(
      (state) =>
          state.groups.length == 1 && state.groups.first.entries.length == 2,
    );

    cubit.setUnreadOnly(unreadOnly: true);
    await waitFor(
      (state) =>
          state.unreadOnly &&
          state.groups.length == 1 &&
          state.groups.first.entries.length == 1,
    );

    expect(cubit.state.groups.single.entries.single.entryId, 'unread');
    expect(cubit.state.unreadCount, 1);
    expect(cubit.state.hasEntries, isTrue);

    cubit.setUnreadOnly(unreadOnly: false);
    await waitFor(
      (state) =>
          !state.unreadOnly &&
          state.groups.length == 1 &&
          state.groups.first.entries.length == 2,
    );
  });

  test('loads the timeline one page at a time', () async {
    // Given more stored entries than one page holds.
    final paged = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      pageSize: 2,
    );
    addTearDown(paged.close);
    for (var index = 0; index < 5; index++) {
      await addEntry(
        'c1',
        'v$index',
        publishedAt: DateTime(2026, 5, 1).add(Duration(minutes: index)),
      );
    }

    // Then only the first page is loaded and more is reported available.
    await waitForState(
      paged,
      (state) =>
          state.groups.isNotEmpty && state.groups.first.entries.length == 2,
    );
    expect(paged.state.hasMoreEntries, isTrue);
    expect(paged.state.groups.first.entries.map((entry) => entry.entryId), [
      'v4',
      'v3',
    ]);

    // When appending pages until the end.
    paged.loadMore();
    await waitForState(
      paged,
      (state) => state.groups.first.entries.length == 4,
    );
    expect(paged.state.hasMoreEntries, isTrue);

    paged.loadMore();
    await waitForState(
      paged,
      (state) => state.groups.first.entries.length == 5,
    );

    // Then the window stops growing once every row is loaded.
    expect(paged.state.hasMoreEntries, isFalse);
    paged.loadMore();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(paged.state.groups.first.entries, hasLength(5));
  });

  test(
    'appends pages without repeating rows when newer entries arrive',
    () async {
      // Given a page of history.
      final paged = FeedCubit(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
        pageSize: 2,
      );
      addTearDown(paged.close);
      for (var index = 0; index < 4; index++) {
        await addEntry(
          'c1',
          'old$index',
          publishedAt: DateTime(2026, 5, 1).add(Duration(minutes: index)),
        );
      }
      await waitForState(
        paged,
        (state) =>
            state.groups.length == 1 && state.groups.first.entries.length == 2,
      );

      // When a newer entry is written before the next page is appended.
      await addEntry('c1', 'fresh', publishedAt: DateTime(2026, 5, 9));
      await waitForState(
        paged,
        (state) => state.groups.first.entries.first.entryId == 'fresh',
      );
      paged.loadMore();
      await waitForState(
        paged,
        (state) => state.groups.first.entries.length == 4,
      );

      // Then the appended page continues where the window ended: 新条目出现在
      // 顶部，但没有把翻页位置顶乱，也没有重复行。
      final ids = paged.state.groups.first.entries
          .map((entry) => entry.entryId)
          .toList();
      expect(ids, ['fresh', 'old3', 'old2', 'old1']);
      expect(ids.toSet(), hasLength(ids.length));
      expect(paged.state.hasMoreEntries, isTrue);

      // 再翻一页就到头，历史里没有剩下的行。
      paged.loadMore();
      await waitForState(
        paged,
        (state) => state.groups.first.entries.length == 5,
      );
      expect(paged.state.groups.first.entries.map((entry) => entry.entryId), [
        'fresh',
        'old3',
        'old2',
        'old1',
        'old0',
      ]);
      expect(paged.state.hasMoreEntries, isFalse);
    },
  );

  test('reloads the new filter when it changes during an append', () async {
    // Given two sources where one has several pages of history.
    final paged = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      pageSize: 2,
    );
    addTearDown(paged.close);
    await addSubscription('c1', 'Bili channel');
    await addSubscription('y1', 'Tube channel', sourceId: 'youtube');
    for (var index = 0; index < 6; index++) {
      await addEntry(
        'c1',
        'b$index',
        publishedAt: DateTime(2026, 5, 1).add(Duration(minutes: index)),
      );
    }
    await addEntry(
      'y1',
      'only',
      publishedAt: DateTime(2026, 4, 1),
      sourceId: 'youtube',
    );
    await waitForState(
      paged,
      (state) => state.groups.isNotEmpty && state.hasMoreEntries,
    );

    // When the filter changes while a page is being appended.
    paged.loadMore();
    paged.setSourceFilter('youtube');

    // Then the append result is dropped and the new filter is read: 旧筛选的
    // 页不能留在 state 里，加载中标记也要收掉。
    await waitForState(
      paged,
      (state) =>
          state.sourceFilter == 'youtube' &&
          !state.isLoadingMore &&
          state.groups.length == 1 &&
          state.groups.first.sourceId == 'youtube',
    );
    expect(paged.state.groups.first.entries.single.entryId, 'only');
    expect(paged.state.hasMoreEntries, isFalse);
  });

  test(
    'unsubscribed history leaves both the timeline and the source menu',
    () async {
      // Given an entry whose channel is no longer subscribed at load time.
      final paged = FeedCubit(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
        pageSize: 10,
      );
      addTearDown(paged.close);
      await addSubscription('c1', 'Bili channel');
      await addEntry('c1', 'b1', publishedAt: DateTime(2026, 5, 1));
      await addEntry(
        'gone',
        'orphan',
        publishedAt: DateTime(2026, 5, 2),
        sourceId: 'youtube',
      );
      await db.subscriptionsDao.removeSubscription('youtube', 'gone');

      // 等终态而不是「有分组」：youtube 的条目写在退订之前，只等非空可能
      // 落在退订写入可见之前的那一帧上。
      await waitForState(
        paged,
        (state) =>
            state.groups.length == 1 &&
            state.groups.single.sourceId == 'bilibili',
      );

      // Then neither the timeline nor the menu mentions the dropped channel,
      // while its history stays in the local database (ADR-0005 D6).
      expect(paged.state.groups.map((group) => group.sourceId).toSet(), {
        'bilibili',
      });
      expect(paged.state.availableSourceIds, ['bilibili']);
      expect(
        (await db.feedDao.getEntriesByIds(
          sourceId: 'youtube',
          channelId: 'gone',
          entryIds: ['orphan'],
        )).keys,
        ['orphan'],
      );
    },
  );

  test(
    'keeps the loaded window when read state changes while paging',
    () async {
      // Given two pages of history, all unread.
      final paged = FeedCubit(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
        pageSize: 2,
      );
      addTearDown(paged.close);
      for (var index = 0; index < 4; index++) {
        await addEntry(
          'c1',
          'v$index',
          publishedAt: DateTime(2026, 5, 1).add(Duration(minutes: index)),
        );
      }
      await waitForState(paged, (state) => state.totalUnreadCount == 4);
      paged.loadMore();
      await waitForState(
        paged,
        (state) => state.groups.first.entries.length == 4,
      );

      // When one of the loaded entries is marked read.
      final read = paged.state.groups.first.entries.first;
      await paged.markEntryRead(read);

      // Then the rows stay in place, only the counts move.
      await waitForState(paged, (state) => state.totalUnreadCount == 3);
      expect(paged.state.groups.first.entries, hasLength(4));
      expect(paged.state.groups.first.entries.first.entryId, read.entryId);
      expect(paged.state.hasMoreEntries, isFalse);
    },
  );

  test('keeps unread counts independent of the loaded window', () async {
    // Given 5 unread entries but a page that only holds one.
    final paged = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      pageSize: 1,
    );
    addTearDown(paged.close);
    for (var index = 0; index < 5; index++) {
      await addEntry(
        'c1',
        'v$index',
        publishedAt: DateTime(2026, 5, 1).add(Duration(minutes: index)),
      );
    }

    await waitForState(
      paged,
      (state) => state.groups.isNotEmpty && state.totalUnreadCount == 5,
    );

    // Then both the global and the channel count cover the whole table.
    expect(paged.state.groups.first.entries, hasLength(1));
    expect(paged.state.unreadCount, 5);
    expect(paged.state.groups.first.unreadCount, 5);
  });

  test('filters by source in SQL so a quiet source stays reachable', () async {
    // Given a busy source and a single entry from another one.
    final paged = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      pageSize: 2,
    );
    addTearDown(paged.close);
    await addSubscription('c1', 'Bili channel');
    await addSubscription('y1', 'Tube channel', sourceId: 'youtube');
    for (var index = 0; index < 6; index++) {
      await addEntry(
        'c1',
        'b$index',
        publishedAt: DateTime(2026, 5, 1).add(Duration(minutes: index)),
      );
    }
    await addEntry(
      'y1',
      'only',
      publishedAt: DateTime(2026, 4, 1),
      sourceId: 'youtube',
    );

    await waitForState(paged, (state) => state.groups.isNotEmpty);

    // When filtering to the quiet source.
    paged.setSourceFilter('youtube');

    // Then the page is read from the filtered set instead of an already
    // truncated window: 先截断再过滤会让这个来源整页消失。
    await waitForState(
      paged,
      (state) =>
          state.sourceFilter == 'youtube' &&
          state.groups.length == 1 &&
          state.groups.first.sourceId == 'youtube',
    );
    expect(paged.state.groups.first.entries.single.entryId, 'only');
    expect(paged.state.hasMoreEntries, isFalse);
  });

  test(
    'reaches a quiet source and its unread counts beyond the page',
    () async {
      // Given 一个活跃来源占满第一页，另一个来源的条目与未读都在页面之外。
      final paged = FeedCubit(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
        pageSize: 2,
      );
      addTearDown(paged.close);
      await addSubscription('c1', 'Bili channel');
      await addSubscription('y1', 'Tube channel', sourceId: 'youtube');
      for (var index = 0; index < 6; index++) {
        await addEntry(
          'c1',
          'b$index',
          publishedAt: DateTime(2026, 5, 1).add(Duration(minutes: index)),
        );
      }
      for (var index = 0; index < 3; index++) {
        await addEntry(
          'y1',
          'q$index',
          publishedAt: DateTime(2026, 4, 1).add(Duration(minutes: index)),
          sourceId: 'youtube',
        );
      }

      await waitForState(
        paged,
        (state) => state.groups.isNotEmpty && state.totalUnreadCount == 9,
      );

      // Then 第一页只有活跃来源的两条，频道未读仍覆盖整表。
      expect(paged.state.groups.single.sourceId, 'bilibili');
      expect(paged.state.groups.single.entries, hasLength(2));
      expect(paged.state.groups.single.unreadCount, 6);
      expect(paged.state.hasMoreEntries, isTrue);

      // When 筛选到页面之外的来源。
      paged.setSourceFilter('youtube');
      await waitForState(
        paged,
        (state) =>
            state.sourceFilter == 'youtube' &&
            state.groups.length == 1 &&
            state.groups.single.sourceId == 'youtube',
      );

      // Then 条目来自筛选后的查询，未读来自聚合，都不受已加载页限制；
      // 全局角标仍是全来源口径，不随筛选缩小。
      expect(paged.state.groups.single.sourceId, 'youtube');
      expect(paged.state.groups.single.entries, hasLength(2));
      expect(paged.state.groups.single.unreadCount, 3);
      expect(paged.state.totalUnreadCount, 9);
      expect(paged.state.hasMoreEntries, isTrue);

      // When 加载下一页。
      paged.loadMore();

      // Then 翻页能读到剩下的条目，且翻到底后不再声称还有更多。
      await waitForState(
        paged,
        (state) => state.groups.single.entries.length == 3,
      );
      expect(paged.state.hasMoreEntries, isFalse);
    },
  );

  test('lists filter sources from subscriptions, not loaded entries', () async {
    // Given a subscribed source whose entries are not loaded yet.
    final paged = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      pageSize: 1,
    );
    addTearDown(paged.close);
    await addSubscription('c1', 'Bili channel');
    await addSubscription('y1', 'Tube channel', sourceId: 'youtube');
    await addEntry('c1', 'b1', publishedAt: DateTime(2026, 5, 1));

    await waitForState(paged, (state) => state.availableSourceIds.length == 2);

    // Then the menu offers every subscribed source even though only one of
    // them has a loaded entry.
    expect(paged.state.availableSourceIds, ['bilibili', 'youtube']);
    expect(paged.state.groups.single.sourceId, 'bilibili');
  });

  test('keeps the unread filter when an entry is marked unread', () async {
    await addEntry(
      'c1',
      'read',
      publishedAt: DateTime(2026, 5, 1),
      isRead: true,
    );
    await waitFor((state) => state.groups.isNotEmpty);

    cubit.setUnreadOnly(unreadOnly: true);
    await waitFor((state) => state.unreadOnly && state.groups.isEmpty);
    expect(cubit.state.hasEntries, isTrue);

    final entry = (await db.feedDao.getEntries()).single;
    await cubit.markEntryUnread(entry);

    await waitFor(
      (state) =>
          state.groups.length == 1 && state.groups.first.entries.length == 1,
    );
    expect(cubit.state.groups.first.entries.single.isRead, isFalse);
    expect(cubit.state.unreadCount, 1);
  });

  test('marks every source read in one call', () async {
    await addEntry('c1', 'v1', publishedAt: DateTime(2026, 5, 1));
    await addEntry(
      'c2',
      'v2',
      publishedAt: DateTime(2026, 5, 2),
      sourceId: 'youtube',
    );
    await waitFor((state) => state.unreadCount == 2);

    await cubit.markAllSourcesRead();

    await waitFor((state) => state.unreadCount == 0);
    expect(cubit.state.groups, hasLength(2));
    expect(cubit.state.groups.every((group) => !group.hasUnread), isTrue);
  });

  test('counts unread entries across sources regardless of filters', () async {
    await addEntry('c1', 'v1', publishedAt: DateTime(2026, 5, 1));
    await addEntry(
      'c2',
      'v2',
      publishedAt: DateTime(2026, 5, 2),
      sourceId: 'youtube',
    );
    await waitFor((state) => state.totalUnreadCount == 2);

    cubit.setSourceFilter('youtube');
    await waitFor(
      (state) =>
          state.sourceFilter == 'youtube' &&
          state.groups.length == 1 &&
          state.groups.single.sourceId == 'youtube',
    );

    // 分组未读数跟着来源筛选收窄，全局统计不跟着变。
    expect(cubit.state.unreadCount, 1);
    expect(cubit.state.totalUnreadCount, 2);
  });

  test('keeps the nothing-unread state while an empty filter loads', () async {
    // Given a cached entry that is already read and the unread filter on.
    await addEntry('c1', 'v1', publishedAt: DateTime(2026, 5, 1), isRead: true);
    final pending = Completer<FeedLoadResult>();
    final loading = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      sourceId: 'bilibili',
      feedLoadManager: _PendingFeedLoadManager(pending),
    );
    addTearDown(loading.close);
    await _waitForState(loading, (state) => state.hasEntries);
    loading.setUnreadOnly(unreadOnly: true);
    await _waitForState(
      loading,
      (state) => state.unreadOnly && state.groups.isEmpty,
    );

    // Then the cached entries keep the page out of the full-page spinner.
    expect(loading.state.isLoading, isFalse);

    pending.complete(const FeedLoadResult());
  });

  test('keeps the nothing-unread state when a refresh fails', () async {
    // Given a cached entry that is already read and the unread filter on.
    await addEntry('c1', 'v1', publishedAt: DateTime(2026, 5, 1), isRead: true);
    final pending = Completer<FeedLoadResult>();
    final loading = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      sourceId: 'bilibili',
      feedLoadManager: _PendingFeedLoadManager(pending),
    );
    addTearDown(loading.close);
    await _waitForState(loading, (state) => state.hasEntries);
    loading.setUnreadOnly(unreadOnly: true);
    await _waitForState(loading, (state) => state.groups.isEmpty);

    // When the refresh fails.
    pending.completeError(StateError('offline'));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    // Then the cached state stays visible instead of the error page.
    expect(loading.state.hasError, isFalse);
    expect(loading.state.isLoading, isFalse);
  });

  test('keeps the source filter while toggling the unread filter', () async {
    await addEntry('c1', 'v1', publishedAt: DateTime(2026, 5, 1));
    await addEntry(
      'c2',
      'v2',
      publishedAt: DateTime(2026, 5, 2),
      sourceId: 'youtube',
    );
    await waitFor((state) => state.groups.length == 2);

    cubit.setSourceFilter('youtube');
    await waitFor((state) => state.groups.length == 1);
    cubit.setUnreadOnly(unreadOnly: true);

    await waitFor(
      (state) =>
          state.unreadOnly &&
          state.groups.length == 1 &&
          state.groups.first.sourceId == 'youtube',
    );
    expect(cubit.state.hasEntries, isTrue);
  });
  test(
    'publishes the per-source refresh report and last update time',
    () async {
      final refresher = _ScriptedRefresher(
        report: FeedRefreshReport(
          outcomes: const [
            FeedSourceRefreshOutcome(
              sourceId: 'bilibili',
              status: FeedSourceRefreshStatus.updated,
              newEntryCount: 2,
            ),
            FeedSourceRefreshOutcome(
              sourceId: 'youtube',
              status: FeedSourceRefreshStatus.noUpdate,
            ),
          ],
          unreadCount: 2,
          completedAt: DateTime(2026, 5, 1, 12),
        ),
      );
      final feedCubit = FeedCubit(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
        refresher: refresher,
      );
      addTearDown(feedCubit.close);

      await _waitForState(feedCubit, (state) => state.refreshReport != null);

      // Then the page can tell which sources had news and which had none.
      expect(feedCubit.state.refreshReport!.newEntryCount, 2);
      expect(feedCubit.state.failedSources, isEmpty);
      expect(feedCubit.state.lastRefreshAt, DateTime(2026, 5, 1, 12));
      expect(feedCubit.state.isRefreshing, isFalse);
    },
  );

  test('runs one refresh when several triggers land at once', () async {
    final completer = Completer<FeedRefreshReport>();
    final refresher = _ScriptedRefresher(pending: completer);
    final feedCubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      refresher: refresher,
    );
    addTearDown(feedCubit.close);

    // The constructor already started one refresh; a resume and a manual tap
    // land while it is still in flight.
    await pumpEventQueue();
    final resume = feedCubit.refresh();
    final manual = feedCubit.refresh();
    completer.complete(const FeedRefreshReport());
    await Future.wait([resume, manual]);

    // Then the in-flight refresh is shared instead of started twice.
    expect(refresher.refreshAllCalls, 1);
  });

  test(
    'merges a resume that lands while the initial refresh is in flight',
    () async {
      final pending = Completer<FeedRefreshReport>();
      final refresher = _ScriptedRefresher(pending: pending);
      final feedCubit = FeedCubit(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
        refresher: refresher,
      );
      addTearDown(feedCubit.close);
      await pumpEventQueue();

      // When the app resumes before the constructor's refresh has finished.
      final resume = feedCubit.refresh(trigger: FeedRefreshTrigger.appResumed);
      pending.complete(const FeedRefreshReport());
      await resume;

      // Then the initialization round is reused, not repeated.
      expect(refresher.refreshAllCalls, 1);
    },
  );

  test('skips an automatic refresh on resume within the cooldown', () async {
    var now = DateTime(2026, 5, 1, 12);
    final refresher = _ScriptedRefresher(
      report: FeedRefreshReport(completedAt: now),
    );
    final feedCubit = cooldownCubit(refresher: refresher, now: () => now);
    await _waitForState(feedCubit, (state) => state.refreshReport != null);
    expect(refresher.refreshAllCalls, 1);

    // When the app returns to the foreground one second before the cooldown
    // elapses.
    now = now.add(const Duration(minutes: 5) - const Duration(seconds: 1));
    await feedCubit.refresh(trigger: FeedRefreshTrigger.appResumed);

    // Then no second round of requests goes out.
    expect(refresher.refreshAllCalls, 1);
  });

  test('refreshes on resume once the cooldown has elapsed', () async {
    var now = DateTime(2026, 5, 1, 12);
    final refresher = _ScriptedRefresher(
      report: FeedRefreshReport(completedAt: now),
    );
    final feedCubit = cooldownCubit(refresher: refresher, now: () => now);
    await _waitForState(feedCubit, (state) => state.refreshReport != null);

    // When the app resumes exactly at the five minute boundary.
    now = now.add(FeedCubit.autoRefreshCooldown);
    await feedCubit.refresh(trigger: FeedRefreshTrigger.appResumed);

    // Then the automatic refresh is allowed again.
    expect(refresher.refreshAllCalls, 2);
  });

  test('manual refresh bypasses the auto refresh cooldown', () async {
    var now = DateTime(2026, 5, 1, 12);
    final refresher = _ScriptedRefresher(
      report: FeedRefreshReport(completedAt: now),
    );
    final feedCubit = cooldownCubit(refresher: refresher, now: () => now);
    await _waitForState(feedCubit, (state) => state.refreshReport != null);

    // When the user refreshes one second after the automatic round.
    now = now.add(const Duration(seconds: 1));
    await feedCubit.refresh(trigger: FeedRefreshTrigger.manual);

    // Then the request goes out anyway.
    expect(refresher.refreshAllCalls, 2);
  });

  test('starts the auto refresh cooldown when a refresh completes', () async {
    var now = DateTime(2026, 5, 1, 12);
    final pending = Completer<FeedRefreshReport>();
    final refresher = _ScriptedRefresher(pending: pending);
    final feedCubit = cooldownCubit(refresher: refresher, now: () => now);
    await pumpEventQueue();

    // The first refresh starts at 12:00 but only finishes two minutes later.
    now = now.add(const Duration(minutes: 2));
    pending.complete(const FeedRefreshReport());
    await _waitForState(feedCubit, (state) => !state.isRefreshing);
    await pumpEventQueue();

    // A resume four minutes after completion is still inside the cooldown,
    // even though it is more than five minutes after the refresh started.
    now = DateTime(2026, 5, 1, 12, 6);
    await feedCubit.refresh(trigger: FeedRefreshTrigger.appResumed);
    expect(refresher.refreshAllCalls, 1);

    // Five minutes after completion the automatic refresh is allowed.
    now = DateTime(2026, 5, 1, 12, 7);
    await feedCubit.refresh(trigger: FeedRefreshTrigger.appResumed);
    expect(refresher.refreshAllCalls, 2);
  });

  test('a failed refresh still starts the auto refresh cooldown', () async {
    var now = DateTime(2026, 5, 1, 12);
    final pending = Completer<FeedRefreshReport>();
    final refresher = _ScriptedRefresher(pending: pending);
    final feedCubit = cooldownCubit(refresher: refresher, now: () => now);
    await pumpEventQueue();

    // The first round fails at 12:00 instead of returning a report.
    pending.completeError(StateError('offline'));
    await _waitForState(feedCubit, (state) => !state.isRefreshing);
    await pumpEventQueue();

    // A resume four minutes later is skipped: failures must not turn into a
    // request storm while the user keeps bringing the app back.
    now = now.add(const Duration(minutes: 4));
    await feedCubit.refresh(trigger: FeedRefreshTrigger.appResumed);
    expect(refresher.refreshAllCalls, 1);

    // Five minutes after the failed round finished the retry is allowed.
    now = now.add(const Duration(minutes: 1));
    await feedCubit.refresh(trigger: FeedRefreshTrigger.appResumed);
    expect(refresher.refreshAllCalls, 2);
  });

  test(
    'does not emit when a refresh finishes after the cubit is closed',
    () async {
      final pending = Completer<FeedRefreshReport>();
      final refresher = _ScriptedRefresher(pending: pending);
      final feedCubit = FeedCubit(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
        refresher: refresher,
      );
      addTearDown(feedCubit.close);
      await pumpEventQueue();

      await feedCubit.close();
      pending.complete(const FeedRefreshReport());
      await pumpEventQueue();

      // Then the late result is dropped instead of emitted on a closed cubit.
      expect(feedCubit.state.refreshReport, isNull);
    },
  );

  test(
    'keeps entries and exposes failed sources on a partial failure',
    () async {
      await addSubscription('c1', 'One');
      await addEntry('c1', 'v1', publishedAt: DateTime(2026, 5, 1));
      final refresher = _ScriptedRefresher(
        report: const FeedRefreshReport(
          outcomes: [
            FeedSourceRefreshOutcome(
              sourceId: 'bilibili',
              status: FeedSourceRefreshStatus.noUpdate,
            ),
            FeedSourceRefreshOutcome(
              sourceId: 'youtube',
              status: FeedSourceRefreshStatus.failed,
            ),
          ],
        ),
      );
      final feedCubit = FeedCubit(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
        refresher: refresher,
      );
      addTearDown(feedCubit.close);

      await _waitForState(
        feedCubit,
        (state) => state.refreshReport != null && state.groups.isNotEmpty,
      );

      // Then the cached timeline stays and only the failed source needs action.
      expect(feedCubit.state.groups, isNotEmpty);
      expect(feedCubit.state.hasError, isFalse);
      expect(feedCubit.state.failedSources.map((outcome) => outcome.sourceId), [
        'youtube',
      ]);
    },
  );

  test('retrying one source only replaces that source outcome', () async {
    final refresher = _ScriptedRefresher(
      report: FeedRefreshReport(
        outcomes: const [
          FeedSourceRefreshOutcome(
            sourceId: 'bilibili',
            status: FeedSourceRefreshStatus.failed,
          ),
          FeedSourceRefreshOutcome(
            sourceId: 'youtube',
            status: FeedSourceRefreshStatus.failed,
          ),
        ],
        completedAt: DateTime(2026, 5, 1, 12),
      ),
      retried: const FeedSourceRefreshOutcome(
        sourceId: 'youtube',
        status: FeedSourceRefreshStatus.updated,
        newEntryCount: 1,
      ),
    );
    final feedCubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      refresher: refresher,
    );
    addTearDown(feedCubit.close);

    await _waitForState(feedCubit, (state) => state.refreshReport != null);
    await feedCubit.retrySource('youtube');

    // Then only youtube is recovered; bilibili still shows as failed and the
    // report keeps the time of the last full refresh.
    expect(refresher.retriedSourceIds, ['youtube']);
    expect(feedCubit.state.failedSources.map((outcome) => outcome.sourceId), [
      'bilibili',
    ]);
    expect(
      feedCubit.state.refreshReport!.completedAt,
      DateTime(2026, 5, 1, 12),
    );
    expect(feedCubit.state.retryingSourceIds, isEmpty);
  });

  test(
    'does not claim an update when the retried source has no channels',
    () async {
      final refresher = _ScriptedRefresher(
        report: const FeedRefreshReport(
          outcomes: [
            FeedSourceRefreshOutcome(
              sourceId: 'youtube',
              status: FeedSourceRefreshStatus.failed,
            ),
          ],
        ),
        retried: const FeedSourceRefreshOutcome(
          sourceId: 'youtube',
          status: FeedSourceRefreshStatus.noSubscriptions,
        ),
        storedLastSuccessAt: DateTime(2026, 4, 30, 9),
      );
      final feedCubit = FeedCubit(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
        refresher: refresher,
      );
      addTearDown(feedCubit.close);

      await _waitForState(feedCubit, (state) => state.refreshReport != null);
      await feedCubit.retrySource('youtube');

      // Then the source stopped failing, but no request went out, so the
      // "last updated" stamp still points at the last real success.
      expect(feedCubit.state.failedSources, isEmpty);
      expect(feedCubit.state.lastRefreshAt, DateTime(2026, 4, 30, 9));
    },
  );

  test('reads the persisted last update time when created', () async {
    final refresher = _ScriptedRefresher(
      storedLastSuccessAt: DateTime(2026, 4, 30, 9),
    );
    final feedCubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      refresher: refresher,
    );
    addTearDown(feedCubit.close);

    await _waitForState(feedCubit, (state) => state.lastRefreshAt != null);

    expect(feedCubit.state.lastRefreshAt, DateTime(2026, 4, 30, 9));
  });

  test(
    'does not claim an update when refreshAll sends no successful requests',
    () async {
      final previousSuccess = DateTime(2026, 4, 30, 9);
      final refresher = _ScriptedRefresher(
        report: FeedRefreshReport(
          outcomes: const [
            FeedSourceRefreshOutcome(
              sourceId: 'bilibili',
              status: FeedSourceRefreshStatus.noSubscriptions,
            ),
            FeedSourceRefreshOutcome(
              sourceId: 'youtube',
              status: FeedSourceRefreshStatus.unsupported,
            ),
          ],
          completedAt: DateTime(2026, 5, 1, 12),
        ),
        storedLastSuccessAt: previousSuccess,
      );
      final feedCubit = FeedCubit(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
        refresher: refresher,
      );
      addTearDown(feedCubit.close);

      await _waitForState(feedCubit, (state) => state.refreshReport != null);
      await feedCubit.refresh();

      // No source actually issued a successful request, so lastRefreshAt must
      // stay aligned with CrossSourceFeedLoader._recordSuccess and retrySource.
      expect(feedCubit.state.lastRefreshAt, previousSuccess);
    },
  );

  test(
    'keeps cached entries and exposes failed sources when every source fails',
    () async {
      await addSubscription('c1', 'One');
      await addEntry('c1', 'v1', publishedAt: DateTime(2026, 5, 1));
      final refresher = _ScriptedRefresher(
        report: const FeedRefreshReport(
          outcomes: [
            FeedSourceRefreshOutcome(
              sourceId: 'bilibili',
              status: FeedSourceRefreshStatus.failed,
            ),
            FeedSourceRefreshOutcome(
              sourceId: 'youtube',
              status: FeedSourceRefreshStatus.failed,
            ),
          ],
        ),
      );
      final feedCubit = FeedCubit(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
        refresher: refresher,
      );
      addTearDown(feedCubit.close);

      await _waitForState(
        feedCubit,
        (state) => state.refreshReport != null && state.groups.isNotEmpty,
      );

      // Then the cached timeline stays on screen, the failure stays visible and
      // each failed source keeps its retry entry.
      expect(feedCubit.state.groups, isNotEmpty);
      expect(feedCubit.state.hasError, isFalse);
      expect(feedCubit.state.failedSources.map((outcome) => outcome.sourceId), [
        'bilibili',
        'youtube',
      ]);
    },
  );

  test(
    'shows a failure state when every source fails and nothing is cached',
    () async {
      final refresher = _ScriptedRefresher(
        report: const FeedRefreshReport(
          outcomes: [
            FeedSourceRefreshOutcome(
              sourceId: 'bilibili',
              status: FeedSourceRefreshStatus.failed,
            ),
          ],
        ),
      );
      final feedCubit = FeedCubit(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
        refresher: refresher,
      );
      addTearDown(feedCubit.close);

      await _waitForState(feedCubit, (state) => state.hasError);

      // Then an empty timeline shows the failure instead of "nothing new".
      expect(feedCubit.state.groups, isEmpty);
      expect(feedCubit.state.isEmpty, isFalse);
      expect(feedCubit.state.refreshReport, isNotNull);
    },
  );

  test(
    'clears the total-failure error when a retry recovers the only source',
    () async {
      final refresher = _ScriptedRefresher(
        report: const FeedRefreshReport(
          outcomes: [
            FeedSourceRefreshOutcome(
              sourceId: 'bilibili',
              status: FeedSourceRefreshStatus.failed,
            ),
          ],
        ),
        retried: const FeedSourceRefreshOutcome(
          sourceId: 'bilibili',
          status: FeedSourceRefreshStatus.noUpdate,
        ),
      );
      final feedCubit = FeedCubit(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
        refresher: refresher,
      );
      addTearDown(feedCubit.close);
      await _waitForState(feedCubit, (state) => state.hasError);

      // When the only source is retried successfully without new entries.
      await feedCubit.retrySource('bilibili');

      // Then the failure page is gone even though nothing was written.
      expect(feedCubit.state.hasError, isFalse);
      expect(feedCubit.state.failedSources, isEmpty);
      expect(feedCubit.state.isEmpty, isTrue);
    },
  );

  test('keeps the failure state when a retry fails again', () async {
    final refresher = _ScriptedRefresher(
      report: const FeedRefreshReport(
        outcomes: [
          FeedSourceRefreshOutcome(
            sourceId: 'bilibili',
            status: FeedSourceRefreshStatus.failed,
          ),
        ],
      ),
      retried: const FeedSourceRefreshOutcome(
        sourceId: 'bilibili',
        status: FeedSourceRefreshStatus.failed,
      ),
    );
    final feedCubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      refresher: refresher,
    );
    addTearDown(feedCubit.close);
    await _waitForState(feedCubit, (state) => state.hasError);

    // When the retry fails again.
    await feedCubit.retrySource('bilibili');

    // Then the empty timeline keeps showing the failure and the retry entry.
    expect(feedCubit.state.hasError, isTrue);
    expect(feedCubit.state.failedSources.map((outcome) => outcome.sourceId), [
      'bilibili',
    ]);
  });

  test(
    'keeps a completed refresh time when the persisted read lands later',
    () async {
      final persisted = Completer<DateTime?>();
      final refresher = _ScriptedRefresher(
        report: FeedRefreshReport(
          outcomes: const [
            FeedSourceRefreshOutcome(
              sourceId: 'bilibili',
              status: FeedSourceRefreshStatus.updated,
            ),
          ],
          completedAt: DateTime(2026, 5, 1, 12),
        ),
        pendingLastSuccessAt: persisted,
      );
      final feedCubit = FeedCubit(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
        refresher: refresher,
      );
      addTearDown(feedCubit.close);

      await _waitForState(feedCubit, (state) => state.lastRefreshAt != null);
      expect(feedCubit.state.lastRefreshAt, DateTime(2026, 5, 1, 12));

      // The persisted read started before the refresh wrote its time and only
      // resolves with the older value afterwards.
      persisted.complete(DateTime(2026, 4, 30, 9));
      await pumpEventQueue();

      // Then the stale value does not overwrite the completed refresh.
      expect(feedCubit.state.lastRefreshAt, DateTime(2026, 5, 1, 12));
    },
  );
}

Future<void> _waitForState(
  FeedCubit target,
  bool Function(FeedState state) predicate, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  if (predicate(target.state)) return;
  await target.stream.firstWhere(predicate).timeout(timeout);
}

final class _PendingFeedLoadManager(final Completer<FeedLoadResult> completer)
    implements FeedLoadManager {
  @override
  Future<FeedLoadResult> load({required String sourceId}) => completer.future;
}

final class _FailingFeedLoadManager() implements FeedLoadManager {
  @override
  Future<FeedLoadResult> load({required String sourceId}) async {
    throw StateError('offline');
  }
}

final class _RecordingFeedLoadManager() implements FeedLoadManager {
  final loadedSourceIds = <String>[];

  @override
  Future<FeedLoadResult> load({required String sourceId}) async {
    loadedSourceIds.add(sourceId);
    return const FeedLoadResult();
  }
}

/// 可编排的刷新器：既能立刻返回报告，也能挂起等待测试放行。
final class _ScriptedRefresher({
  final FeedRefreshReport? report,
  final Completer<FeedRefreshReport>? pending,
  final FeedSourceRefreshOutcome? retried,
  final DateTime? storedLastSuccessAt,
  final Completer<DateTime?>? pendingLastSuccessAt,
}) implements FeedRefresher {
  int refreshAllCalls = 0;
  final retriedSourceIds = <String>[];

  @override
  Future<FeedRefreshReport> refreshAll() {
    refreshAllCalls += 1;
    return pending?.future ?? Future.value(report ?? const FeedRefreshReport());
  }

  @override
  Future<FeedSourceRefreshOutcome> refreshSource(String sourceId) async {
    retriedSourceIds.add(sourceId);
    return retried ??
        FeedSourceRefreshOutcome(
          sourceId: sourceId,
          status: FeedSourceRefreshStatus.noUpdate,
        );
  }

  @override
  Future<DateTime?> lastSuccessAt() =>
      pendingLastSuccessAt?.future ?? Future.value(storedLastSuccessAt);
}
