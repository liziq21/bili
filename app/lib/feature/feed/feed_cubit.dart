import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:logging/logging.dart';
import 'package:stream_transform/stream_transform.dart';

import '../../database/app_database.dart';
import '../../database/dao/feed_dao.dart';
import '../../database/dao/subscriptions_dao.dart';
import '../../domain/feed_load_manager.dart';

import 'feed_state.dart';

export 'feed_state.dart';

/// 订阅动态页的数据源：把已落库的 `feed_entry` 按「来源 + 频道」分组。
///
/// 默认读取所有来源的条目，不要求用户先选择一个来源；[sourceId] 只是初始
/// 筛选条件，页面可以在不改动订阅关系的前提下切换全来源/单来源。两个 Drift
/// 查询流合流后重算分组，因此新条目落库、标记已读、退订都会让页面自己更新。
class FeedCubit({
  required final FeedDao feedDao,
  required final SubscriptionsDao subscriptionsDao,
  final String? sourceId,
  final FeedLoadManager? feedLoadManager,
  final Future<void> Function()? refreshFeed,
}) extends Cubit<FeedState> {
  this
    : _feedDao = feedDao,
      _subscriptionsDao = subscriptionsDao,
      _sourceId = sourceId,
      _feedLoadManager = feedLoadManager,
      _refreshFeed = refreshFeed,
      super(FeedState(sourceFilter: sourceId)) {
    _watch();
    // 进入订阅动态页即拉一次增量：桌面端没有下拉手势入口，只靠启动时
    // 的一次拉取会让新关注频道的投稿一直空着。加载入口对并发触发去重，
    // 与启动加载撞在一起也不会重复请求。
    unawaited(refresh());
  }

  final FeedDao _feedDao;
  final SubscriptionsDao _subscriptionsDao;
  final String? _sourceId;
  final FeedLoadManager? _feedLoadManager;
  final Future<void> Function()? _refreshFeed;
  final _log = Logger('FeedCubit');

  // 订阅在 [close] 中取消，生命周期与 cubit 相同。
  // ignore: cancel_subscriptions
  StreamSubscription<void>? _subscription;
  bool _isClosing = false;
  bool _isRefreshing = false;
  bool _refreshFailed = false;

  List<FeedEntryEntity> _entries = const [];
  List<LocalSubscriptionEntity> _subscriptions = const [];

  /// 是否有可用的刷新入口。
  // 构造期就确定的只读能力，页面据此决定是否渲染刷新按钮。
  // ignore: prefer_void_public_cubit_methods
  bool get canRefresh =>
      _refreshFeed != null || (_feedLoadManager != null && _sourceId != null);

  /// 合流后重算分组，而不是各自增量维护：两个流谁先到都不影响结果。
  void _watch() {
    _subscription = _feedDao
        .watchEntries()
        .combineLatest(
          _subscriptionsDao.watchSubscriptions(),
          (entries, subscriptions) => (entries, subscriptions),
        )
        .listen(
          (snapshot) {
            _entries = snapshot.$1;
            _subscriptions = snapshot.$2;
            _emitGroups();
          },
          onError: (Object error, StackTrace stackTrace) {
            if (_isClosing || isClosed) return;
            _log.warning(
              'Failed to watch subscription feed',
              error,
              stackTrace,
            );
            emit(state.copyWith(isLoading: false, error: error));
          },
        );
  }

  void _emitGroups() {
    if (_isClosing || isClosed) return;

    // 订阅名按「来源 + 频道」索引：不同来源可以有相同的频道 id。
    final names = {
      for (final subscription in _subscriptions)
        '${subscription.sourceId}/${subscription.originalId}': subscription,
    };

    final availableSourceIds = {
      for (final entry in _entries) entry.sourceId,
    }.toList()..sort();

    final filter = state.sourceFilter;
    final unreadOnly = state.unreadOnly;
    final scoped = filter == null
        ? _entries
        : [
            for (final entry in _entries)
              if (entry.sourceId == filter) entry,
          ];
    final grouped = <String, List<FeedEntryEntity>>{};
    for (final entry in scoped) {
      if (unreadOnly && entry.isRead) continue;
      grouped
          .putIfAbsent('${entry.sourceId}/${entry.channelId}', () => [])
          .add(entry);
    }

    final groups = [
      for (final MapEntry(key: groupKey, value: channelEntries)
          in grouped.entries)
        FeedChannelGroup(
          sourceId: channelEntries.first.sourceId,
          channelId: channelEntries.first.channelId,
          channelName:
              names[groupKey]?.name ??
              channelEntries.first.creatorProfileName ??
              channelEntries.first.channelId,
          thumbnailUrl: names[groupKey]?.thumbnailUrl,
          entries: List.unmodifiable(channelEntries),
          unreadCount: channelEntries.where((e) => !e.isRead).length,
        ),
    ]..sort(_compareGroups);

    // 缓存判断用来源范围内的条目数，而不是过滤后的分组数：只看未读时
    // 全部读完也会得到空分组，那时刷新不该把页面换成整页 spinner 或错误页。
    final keepRefreshError = _refreshFailed && scoped.isEmpty;
    emit(
      state.copyWith(
        // 没有缓存时才显示整页 loading；已有缓存时直接展示缓存。
        isLoading: _isRefreshing && scoped.isEmpty,
        // 空 feed 的刷新失败要留在 state 里，不能被后续本地快照清掉。
        clearError: !keepRefreshError,
        groups: List.unmodifiable(groups),
        availableSourceIds: List.unmodifiable(availableSourceIds),
        hasEntries: scoped.isNotEmpty,
        totalUnreadCount: _entries.where((entry) => !entry.isRead).length,
      ),
    );
  }

  /// 跨来源默认按发布时间倒序；时间缺失的条目排在最后，再按来源与频道名
  /// 稳定排序，避免同一时间戳下顺序抖动。
  int _compareGroups(FeedChannelGroup a, FeedChannelGroup b) {
    final order = switch ((
      a.entries.first.publishedAt,
      b.entries.first.publishedAt,
    )) {
      (final DateTime aTime, final DateTime bTime) => bTime.compareTo(aTime),
      (final DateTime _, null) => -1,
      (null, final DateTime _) => 1,
      (null, null) => 0,
    };
    if (order != 0) return order;
    final bySource = a.sourceId.compareTo(b.sourceId);
    return bySource != 0 ? bySource : a.channelName.compareTo(b.channelName);
  }

  /// 切换来源筛选；null 表示回到全来源时间线。只改展示，不动订阅关系。
  void setSourceFilter(String? sourceId) {
    if (state.sourceFilter == sourceId) return;
    emit(
      state.copyWith(
        sourceFilter: sourceId,
        clearSourceFilter: sourceId == null,
      ),
    );
    _emitGroups();
  }

  /// 只看未读 / 显示全部。只改展示，不写库、不动已读状态。
  void setUnreadOnly({required bool unreadOnly}) {
    if (state.unreadOnly == unreadOnly) return;
    emit(state.copyWith(unreadOnly: unreadOnly));
    _emitGroups();
  }

  /// 拉取一次订阅增量。失败不回滚已展示的分组：本地条目仍然有效。
  ///
  /// 空 feed 的加载失败会写入 [FeedState.error]，让页面显示失败态而不是
  /// 误导性的「暂无更新」；已有缓存时只记日志，不把内容替换成错误页。
  Future<void> refresh() async {
    final refreshFeed = _refreshFeed;
    final manager = _feedLoadManager;
    final sourceId = _sourceId;
    if ((refreshFeed == null && (manager == null || sourceId == null)) ||
        _isRefreshing) {
      return;
    }
    _isRefreshing = true;
    _refreshFailed = false;
    if (!state.hasEntries) {
      emit(state.copyWith(isLoading: true, clearError: true));
    }
    try {
      if (refreshFeed != null) {
        await refreshFeed();
      } else {
        await manager!.load(sourceId: sourceId!);
      }
    } on Object catch (error, stackTrace) {
      _isRefreshing = false;
      _refreshFailed = true;
      _log.warning('Failed to refresh subscription feed', error, stackTrace);
      if (_isClosing || isClosed) return;
      // 没有缓存时失败才换成错误页；已有缓存（哪怕被未读筛选藏起来）时
      // 保留缓存，只记日志。
      if (!state.hasEntries) {
        emit(state.copyWith(isLoading: false, error: error));
      }
      return;
    }
    _isRefreshing = false;
    _refreshFailed = false;
    if (_isClosing || isClosed) return;
    if (state.isLoading || state.hasError) {
      emit(state.copyWith(isLoading: false, clearError: true));
    }
  }

  void toggleChannel(String groupKey) {
    final collapsed = {...state.collapsedChannelIds};
    if (!collapsed.remove(groupKey)) collapsed.add(groupKey);
    emit(state.copyWith(collapsedChannelIds: collapsed));
  }

  Future<void> markEntryRead(FeedEntryEntity entry) =>
      _feedDao.markAsRead(entry.sourceId, entry.channelId, entry.entryId);

  Future<void> markEntryUnread(FeedEntryEntity entry) =>
      _feedDao.markAsUnread(entry.sourceId, entry.channelId, entry.entryId);

  Future<void> markChannelRead(FeedChannelGroup group) =>
      _feedDao.markAllRead(group.sourceId, group.channelId);

  /// 全来源全部已读：统一 Feed 的批量操作覆盖所有来源。
  Future<void> markAllSourcesRead() => _feedDao.markAllEntriesRead();

  @override
  Future<void> close() async {
    _isClosing = true;
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
    return super.close();
  }
}
