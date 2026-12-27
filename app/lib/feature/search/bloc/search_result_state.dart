part of 'search_result_bloc.dart';

const Object _unset = Object();
const Object _unsetIdentity = Object();

final class const SearchResultState<T>({
  required final String sourceId,
  required final SearchKind searchKind,
  required final String query,
  final List<FilterGroup> filters = const [],
  final List<SortOption> sortOption = const [],
  final SortOption? currentSort,
  required final PagingState<int, T> pagingState,

  /// 现有 `pages` 实际所属的查询。只有新查询首屏成功后才更新，因此「当前
  /// 选择变了但结果还没回来」是可以表达的状态，而不是把旧结果冒充成新查询
  /// 的结果。
  final SearchQueryIdentity? displayedQueryIdentity,

  /// 首屏请求仍在替换现有结果，或这次首屏刷新失败后等待重试。
  ///
  /// 不能由 [displayedQueryIdentity] 与 [desiredQueryIdentity] 推导：条件切回
  /// 已显示的查询时两者会重新相等，但那次刷新（以及失败后的重试）依然要重查
  /// 第 1 页。请求意图是事件事实，必须显式保存在状态里。
  final bool pendingRefresh = false,

  /// Local content filter rules currently applied to the raw pages (#1268).
  final ContentFilterRules contentFilterRules = ContentFilterRules.empty,

  /// Number of consecutive source pages whose visible result was empty.
  final int consecutiveEmptyVisiblePages = 0,
}) extends Equatable {
  /// Raw deduped pages with hidden items removed for display.
  List<List<T>> get visiblePages => [
    for (final page in pagingState.pages)
      contentFilterRules.filter(page, _itemTitle),
  ];

  /// Whether any raw item has been loaded from the source.
  bool get hasRawItems => pagingState.pages.any((page) => page.isNotEmpty);

  /// Whether any visible item remains after applying the current rules.
  bool get hasVisibleItems => visiblePages.any((page) => page.isNotEmpty);

  /// Whether the source returned items but every one is hidden by the rules.
  bool get isFilteredEmpty => hasRawItems && !hasVisibleItems;

  /// Paging state projected to visible items while keeping the raw paging
  /// flags (loading, error, hasNextPage) and page keys intact.
  PagingState<int, T> get visiblePagingState =>
      pagingState.copyWith(pages: visiblePages);

  /// Whether the bloc should automatically request the next source page.
  bool get shouldAutoContinueEmptyPage =>
      pagingState.error == null &&
      pagingState.hasNextPage &&
      !pendingRefresh &&
      !pagingState.isLoading &&
      !hasVisibleItems &&
      consecutiveEmptyVisiblePages < kMaxConsecutiveEmptyPages;

  /// 用户当前选择，也是下一次请求的目标。
  SearchQueryIdentity get desiredQueryIdentity =>
      SearchQueryIdentity.fromSelection(
        sourceId: sourceId,
        searchKind: searchKind,
        query: query,
        sortOption: currentSort,
        filters: filters,
      );

  /// 现有 pages 不能代表最新一次首屏请求：可能属于旧查询，也可能是同一查询
  /// 上一次刷新的结果。可以继续显示，但必须让用户知道它们不是最终结果。
  bool get isShowingStaleResults =>
      pagingState.pages.isNotEmpty && pendingRefresh;

  /// 首屏刷新（含失败后的重试）固定回第一页：即使首屏请求失败，重试也必须
  /// 重跑第 1 页，而不是沿着旧结果翻到下一页。
  SearchQuery get searchQuery => .new(
    query: query,
    sortOption: currentSort,
    filters: filters,
    pageKey: pendingRefresh ? 1 : pagingState.nextIntPageKey,
  );

  SearchResultState<T> toLoading() {
    return copyWith(pagingState: pagingState.copyWith(isLoading: true));
  }

  SearchResultState<T> updatePagingStete(
    PagingState<int, T> Function(PagingState<int, T>) update,
  ) {
    return copyWith(pagingState: update(pagingState));
  }

  SearchResultState<T> toResult(PagingState<int, T> newPagingState) {
    return copyWith(pagingState: newPagingState);
  }

  @override
  List<Object?> get props => [
    sourceId,
    searchKind,
    query,
    filters,
    sortOption,
    currentSort,
    pagingState,
    displayedQueryIdentity,
    pendingRefresh,
    contentFilterRules,
    consecutiveEmptyVisiblePages,
  ];

  SearchResultState<T> copyWith({
    String? query,
    List<FilterGroup>? filters,
    List<SortOption>? sortOption,
    Object? currentSort = _unset,
    PagingState<int, T>? pagingState,
    Object? displayedQueryIdentity = _unsetIdentity,
    bool? pendingRefresh,
    ContentFilterRules? contentFilterRules,
    int? consecutiveEmptyVisiblePages,
  }) => SearchResultState<T>(
    sourceId: sourceId,
    searchKind: searchKind,
    query: query ?? this.query,
    filters: filters ?? this.filters,
    sortOption: sortOption ?? this.sortOption,
    currentSort: identical(currentSort, _unset)
        ? this.currentSort
        : currentSort as SortOption?,
    pagingState: pagingState ?? this.pagingState,
    displayedQueryIdentity: identical(displayedQueryIdentity, _unsetIdentity)
        ? this.displayedQueryIdentity
        : displayedQueryIdentity as SearchQueryIdentity?,
    pendingRefresh: pendingRefresh ?? this.pendingRefresh,
    contentFilterRules: contentFilterRules ?? this.contentFilterRules,
    consecutiveEmptyVisiblePages:
        consecutiveEmptyVisiblePages ?? this.consecutiveEmptyVisiblePages,
  );
}
