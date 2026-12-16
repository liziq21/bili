import 'package:data/data.dart';
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';

import '../data/repository/feed_repository.dart';
import '../database/dao/feed_dao.dart';
import '../database/dao/subscriptions_dao.dart';
import '../datastore/preferences_data_source.dart';
import '../domain/feed_load_manager.dart';
import '../domain/feed_update_notifier.dart';
import 'media_sources_provider.dart';

/// 一次全来源前台刷新的汇总。
@immutable
final class const CrossSourceFeedLoadResult({
  final int newEntryCount = 0,
  final List<String> loadedSourceIds = const [],
  final List<String> failedSourceIds = const [],
  final int unreadCount = 0,
}) {
  bool get hasFailures => failedSourceIds.isNotEmpty;
}

/// 逐个已注册来源加载订阅增量。
///
/// 来源之间独立执行：一个来源抛错只记入
/// [CrossSourceFeedLoadResult.failedSourceIds]，不阻塞其他来源，也不清空本地
/// 已有条目。拉取复用 [FeedRepository] 的增量逻辑，本类只负责遍历来源、
/// 隔离失败和合并未读计数。所有来源都失败时把第一个错误抛给调用方，让空
/// 时间线显示失败而不是「暂无更新」。来源实例按需创建并在加载结束后关闭：
/// 能力实例（分页 continuation、直播弹幕流等）只服务本次加载，不跨刷新持有。
/// 共享的 HTTP client 由来源包注入，关闭来源不会关闭它。
final class CrossSourceFeedLoader({
  required final MediaSourceCatalog catalog,
  required final FeedDao feedDao,
  required final SubscriptionsDao subscriptionsDao,
  required final FeedUpdateNotifier notifier,
  required final PreferencesDataSource preferences,
  final FeedLoadCoordinator? coordinator,
}) {
  final _log = Logger('CrossSourceFeedLoader');

  Future<CrossSourceFeedLoadResult> loadAll() async {
    var newEntryCount = 0;
    final loaded = <String>[];
    final failed = <String>[];
    var attemptedChannels = 0;
    var succeededChannels = 0;
    Object? firstError;
    StackTrace? firstStackTrace;

    for (final definition in catalog.definitions) {
      MediaSource? source;
      try {
        source = definition.create();
        final channel = source.capabilities.channel;
        final videos = channel.videos;
        final articles = channel.articles;
        if (videos == null && articles == null) continue;

        final repository = FeedRepository(
          feedDao: feedDao,
          subscriptionsDao: subscriptionsDao,
          videoDataSource: videos,
          articleDataSource: articles,
        );
        Future<FeedLoadResult> load() =>
            repository.loadIncremental(sourceId: definition.id);
        final coordinator = this.coordinator;
        final result = await (coordinator == null
            ? load()
            : coordinator.run(definition.id, load));
        newEntryCount += result.newEntryCount;
        attemptedChannels += result.attemptedChannelCount;
        succeededChannels += result.succeededChannelCount;
        // 仓库把频道级失败收进 failedChannelIds 正常返回；只有所有频道都
        // 没成功时才算这个来源失败，没有订阅的来源不算失败。
        final allChannelsFailed =
            result.attemptedChannelCount > 0 &&
            result.succeededChannelCount == 0;
        if (allChannelsFailed) {
          firstError ??= StateError(
            'All feed channels failed for ${definition.id}',
          );
          firstStackTrace ??= StackTrace.current;
          failed.add(definition.id);
        } else {
          loaded.add(definition.id);
        }
      } on Object catch (error, stackTrace) {
        firstError ??= error;
        firstStackTrace ??= stackTrace;
        _log.warning(
          'Failed to load feed for ${definition.id}',
          error,
          stackTrace,
        );
        failed.add(definition.id);
      } finally {
        try {
          await source?.close();
        } on Object catch (error, stackTrace) {
          _log.warning(
            'Failed to close source ${definition.id}',
            error,
            stackTrace,
          );
        }
      }
    }

    final unreadCount = await feedDao.getUnreadCountForAllSources();
    await notifyFeedUnreadCount(
      notifier: notifier,
      preferences: preferences,
      unreadCount: unreadCount,
      onError: (error) =>
          _log.warning('Feed update notification failed', error),
    );

    // 无订阅的来源会正常「加载成功」，不能用它掩盖别的来源全部失败。
    final allAttemptedChannelsFailed =
        attemptedChannels > 0 && succeededChannels == 0;
    if (allAttemptedChannelsFailed || (loaded.isEmpty && failed.isNotEmpty)) {
      Error.throwWithStackTrace(firstError!, firstStackTrace!);
    }

    return CrossSourceFeedLoadResult(
      newEntryCount: newEntryCount,
      loadedSourceIds: List.unmodifiable(loaded),
      failedSourceIds: List.unmodifiable(failed),
      unreadCount: unreadCount,
    );
  }
}
