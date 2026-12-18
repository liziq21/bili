import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';

import '../../database/app_database.dart';
import '../../domain/feed_refresh_report.dart';

/// 订阅动态里的一个频道分组
///
/// 分组身份是 `sourceId` + `channelId`：不同来源可以有相同的频道 id，
/// 只用 `channelId` 做键会把两个来源的频道合并成一组。
@immutable
final class const FeedChannelGroup({
  required final String sourceId,
  required final String channelId,
  required final String channelName,
  final String? thumbnailUrl,
  final List<FeedEntryEntity> entries = const [],
  final int unreadCount = 0,
}) extends Equatable {
  /// 分组的稳定键：展开状态与 widget key 都用它，避免跨来源 id 冲突。
  String get key => '$sourceId/$channelId';

  bool get hasUnread => unreadCount > 0;

  @override
  List<Object?> get props => [
    sourceId,
    channelId,
    channelName,
    thumbnailUrl,
    entries,
    unreadCount,
  ];
}

@immutable
final class const FeedState({
  final bool isLoading = true,
  final Object? error,
  final List<FeedChannelGroup> groups = const [],

  /// 当前筛选的来源；null 表示全来源时间线。
  final String? sourceFilter,

  /// 只看未读：列表只保留未读条目，已读条目与随之变空的分组一起隐藏。
  ///
  /// 只影响展示，不写库：关掉筛选后已读条目会原样回来。
  final bool unreadOnly = false,

  /// 当前来源范围内是否存过条目，不受 [unreadOnly] 影响。
  ///
  /// 用来区分「整个 Feed 为空」与「未读筛选下没有内容」两种空态，
  /// 也决定刷新时是否已经有缓存可展示。它来自数据库计数，与已加载页数无关。
  final bool hasEntries = false,

  /// 当前筛选下是否还有没加载的条目（分页）。
  final bool hasMoreEntries = false,

  /// 正在追加下一页。
  final bool isLoadingMore = false,

  /// 全来源未读总数，不受 [sourceFilter] 与 [unreadOnly] 影响。
  ///
  /// 应用栏角标与「全部标记为已读」的启用条件都用它：批量操作覆盖所有
  /// 来源，不能用被来源筛选收窄的 [unreadCount] 判断。
  final int totalUnreadCount = 0,

  /// 本地有内容的来源 id，供筛选入口使用；不受 [sourceFilter] 影响。
  final List<String> availableSourceIds = const [],

  /// 用户主动收起的频道（按 [FeedChannelGroup.key]）。默认全部展开：进来就能
  /// 看到新条目，收起是省空间的手段而不是默认态。
  final Set<String> collapsedChannelIds = const {},

  /// 是否有一轮全量刷新正在进行（不代表整页 loading）。
  final bool isRefreshing = false,

  /// 正在单独重试的来源，用于在失败行上显示进度而不是整页转圈。
  final Set<String> retryingSourceIds = const {},

  /// 最近一次全量刷新的逐来源结果；null 表示本次进程还没刷新过。
  final FeedRefreshReport? refreshReport,

  /// 上一次有来源成功更新的时刻（来自本地持久化），null 表示从未成功。
  final DateTime? lastRefreshAt,
}) extends Equatable {
  bool get hasError => error != null;

  bool get isEmpty => !isLoading && error == null && groups.isEmpty;

  int get unreadCount =>
      groups.fold(0, (sum, group) => sum + group.unreadCount);

  bool isExpanded(String groupKey) => !collapsedChannelIds.contains(groupKey);

  /// 需要用户处理的来源失败；没有失败或还没刷新过时为空。
  List<FeedSourceRefreshOutcome> get failedSources =>
      refreshReport?.failures ?? const [];

  FeedState copyWith({
    bool? isLoading,
    Object? error,
    bool clearError = false,
    List<FeedChannelGroup>? groups,
    String? sourceFilter,
    bool clearSourceFilter = false,
    List<String>? availableSourceIds,
    Set<String>? collapsedChannelIds,
    bool? unreadOnly,
    bool? hasEntries,
    bool? hasMoreEntries,
    bool? isLoadingMore,
    int? totalUnreadCount,
    bool? isRefreshing,
    Set<String>? retryingSourceIds,
    FeedRefreshReport? refreshReport,
    bool clearRefreshReport = false,
    DateTime? lastRefreshAt,
  }) => FeedState(
    isLoading: isLoading ?? this.isLoading,
    error: clearError ? null : (error ?? this.error),
    groups: groups ?? this.groups,
    sourceFilter: clearSourceFilter
        ? null
        : (sourceFilter ?? this.sourceFilter),
    availableSourceIds: availableSourceIds ?? this.availableSourceIds,
    collapsedChannelIds: collapsedChannelIds ?? this.collapsedChannelIds,
    unreadOnly: unreadOnly ?? this.unreadOnly,
    hasEntries: hasEntries ?? this.hasEntries,
    hasMoreEntries: hasMoreEntries ?? this.hasMoreEntries,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    totalUnreadCount: totalUnreadCount ?? this.totalUnreadCount,
    isRefreshing: isRefreshing ?? this.isRefreshing,
    retryingSourceIds: retryingSourceIds ?? this.retryingSourceIds,
    refreshReport: clearRefreshReport
        ? null
        : (refreshReport ?? this.refreshReport),
    lastRefreshAt: lastRefreshAt ?? this.lastRefreshAt,
  );

  @override
  List<Object?> get props => [
    isLoading,
    error,
    groups,
    sourceFilter,
    availableSourceIds,
    collapsedChannelIds,
    unreadOnly,
    hasEntries,
    hasMoreEntries,
    isLoadingMore,
    totalUnreadCount,
    isRefreshing,
    retryingSourceIds,
    refreshReport,
    lastRefreshAt,
  ];
}
