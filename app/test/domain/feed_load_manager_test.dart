import 'package:app/data/repository/feed_repository.dart';
import 'package:app/database/app_database.dart';
import 'package:app/database/table/local_library.dart';
import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/domain/feed_load_manager.dart';
import 'package:app/domain/feed_update_notifier.dart';
import 'package:data/data.dart' hide Page;
import 'package:data/data.dart' as data show Page;
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model/model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// 记录每次通知调用的参数，并按预设返回基线。
final class _RecordingNotifier({final Result<int, Exception>? result})
    implements FeedUpdateNotifier {
  final calls = <({int currentCount, int threshold, int lastNotifiedCount})>[];

  @override
  bool get isSupported => true;

  @override
  Stream<void> get feedOpened => const Stream.empty();

  @override
  Future<Result<void, Exception>> initialize() async =>
      const Result.success(null);

  @override
  Future<Result<bool, Exception>> requestPermission() async =>
      const Result.success(true);

  @override
  Future<Result<int, Exception>> notifyIfThresholdReached({
    required int currentCount,
    required int threshold,
    required int lastNotifiedCount,
  }) async {
    calls.add((
      currentCount: currentCount,
      threshold: threshold,
      lastNotifiedCount: lastNotifiedCount,
    ));
    return result ??
        Result.success(
          currentCount - lastNotifiedCount >= threshold
              ? currentCount
              : lastNotifiedCount,
        );
  }

  @override
  Future<void> dispose() async {}
}

/// 订阅之后才发布的条目：只有可信且晚于订阅时刻的时间才算未读。
DateTime _publishedAfterSubscription() =>
    DateTime.now().toUtc().add(const Duration(days: 1));

final class _FakeUserVideosDataSource({
  required final Map<String, List<List<String>>> pagesByChannel,
  final Map<String, DateTime?> datesById = const {},
}) implements UserVideosRemoteDataSource {
  int requestCount = 0;

  @override
  String get sourceId => 'bilibili';

  @override
  Future<Result<data.Page<VideoModel>, Exception>> fetchUserVideos({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  }) async {
    requestCount++;
    final pages = pagesByChannel[channelId] ?? const [];
    if (page < 1 || page > pages.length) {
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
              title: id,
              url: 'https://example.test/$id',
              uploadDate: datesById[id] ?? _publishedAfterSubscription(),
              publishedAtPrecision: PublishedAtPrecision.exact,
            ),
        ],
      ),
    );
  }
}

