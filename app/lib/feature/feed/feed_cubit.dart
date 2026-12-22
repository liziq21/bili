import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:drift/drift.dart' show TableUpdate;
import 'package:logging/logging.dart';

import '../../database/app_database.dart';
import '../../database/dao/feed_dao.dart';
import '../../database/dao/subscriptions_dao.dart';
import '../../domain/feed_load_manager.dart';
import '../../domain/feed_refresh_report.dart';
import '../../domain/feed_refresh_trigger.dart';

import 'feed_state.dart';

export 'feed_state.dart';

/// 订阅动态页的数据源：把已落库的 `feed_entry` 按「来源 + 频道」分组。
///
/// 默认读取所有来源的条目，不要求用户先选择一个来源；[sourceId] 只是初始
/// 筛选条件，页面可以在不改动订阅关系的前提下切换全来源/单来源。读取按页
/// 进行，来源与未读筛选都下推到 SQL；表一变就重读当前页，因此新条目落库、
/// 标记已读、退订都会让页面自己更新。
class FeedCubit({
  required final FeedDao feedDao,
  required final SubscriptionsDao subscriptionsDao,
  final String? sourceId,
  final FeedLoadManager? feedLoadManager,

  /// 统一 Feed 的跨来源刷新入口：返回逐来源结果，供页面区分「有更新 /
  /// 无更新 / 部分失败」并单独重试失败来源。
  final FeedRefresher? refresher,

  /// 每页条目数：首屏只读一页，滚到底部再按页追加。
  ///
  /// 页面持有的条目数因此是 `pageSize × 已加载页数`，与表里存了多少历史无关
  /// （#1157）。`feed_entry` 不做保留期清理，历史会一直增长，读取必须有界。
  final int pageSize = 50,

  /// 当前时刻的来源，供自动刷新冷却判断。
  ///
  /// 注入而不是直接读 [DateTime.now]：5 分钟边界要能在测试里用可控时间稳定
  /// 验证，而不是真实等待。
  final DateTime Function() now = DateTime.now,
}) extends Cubit<FeedState> {
  this
    : _feedDao = feedDao,
      _subscriptionsDao = subscriptionsDao,
      _sourceId = sourceId,
      _feedLoadManager = feedLoadManager,
      _refresher = refresher,
      super(FeedState(sourceFilter: sourceId)) {
    _watch();
    unawaited(_readLastRefreshAt());
    // 进入订阅动态页即拉一次增量：桌面端没有下拉手势入口，只靠启动时
    // 的一次拉取会让新关注频道的投稿一直空着。初始化不受自动刷新冷却
    // 限制，但并发触发仍由 [refresh] 的在途合并去重。
    unawaited(refresh(trigger: FeedRefreshTrigger.initial));
  }

  /// 自动刷新的最小间隔：距上一次刷新完成不足该时长时，回到前台触发的
  /// 自动刷新会被跳过。用户主动刷新不受此限制。
  static const autoRefreshCooldown = Duration(minutes: 5);

  final FeedDao _feedDao;
  final SubscriptionsDao _subscriptionsDao;
  final String? _sourceId;
  final FeedLoadManager? _feedLoadManager;
  final FeedRefresher? _refresher;
  final _log = Logger('FeedCubit');

  bool _isClosing = false;
  bool _isRefreshing = false;
  bool _refreshFailed = false;
  Future<void>? _inFlightRefresh;

  /// 最近一次刷新完成的时刻，用于自动刷新冷却。
  ///
  /// 按「完成」而不是「开始」计时：失败或部分失败同样会刷新时间戳，避免
  /// 反复切前台时形成请求风暴。null 表示本次进程还没刷新过。
  DateTime? _lastRefreshCompletedAt;

  List<FeedEntryEntity> _entries = const [];
  List<LocalSubscriptionEntity> _subscriptions = const [];

  /// 当前已订阅的页数；[loadMore] 加一，筛选变化重置。
  int _loadedPages = 1;

  /// 表变更通知：条目的写入与已读状态变化都会触发重读。订阅在 [close] 中取消。
  // ignore: cancel_subscriptions
  StreamSubscription<Set<TableUpdate>>? _updates;

  /// 正在读库（重读窗口或追加一页）；期间到达的变更折叠成一轮补读。
  bool _reading = false;

  /// 读的过程中又有变更，需要再读一轮。
  bool _reloadAgain = false;

  /// 重读期间用户点了「加载更多」，等这轮读完再追加。
  bool _appendAgain = false;

  /// 当前筛选范围内是否还有未加载的条目。
  bool _hasMore = false;

  /// 来源范围内的条目数，来自数据库聚合：决定是否还有缓存可展示。
  int _entryCount = 0;

  /// 全来源未读总数，来自数据库聚合：应用栏角标与批量已读用它。
  int _unreadCount = 0;

  /// 按 `source/channel` 聚合的未读数，来自数据库聚合。
  Map<String, int> _channelUnreadCounts = const {};

  /// 是否有可用的刷新入口。
  // 构造期就确定的只读能力，页面据此决定是否渲染刷新按钮。
  // ignore: prefer_void_public_cubit_methods
  bool get canRefresh =>
      _refresher != null || (_feedLoadManager != null && _sourceId != null);

  /// 读取上次成功更新的时刻：持久化值在冷启动后仍要能显示。
  Future<void> _readLastRefreshAt() async {
    final refresher = _refresher;
    if (refresher == null) return;
    final lastSuccessAt = await refresher.lastSuccessAt();
    if (lastSuccessAt == null || isClosed || _isClosing) return;
    // 读取是异步的：这一轮刷新可能已经先完成并写入了更新的时间戳，持久化
    // 读到的旧值不能把它盖回去。
    final current = state.lastRefreshAt;
    if (current != null && !lastSuccessAt.isAfter(current)) return;
    emit(state.copyWith(lastRefreshAt: lastSuccessAt));
  }

  /// 订阅表变更，并读一次当前页。
  ///
  /// 页面、订阅关系与未读聚合都用一次性查询 + 表变更通知，而不是各自挂一条
  /// 查询流：多流合流时每个流独立失效，合流出来的状态会短暂自相矛盾（条目
  /// 已经到了、未读数还是上一轮），也让「换筛选」变成取消并重开多条 Drift
  /// 查询流。表变更通知是一条广播流，筛选变化只是重跑一次查询。
  void _watch() {
    _updates ??= _feedDao.watchTimelineChanges().listen(
      (_) => unawaited(_reload()),
      onError: _failWatch,
    );
    unawaited(_reload());
  }

  /// 读当前筛选与页数对应的数据，期间到达的变更合并成下一轮。
  ///
  /// 一次刷新会写很多行，逐条重读整页没有意义；这里用「进行中」标记把这一
  /// 轮里的重复通知折叠掉，只保证最后一次读的是最新状态。
  Future<void> _reload() async {
    if (_isClosing || isClosed) return;
    if (_reading) {
      _reloadAgain = true;
      return;
    }
    _reading = true;
    var loaded = false;
    try {
      do {
        _reloadAgain = false;
        final filter = state.sourceFilter;
        final unreadOnly = state.unreadOnly;
        final page = await _feedDao.getEntriesPage(
          sourceId: filter,
          unreadOnly: unreadOnly ? true : null,
          limit: pageSize * _loadedPages,
        );
        final subscriptions = await _subscriptionsDao.getSubscriptions();
        final unreadCount = await _feedDao.getUnreadCountForAllSources();
        final channelUnreadCounts = await _feedDao.getUnreadCountsByChannel();
        final entryCount = await _feedDao.getEntryCount(sourceId: filter);
        if (_isClosing || isClosed) return;
        // 读的过程中筛选又变了：这一轮的结果对应旧筛选，丢掉重读。
        if (filter != state.sourceFilter || unreadOnly != state.unreadOnly) {
          _reloadAgain = true;
          continue;
        }
        _entries = page.entries;
        _hasMore = page.hasMore;
        _subscriptions = subscriptions;
        _unreadCount = unreadCount;
        _channelUnreadCounts = channelUnreadCounts;
        _entryCount = entryCount;
        loaded = true;
      } while (_reloadAgain);
    } on Object catch (error, stackTrace) {
      _failWatch(error, stackTrace);
    } finally {
      _reading = false;
    }
    // 先释放「正在读」标记再通知状态：监听方（例如刚被放行的「加载更多」）
    // 看到新状态时不该再被自己的锁挡住。
    if (loaded) _emitGroups();
    _startPendingAppend();
  }

  void _failWatch(Object error, StackTrace stackTrace) {
    if (_isClosing || isClosed) return;
    _log.warning('Failed to read subscription feed', error, stackTrace);
    emit(state.copyWith(isLoading: false, error: error));
  }

  void _emitGroups() {
    if (_isClosing || isClosed) return;

    // 订阅名按「来源 + 频道」索引：不同来源可以有相同的频道 id。
    final names = {
      for (final subscription in _subscriptions)
        '${subscription.sourceId}/${subscription.originalId}': subscription,
    };

    // 来源筛选入口只来自订阅关系，不从已加载的条目推导（#1157 维护者决策 5）：
    // 从窗口推导会让「条目还没读出来」的来源从菜单里消失。当前筛选始终保留，
    // 否则选中后退订该来源时菜单会失去自己正在展示的那一项。
    final availableSourceIds = {
      for (final subscription in _subscriptions) subscription.sourceId,
      ?state.sourceFilter,
    }.toList()..sort();

    final grouped = <String, List<FeedEntryEntity>>{};
    for (final entry in _entries) {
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
          // 频道未读来自数据库聚合，与本页加载了多少条无关：按已加载条目
          // 求和会让同一个频道在「加载更多」前后显示不同的数字。
          unreadCount: _channelUnreadCounts[groupKey] ?? 0,
        ),
    ]..sort(_compareGroups);

    // 缓存判断用来源范围内是否存过条目，而不是当前页有几条：只看未读时全部
    // 读完也会得到空分组，那时刷新不该把页面换成整页 spinner 或错误页。
    final hasCache = _entryCount > 0;
    final keepRefreshError = _refreshFailed && !hasCache;
    emit(
      state.copyWith(
        // 没有缓存时才显示整页 loading；已有缓存时直接展示缓存。
        isLoading: _isRefreshing && !hasCache,
        // 空 feed 的刷新失败要留在 state 里，不能被后续本地快照清掉。
        clearError: !keepRefreshError,
        groups: List.unmodifiable(groups),
        availableSourceIds: List.unmodifiable(availableSourceIds),
        hasEntries: _entryCount > 0,
        hasMoreEntries: _hasMore,
        isLoadingMore: false,
        totalUnreadCount: _unreadCount,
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
  ///
  /// 筛选下推到 SQL，所以这里要重建查询流并从第一页重新读，而不是在当前
  /// 已加载的条目里过滤——后者会把「还没加载到」的条目当成不存在。
  void setSourceFilter(String? sourceId) {
    if (state.sourceFilter == sourceId) return;
    emit(
      state.copyWith(
        sourceFilter: sourceId,
        clearSourceFilter: sourceId == null,
      ),
    );
    _restartQuery();
  }

  /// 只看未读 / 显示全部。只改展示，不写库、不动已读状态。
  void setUnreadOnly({required bool unreadOnly}) {
    if (state.unreadOnly == unreadOnly) return;
    emit(state.copyWith(unreadOnly: unreadOnly));
    _restartQuery();
  }

  /// 追加一页：用 keyset 游标从已加载的最后一行之后继续读。
  ///
  /// 不用「扩大窗口重读」：翻页期间新写入的条目会插在已加载区之前，重读窗口会
  /// 让已展示的行整体后移；游标只依赖排序键，跨页不重不漏。
  void loadMore() {
    if (!_hasMore || state.isLoadingMore) return;
    emit(state.copyWith(isLoadingMore: true));
    if (_reading) {
      // 正在重读窗口：等它结束后再追加，按钮已经显示加载中。
      _appendAgain = true;
      return;
    }
    unawaited(_appendPage());
  }

  Future<void> _appendPage() async {
    final filter = state.sourceFilter;
    final unreadOnly = state.unreadOnly;
    final cursor = _entries.isEmpty
        ? null
        : FeedCursor(_entries.last.publishedAt, _entries.last.internalId);
    _reading = true;
    var appended = false;
    try {
      final page = await _feedDao.getEntriesPage(
        sourceId: filter,
        unreadOnly: unreadOnly ? true : null,
        after: cursor,
        limit: pageSize,
      );
      // 读的过程中筛选变了：这一页属于旧筛选，丢掉，交给重读。
      if (filter == state.sourceFilter && unreadOnly == state.unreadOnly) {
        _loadedPages++;
        _entries = [..._entries, ...page.entries];
        _hasMore = page.hasMore;
        appended = true;
      }
    } on Object catch (error, stackTrace) {
      _failWatch(error, stackTrace);
    } finally {
      _reading = false;
    }
    if (_isClosing || isClosed) return;
    if (appended) {
      _emitGroups();
    } else {
      emit(state.copyWith(isLoadingMore: false));
    }
    // 追加期间到达的筛选变化或表变更：这一页可能已经过时，补一轮重读。
    if (_reloadAgain) {
      _reloadAgain = false;
      unawaited(_reload());
      return;
    }
    _startPendingAppend();
  }

  /// 追加请求在重读期间被挂起时，等重读结束后补上。
  void _startPendingAppend() {
    if (!_appendAgain) return;
    _appendAgain = false;
    if (!_hasMore || _isClosing || isClosed) {
      emit(state.copyWith(isLoadingMore: false));
      return;
    }
    unawaited(_appendPage());
  }

  /// 筛选变化后回到第一页并重建查询流。
  void _restartQuery() {
    _loadedPages = 1;
    _watch();
  }

  /// 拉取一次订阅增量。失败不回滚已展示的分组：本地条目仍然有效。
  ///
  /// 空 feed 的加载失败会写入 [FeedState.error]，让页面显示失败态而不是
  /// 误导性的「暂无更新」；已有缓存时只记日志，不把内容替换成错误页。
  /// 并发触发复用同一个进行中的刷新，不会打出两轮请求。
  ///
  /// [trigger] 决定这次请求是否需要过冷却：只有 [FeedRefreshTrigger.appResumed]
  /// 会被跳过；初始化与用户主动刷新始终发出请求。默认值是手动触发，避免
  /// 忘记传参时把用户的刷新请求静默丢掉。
  Future<void> refresh({
    FeedRefreshTrigger trigger = FeedRefreshTrigger.manual,
  }) {
    final existing = _inFlightRefresh;
    if (existing != null) return existing;
    if (!canRefresh) return Future<void>.value();
    if (trigger == FeedRefreshTrigger.appResumed && _autoRefreshCoolingDown) {
      return Future<void>.value();
    }
    final future = _refresh();
    _inFlightRefresh = future;
    return future.whenComplete(() => _inFlightRefresh = null);
  }

  /// 距上次刷新完成是否还不足 [autoRefreshCooldown]。
  bool get _autoRefreshCoolingDown {
    final completedAt = _lastRefreshCompletedAt;
    if (completedAt == null) return false;
    return now().difference(completedAt) < autoRefreshCooldown;
  }

  Future<void> _refresh() async {
    final refresher = _refresher;
    final manager = _feedLoadManager;
    final sourceId = _sourceId;
    _isRefreshing = true;
    _refreshFailed = false;
    // 上一轮的结果在刷新开始时清掉：让「3 个来源失败」的横幅不会停在一个
    // 正在重试的旧结果上。
    emit(
      state.copyWith(
        isLoading: !state.hasEntries,
        clearError: true,
        isRefreshing: true,
        clearRefreshReport: true,
      ),
    );
    try {
      if (refresher != null) {
        final report = await refresher.refreshAll();
        if (_isClosing || isClosed) return;
        _isRefreshing = false;
        _refreshFailed = report.hasFailures;
        // 全部来源失败且本地没有缓存时，空时间线必须显示失败态，而不是
        // 「暂无更新」。有缓存时保留内容：逐来源结果会给出失败来源和重试入口。
        final totalFailure = _isTotalFailure(report);
        emit(
          state.copyWith(
            isLoading: false,
            clearError: !totalFailure,
            error: totalFailure ? StateError('All feed sources failed') : null,
            isRefreshing: false,
            refreshReport: report,
            // 与 CrossSourceFeedLoader._recordSuccess 及 retrySource 保持一致：
            // 只有至少一个来源真正发出请求并成功时才推进「上次更新」时间，
            // 否则无订阅/不支持的来源也会让内存态误报刚更新过。
            lastRefreshAt: report.refreshedSourceCount > 0
                ? (report.completedAt ?? state.lastRefreshAt)
                : state.lastRefreshAt,
          ),
        );
        return;
      }
      await manager!.load(sourceId: sourceId!);
    } on Object catch (error, stackTrace) {
      _isRefreshing = false;
      _refreshFailed = true;
      _log.warning('Failed to refresh subscription feed', error, stackTrace);
      if (_isClosing || isClosed) return;
      // 没有缓存时失败才换成错误页；已有缓存（哪怕被未读筛选藏起来）时
      // 保留缓存，只记日志。
      emit(
        state.copyWith(
          isLoading: false,
          isRefreshing: false,
          error: state.hasEntries ? null : error,
          clearError: state.hasEntries,
        ),
      );
      return;
    } finally {
      _lastRefreshCompletedAt = now();
    }
    _isRefreshing = false;
    _refreshFailed = false;
    if (_isClosing || isClosed) return;
    emit(
      state.copyWith(isLoading: false, isRefreshing: false, clearError: true),
    );
  }

  /// 单独重试一个刷新失败的来源。
  ///
  /// 只替换该来源在报告里的结果，其余来源仍是上一轮全量的结果：把一次重试
  /// 说成「全部刚更新」会掩盖还没恢复的来源。
  Future<void> retrySource(String sourceId) async {
    final refresher = _refresher;
    if (refresher == null || _isClosing || isClosed) return;
    if (state.retryingSourceIds.contains(sourceId)) return;
    emit(
      state.copyWith(retryingSourceIds: {...state.retryingSourceIds, sourceId}),
    );
    FeedSourceRefreshOutcome? outcome;
    try {
      outcome = await refresher.refreshSource(sourceId);
    } on Object catch (error, stackTrace) {
      _log.warning('Failed to retry feed source $sourceId', error, stackTrace);
      outcome = FeedSourceRefreshOutcome(
        sourceId: sourceId,
        status: FeedSourceRefreshStatus.failed,
      );
    }
    if (_isClosing || isClosed) return;
    final retrying = {...state.retryingSourceIds}..remove(sourceId);
    final next = state.refreshReport?.replace(outcome);
    if (next != null) _refreshFailed = next.hasFailures;
    // 重试成功后必须按替换后的报告重算失败态：否则全失败时写入的 error 会
    // 留在 state 里，页面停在失败态（重试可能没有新条目，不会触发 _emitGroups）。
    final totalFailure = _isTotalFailure(next);
    emit(
      state.copyWith(
        retryingSourceIds: retrying,
        refreshReport: next,
        clearError: next != null && !totalFailure,
        error: totalFailure
            ? (state.error ?? StateError('All feed sources failed'))
            : null,
        // 只有真的发出并成功的请求才算一次更新：没有订阅或来源不支持都
        // 没拉到东西，失败也不动时间戳。部分失败仍算更新过一部分内容。
        lastRefreshAt: outcome.succeeded ? DateTime.now() : state.lastRefreshAt,
      ),
    );
  }

  /// 本轮报告是否意味着「全部来源失败且没有缓存」，此时空时间线要显示失败页。
  bool _isTotalFailure(FeedRefreshReport? report) =>
      report != null && report.isTotalFailure && !state.hasEntries;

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
    final updates = _updates;
    _updates = null;
    await updates?.cancel();
    return super.close();
  }
}
