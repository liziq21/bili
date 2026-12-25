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
}) extends Equatable {
  /// 用户当前选择，也是下一次请求的目标。
  SearchQueryIdentity get desiredQueryIdentity =>
      SearchQueryIdentity.fromSelection(
        sourceId: sourceId,
        searchKind: searchKind,
        query: query,
        sortOption: currentSort,
        filters: filters,
      );

  /// 首屏刷新是否还没提交：现有 pages 属于另一个查询。
  ///
  /// 首次加载成功前 [displayedQueryIdentity] 为空，那时没有旧结果，也就没有
  /// 刷新语义。该值同时固定页码从第 1 页开始（见 [searchQuery]），所以刷新
  /// 失败后的重试会重跑首屏，而不是接着旧结果翻页。
  ///
  /// 它表达的是「展示态」，不是「本次请求是不是刷新」：条件切回已显示的查询
  /// 时它会重新变 false，所以条件变化触发的刷新由 Bloc 显式要求第 1 页。
  bool get pendingRefresh {
    final displayed = displayedQueryIdentity;
    return displayed != null && displayed != desiredQueryIdentity;
  }

  /// 正在展示的 pages 属于旧查询：可以继续显示，但必须让用户知道它们不是
  /// 当前选择的结果。
  bool get isShowingStaleResults =>
      pagingState.pages.isNotEmpty && pendingRefresh;

  /// 待刷新时固定回第一页：排序/筛选变化后即使首屏请求失败，重试也必须重跑
  /// 第 1 页，而不是沿着旧结果翻到下一页。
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
  ];

  SearchResultState<T> copyWith({
    String? query,
    List<FilterGroup>? filters,
    List<SortOption>? sortOption,
    Object? currentSort = _unset,
    PagingState<int, T>? pagingState,
    Object? displayedQueryIdentity = _unsetIdentity,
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
  );
}