void main() {
  late AppDatabase db;
  late PreferencesDataSource preferences;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    preferences = PreferencesDataSource(
      sharedPreferences: SharedPreferencesAsync(),
    );
  });

  tearDown(() async {
    preferences.dispose();
    await db.close();
  });

  Future<void> subscribe(String channelId) =>
      db.subscriptionsDao.saveSubscription(
        LocalSubscriptionCompanion.insert(
          sourceId: 'bilibili',
          originalId: channelId,
          name: channelId,
        ),
      );

  FeedLoadManager buildManager(
    UserVideosRemoteDataSource remote,
    FeedUpdateNotifier notifier, {
    FeedLoadCoordinator? coordinator,
  }) => FeedLoadManager(
    repository: FeedRepository(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      videoDataSource: remote,
    ),
    notifier: notifier,
    preferences: preferences,
    coordinator: coordinator,
  );

  test('coalesces concurrent loads into a single remote pass', () async {
    // Given one subscription and two triggers fired together.
    await subscribe('creator-1');
    final remote = _FakeUserVideosDataSource(
      pagesByChannel: {
        'creator-1': [
          ['v1'],
        ],
      },
    );
    final manager = buildManager(remote, _RecordingNotifier());

    // When both loads start before the first finishes.
    final results = await Future.wait([
      manager.load(sourceId: 'bilibili'),
      manager.load(sourceId: 'bilibili'),
    ]);

    // Then the same work is shared instead of duplicated.
    expect(remote.requestCount, 1);
    expect(results.map((result) => result.newEntryCount), [1, 1]);
  });

  test('shares in-flight loads across managers with one coordinator', () async {
    // Given two branch-scoped managers that share an app-level coordinator.
    await subscribe('creator-1');
    final remote = _FakeUserVideosDataSource(
      pagesByChannel: {
        'creator-1': [
          ['v1'],
        ],
      },
    );
    final notifier = _RecordingNotifier();
    final coordinator = FeedLoadCoordinator();
    final homeManager = buildManager(
      remote,
      notifier,
      coordinator: coordinator,
    );
    final feedManager = buildManager(
      remote,
      notifier,
      coordinator: coordinator,
    );

    // When home and feed both trigger a load before either finishes.
    final results = await Future.wait([
      homeManager.load(sourceId: 'bilibili'),
      feedManager.load(sourceId: 'bilibili'),
    ]);

    // Then only one remote pass runs and both callers see its result.
    expect(remote.requestCount, 1);
    expect(results.map((result) => result.newEntryCount), [1, 1]);
  });

  test('notifies with the unread count and the stored threshold', () async {
    // Given a threshold of 2 and three fresh entries.
    await preferences.set(PreferencesKey.feedUpdateNotificationThreshold, 2);
    await subscribe('creator-1');
    final notifier = _RecordingNotifier();
    final manager = buildManager(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1', 'v2', 'v3'],
          ],
        },
      ),
      notifier,
    );

    // When the feed loads.
    await manager.load(sourceId: 'bilibili');

    // Then the notifier sees the unread total and the persisted threshold.
    expect(notifier.calls, hasLength(1));
    expect(notifier.calls.single.currentCount, 3);
    expect(notifier.calls.single.threshold, 2);
    expect(notifier.calls.single.lastNotifiedCount, 0);
    expect(
      await preferences.get(PreferencesKey.feedUpdateNotificationLastCount),
      isA<Success<int, Exception>>(),
    );
  });

  test('first sync history never raises the notification baseline', () async {
    // Given a threshold of 1 and a channel whose newest page is all history.
    await preferences.set(PreferencesKey.feedUpdateNotificationThreshold, 1);
    await subscribe('creator-1');
    final notifier = _RecordingNotifier();
    final manager = buildManager(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['old-1', 'old-2'],
          ],
        },
        datesById: {
          'old-1': DateTime.now().toUtc().subtract(const Duration(days: 3)),
          'old-2': DateTime.now().toUtc().subtract(const Duration(days: 2)),
        },
      ),
      notifier,
    );

    // When the feed loads for the first time.
    final result = await manager.load(sourceId: 'bilibili');

    // Then the entries are stored but read, so the notifier only ever sees an
    // unread count of zero and no "subscription has updates" reminder fires
    // (ADR-0005 D2, D4).
    expect(result.newEntryCount, 2);
    expect(result.unreadCount, 0);
    expect(notifier.calls.single.currentCount, 0);
    expect(
      await preferences.get(PreferencesKey.feedUpdateNotificationLastCount),
      isA<Success<int, Exception>>(),
    );
  });

  test('lowers the baseline when unread count falls back', () async {
    // Given a baseline above the current unread count.
    await preferences.set(PreferencesKey.feedUpdateNotificationLastCount, 10);
    await subscribe('creator-1');
    final manager = buildManager(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
          ],
        },
      ),
      _RecordingNotifier(),
    );

    // When the feed reloads with only one unread entry.
    await manager.load(sourceId: 'bilibili');

    // Then the baseline drops so future growth can notify again.
    final stored = await preferences.get(
      PreferencesKey.feedUpdateNotificationLastCount,
    );
    expect((stored as Success<int, Exception>).success, 1);
  });

  test('keeps loading results when the notifier fails', () async {
    // Given a notifier that reports an error.
    await subscribe('creator-1');
    final manager = buildManager(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1', 'v2'],
          ],
        },
      ),
      _RecordingNotifier(result: Result.error(Exception('no permission'))),
    );

    // When the feed loads.
    final result = await manager.load(sourceId: 'bilibili');

    // Then the entries are still reported as loaded.
    expect(result.newEntryCount, 2);
    expect(result.unreadCount, 2);
  });

  test('notifies with the all-source unread total', () async {
    // Given an unread entry from another subscribed source and one fresh
    // bilibili entry.
    await db.subscriptionsDao.saveSubscription(
      LocalSubscriptionCompanion.insert(
        sourceId: 'youtube',
        originalId: 'yt-1',
        name: 'yt-1',
      ),
    );
    await db.feedDao.upsertEntries([
      FeedEntryCompanion.insert(
        sourceId: 'youtube',
        channelId: 'yt-1',
        entryId: 'y1',
        entryType: FeedEntry.typeVideo,
        title: 'YouTube video',
        url: 'https://example.test/y1',
        publishedAt: Value(DateTime.utc(2026, 5, 1)),
      ),
    ]);
    await subscribe('creator-1');
    final notifier = _RecordingNotifier();
    final manager = buildManager(
      _FakeUserVideosDataSource(
        pagesByChannel: {
          'creator-1': [
            ['v1'],
          ],
        },
      ),
      notifier,
    );

    // When the single source loads.
    final result = await manager.load(sourceId: 'bilibili');

    // Then the source scope and the notification baseline differ.
    expect(result.unreadCount, 1);
    expect(result.totalUnreadCount, 2);
    expect(notifier.calls.single.currentCount, 2);
  });

  test('loads nothing when the source lacks channel support', () async {
    // Given a manager whose repository has no remote capability.
    final notifier = _RecordingNotifier();
    final manager = FeedLoadManager(
      repository: FeedRepository(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
      ),
      notifier: notifier,
      preferences: preferences,
    );

    // When it loads.
    final result = await manager.load(sourceId: 'bilibili');

    // Then nothing is stored and no notification is attempted.
    expect(result.newEntryCount, 0);
    expect(await db.feedDao.getEntries(sourceId: 'bilibili'), isEmpty);
    expect(notifier.calls.single.currentCount, 0);
  });

  group(notifyFeedUnreadCount, () {
    Future<int> storedBaseline() async {
      final result = await preferences.get(
        PreferencesKey.feedUpdateNotificationLastCount,
      );
      return switch (result) {
        Success(:final success) => success,
        Error() => -1,
      };
    }

    test('passes the count and threshold to the notifier', () async {
      // Given a threshold of 2 and a previous baseline of 1.
      await preferences.set(PreferencesKey.feedUpdateNotificationThreshold, 2);
      await preferences.set(PreferencesKey.feedUpdateNotificationLastCount, 1);
      final notifier = _RecordingNotifier();

      // When five unread entries are reported.
      await notifyFeedUnreadCount(
        notifier: notifier,
        preferences: preferences,
        unreadCount: 5,
      );

      // Then the notifier gets the full context; raising the baseline is the
      // notifier's job because only it knows whether a notification was shown.
      expect(notifier.calls.single.currentCount, 5);
      expect(notifier.calls.single.threshold, 2);
      expect(notifier.calls.single.lastNotifiedCount, 1);
      expect(await storedBaseline(), 1);
    });

    test('keeps the baseline when the notifier fails', () async {
      // Given an existing baseline and a notifier that fails.
      await preferences.set(PreferencesKey.feedUpdateNotificationThreshold, 1);
      await preferences.set(PreferencesKey.feedUpdateNotificationLastCount, 4);
      final notifier = _RecordingNotifier(
        result: Result.error(Exception('no permission')),
      );
      Object? reported;

      // When nine unread entries are reported.
      await notifyFeedUnreadCount(
        notifier: notifier,
        preferences: preferences,
        unreadCount: 9,
        onError: (error) => reported = error,
      );

      // Then the failure is reported and the baseline is untouched.
      expect(reported, isA<Exception>());
      expect(await storedBaseline(), 4);
    });

    test('lowers the baseline when unread entries drop', () async {
      // Given a baseline of seven and only two unread entries left.
      await preferences.set(PreferencesKey.feedUpdateNotificationThreshold, 3);
      await preferences.set(PreferencesKey.feedUpdateNotificationLastCount, 7);

      // When the lower count is reported.
      await notifyFeedUnreadCount(
        notifier: _RecordingNotifier(),
        preferences: preferences,
        unreadCount: 2,
      );

      // Then the baseline follows so future growth can reach the threshold.
      expect(await storedBaseline(), 2);
    });
  });
}
