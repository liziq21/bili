import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';

/// 单个 Feed 区块的加载状态
enum FeedStatus() {
  initial,
  loading,
  loadingMore,
  success,
  failure,
}

/// 主页单个 Feed 区块（视频流或直播流）的状态
@immutable
final class const FeedSectionState<T>({
  required final String id,
  required final String title,
  final FeedStatus status = FeedStatus.initial,
  final List<T> items = const [],
  final int pageKey = 0,
  final bool hasMore = false,
  final Object? error,

  /// 列表是否按名次排列（1 为最高），决定卡片是否显示名次而不是头像。
  final bool ranked = false,
}) extends Equatable {
  /// 首屏还没内容可展示：未开始加载（按需加载的未选中 tab）与正在加载
  /// 都按骨架屏处理，不能落到「没有更多了」的空列表分支。
  bool get isInitialLoading =>
      items.isEmpty &&
      (status == FeedStatus.loading || status == FeedStatus.initial);

  /// 刷新中：旧内容还在展示，此刻不能续页。
  bool get isReloading => status == FeedStatus.loading && items.isNotEmpty;

  /// 正在追加下一页
  bool get isLoadingMore => status == FeedStatus.loadingMore;

  /// 加载失败且无任何可展示数据
  bool get isFailure => status == FeedStatus.failure && items.isEmpty;

  /// 加载成功但结果为空
  bool get isEmpty => status == FeedStatus.success && items.isEmpty;

  FeedSectionState<T> copyWith({
    String? title,
    FeedStatus? status,
    List<T>? items,
    int? pageKey,
    bool? hasMore,
    Object? error,
    bool clearError = false,
  }) => FeedSectionState<T>(
    id: id,
    title: title ?? this.title,
    status: status ?? this.status,
    items: items ?? this.items,
    pageKey: pageKey ?? this.pageKey,
    hasMore: hasMore ?? this.hasMore,
    error: clearError ? null : (error ?? this.error),
    ranked: ranked,
  );

  @override
  List<Object?> get props => [
    id,
    title,
    status,
    items,
    pageKey,
    hasMore,
    error,
    ranked,
  ];
}
