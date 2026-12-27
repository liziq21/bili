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

  /// 经过本地内容过滤规则后的可见条目；来源原始的已加载条目保存在 [rawItems]。
  final List<T> items = const [],

  /// 来源原始已加载条目（未过滤）。为空表示调用方只提供了可见条目。
  ///
  /// 过滤后的 [items] 不是唯一缓存：规则变化时从这里重新计算可见结果。
  final List<T>? rawItems,

  /// 连续多少个来源页的可见结果为空（#1268）。
  ///
  /// 用于限制自动续页次数；到上限后由界面提供显式继续加载入口。
  final int consecutiveEmptyVisiblePages = 0,
  final int pageKey = 0,
  final bool hasMore = false,
  final Object? error,

  /// 列表是否按名次排列（1 为最高），决定卡片是否显示名次而不是头像。
  final bool ranked = false,
}) extends Equatable {
  /// 来源已加载的原始条目；旧调用方只给 [items] 时按可见条目处理。
  List<T> get allItems => rawItems ?? items;

  /// 已加载的原始条目中是否有内容（即不是来源本身为空）。
  bool get hasRawItems => allItems.isNotEmpty;

  /// 可见条目是否非空。
  bool get hasVisibleItems => items.isNotEmpty;

  /// 来源有内容，但全部被本地过滤规则隐藏。
  bool get isFilteredEmpty =>
      items.isEmpty && allItems.isNotEmpty && status == FeedStatus.success;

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
    List<T>? rawItems,
    int? consecutiveEmptyVisiblePages,
    int? pageKey,
    bool? hasMore,
    Object? error,
    bool clearError = false,
  }) => FeedSectionState<T>(
    id: id,
    title: title ?? this.title,
    status: status ?? this.status,
    items: items ?? this.items,
    rawItems: rawItems ?? this.rawItems,
    consecutiveEmptyVisiblePages:
        consecutiveEmptyVisiblePages ?? this.consecutiveEmptyVisiblePages,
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
    rawItems,
    consecutiveEmptyVisiblePages,
    pageKey,
    hasMore,
    error,
    ranked,
  ];
}
