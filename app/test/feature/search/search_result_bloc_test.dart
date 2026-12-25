import 'dart:async';

import 'package:app/data/repository/search_contents_repository.dart';
import 'package:app/domain/search_query_identity.dart';
import 'package:app/feature/search/bloc/search_result_bloc.dart';
import 'package:bilibili/bilibili.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model/model.dart';

void main() {
  test('initial state carries the source filters and first sort', () {
    final repository = _RecordingSearchContentsRepository();
    final bloc = _bloc(repository);
    addTearDown(bloc.close);

    expect(bloc.state.filters, repository.filters);
    expect(bloc.state.sortOption, repository.sortOptions);
    expect(bloc.state.currentSort, repository.sortOptions.first);
  });

  test('applying filters and sort restarts from page one', () async {
    final repository = _RecordingSearchContentsRepository();
    final bloc = _bloc(repository);
    addTearDown(bloc.close);

    bloc.add(const FetchNextPage());
    await _settle();

    expect(repository.queries, hasLength(1));
    expect(repository.queries.single.pageKey, 1);
    expect(
      repository.queries.single.sortOption,
      PhotoOrVideoSearchSort.totalrank,
    );

    bloc.add(
      ApplySearchOptions(
        filters: [
          const VideoDurationFilter().copyWith(
            selection: VideoDurationFilterOption.tenTo30Minutes,
          ),
        ],
        sortOption: PhotoOrVideoSearchSort.pubdate,
      ),
    );
    await _settle();

    expect(repository.queries, hasLength(2));
    expect(repository.queries.last.pageKey, 1);
    expect(repository.queries.last.sortOption, PhotoOrVideoSearchSort.pubdate);
    expect(
      (repository.queries.last.filters.single as SingleFilterGroup).selection,
      VideoDurationFilterOption.tenTo30Minutes,
    );
  });

  test('serializes a filter change behind the in-flight request', () async {
    final repository = _DelayedSearchContentsRepository();
    final bloc = _bloc(repository);
    addTearDown(bloc.close);

    bloc.add(const FetchNextPage());
    await _settle();
    expect(repository.completers, hasLength(1));

    bloc.add(
      ApplySearchOptions(
        filters: const [VideoDurationFilter()],
        sortOption: PhotoOrVideoSearchSort.pubdate,
      ),
    );
    await _settle();
    // 排序变化不能和在途请求并发发出，否则同一个风控窗口里叠两个请求。
    expect(repository.completers, hasLength(1));

    repository.completers[0].complete(
      Result.success(
        Page<VideoModel>(
          data: const [
            VideoModel(id: 'stale', title: 'stale', url: 'https://stale'),
          ],
          number: 1,
          totalPages: 1,
        ),
      ),
    );
    await _settle();

    // 上一个请求结束后才发出新的第一页请求。
    expect(repository.completers, hasLength(2));
    expect(repository.queries.last.pageKey, 1);
    expect(repository.queries.last.sortOption, PhotoOrVideoSearchSort.pubdate);

    repository.completers[1].complete(
      Result.success(
        Page<VideoModel>(
          data: const [
            VideoModel(id: 'fresh', title: 'fresh', url: 'https://fresh'),
          ],
          number: 1,
          totalPages: 1,
        ),
      ),
    );
    await _settle();

    expect(bloc.state.pagingState.pages.single.single.id, 'fresh');
  });

  test('drops a late success that belongs to the previous query', () async {
    final repository = _DelayedSearchContentsRepository();
    final bloc = _bloc(repository);
    addTearDown(bloc.close);

    bloc.add(const FetchNextPage());
    await _settle();
    expect(repository.completers, hasLength(1));

    bloc.add(
      ApplySearchOptions(
        filters: const [VideoDurationFilter()],
        sortOption: PhotoOrVideoSearchSort.pubdate,
      ),
    );
    await _settle();

    repository.completers[0].complete(
      Result.success(
        Page<VideoModel>(
          data: const [
            VideoModel(id: 'stale', title: 'stale', url: 'https://stale'),
          ],
          number: 1,
          totalPages: 1,
        ),
      ),
    );
    await _settle();

    // 旧条件的结果不能写进新条件的状态，哪怕新条件的请求还没回来。
    expect(bloc.state.pagingState.pages, isEmpty);
    expect(repository.completers, hasLength(2));

    repository.completers[1].complete(
      Result.success(
        Page<VideoModel>(
          data: const [
            VideoModel(id: 'fresh', title: 'fresh', url: 'https://fresh'),
          ],
          number: 1,
          totalPages: 1,
        ),
      ),
    );
    await _settle();

    expect(bloc.state.pagingState.pages.single.single.id, 'fresh');
  });

  test('drops a late failure that belongs to the previous query', () async {
    final repository = _DelayedSearchContentsRepository();
    final bloc = _bloc(repository);
    addTearDown(bloc.close);

    bloc.add(const FetchNextPage());
    await _settle();

    bloc.add(
      ApplySearchOptions(
        filters: const [VideoDurationFilter()],
        sortOption: PhotoOrVideoSearchSort.pubdate,
      ),
    );
    await _settle();

    repository.completers[0].complete(Result.error(Exception('boom')));
    await _settle();

    // 旧条件的失败也不能挂到新条件下面。
    expect(bloc.state.pagingState.error, isNull);
    expect(repository.completers, hasLength(2));

    repository.completers[1].complete(
      Result.success(
        Page<VideoModel>(
          data: const [
            VideoModel(id: 'fresh', title: 'fresh', url: 'https://fresh'),
          ],
          number: 1,
          totalPages: 1,
        ),
      ),
    );
    await _settle();

    expect(bloc.state.pagingState.error, isNull);
    expect(bloc.state.pagingState.pages.single.single.id, 'fresh');
  });

  test('keeps results and the chosen sort when a refresh is rejected, '
      'and retry re-runs page one', () async {
    final repository = _FailingRefreshSearchContentsRepository();
    final bloc = _bloc(repository);
    addTearDown(bloc.close);

    bloc.add(const FetchNextPage());
    await _settle();
    expect(bloc.state.pagingState.pages.single.single.id, 'old');

    bloc.add(
      ApplySearchOptions(
        filters: const [VideoDurationFilter()],
        sortOption: PhotoOrVideoSearchSort.pubdate,
      ),
    );
    await _settle();

    // 刷新失败：保留上一轮结果与用户选择的排序，而不是整页换成错误态。
    expect(bloc.state.currentSort, PhotoOrVideoSearchSort.pubdate);
    expect(bloc.state.pendingRefresh, isTrue);
    expect(bloc.state.pagingState.error, isNotNull);
    expect(bloc.state.pagingState.pages.single.single.id, 'old');

    // 重试必须重跑第 1 页（新的排序），而不是接着旧结果翻页。
    bloc.add(const FetchNextPage());
    await _settle();
    expect(repository.queries.last.pageKey, 1);
    expect(repository.queries.last.sortOption, PhotoOrVideoSearchSort.pubdate);
    expect(bloc.state.pendingRefresh, isFalse);
    expect(bloc.state.pagingState.error, isNull);
    expect(bloc.state.pagingState.pages.single.single.id, 'fresh');
  });

  test('re-applying the same selection does not re-query', () async {
    final repository = _RecordingSearchContentsRepository();
    final bloc = _bloc(repository);
    addTearDown(bloc.close);

    bloc.add(const FetchNextPage());
    await _settle();
    expect(repository.queries, hasLength(1));

    bloc.add(
      ApplySearchOptions(
        filters: repository.filters,
        sortOption: bloc.state.currentSort,
      ),
    );
    await _settle();

    expect(repository.queries, hasLength(1));
  });

  test(
    'coalesces sort changes that arrive during an in-flight request',
    () async {
      final repository = _DelayedSearchContentsRepository();
      final bloc = _bloc(repository);
      addTearDown(bloc.close);

      bloc.add(const FetchNextPage());
      await _settle();
      expect(repository.completers, hasLength(1));

      bloc.add(
        ApplySearchOptions(
          filters: const [VideoDurationFilter()],
          sortOption: PhotoOrVideoSearchSort.pubdate,
        ),
      );
      await _settle();
      bloc.add(
        ApplySearchOptions(
          filters: const [VideoDurationFilter()],
          sortOption: PhotoOrVideoSearchSort.scores,
        ),
      );
      await _settle();

      // 状态立即跟随最新选择，但在途请求结束前不再发新请求。
      expect(bloc.state.currentSort, PhotoOrVideoSearchSort.scores);
      expect(repository.completers, hasLength(1));

      repository.completers[0].complete(
        Result.success(
          Page<VideoModel>(
            data: const [
              VideoModel(id: 'stale', title: 'stale', url: 'https://stale'),
            ],
            number: 1,
            totalPages: 1,
          ),
        ),
      );
      await _settle();

      // 被取代的最初选择不再单独发请求，只为最新选择发一次。
      expect(repository.completers, hasLength(2));
      expect(repository.queries.last.sortOption, PhotoOrVideoSearchSort.scores);
      expect(repository.queries.last.pageKey, 1);

      repository.completers.last.complete(
        Result.success(
          Page<VideoModel>(
            data: const [
              VideoModel(id: 'latest', title: 'latest', url: 'https://latest'),
            ],
            number: 1,
            totalPages: 1,
          ),
        ),
      );
      await _settle();

      // 只有最后一次选择能成为 displayed 身份。
      expect(
        bloc.state.displayedQueryIdentity!.sortValue,
        PhotoOrVideoSearchSort.scores.value,
      );
      expect(
        bloc.state.displayedQueryIdentity,
        bloc.state.desiredQueryIdentity,
      );
      expect(bloc.state.pagingState.pages.single.single.id, 'latest');
    },
  );

  test(
    'drops a duplicate next-page request while a request is in flight',
    () async {
      final repository = _DelayedSearchContentsRepository();
      final bloc = _bloc(repository);
      addTearDown(bloc.close);

      bloc.add(const FetchNextPage());
      await _settle();
      expect(repository.completers, hasLength(1));

      // 在途时的重复翻页请求必须丢弃，否则结果会多翻一页。
      bloc.add(const FetchNextPage());
      await _settle();
      expect(repository.completers, hasLength(1));

      repository.completers[0].complete(
        Result.success(
          Page<VideoModel>(
            data: const [VideoModel(id: 'p1', title: 'p1', url: 'https://p1')],
            number: 1,
            totalPages: 3,
          ),
        ),
      );
      await _settle();

      expect(repository.completers, hasLength(1));
      expect(bloc.state.pagingState.pages, hasLength(1));
    },
  );

  test('a successful retry clears the previous error', () async {
    // 成功分支必须清掉 error，否则错误视图的「成功 → 清零冷却」监听器看不到
    // 成功状态，且旧的错误标记会残留在已加载的列表上。
    final repository = _FailThenSucceedSearchContentsRepository();
    final bloc = _bloc(repository);
    addTearDown(bloc.close);

    bloc.add(const FetchNextPage());
    await _settle();
    expect(bloc.state.pagingState.error, isNotNull);
    expect(bloc.state.pagingState.pages, isEmpty);

    bloc.add(const FetchNextPage());
    await _settle();
    expect(bloc.state.pagingState.error, isNull);
    expect(bloc.state.pagingState.pages, hasLength(1));
  });

  test('ends the chain when a next page has no continuation token', () async {
    // 续页令牌不可达是永久状态：同一页重试永远不会成功，所以不能留下错误
    // 视图和重试入口，只能结束这条链；重查首屏会重建分页链。
    final repository = _ChainBrokenOnNextPageRepository();
    final bloc = _bloc(repository);
    addTearDown(bloc.close);

    bloc.add(const FetchNextPage());
    await _settle();
    expect(bloc.state.pagingState.hasNextPage, isTrue);

    bloc.add(const FetchNextPage());
    await _settle();

    expect(repository.queries.last.pageKey, 2);
    expect(bloc.state.pagingState.error, isNull);
    expect(bloc.state.pagingState.hasNextPage, isFalse);
    expect(bloc.state.pagingState.pages.single, hasLength(2));
  });

  test('deduplicates creators that repeat on a later page', () async {
    // YouTube channel search can return the same channel twice; without
    // dedupe the grid shows identical cards (#867).
    final repository = _PagedCreatorRepository();
    final bloc = _bloc<CreatorProfile>(
      repository,
      query: 'lofi',
      sourceId: 'youtube',
      searchKind: SearchKind.channel,
    );
    addTearDown(bloc.close);

    bloc.add(const FetchNextPage());
    await _settle();
    bloc.add(const FetchNextPage());
    await _settle();

    final ids = bloc.state.pagingState.pages
        .expand((page) => page)
        .map((creator) => creator.id)
        .toList();
    expect(ids, ['a', 'b', 'c']);
  });

  final failThenSucceed = _FailSecondPageThenSucceedRepository();
  blocTest<SearchResultBloc<VideoModel>, SearchResultState<VideoModel>>(
    'a failed next page keeps the loaded pages and retries the same page',
    build: () => _bloc(failThenSucceed),
    act: (bloc) async {
      await _fetchNext(bloc);
      await _fetchNext(bloc);
      await _fetchNext(bloc);
    },
    expect: () => [
      _state(pages: 0, loading: true),
      _state(pages: 1, hasNextPage: true),
      _state(pages: 1, loading: true),
      // 续页网络失败：已加载的第一页保留，错误可重试，链没有结束。
      _state(pages: 1, failed: true, hasNextPage: true),
      _state(pages: 1, loading: true),
      _state(pages: 2, hasNextPage: true),
    ],
    verify: (bloc) {
      expect(failThenSucceed.queries.map((query) => query.pageKey), [
        1,
        2,
        2,
      ], reason: 'the retry must re-request page 2, not page 1');
      expect(bloc.state.pagingState.pages.last.single.id, 'c');
    },
  );

  final chainBroken = _ChainBrokenThenRebuiltRepository();
  blocTest<SearchResultBloc<VideoModel>, SearchResultState<VideoModel>>(
    'an explicit refresh rebuilds the chain after it broke',
    build: () => _bloc(chainBroken),
    act: (bloc) async {
      await _fetchNext(bloc);
      await _fetchNext(bloc);
      await _applyOptions(
        bloc,
        filters: const [VideoDurationFilter()],
        sortOption: PhotoOrVideoSearchSort.pubdate,
      );
      await _fetchNext(bloc);
    },
    expect: () => [
      _state(pages: 0, loading: true),
      _state(pages: 1, hasNextPage: true),
      _state(pages: 1, loading: true),
      // 缺续页令牌是永久状态：不留错误，也不留翻页入口。
      _state(pages: 1, hasNextPage: false),
      _state(pages: 1, loading: true),
      // 重查首屏建立新链：第 1 页替换旧结果，翻页能力恢复。
      _state(pages: 1, hasNextPage: true),
      _state(pages: 1, loading: true),
      _state(pages: 2, hasNextPage: false),
    ],
    verify: (bloc) {
      expect(chainBroken.queries.map((query) => query.pageKey), [
        1,
        2,
        1,
        2,
      ], reason: 'the refresh must restart the chain from page 1');
      expect(
        bloc.state.pagingState.pages.first.single.id,
        'fresh',
        reason: 'the new chain replaces the stale first page',
      );
      expect(bloc.state.pagingState.pages.last.single.id, 'c');
    },
  );

  test(
    'a response that lands after close issues no follow-up request',
    () async {
      // 生命周期用例：`bloc.close()` 会取消在途 emitter，所以「关闭后不发布状态」
      // 由 bloc 保证；这里断言的是本仓库自己的责任——关闭后不再补发请求。
      final repository = _DelayedSearchContentsRepository();
      final bloc = _bloc(repository);

      await _fetchNext(bloc);
      expect(repository.queries, hasLength(1));

      // 在途时排队一次刷新：它必须等当前请求结束才可能发出，正好卡在关闭窗口里。
      bloc.add(
        ApplySearchOptions(
          filters: [
            VideoDurationFilter().copyWith(
              selection: VideoDurationFilterOption.tenTo30Minutes,
            ),
          ],
          sortOption: bloc.state.currentSort,
        ),
      );
      await _settle();
      expect(
        repository.queries,
        hasLength(1),
        reason: 'the queued refresh must wait for the in-flight request',
      );

      await bloc.close();
      repository.completers.first.complete(
        Result.success(_videoPage(['late'])),
      );
      await _settle();

      // 关闭后既不能再发请求，也不能发布结果。
      expect(repository.queries, hasLength(1));
      expect(bloc.state.pagingState.pages, isEmpty);
    },
  );

  final delayedRepository = _DelayedSearchContentsRepository();
  blocTest<SearchResultBloc<VideoModel>, SearchResultState<VideoModel>>(
    'successive filter changes each start from page one',
    build: () => _bloc(delayedRepository),
    act: (bloc) async {
      // 排序保持不变，只改筛选：刷新必须由筛选差异驱动，否则这里只会查一次。
      final sort = bloc.state.currentSort;
      await _fetchNext(bloc);
      await _completeLast(delayedRepository, 'a');
      await _applyOptions(
        bloc,
        filters: [
          VideoDurationFilter().copyWith(
            selection: VideoDurationFilterOption.tenTo30Minutes,
          ),
        ],
        sortOption: sort,
      );
      await _completeLast(delayedRepository, 'b');
      await _applyOptions(
        bloc,
        filters: [
          VideoDurationFilter().copyWith(
            selection: VideoDurationFilterOption.above60Minutes,
          ),
        ],
        sortOption: sort,
      );
      await _completeLast(delayedRepository, 'c');
    },
    skip: 2,
    expect: () => [
      _state(pages: 1, loading: true),
      _state(pages: 1),
      _state(pages: 1, loading: true),
      _state(pages: 1),
    ],
    verify: (bloc) {
      // 每次筛选变化都从第 1 页重查，最后展示的是最后一次选择的结果。
      expect(delayedRepository.queries.map((query) => query.pageKey), [
        1,
        1,
        1,
      ]);
      expect(bloc.state.pagingState.pages.single.single.id, 'c');
      expect(
        (bloc.state.filters.single as SingleFilterGroup).selection,
        VideoDurationFilterOption.above60Minutes,
      );
      expect(
        bloc.state.displayedQueryIdentity,
        bloc.state.desiredQueryIdentity,
        reason: 'the committed identity must be the last applied selection',
      );
    },
  );

  group('query identity', () {
    test('starts with a desired identity and nothing displayed', () {
      final bloc = _bloc(_RecordingSearchContentsRepository());
      addTearDown(bloc.close);

      expect(
        bloc.state.desiredQueryIdentity,
        SearchQueryIdentity.fromSelection(
          sourceId: 'bilibili',
          searchKind: SearchKind.video,
          query: 'flutter',
          sortOption: PhotoOrVideoSearchSort.totalrank,
          filters: const [VideoDurationFilter()],
        ),
      );
      expect(bloc.state.displayedQueryIdentity, isNull);
      expect(bloc.state.pendingRefresh, isFalse);
      expect(bloc.state.isShowingStaleResults, isFalse);
    });

    test(
      'commits the displayed identity when the first page succeeds',
      () async {
        final repository = _RecordingSearchContentsRepository();
        final bloc = _bloc(repository);
        addTearDown(bloc.close);

        await _fetchNext(bloc);

        expect(
          bloc.state.displayedQueryIdentity,
          bloc.state.desiredQueryIdentity,
        );
        expect(bloc.state.pendingRefresh, isFalse);
        expect(bloc.state.isShowingStaleResults, isFalse);
      },
    );

    test(
      'keeps the old pages flagged until the new first page lands',
      () async {
        final repository = _DelayedSearchContentsRepository();
        final bloc = _bloc(repository);
        addTearDown(bloc.close);

        await _fetchNext(bloc);
        repository.completers.single.complete(
          Result.success(_videoPage(['old'], totalPages: 3)),
        );
        await _settle();
        final oldIdentity = bloc.state.displayedQueryIdentity;
        expect(oldIdentity, isNotNull);

        bloc.add(
          ApplySearchOptions(
            filters: const [VideoDurationFilter()],
            sortOption: PhotoOrVideoSearchSort.pubdate,
          ),
        );
        await _settle();

        // 新首屏还没回来：旧条目继续显示，但必须标成「不是当前选择的结果」。
        expect(bloc.state.pagingState.pages.single.single.id, 'old');
        expect(bloc.state.displayedQueryIdentity, oldIdentity);
        expect(bloc.state.desiredQueryIdentity, isNot(oldIdentity));
        expect(bloc.state.isShowingStaleResults, isTrue);
        expect(bloc.state.pendingRefresh, isTrue);

        repository.completers.last.complete(
          Result.success(_videoPage(['fresh'], totalPages: 1)),
        );
        await _settle();

        // 首屏成功后原子提交：pages 与 displayed 身份一起换到新查询。
        expect(bloc.state.pagingState.pages.single.single.id, 'fresh');
        expect(
          bloc.state.displayedQueryIdentity,
          bloc.state.desiredQueryIdentity,
        );
        expect(bloc.state.isShowingStaleResults, isFalse);
      },
    );

    test('a failed first page keeps the old pages and identity', () async {
      final repository = _FailingRefreshSearchContentsRepository();
      final bloc = _bloc(repository);
      addTearDown(bloc.close);

      await _fetchNext(bloc);
      final oldIdentity = bloc.state.displayedQueryIdentity;

      bloc.add(
        ApplySearchOptions(
          filters: const [VideoDurationFilter()],
          sortOption: PhotoOrVideoSearchSort.pubdate,
        ),
      );
      await _settle();

      expect(bloc.state.pagingState.pages.single.single.id, 'old');
      expect(bloc.state.displayedQueryIdentity, oldIdentity);
      expect(bloc.state.pagingState.error, isNotNull);
      expect(bloc.state.isShowingStaleResults, isTrue);

      // 重试重跑新选择的第 1 页，成功后旧结果才被替换。
      await _fetchNext(bloc);
      expect(repository.queries.last.pageKey, 1);
      expect(
        repository.queries.last.sortOption?.value,
        PhotoOrVideoSearchSort.pubdate.value,
      );
      expect(
        bloc.state.displayedQueryIdentity!.sortValue,
        PhotoOrVideoSearchSort.pubdate.value,
      );
      expect(bloc.state.pagingState.pages.single.single.id, 'fresh');
    });

    test(
      'a late next page of the replaced query cannot touch the state',
      () async {
        final repository = _DelayedSearchContentsRepository();
        final bloc = _bloc(repository);
        addTearDown(bloc.close);

        await _fetchNext(bloc);
        repository.completers[0].complete(
          Result.success(_videoPage(['old'], totalPages: 3)),
        );
        await _settle();
        final oldIdentity = bloc.state.displayedQueryIdentity;

        // 第 2 页在途时切换条件：它属于即将被替换的分页链。
        await _fetchNext(bloc);
        expect(repository.queries.last.pageKey, 2);
        expect(repository.completers, hasLength(2));

        bloc.add(
          ApplySearchOptions(
            filters: const [VideoDurationFilter()],
            sortOption: PhotoOrVideoSearchSort.pubdate,
          ),
        );
        await _settle();

        repository.completers[1].complete(
          Result.success(_videoPage(['stale'], number: 2, totalPages: 3)),
        );
        await _settle();

        expect(
          bloc.state.pagingState.pages
              .expand((page) => page)
              .map((item) => item.id),
          ['old'],
          reason: 'a page of the replaced chain must not be appended',
        );
        expect(bloc.state.pagingState.keys, [1]);
        expect(bloc.state.displayedQueryIdentity, oldIdentity);
        expect(bloc.state.isShowingStaleResults, isTrue);

        repository.completers.last.complete(
          Result.success(_videoPage(['fresh'], totalPages: 1)),
        );
        await _settle();

        expect(bloc.state.pagingState.pages.single.single.id, 'fresh');
        expect(bloc.state.isShowingStaleResults, isFalse);
      },
    );

    test('selecting the displayed query back still reloads page one', () async {
      final repository = _DelayedSearchContentsRepository();
      final bloc = _bloc(repository);
      addTearDown(bloc.close);

      await _fetchNext(bloc);
      repository.completers.single.complete(
        Result.success(_videoPage(['old'], totalPages: 3)),
      );
      await _settle();
      final originalFilters = bloc.state.filters;
      final originalSort = bloc.state.currentSort;

      // 切到另一个查询，首屏还没回来时又切回原查询。
      await _applyOptions(
        bloc,
        filters: const [VideoDurationFilter()],
        sortOption: PhotoOrVideoSearchSort.pubdate,
      );
      expect(repository.completers, hasLength(2));
      await _applyOptions(
        bloc,
        filters: originalFilters,
        sortOption: originalSort,
      );

      repository.completers[1].complete(
        Result.success(_videoPage(['abandoned'])),
      );
      await _settle();

      // 切回原条件是新的条件变化，即便 desired 与 displayed 又相等；
      // 刷新必须重查第 1 页，不能退化成旧结果的续页请求。
      expect(repository.completers, hasLength(3));
      expect(repository.queries.map((query) => query.pageKey), [1, 1, 1]);
      expect(repository.queries.last.sortOption, originalSort);

      // 这次刷新失败：旧结果保留、标记仍在，重试不能接着翻第 2 页。
      repository.completers.last.complete(
        Result.error(_RateLimitedSearchFailure()),
      );
      await _settle();

      expect(bloc.state.pendingRefresh, isTrue);
      expect(bloc.state.pagingState.error, isNotNull);
      expect(bloc.state.pagingState.pages.single.single.id, 'old');

      await _fetchNext(bloc);

      expect(repository.queries.map((query) => query.pageKey), [1, 1, 1, 1]);
      repository.completers.last.complete(
        Result.success(_videoPage(['fresh'], totalPages: 3)),
      );
      await _settle();

      expect(bloc.state.pagingState.pages.single.single.id, 'fresh');
      expect(bloc.state.pagingState.keys, [1]);
      expect(
        bloc.state.displayedQueryIdentity,
        bloc.state.desiredQueryIdentity,
      );
      expect(bloc.state.isShowingStaleResults, isFalse);
      expect(bloc.state.pendingRefresh, isFalse);
    });

    test('re-ordering the same filters is not a new query', () async {
      final repository = _RecordingSearchContentsRepository();
      final bloc = _bloc(repository);
      addTearDown(bloc.close);
      final selection = bloc.state.filters;
      final extra = _orderFilter(selection: _OrderOption.hot);

      await _applyOptions(
        bloc,
        filters: [...selection, extra],
        sortOption: bloc.state.currentSort,
      );
      expect(repository.queries, hasLength(1));

      // 同样的筛选换一个插入顺序：身份相同，不必重发请求。
      await _applyOptions(
        bloc,
        filters: [extra, ...selection],
        sortOption: bloc.state.currentSort,
      );
      expect(repository.queries, hasLength(1));

      await _applyOptions(
        bloc,
        filters: [
          _orderFilter(selection: _OrderOption.newest),
          ...selection,
        ],
        sortOption: bloc.state.currentSort,
      );
      expect(repository.queries, hasLength(2));
    });

    test('trims the keyword identity without folding case', () async {
      final repository = _RecordingSearchContentsRepository();
      final trimmed = _bloc(repository, query: '  flutter  ');
      final plain = _bloc(repository, query: 'flutter');
      final cased = _bloc(repository, query: 'Flutter');
      addTearDown(trimmed.close);
      addTearDown(plain.close);
      addTearDown(cased.close);

      expect(
        trimmed.state.desiredQueryIdentity,
        plain.state.desiredQueryIdentity,
      );
      expect(
        cased.state.desiredQueryIdentity,
        isNot(plain.state.desiredQueryIdentity),
        reason: 'case is only equivalent when the source contract says so',
      );
    });

    test(
      'sessions with different sources keep their own pages and identity',
      () async {
        final repository = _DelayedSearchContentsRepository();
        final bili = _bloc(repository);
        final youtube = _bloc(repository, sourceId: 'youtube');
        addTearDown(bili.close);
        addTearDown(youtube.close);

        await _fetchNext(bili);
        await _fetchNext(youtube);
        expect(
          bili.state.desiredQueryIdentity,
          isNot(youtube.state.desiredQueryIdentity),
        );

        // 倒序完成：后发的请求先回来也不能写进另一个会话。
        repository.completers[1].complete(
          Result.success(_videoPage(['youtube'])),
        );
        await _settle();
        expect(youtube.state.pagingState.pages.single.single.id, 'youtube');
        expect(bili.state.pagingState.pages, isEmpty);
        expect(bili.state.displayedQueryIdentity, isNull);

        repository.completers[0].complete(
          Result.success(_videoPage(['bilibili'])),
        );
        await _settle();
        expect(bili.state.pagingState.pages.single.single.id, 'bilibili');
        expect(bili.state.displayedQueryIdentity!.sourceId, 'bilibili');
        expect(youtube.state.displayedQueryIdentity!.sourceId, 'youtube');
      },
    );

    test(
      'a refresh in one session does not invalidate another session',
      () async {
        final repository = _DelayedSearchContentsRepository();
        final video = _bloc(repository);
        final channel = _bloc(repository, searchKind: SearchKind.channel);
        addTearDown(video.close);
        addTearDown(channel.close);

        await _fetchNext(video);
        await _fetchNext(channel);
        expect(repository.completers, hasLength(2));

        // 另一个会话刷新只推进自己的请求世代。
        channel.add(
          ApplySearchOptions(
            filters: const [VideoDurationFilter()],
            sortOption: PhotoOrVideoSearchSort.pubdate,
          ),
        );
        await _settle();

        repository.completers[0].complete(
          Result.success(_videoPage(['video'])),
        );
        await _settle();
        expect(
          video.state.pagingState.pages.single.single.id,
          'video',
          reason: 'the other session must not drop this in-flight first page',
        );

        // channel 的旧首屏被自己的刷新作废，刷新后的首屏随后返回。
        repository.completers[1].complete(
          Result.success(_videoPage(['stale'])),
        );
        await _settle();
        repository.completers.last.complete(
          Result.success(_videoPage(['channel'])),
        );
        await _settle();

        expect(channel.state.pagingState.pages.single.single.id, 'channel');
        expect(channel.state.isShowingStaleResults, isFalse);
        expect(video.state.pagingState.pages.single.single.id, 'video');
      },
    );
  });
}

