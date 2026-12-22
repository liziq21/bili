import 'package:app/database/app_database.dart';
import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/domain/feed_refresh_report.dart';
import 'package:app/domain/feed_update_notifier.dart';
import 'package:app/providers/cross_source_feed_loader.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:data/data.dart' hide Page;
import 'package:data/data.dart' as data show Page;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model/model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

final class _RecordingNotifier() implements FeedUpdateNotifier {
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
    return Result.success(lastNotifiedCount);
  }

  @override
  Future<void> dispose() async {}
}

final class _FakeVideos({
  @override required final String sourceId,
  required final List<String> videoIds,
  final Set<String> failingChannels = const {},
}) implements UserVideosRemoteDataSource {
  final requestedChannels = <String>[];

  @override
  Future<Result<data.Page<VideoModel>, Exception>> fetchUserVideos({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  }) async {
    if (page == 1) requestedChannels.add(channelId);
    if (failingChannels.contains(channelId)) {
      return Result.error(Exception('offline'));
    }
    if (page > 1) return Result.error(Exception('no more pages'));
    return Result.success(
      data.Page<VideoModel>(
        number: 1,
        totalPages: 1,
        data: [
          for (final id in videoIds)
            VideoModel(id: id, title: id, url: 'https://example.test/$id'),
        ],
      ),
    );
  }
}

final class _FailingVideos({@override required final String sourceId})
    implements UserVideosRemoteDataSource {
  @override
  Future<Result<data.Page<VideoModel>, Exception>> fetchUserVideos({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  }) async => Result.error(Exception('offline'));
}

final class _FakeSource(
  @override final String id,
  @override final SourceCapabilities capabilities, {
  final void Function()? onClose,
}) extends MediaSource {
  @override
  Future<void> close() async => onClose?.call();
}

