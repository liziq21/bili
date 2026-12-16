import 'dart:async';

import 'package:logging/logging.dart';
import 'package:model/model.dart';

import '../data/repository/feed_repository.dart';
import '../datastore/preferences_data_source.dart';
import 'feed_update_notifier.dart';

/// 跨 [FeedLoadManager] 实例协调同一数据源的进行中加载。
///
/// 首页与订阅动态分支各自持有一个 manager；没有协调器时，两处同时进入会各跑
/// 一轮增量，后失败的一轮回滚还会删掉另一轮已写入的条目。协调器只保存进行中
/// 的 Future，不持有仓库或数据源，避免把某个作用域的生命周期拖长。
final class FeedLoadCoordinator() {
  final _inFlight = <String, Future<FeedLoadResult>>{};

  Future<FeedLoadResult> run(
    String sourceId,
    Future<FeedLoadResult> Function() load,
  ) {
    final existing = _inFlight[sourceId];
    if (existing != null) return existing;

    final future = load();
    _inFlight[sourceId] = future;
    return future.whenComplete(() {
      if (identical(_inFlight[sourceId], future)) {
        _inFlight.remove(sourceId);
      }
    });
  }
}

/// 订阅 Feed 的触发式加载入口。
///
/// 触发点是应用启动、订阅动态页进入或重新可见、以及用户主动刷新，不引入
/// 定时后台任务。加载本身只追加新条目（[FeedRepository] 负责判定），通知
/// 是否发出交给 [FeedUpdateNotifier]，本类不碰平台细节。
class FeedLoadManager({
  required final FeedRepository _repository,
  required final FeedUpdateNotifier _notifier,
  required final PreferencesDataSource _preferences,
  final FeedLoadCoordinator? _coordinator,
}) {
  final _log = Logger('FeedLoadManager');

  /// 进行中的加载。重复触发复用同一个 Future，避免并发重复拉取。
  Future<FeedLoadResult>? _inFlight;

  /// 加载 [sourceId] 下的订阅增量，必要时发更新通知。
  ///
  /// 通知与通知写入失败都不影响返回的加载结果：用户至少要看到新条目。
  Future<FeedLoadResult> load({required String sourceId}) {
    final coordinator = _coordinator;
    if (coordinator != null) {
      return coordinator.run(sourceId, () => _load(sourceId));
    }

    final existing = _inFlight;
    if (existing != null) return existing;

    final future = _load(sourceId);
    _inFlight = future;
    return future.whenComplete(() => _inFlight = null);
  }

  Future<FeedLoadResult> _load(String sourceId) async {
    final result = await _repository.loadIncremental(sourceId: sourceId);
    if (result.newEntryCount > 0) {
      _log.info('Loaded ${result.newEntryCount} new feed entries');
    }
    // 通知基线是全来源共用的：单来源加载也写入全来源未读总数，否则交替
    // 刷新时会把基线拉低，重复提醒旧投稿。
    await _notifyIfNeeded(result.totalUnreadCount);
    return result;
  }

  Future<void> _notifyIfNeeded(int unreadCount) => notifyFeedUnreadCount(
    notifier: _notifier,
    preferences: _preferences,
    unreadCount: unreadCount,
    onError: (error) => _log.warning('Feed update notification failed', error),
  );
}

/// 按阈值发一次订阅更新通知，并把已通知基线维护在偏好里。
///
/// 单来源加载与跨来源统一加载共用：统一加载用全来源未读总数调用一次，
/// 不按来源各发一次。
Future<void> notifyFeedUnreadCount({
  required FeedUpdateNotifier notifier,
  required PreferencesDataSource preferences,
  required int unreadCount,
  void Function(Object error)? onError,
}) async {
  final threshold = await _readInt(
    preferences,
    PreferencesKey.feedUpdateNotificationThreshold,
  );
  final lastCount = await _readInt(
    preferences,
    PreferencesKey.feedUpdateNotificationLastCount,
  );
  final notified = await notifier.notifyIfThresholdReached(
    currentCount: unreadCount,
    threshold: threshold,
    lastNotifiedCount: lastCount,
  );
  final baseline = switch (notified) {
    Success(:final success) => success,
    Error(:final error) => () {
      onError?.call(error);
      return lastCount;
    }(),
  };
  // 未读数回落到已通知基线以下（用户读过或退订）时同步下调基线，
  // 否则之后的增长永远够不到阈值，再也不会提醒。
  if (unreadCount < baseline) {
    await preferences.set(
      PreferencesKey.feedUpdateNotificationLastCount,
      unreadCount,
    );
  }
}

Future<int> _readInt(
  PreferencesDataSource preferences,
  PreferencesKey<int> key,
) async {
  final result = await preferences.get(key);
  return switch (result) {
    Success(:final success) => success,
    Error() => key.defaultValue,
  };
}
