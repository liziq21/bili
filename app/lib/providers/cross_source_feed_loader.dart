import 'package:logging/logging.dart';
import 'package:model/model.dart' as model;

import '../data/repository/feed_repository.dart';
import '../database/dao/feed_dao.dart';
import '../database/dao/subscriptions_dao.dart';
import '../datastore/preferences_data_source.dart';
import '../domain/feed_load_manager.dart';
import '../domain/feed_refresh_report.dart';
import '../domain/feed_update_notifier.dart';
import 'configured_source_access.dart';

/// 逐个已注册来源加载订阅增量，并把每个来源的结果交给调用方。
///
/// 来源之间独立执行：一个来源抛错只记入它自己的 [FeedSourceRefreshOutcome]，
/// 不阻塞其他来源，也不清空本地已有条目。拉取复用 [FeedRepository] 的增量
/// 逻辑，本类只负责遍历来源、隔离失败、记录结果和合并未读计数。
///
/// 全部来源都失败时同样返回逐来源结果，不抛异常：调用方需要这份报告才能保留
/// 已缓存内容并给出失败来源与重试入口；空时间线的失败态由调用方按
/// [FeedRefreshReport.isTotalFailure] 决定。来源实例按需创建并在加载结束后
/// 关闭：能力实例（分页 continuation、直播弹幕流等）只服务本次加载，不跨刷新
/// 持有。共享的 HTTP client 由来源包注入，关闭来源不会关闭它。
///
/// 来源是否可创建、订阅视频/文章是否可请求都由 [ConfiguredSourceAccess] 按
/// 用户配置决定：被禁用的来源不会创建实例，也不会被算作失败。
final class CrossSourceFeedLoader({
  required final ConfiguredSourceAccess sourceAccess,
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

    for (final definition in sourceAccess.definitions) {
      outcomes.add(await _refreshSource(definition.id));
    }

    final unreadCount = await _publishUnreadCount();
    final report = FeedRefreshReport(
      outcomes: List.unmodifiable(outcomes),
      unreadCount: unreadCount,
      completedAt: DateTime.now(),
    );
    await _recordSuccess(report);
    return report;
  }

  @override
  Future<FeedSourceRefreshOutcome> refreshSource(String sourceId) async {
    if (!sourceAccess.contains(sourceId)) {
      return FeedSourceRefreshOutcome(
        sourceId: sourceId,
        status: FeedSourceRefreshStatus.failed,
      );
    }
    final outcome = await _refreshSource(sourceId);
    await _publishUnreadCount();
    // 单来源重试成功同样要落盘：否则重启后「上次更新」会退回更早的值，
    // 与全量刷新写下的时间戳不一致。
    if (outcome.succeeded) {
      await _persistLastRefreshAt(DateTime.now());
    }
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
    await _persistLastRefreshAt(completedAt);
  }

  Future<void> _persistLastRefreshAt(DateTime completedAt) async {
    final written = await preferences.set(
      PreferencesKey.feedLastRefreshAt,
      completedAt.millisecondsSinceEpoch,
    );
    if (written case model.Error(:final error)) {
      _log.warning('Failed to persist the last feed refresh time', error);
    }
  }

  Future<FeedSourceRefreshOutcome> _refreshSource(String sourceId) async {
    ConfiguredSourceSession? session;
    try {
      final opened = sourceAccess.open(sourceId);
      if (opened is ConfiguredSourceUnavailable) {
        return FeedSourceRefreshOutcome(
          sourceId: sourceId,
          status: opened.reason == ConfiguredSourceUnavailableReason.disabled
              ? FeedSourceRefreshStatus.disabled
              : FeedSourceRefreshStatus.failed,
        );
      }
      // The loader owns this background-only instance and closes it once in
      // the finally below; route scopes never share it.
      session = (opened as ConfiguredSourceOpened).session;
      if (!session.declaresSubscriptionChannel) {
        return FeedSourceRefreshOutcome(
          sourceId: sourceId,
          status: FeedSourceRefreshStatus.unsupported,
        );
      }
      final videos = session.subscriptionVideos;
      final articles = session.subscriptionArticles;
      if (videos == null && articles == null) {
        return FeedSourceRefreshOutcome(
          sourceId: sourceId,
          status: FeedSourceRefreshStatus.disabled,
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
      // 部分频道/能力失败仍算这个来源刷新不完整：已落库内容有效，但要给
      // 用户一个重试入口，不能报成完全成功。
      if (result.failedChannelIds.isNotEmpty) {
        _log.warning('Some feed channels failed for $sourceId');
        return FeedSourceRefreshOutcome(
          sourceId: sourceId,
          status: FeedSourceRefreshStatus.partiallyFailed,
          newEntryCount: result.newEntryCount,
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
        await session?.close();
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