Future<void> _settle() async {
  for (var i = 0; i < 4; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<void> _fetchNext(SearchResultBloc<VideoModel> bloc) async {
  bloc.add(const FetchNextPage());
  await _settle();
}

class _RecordingSearchContentsRepository() extends _VideoSearchRepositoryBase {
  @override
  Future<PagedResult<VideoModel>> search(SearchQuery searchQuery) async {
    queries.add(searchQuery);
    return Result.success(
      Page<VideoModel>(data: const [], number: 1, totalPages: 1),
    );
  }
}

class _DelayedSearchContentsRepository() extends _VideoSearchRepositoryBase {
  final List<Completer<PagedResult<VideoModel>>> completers = [];

  @override
  Future<PagedResult<VideoModel>> search(SearchQuery searchQuery) {
    queries.add(searchQuery);
    final completer = Completer<PagedResult<VideoModel>>();
    completers.add(completer);
    return completer.future;
  }
}

/// 第一次成功，刷新被拒，重试再次成功。
class _FailingRefreshSearchContentsRepository()
    extends _VideoSearchRepositoryBase {
  int calls = 0;

  @override
  Future<PagedResult<VideoModel>> search(SearchQuery searchQuery) async {
    queries.add(searchQuery);
    calls++;
    if (calls == 2) return Result.error(_RateLimitedSearchFailure());
    final id = calls == 1 ? 'old' : 'fresh';
    return Result.success(
      Page<VideoModel>(
        data: [VideoModel(id: id, title: id, url: 'https://$id')],
        number: 1,
        totalPages: 1,
      ),
    );
  }
}

class _PagedCreatorRepository()
    implements SearchContentsRepository<CreatorProfile> {
  @override
  List<FilterGroup> get filters => const [];

  @override
  List<SortOption> get sortOptions => const [];

  @override
  Future<PagedResult<CreatorProfile>> search(SearchQuery searchQuery) async {
    final data = searchQuery.pageKey == 1
        ? const [
            CreatorProfile(id: 'a', name: 'A'),
            CreatorProfile(id: 'b', name: 'B'),
          ]
        : const [
            CreatorProfile(id: 'b', name: 'B'),
            CreatorProfile(id: 'c', name: 'C'),
          ];
    return Result.success(
      Page<CreatorProfile>(
        data: data,
        number: searchQuery.pageKey,
        totalPages: 2,
      ),
    );
  }
}

class const _RateLimitedSearchFailure() implements RateLimitedFailure;

class _ChainBrokenOnNextPageRepository() extends _VideoSearchRepositoryBase {
  @override
  Future<PagedResult<VideoModel>> search(SearchQuery searchQuery) async {
    queries.add(searchQuery);
    if (searchQuery.pageKey > 1) {
      return Result.error(
        const PaginationChainBrokenFailure(
          resource: 'youtube.video-search',
          page: 2,
        ),
      );
    }
    return Result.success(
      Page<VideoModel>(
        data: const [
          VideoModel(id: 'a', title: 'a', url: 'https://a'),
          VideoModel(id: 'b', title: 'b', url: 'https://b'),
        ],
        number: 1,
        totalPages: 2,
      ),
    );
  }
}

class _FailThenSucceedSearchContentsRepository()
    implements SearchContentsRepository<VideoModel> {
  int calls = 0;

  @override
  List<FilterGroup> get filters => const [VideoDurationFilter()];

  @override
  List<SortOption> get sortOptions => PhotoOrVideoSearchSort.values;

  @override
  Future<PagedResult<VideoModel>> search(SearchQuery searchQuery) async {
    calls++;
    if (calls == 1) return Result.error(Exception('rate limited'));
    return Result.success(
      Page<VideoModel>(
        data: const [VideoModel(id: 'ok', title: 'ok', url: 'https://ok')],
        number: 1,
        totalPages: 1,
      ),
    );
  }
}

/// Shared filters/sort metadata and request log for the fakes below; each
/// subclass only decides what a request returns.
abstract class _VideoSearchRepositoryBase()
    implements SearchContentsRepository<VideoModel> {
  final List<SearchQuery> queries = [];

  @override
  List<FilterGroup> get filters => const [VideoDurationFilter()];

  @override
  List<SortOption> get sortOptions => PhotoOrVideoSearchSort.values;
}

VideoModel _video(String id) =>
    VideoModel(id: id, title: id, url: 'https://$id');

Page<VideoModel> _videoPage(
  List<String> ids, {
  int number = 1,
  int totalPages = 1,
}) => Page<VideoModel>(
  data: [for (final id in ids) _video(id)],
  number: number,
  totalPages: totalPages,
);

SearchResultBloc<T> _bloc<T>(
  SearchContentsRepository<T> repository, {
  String query = 'flutter',
  String sourceId = 'bilibili',
  SearchKind searchKind = SearchKind.video,
}) => SearchResultBloc<T>(
  searchContentsRepository: repository,
  query: query,
  sourceId: sourceId,
  searchKind: searchKind,
);

Future<void> _applyOptions(
  SearchResultBloc<VideoModel> bloc, {
  required List<FilterGroup> filters,
  required SortOption? sortOption,
}) async {
  bloc.add(ApplySearchOptions(filters: filters, sortOption: sortOption));
  await _settle();
}

Future<void> _completeLast(
  _DelayedSearchContentsRepository repository,
  String id,
) async {
  repository.completers.last.complete(Result.success(_videoPage([id])));
  await _settle();
}

/// Matches only the paging-relevant fields of a state, so each expectation
/// stays readable instead of restating the query and the option lists.
Matcher _state({
  required int pages,
  bool loading = false,
  bool failed = false,
  Object? hasNextPage = _anyHasNextPage,
}) => isA<SearchResultState<VideoModel>>()
    .having((state) => state.pagingState.pages.length, 'pages', pages)
    .having((state) => state.pagingState.isLoading, 'isLoading', loading)
    .having(
      (state) => state.pagingState.error,
      'error',
      failed ? isNotNull : isNull,
    )
    .having(
      (state) => state.pagingState.hasNextPage,
      'hasNextPage',
      identical(hasNextPage, _anyHasNextPage) ? anything : hasNextPage,
    );

const _anyHasNextPage = Object();

enum _OrderOption(@override final String label) implements FilterOption {
  hot('Hot'),
  newest('Newest');

  @override
  String get value => name;
}

SingleFilterGroup _orderFilter({_OrderOption? selection}) => SingleFilterGroup(
  key: 'order',
  label: 'Order',
  options: _OrderOption.values,
  selection: selection,
);

class _FailSecondPageThenSucceedRepository()
    extends _VideoSearchRepositoryBase {
  int _pageTwoCalls = 0;

  @override
  Future<PagedResult<VideoModel>> search(SearchQuery searchQuery) async {
    queries.add(searchQuery);
    if (searchQuery.pageKey == 1) {
      return Result.success(_videoPage(['a', 'b'], totalPages: 3));
    }
    _pageTwoCalls++;
    if (_pageTwoCalls == 1) return Result.error(Exception('network'));
    return Result.success(_videoPage(['c'], number: 2, totalPages: 3));
  }
}

/// 第 1 页成功，第 2 页缺令牌；改用另一个排序重查后，新链的第 2 页可用。
class _ChainBrokenThenRebuiltRepository() extends _VideoSearchRepositoryBase {
  @override
  Future<PagedResult<VideoModel>> search(SearchQuery searchQuery) async {
    queries.add(searchQuery);
    final rebuilt =
        searchQuery.sortOption?.value == PhotoOrVideoSearchSort.pubdate.value;
    if (searchQuery.pageKey == 1) {
      return Result.success(
        _videoPage(rebuilt ? ['fresh'] : ['a', 'b'], totalPages: 2),
      );
    }
    if (!rebuilt) {
      return Result.error(
        const PaginationChainBrokenFailure(
          resource: 'youtube.video-search',
          page: 2,
        ),
      );
    }
    return Result.success(_videoPage(['c'], number: 2, totalPages: 2));
  }
}
