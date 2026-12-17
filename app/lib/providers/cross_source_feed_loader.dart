import 'package:data/data.dart';
import 'package:logging/logging.dart';
import 'package:model/model.dart' as model;

import '../data/repository/feed_repository.dart';
import '../database/dao/feed_dao.dart';
import '../database/dao/subscriptions_dao.dart';
import '../datastore/preferences_data_source.dart';
import '../domain/feed_load_manager.dart';
import '../domain/feed_refresh_report.dart';
import '../domain/feed_update_notifier.dart';
import 'media_sources_provider.dart';

/// 逐个已注册来源加载订阅增量，并把每个来源的结果交给调用方。
///
/// 来源之间独立执行：一个来源抛错只记入它自己的 [FeedSourceRefreshOutcome]，
/// 不阻塞其他来源，也不清空本地已有条目。拉取复用 [FeedRepository] 的增量
/// 逻辑，本类只负责遍历来源、隔离失败、记录结果和合并未读计数。所有订阅来源
/// 都失败时把第一个错误抛给调用方，让空时间线显示失败而不是「暂无更新」。
/// 来源实例按需创建并在加载结束后关闭：能力实例（分页 continuation、直播
/// 弹幕流等）只服务本次加载，不跨刷新持有。共享的 HTTP client 由来源包注入，
/// 关闭来源不会关闭它。
final class CrossSourceFeedLoader({
  required final MediaSourceCatalog catalog,
  required final FeedDao feedDao,
  required final SubscriptionsDao subscriptionsDao,
  required final FeedUpdateNotifier notifier,
  required final PreferencesDataSource preferences,
  final FeedLoadCoordinator? coordinator,
}) implements FeedRefresher {
  final _log = Logger('CrossSourceFeedLoader');

  @override
  Future<FeedRefreshReport> refreshAll() async {
    final outcomes = <FeedSourceRefreshOutcome>[];
    var succeededSources = 0;
    Object? firstError;
    StackTrace? firstStackTrace;

    for (final definition in catalog.definitions) {
      final outcome = await _refreshSource(definition);
      outcomes.add(outcome);
      if (outcome.isFailure) {
        firstError ??= StateError(
          'All feed channels failed for ${definition.id}',
        );
        firstStackTrace ??= StackTrace.current;
      } else if (outcome.didRequest) {
        succeededSources += 1;
      }
    }

    final unreadCount = await _publishUnreadCount();
    final report = FeedRefreshReport(
      outcomes: List.unmodifiable(outcomes),
      unreadCount: unreadCount,
      completedAt: DateTime.now(),
    );
    await _recordSuccess(report);

    // 无订阅的来源会正常「加载成功」，不能用它掩盖别的来源全部失败；只要
    // 有来源失败且没有任何来源成功，就把第一个错误交给调用方。
    if (report.hasFailures && succeededSources == 0) {
      Error.throwWithStackTrace(firstError!, firstStackTrace!);
    }

    return report;
  }

  @override
  Future<FeedSourceRefreshOutcome> refreshSource(String sourceId) async {
    final definition = catalog.find(sourceId);
    if (definition == null) {
      return FeedSourceRefreshOutcome(
        sourceId: sourceId,
        status: FeedSourceRefreshStatus.failed,
      );
    }
    final outcome = await _refreshSource(definition);
    await _publishUnreadCount();
    return outcome;
  }

  @override
  Future<DateTime?> lastSuccessAt() async {
    final stored = await preferences.get(PreferencesKey.feedLastRefreshAt);
    final millis = switch (stored) {
      model.Success(:final success) => success,
      model.Error() => 0,
    };
    return millis <= 0 ? null : DateTime.fromMillisecondsSinceEpoch(millis);
  }

  /// 记录「上次成功更新」的时刻：只要有来源真的拉成功了就更新，部分失败
  /// 也照样记录——用户至少看到了一部分来源的新内容。
  Future<void> _recordSuccess(FeedRefreshReport report) async {
    final completedAt = report.completedAt;
    if (completedAt == null || report.refreshedSourceCount == 0) return;
    final written = await preferences.set(
      PreferencesKey.feedLastRefreshAt,
      completedAt.millisecondsSinceEpoch,
    );
    if (written case model.Error(:final error)) {
      _log.warning('Failed to persist the last feed refresh time', error);
    }
  }

  Future<FeedSourceRefreshOutcome> _refreshSource(
    MediaSourceDefinition definition,
  ) async {
    final sourceId = definition.id;
    MediaSource? source;
    try {
      source = definition.create();
      final channel = source.capabilities.channel;
      final videos = channel.videos;
      final articles = channel.articles;
      if (videos == null && articles == null) {
        return FeedSourceRefreshOutcome(
          sourceId: sourceId,
          status: FeedSourceRefreshStatus.unsupported,
        );
      }

      final repository = FeedRepository(
        feedDao: feedDao,
        subscriptionsDao: subscriptionsDao,
        videoDataSource: videos,
        articleDataSource: articles,
      );
      Future<FeedLoadResult> load() =>
          repository.loadIncremental(sourceId: sourceId);
      final coordinator = this.coordinator;
      final result = await (coordinator == null
          ? load()
          : coordinator.run(sourceId, load));

      // 没有订阅的来源不算失败：它只是没东西可拉，也不会发出请求。
      if (result.attemptedChannelCount == 0) {
        return FeedSourceRefreshOutcome(
          sourceId: sourceId,
          status: FeedSourceRefreshStatus.noSubscriptions,
        );
      }
      // 仓库把频道级失败收进 failedChannelIds 正常返回；只有所有频道都
      // 没成功时才算这个来源失败。
      if (result.succeededChannelCount == 0) {
        _log.warning('All feed channels failed for $sourceId');
        return FeedSourceRefreshOutcome(
          sourceId: sourceId,
          status: FeedSourceRefreshStatus.failed,
        );
      }
      return FeedSourceRefreshOutcome(
        sourceId: sourceId,
        status: result.newEntryCount > 0
            ? FeedSourceRefreshStatus.updated
            : FeedSourceRefreshStatus.noUpdate,
        newEntryCount: result.newEntryCount,
      );
    } on Object catch (error, stackTrace) {
      _log.warning('Failed to load feed for $sourceId', error, stackTrace);
      return FeedSourceRefreshOutcome(
        sourceId: sourceId,
        status: FeedSourceRefreshStatus.failed,
      );
    } finally {
      try {
        await source?.close();
      } on Object catch (error, stackTrace) {
        _log.warning('Failed to close source $sourceId', error, stackTrace);
      }
    }
  }

  /// 全来源未读总数既是通知基线，也是刷新结果的一部分。
  Future<int> _publishUnreadCount() async {
    final unreadCount = await feedDao.getUnreadCountForAllSources();
    await notifyFeedUnreadCount(
      notifier: notifier,
      preferences: preferences,
      unreadCount: unreadCount,
      onError: (error) =>
          _log.warning('Feed update notification failed', error),
    );
    return unreadCount;
  }
}
