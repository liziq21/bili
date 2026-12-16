import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';

import '../../database/app_database.dart';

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

  /// 本地有内容的来源 id，供筛选入口使用；不受 [sourceFilter] 影响。
  final List<String> availableSourceIds = const [],

  /// 用户主动收起的频道（按 [FeedChannelGroup.key]）。默认全部展开：进来就能
  /// 看到新条目，收起是省空间的手段而不是默认态。
  final Set<String> collapsedChannelIds = const {},
}) extends Equatable {
  bool get hasError => error != null;

  bool get isEmpty => !isLoading && error == null && groups.isEmpty;

  int get unreadCount =>
      groups.fold(0, (sum, group) => sum + group.unreadCount);

  bool isExpanded(String groupKey) => !collapsedChannelIds.contains(groupKey);

  FeedState copyWith({
    bool? isLoading,
    Object? error,
    bool clearError = false,
    List<FeedChannelGroup>? groups,
    String? sourceFilter,
    bool clearSourceFilter = false,
    List<String>? availableSourceIds,
    Set<String>? collapsedChannelIds,
  }) => FeedState(
    isLoading: isLoading ?? this.isLoading,
    error: clearError ? null : (error ?? this.error),
    groups: groups ?? this.groups,
    sourceFilter: clearSourceFilter
        ? null
        : (sourceFilter ?? this.sourceFilter),
    availableSourceIds: availableSourceIds ?? this.availableSourceIds,
    collapsedChannelIds: collapsedChannelIds ?? this.collapsedChannelIds,
  );

  @override
  List<Object?> get props => [
    isLoading,
    error,
    groups,
    sourceFilter,
    availableSourceIds,
    collapsedChannelIds,
  ];
}
