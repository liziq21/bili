import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:data/data.dart';
// ignore: depend_on_referenced_packages
import 'package:equatable/equatable.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:logging/logging.dart';
import 'package:model/model.dart';

import '../../../data/repository/search_contents_repository.dart';
import '../../../domain/content_filter_rules.dart';
import '../../../domain/content_filter_rules_repository.dart';
import '../../../domain/paged_request.dart';
import '../../../domain/search_query_identity.dart';

part 'search_result_event.dart';
part 'search_result_state.dart';

class SearchResultBloc<T>({
  required final SearchContentsRepository<T> searchContentsRepository,
  required final String query,
  required final String sourceId,
  required final SearchKind searchKind,

  /// Unified local content filter entry; null keeps filtering disabled.
  final ContentFilterRulesRepository? contentFilterRulesRepository,
}) extends Bloc<SearchResultEvent, SearchResultState<T>> {
  this
    : super(
        SearchResultState(
          sourceId: sourceId,
          searchKind: searchKind,
          query: query,
          filters: searchContentsRepository.filters,
          sortOption: searchContentsRepository.sortOptions,
          currentSort: searchContentsRepository.sortOptions.isEmpty
              ? null
              : searchContentsRepository.sortOptions.first,
          pagingState: .new(),
        ),
      ) {
    // 请求全部由一个驱动循环串行发出：排序/筛选事件不直接查数据，只登记
    // 最新的选择，由循环在空闲时取最新值发一次请求。这样既不会和在途请求
    // 叠在同一个风控窗口里，也会把期间多次改动合并成一次请求。
    on<ApplySearchOptions>(_onApplySearchOptions);
    on<FetchNextPage>(_onFetchNextPage);
    on<ContentFilterRulesChanged>(_onContentFilterRulesChanged);

    _filterSubscription = contentFilterRulesRepository?.watch().listen(
      (rules) => add(ContentFilterRulesChanged(rules)),
    );
  }

  // 仓库筛选/排序元数据是构造期已知的只读配置，供页面首次构建选项；
  // 放进 state 只会让每个实例复制一份相同常量。
  // ignore: avoid_public_bloc_methods
  List<FilterGroup> get defaultFilters => searchContentsRepository.filters;

  final _log = Logger('SearchResultBloc');

  // ignore: avoid_public_bloc_methods
  List<SortOption> get defaultSortOptions =>
      searchContentsRepository.sortOptions;

  /// 最新的期望选择。多次改动在同一个请求期间到达时，只保留最后一次。
  List<FilterGroup>? _desiredFilters;
  SortOption? _desiredSort;
  bool _refreshRequested = false;
  bool _nextPageRequested = false;
  bool _autoContinueRequested = false;
  StreamSubscription<ContentFilterRules>? _filterSubscription;

  /// 同一时刻只有一个驱动循环，所有请求都由它串行发出。
  bool _pumping = false;

  /// 请求世代：新条件到达就作废在途请求，旧响应不得写进新条件的状态。
  final RequestGeneration _generation = RequestGeneration();

  Future<void> _onApplySearchOptions(
    ApplySearchOptions event,
    Emitter<SearchResultState<T>> emit,
  ) async {
    final filters = List<FilterGroup>.unmodifiable(event.filters);
    // 用与状态相同的身份定义判断「选择没变」：筛选顺序、空分组和多余空白都
    // 不构成新查询，不必为它们重发请求。
    final selectionChanged =
        SearchQueryIdentity.fromSelection(
          sourceId: state.sourceId,
          searchKind: state.searchKind,
          query: state.query,
          sortOption: event.sortOption,
          filters: filters,
        ) !=
        state.desiredQueryIdentity;
    if (!state.pendingRefresh && !selectionChanged) {
      return;
    }

    _desiredFilters = filters;
    _desiredSort = event.sortOption;
    _refreshRequested = true;
    // 在途请求手里的结果属于旧条件，回来时不能再写状态。
    _generation.begin();
    // 立刻反映选择：刷新请求可能要等当前请求结束，状态不应停留在旧值。
    // 保留已加载的结果，刷新失败时不要把整页内容换成错误态。
    emit(
      state.copyWith(
        filters: filters,
        currentSort: event.sortOption,
        pendingRefresh: true,
        consecutiveEmptyVisiblePages: 0,
        pagingState: state.pagingState.copyWith(isLoading: true, error: null),
      ),
    );
    await _pump(emit);
  }

  Future<void> _onFetchNextPage(
    FetchNextPage event,
    Emitter<SearchResultState<T>> emit,
  ) async {
    // 正在请求时到达的重复翻页请求直接丢弃：排队执行会让结果多翻一页。
    if (state.pagingState.isLoading) return;
    _nextPageRequested = true;
    await _pump(emit);
  }

  /// Rules changed in storage: recompute visible items from the raw pages.
  /// No new source request is fired from here.
  void _onContentFilterRulesChanged(
    ContentFilterRulesChanged event,
    Emitter<SearchResultState<T>> emit,
  ) {
    if (emit.isDone) return;
    final rules = event.rules;
    if (rules == state.contentFilterRules) return;
    emit(
      state.copyWith(
        contentFilterRules: rules,
        consecutiveEmptyVisiblePages: 0,
      ),
    );
  }

  Future<void> _pump(Emitter<SearchResultState<T>> emit) async {
    if (_pumping) return;
    _pumping = true;
    try {
      while (true) {
        // 关闭后排队中的请求不再发出：结果无处可写，只会多打一次网络。
        if (emit.isDone) break;
        if (_refreshRequested) {
          _refreshRequested = false;
          emit(
            state.copyWith(
              filters: _desiredFilters ?? state.filters,
              currentSort: _desiredSort,
              pendingRefresh: true,
              pagingState: state.pagingState.copyWith(
                isLoading: true,
                error: null,
              ),
            ),
          );
          await _runSearch(emit);
          _queueAutoContinueIfNeeded();
          continue;
        }
        if (_nextPageRequested) {
          _nextPageRequested = false;
          await _runSearch(emit);
          _queueAutoContinueIfNeeded();
          continue;
        }
        if (_autoContinueRequested) {
          _autoContinueRequested = false;
          await _runSearch(emit);
          _queueAutoContinueIfNeeded();
          continue;
        }
        break;
      }
    } finally {
      _pumping = false;
    }
  }

  /// Schedules one more page only when the just-loaded page left the visible
  /// list empty, the source still has a next page and the bound is not reached.
  void _queueAutoContinueIfNeeded() {
    if (state.shouldAutoContinueEmptyPage) _autoContinueRequested = true;
  }

  /// 页码由 [SearchResultState.searchQuery] 决定：首屏刷新（含失败后的重试）
  /// 由状态里的 `pendingRefresh` 固定在第 1 页，续页沿用下一页令牌。
  Future<void> _runSearch(Emitter<SearchResultState<T>> emit) async {
    final searchQuery = state.searchQuery;
    final requestedIdentity = state.desiredQueryIdentity;
    // 第 1 页代表「这个查询的首屏」：成功后才能把结果显示成该查询的结果。
    final commitsIdentity = searchQuery.pageKey == 1;
    final generation = _generation.begin();

    emit(
      state.updatePagingStete(
        (pagingState) => pagingState.copyWith(isLoading: true, error: null),
      ),
    );

    final result = await searchContentsRepository.search(searchQuery);
    if (emit.isDone || !_generation.isCurrent(generation)) return;

    switch (result) {
      case Success(:final success):
        final pages = _dedupePages(
          commitsIdentity
              ? [success.data]
              : [...state.pagingState.pages, success.data],
        );
        // Filtering happens after dedupe; paging progress still follows the raw
        // source pages. The current rules apply when the response lands.
        final rules = state.contentFilterRules;
        final pageVisibleEmpty = rules.filter(pages.last, _itemTitle).isEmpty;
        final consecutive = pageVisibleEmpty
            ? (commitsIdentity ? 1 : state.consecutiveEmptyVisiblePages + 1)
            : 0;
        emit(
          state.copyWith(
            // 首屏成功才提交 displayed 身份；续页成功沿用现有身份。
            displayedQueryIdentity: commitsIdentity
                ? requestedIdentity
                : state.displayedQueryIdentity,
            pendingRefresh: false,
            consecutiveEmptyVisiblePages: consecutive,
            pagingState: state.pagingState.copyWith(
              pages: pages,
              keys: commitsIdentity
                  ? [searchQuery.pageKey]
                  : [...state.pagingState.keys, searchQuery.pageKey],
              hasNextPage: hasNextSourcePage(
                pageKey: searchQuery.pageKey,
                totalPages: success.totalPages,
              ),
              isLoading: false,
              error: null,
            ),
          ),
        );
      case Error(:final error):
        _log.warning('Search failed (page: ${searchQuery.pageKey})', error);
        if (error is PaginationChainBrokenFailure) {
          // 续页令牌已不可达：同一页重试永远不会成功，所以不给重试入口，
          // 直接结束这条链。重查首屏（下拉刷新或改条件）会重建分页链。
          // displayed 身份保持不变：已加载的页仍属于原来的查询。
          emit(
            state.copyWith(
              pagingState: state.pagingState.copyWith(
                error: null,
                hasNextPage: false,
                isLoading: false,
              ),
            ),
          );
          return;
        }
        emit(
          state.copyWith(
            // 失败不提交 displayed 身份：旧 pages 保留，错误归当前 desired。
            pagingState: state.pagingState.copyWith(
              error: error,
              isLoading: false,
            ),
          ),
        );
    }
  }

  @override
  Future<void> close() async {
    await _filterSubscription?.cancel();
    return super.close();
  }
}

/// Drops entries whose stable id already appeared in an earlier page.
///
/// Upstream paging is not always stable: YouTube channel search returned the
/// same channel in consecutive pages, which rendered as identical cards
/// (#867). Keeping the first occurrence is safe because an id identifies one
/// channel, video, or live room.
List<List<T>> _dedupePages<T>(List<List<T>> pages) {
  final seen = <Object?>{};
  return [
    for (final page in pages)
      [
        for (final item in page)
          if (seen.add(_itemId(item))) item,
      ],
  ];
}

Object? _itemId<T>(T item) => switch (item) {
  VideoModel() => (VideoModel, item.id),
  CreatorProfile() => (CreatorProfile, item.id),
  LiveRoomModel() => (LiveRoomModel, item.id),
  _ => item,
};

/// Title used by local content filter rules for a search result item.
///
/// Creators have no title field, and creator names must not be matched
/// implicitly, so they are always preserved.
String? _itemTitle<T>(T item) => switch (item) {
  VideoModel() => item.title,
  LiveRoomModel() => item.title,
  _ => null,
};