void main() {
  late AppDatabase db;
  late PreferencesDataSource preferences;
  late _RecordingNotifier notifier;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    preferences = PreferencesDataSource(
      sharedPreferences: SharedPreferencesAsync(),
    );
    notifier = _RecordingNotifier();
  });

  tearDown(() async {
    preferences.dispose();
    await db.close();
  });

  Future<void> subscribe(String sourceId, String channelId) =>
      db.subscriptionsDao.saveSubscription(
        LocalSubscriptionCompanion.insert(
          sourceId: sourceId,
          originalId: channelId,
          name: channelId,
        ),
      );

  /// 真的向来源发过请求、并且没有失败的来源。
  List<String> loadedSources(FeedRefreshReport report) => [
    for (final outcome in report.outcomes)
      if (outcome.didRequest && !outcome.isFailure) outcome.sourceId,
  ];

  List<String> failedSources(FeedRefreshReport report) => [
    for (final outcome in report.failures) outcome.sourceId,
  ];

  CrossSourceFeedLoader buildLoader(MediaSourceCatalog catalog) =>
      CrossSourceFeedLoader(
        catalog: catalog,
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
        notifier: notifier,
        preferences: preferences,
      );

  MediaSourceDefinition definition(
    String id,
    List<String> videoIds, {
    List<String>? closed,
    UserVideosRemoteDataSource? videos,
  }) => MediaSourceDefinition(
    id: id,
    fallbackName: id,
    create: () => _FakeSource(
      id,
      SourceCapabilities(
        channel: ChannelCapabilities(
          videos: videos ?? _FakeVideos(sourceId: id, videoIds: videoIds),
        ),
      ),
      onClose: closed == null ? null : () => closed.add(id),
    ),
  );

  test('loads every feed-capable source and merges the counts', () async {
    // Given two subscribed sources that each return one new entry.
    await subscribe('bilibili', 'b1');
    await subscribe('youtube', 'y1');
    final closed = <String>[];
    final catalog = MediaSourceCatalog([
      definition('bilibili', ['v1'], closed: closed),
      definition('youtube', ['v2'], closed: closed),
    ]);

    // When the unified feed refreshes.
    final result = await buildLoader(catalog).refreshAll();

    // Then both sources land in one pass, one notification covers the total.
    expect(loadedSources(result), ['bilibili', 'youtube']);
    expect(result.failures, isEmpty);
    expect(result.newEntryCount, 2);
    expect(result.unreadCount, 2);
    expect(await db.feedDao.getEntries(), hasLength(2));
    expect(notifier.calls, hasLength(1));
    expect(notifier.calls.single.currentCount, 2);
    expect(closed, unorderedEquals(['bilibili', 'youtube']));
  });

  test('repeated loads do not duplicate entries', () async {
    // Given a subscribed source that keeps returning the same entry.
    await subscribe('bilibili', 'b1');
    final loader = buildLoader(
      MediaSourceCatalog([
        definition('bilibili', ['v1']),
      ]),
    );

    // When the feed refreshes twice.
    final first = await loader.refreshAll();
    final second = await loader.refreshAll();

    // Then only the first pass inserts, and the total stays stable.
    expect(first.newEntryCount, 1);
    expect(second.newEntryCount, 0);
    expect(await db.feedDao.getEntries(), hasLength(1));
    expect(second.unreadCount, 1);
  });

  test('isolates a source that fails to create and closes the rest', () async {
    // Given one healthy source, one whose factory throws, and one without
    // feed capabilities.
    await subscribe('bilibili', 'b1');
    final closed = <String>[];
    final catalog = MediaSourceCatalog([
      definition('bilibili', ['v1'], closed: closed),
      MediaSourceDefinition(
        id: 'youtube',
        fallbackName: 'youtube',
        create: () => throw StateError('boom'),
      ),
      MediaSourceDefinition(
        id: 'noop',
        fallbackName: 'noop',
        create: () => _FakeSource(
          'noop',
          const SourceCapabilities(),
          onClose: () => closed.add('noop'),
        ),
      ),
    ]);

    // When the unified feed refreshes.
    final result = await buildLoader(catalog).refreshAll();

    // Then the healthy source still loads and every created source is closed.
    expect(loadedSources(result), ['bilibili']);
    expect(failedSources(result), ['youtube']);
    expect(result.newEntryCount, 1);
    expect(closed, unorderedEquals(['bilibili', 'noop']));
  });

  test('treats a source whose channels all fail as failed', () async {
    // Given a subscribed source whose video request fails.
    await subscribe('bilibili', 'b1');
    final catalog = MediaSourceCatalog([
      MediaSourceDefinition(
        id: 'bilibili',
        fallbackName: 'bilibili',
        create: () => _FakeSource(
          'bilibili',
          SourceCapabilities(
            channel: ChannelCapabilities(
              videos: _FailingVideos(sourceId: 'bilibili'),
            ),
          ),
        ),
      ),
    ]);

    // When the unified feed refreshes.
    final report = await buildLoader(catalog).refreshAll();

    // Then the caller still gets a per-source report, and it can tell that
    // nothing at all was refreshed.
    expect(report.outcomes.single.status, FeedSourceRefreshStatus.failed);
    expect(failedSources(report), ['bilibili']);
    expect(report.isTotalFailure, isTrue);
    expect(await db.feedDao.getEntries(), isEmpty);
  });

  test(
    'marks a source partially failed when one channel still succeeds',
    () async {
      // Given a source with two subscribed channels, one of which fails.
      await subscribe('bilibili', 'b1');
      await subscribe('bilibili', 'b2');
      final videos = _FakeVideos(
        sourceId: 'bilibili',
        videoIds: const ['v1'],
        failingChannels: const {'b2'},
      );
      final loader = buildLoader(
        MediaSourceCatalog([definition('bilibili', const [], videos: videos)]),
      );

      // When the unified feed refreshes.
      final report = await loader.refreshAll();

      // Then the source is reported as needing a retry, the healthy channel's
      // entries are kept, and the pass still counts as a successful update.
      final outcome = report.outcomes.single;
      expect(outcome.status, FeedSourceRefreshStatus.partiallyFailed);
      expect(outcome.needsRetry, isTrue);
      expect(outcome.isFailure, isFalse);
      expect(outcome.newEntryCount, 1);
      expect(failedSources(report), ['bilibili']);
      expect(report.isTotalFailure, isFalse);
      expect(report.refreshedSourceCount, 1);
      expect(await db.feedDao.getEntries(), hasLength(1));
      expect(await loader.lastSuccessAt(), isNotNull);
    },
  );

  test(
    'a source without subscriptions does not mask another failure',
    () async {
      // Given an empty source and a subscribed source whose request fails.
      await subscribe('bilibili', 'b1');
      final catalog = MediaSourceCatalog([
        definition('youtube', const []),
        MediaSourceDefinition(
          id: 'bilibili',
          fallbackName: 'bilibili',
          create: () => _FakeSource(
            'bilibili',
            SourceCapabilities(
              channel: ChannelCapabilities(
                videos: _FailingVideos(sourceId: 'bilibili'),
              ),
            ),
          ),
        ),
      ]);

      // When the unified feed refreshes.
      final report = await buildLoader(catalog).refreshAll();

      // Then the empty source cannot turn the failure into a successful pass.
      expect(report.isTotalFailure, isTrue);
      expect(failedSources(report), ['bilibili']);
    },
  );

  test(
    'a source without subscriptions does not hide a factory failure',
    () async {
      // Given an empty source and a subscribed source whose factory throws.
      await subscribe('bilibili', 'b1');
      final catalog = MediaSourceCatalog([
        definition('youtube', const []),
        MediaSourceDefinition(
          id: 'bilibili',
          fallbackName: 'bilibili',
          create: () => throw StateError('offline'),
        ),
      ]);

      // When the unified feed refreshes.
      final report = await buildLoader(catalog).refreshAll();

      // Then the empty source cannot turn the failure into a successful pass.
      expect(report.isTotalFailure, isTrue);
      expect(failedSources(report), ['bilibili']);
    },
  );

  test('returns a report when every source fails', () async {
    // Given a catalog whose only source factory throws.
    final catalog = MediaSourceCatalog([
      MediaSourceDefinition(
        id: 'bilibili',
        fallbackName: 'bilibili',
        create: () => throw StateError('offline'),
      ),
    ]);

    // When the unified feed refreshes.
    final report = await buildLoader(catalog).refreshAll();

    // Then the caller gets the report instead of an exception, so cached
    // content can stay on screen with a retry entry for the failed source.
    expect(report.outcomes.single.status, FeedSourceRefreshStatus.failed);
    expect(report.isTotalFailure, isTrue);
  });

  test('records the last successful update time for later visits', () async {
    // Given a subscribed source that returns one entry.
    await subscribe('bilibili', 'b1');
    final loader = buildLoader(
      MediaSourceCatalog([
        definition('bilibili', ['v1']),
      ]),
    );

    // When the feed refreshes.
    final report = await loader.refreshAll();

    // Then the completed time is persisted for the next cold start. Storage is
    // epoch milliseconds, so compare at that precision.
    final stored = await loader.lastSuccessAt();
    expect(
      stored?.millisecondsSinceEpoch,
      report.completedAt?.millisecondsSinceEpoch,
    );
  });

  test('keeps the last success time when a refresh fails entirely', () async {
    // Given a catalog whose only source factory throws.
    final loader = buildLoader(
      MediaSourceCatalog([
        MediaSourceDefinition(
          id: 'bilibili',
          fallbackName: 'bilibili',
          create: () => throw StateError('offline'),
        ),
      ]),
    );

    // When the refresh fails.
    final report = await loader.refreshAll();

    // Then nothing claims a successful update happened.
    expect(report.isTotalFailure, isTrue);
    expect(await loader.lastSuccessAt(), isNull);
  });

  test('persists the last update time after a successful retry', () async {
    // Given a loader that has not refreshed successfully yet.
    await subscribe('bilibili', 'b1');
    final loader = buildLoader(
      MediaSourceCatalog([
        definition('bilibili', ['v1']),
      ]),
    );
    expect(await loader.lastSuccessAt(), isNull);

    // When a single source is retried successfully.
    final outcome = await loader.refreshSource('bilibili');

    // Then the retry time survives a restart like a full refresh does.
    expect(outcome.status, FeedSourceRefreshStatus.updated);
    expect(await loader.lastSuccessAt(), isNotNull);
  });

  test('does not persist an update time when a retry fails', () async {
    // Given a source whose only channel fails.
    await subscribe('bilibili', 'b1');
    final loader = buildLoader(
      MediaSourceCatalog([
        definition(
          'bilibili',
          const [],
          videos: _FailingVideos(sourceId: 'bilibili'),
        ),
      ]),
    );

    // When the source is retried and fails again.
    final outcome = await loader.refreshSource('bilibili');

    // Then no update is claimed.
    expect(outcome.status, FeedSourceRefreshStatus.failed);
    expect(await loader.lastSuccessAt(), isNull);
  });

  test('refreshes a single source without touching the others', () async {
    // Given two subscribed sources.
    await subscribe('bilibili', 'b1');
    await subscribe('youtube', 'y1');
    final bilibili = _FakeVideos(sourceId: 'bilibili', videoIds: const ['v1']);
    final youtube = _FakeVideos(sourceId: 'youtube', videoIds: const ['v2']);
    final loader = buildLoader(
      MediaSourceCatalog([
        definition('bilibili', const [], videos: bilibili),
        definition('youtube', const [], videos: youtube),
      ]),
    );

    // When only one source is retried.
    final outcome = await loader.refreshSource('youtube');

    // Then only that source is asked for entries.
    expect(outcome.status, FeedSourceRefreshStatus.updated);
    expect(youtube.requestedChannels, ['y1']);
    expect(bilibili.requestedChannels, isEmpty);
  });
}
