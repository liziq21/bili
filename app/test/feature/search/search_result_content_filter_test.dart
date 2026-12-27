import 'dart:async';

import 'package:app/data/repository/search_contents_repository.dart';
import 'package:app/domain/content_filter_rules.dart';
import 'package:app/domain/content_filter_rules_repository.dart';
import 'package:app/feature/search/bloc/search_result_bloc.dart';
import 'package:app/domain/search_query_identity.dart';
import 'package:app/feature/search/search_result.dart';
import 'package:bilibili/bilibili.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Page;
import 'package:model/model.dart';

import '../../helpers/content_filter_test_support.dart';
import '../../helpers/localized_app.dart';
import '../../helpers/preferences_fakes.dart';

void main() {
  late ContentFilterRulesRepository rulesRepository;

  setUp(() {
    rulesRepository = ContentFilterRulesRepository(useInMemoryPreferences());
  });

  Future<SearchResultBloc<T>> searchBloc<T>(
    SearchContentsRepository<T> repository, {
    required SearchKind searchKind,
    required String query,
    ContentFilterRules rules = ContentFilterRules.empty,
  }) async {
    if (rules.isActive) await saveFilterRules(rulesRepository, rules);
    final bloc = SearchResultBloc<T>(
      searchContentsRepository: repository,
      query: query,
      sourceId: 'bilibili',
      searchKind: searchKind,
      contentFilterRulesRepository: rulesRepository,
    );
    addTearDown(bloc.close);
    await waitForFilterCondition(() => bloc.state.contentFilterRules == rules);
    return bloc;
  }

  Future<
    ({
      _PagedVideoSearchRepository repository,
      SearchResultBloc<VideoModel> bloc,
    })
  >
  pagedSearch({
    required Map<int, List<VideoModel>> pages,
    required int totalPages,
    Set<int>? failOnce,
    ContentFilterRules rules = ContentFilterRules.empty,
  }) async {
    final repository = _PagedVideoSearchRepository(
      pages: pages,
      totalPages: totalPages,
      failOnce: failOnce,
    );
    final bloc = await searchBloc(
      repository,
      searchKind: SearchKind.video,
      query: 'flutter',
      rules: rules,
    );
    return (repository: repository, bloc: bloc);
  }

  test(
    'hides matching items while keeping deduped raw pages as cache',
    () async {
      final setup = await pagedSearch(
        pages: {
          1: [
            filterTestVideo('keep', 'Safe title'),
            filterTestVideo('hidden', 'Spoiler title'),
          ],
        },
        totalPages: 1,
        rules: ContentFilterRules.fromKeywords(['spoiler']),
      );
      final bloc = setup.bloc;

      bloc.add(const FetchNextPage());
      await settleFilterBloc();

      expect(bloc.state.pagingState.pages.single.map((v) => v.id), [
        'keep',
        'hidden',
      ]);
      expect(bloc.state.visiblePagingState.pages.single.map((v) => v.id), [
        'keep',
      ]);
      expect(bloc.state.hasRawItems, isTrue);
      expect(bloc.state.hasVisibleItems, isTrue);
      expect(bloc.state.isFilteredEmpty, isFalse);
      expect(setup.repository.requestedPages, [1]);
    },
  );

  test(
    'auto-continues through 5 empty visible pages then waits to continue',
    () async {
      final setup = await pagedSearch(
        pages: {
          for (var page = 1; page <= 5; page++)
            page: [filterTestVideo('h$page', 'Spoiler $page')],
          6: [filterTestVideo('keep', 'Safe after five hidden pages')],
          7: [filterTestVideo('later', 'Later safe page')],
        },
        totalPages: 7,
        rules: ContentFilterRules.fromKeywords(['spoiler']),
      );
      final repository = setup.repository;
      final bloc = setup.bloc;

      bloc.add(const FetchNextPage());
      await waitForFilterCondition(() => repository.requestedPages.length == 5);
      await settleFilterBloc();

      expect(repository.requestedPages, [1, 2, 3, 4, 5]);
      expect(bloc.state.hasVisibleItems, isFalse);
      expect(bloc.state.hasRawItems, isTrue);
      expect(bloc.state.isFilteredEmpty, isTrue);
      expect(
        bloc.state.consecutiveEmptyVisiblePages,
        kMaxConsecutiveEmptyPages,
      );
      expect(bloc.state.pagingState.hasNextPage, isTrue);

      bloc.add(const FetchNextPage());
      await settleFilterBloc();

      expect(repository.requestedPages, [1, 2, 3, 4, 5, 6]);
      expect(bloc.state.visiblePagingState.pages.last.single.id, 'keep');
      expect(bloc.state.consecutiveEmptyVisiblePages, 0);
      expect(bloc.state.pagingState.hasNextPage, isTrue);
    },
  );

  test('stops at the source end when every page is hidden', () async {
    final setup = await pagedSearch(
      pages: {
        1: [filterTestVideo('h1', 'Spoiler one')],
        2: [filterTestVideo('h2', 'Spoiler two')],
      },
      totalPages: 2,
      rules: ContentFilterRules.fromKeywords(['spoiler']),
    );
    final repository = setup.repository;
    final bloc = setup.bloc;

    bloc.add(const FetchNextPage());
    await waitForFilterCondition(() => repository.requestedPages.length == 2);
    await settleFilterBloc();

    expect(repository.requestedPages, [1, 2]);
    expect(bloc.state.hasRawItems, isTrue);
    expect(bloc.state.hasVisibleItems, isFalse);
    expect(bloc.state.isFilteredEmpty, isTrue);
    expect(bloc.state.pagingState.hasNextPage, isFalse);
    expect(bloc.state.consecutiveEmptyVisiblePages, 2);
    expect(bloc.state.pagingState.error, isNull);
  });

  test(
    'keeps raw pages after an auto-continue failure and retries that page',
    () async {
      final setup = await pagedSearch(
        pages: {
          1: [filterTestVideo('h1', 'Spoiler one')],
          2: [filterTestVideo('keep', 'Safe page two')],
          3: [filterTestVideo('later', 'Safe page three')],
        },
        totalPages: 3,
        failOnce: {2},
        rules: ContentFilterRules.fromKeywords(['spoiler']),
      );
      final repository = setup.repository;
      final bloc = setup.bloc;

      bloc.add(const FetchNextPage());
      await waitForFilterCondition(() => repository.requestedPages.length == 2);
      await settleFilterBloc();

      expect(repository.requestedPages, [1, 2]);
      expect(
        bloc.state.pagingState.pages.expand((page) => page).map((v) => v.id),
        ['h1'],
      );
      expect(bloc.state.pagingState.error, isNotNull);
      expect(bloc.state.pagingState.isLoading, isFalse);
      expect(bloc.state.pagingState.hasNextPage, isTrue);
      expect(bloc.state.hasRawItems, isTrue);
      expect(bloc.state.hasVisibleItems, isFalse);
      expect(bloc.state.consecutiveEmptyVisiblePages, 1);

      bloc.add(const FetchNextPage());
      await settleFilterBloc();

      // The retry asks for the same source page again, not the following one.
      expect(repository.requestedPages, [1, 2, 2]);
      expect(bloc.state.pagingState.error, isNull);
      expect(bloc.state.visiblePagingState.pages.last.single.id, 'keep');
      expect(bloc.state.pagingState.hasNextPage, isTrue);
      expect(bloc.state.consecutiveEmptyVisiblePages, 0);
    },
  );

  test(
    'dedupes pages before filtering and keeps the raw page cursor',
    () async {
      final setup = await pagedSearch(
        pages: {
          1: [
            filterTestVideo('a', 'Spoiler A'),
            filterTestVideo('b', 'Safe B'),
          ],
          2: [
            filterTestVideo('b', 'Safe B'),
            filterTestVideo('c', 'Spoiler C'),
          ],
        },
        totalPages: 2,
        rules: ContentFilterRules.fromKeywords(['spoiler']),
      );
      final repository = setup.repository;
      final bloc = setup.bloc;

      bloc.add(const FetchNextPage());
      await settleFilterBloc();
      expect(bloc.state.visiblePagingState.pages.single.map((v) => v.id), [
        'b',
      ]);

      bloc.add(const FetchNextPage());
      await settleFilterBloc();

      expect(repository.requestedPages, [1, 2]);
      expect(bloc.state.pagingState.pages.map((p) => p.map((v) => v.id)), [
        ['a', 'b'],
        ['c'],
      ]);
      expect(
        bloc.state.visiblePagingState.pages.map((p) => p.map((v) => v.id)),
        [
          ['b'],
          <String>[],
        ],
      );
      expect(bloc.state.pagingState.keys, [1, 2]);
    },
  );

  test('rule changes recompute visible results from raw cache without refetch', () async {
    final setup = await pagedSearch(
      pages: {
        1: [
          filterTestVideo('keep', 'Safe title'),
          filterTestVideo('hidden', 'Spoiler title'),
        ],
      },
      totalPages: 1,
    );
    final repository = setup.repository;
    final bloc = setup.bloc;

    bloc.add(const FetchNextPage());
    await settleFilterBloc();
    expect(bloc.state.visiblePagingState.pages.single.map((v) => v.id), [
      'keep',
      'hidden',
    ]);
    expect(repository.requestedPages, [1]);

    // Adding rules hides already-loaded items without asking the source again.
    final spoiler = ContentFilterRules.fromKeywords(['spoiler']);
    await saveFilterRules(rulesRepository, spoiler);
    await waitForFilterCondition(
      () => bloc.state.contentFilterRules == spoiler,
    );
    expect(bloc.state.visiblePagingState.pages.single.map((v) => v.id), [
      'keep',
    ]);
    expect(repository.requestedPages, [1]);

    // Removing rules restores hidden items from the raw cache.
    await saveFilterRules(rulesRepository, ContentFilterRules.empty);
    await waitForFilterCondition(
      () => bloc.state.contentFilterRules == ContentFilterRules.empty,
    );
    expect(bloc.state.visiblePagingState.pages.single.map((v) => v.id), [
      'keep',
      'hidden',
    ]);
    expect(repository.requestedPages, [1]);
  });

  test(
    'a response that lands after a rule update uses the latest rules',
    () async {
      final repository = _DeferredVideoSearchRepository();
      final bloc = await searchBloc(
        repository,
        searchKind: SearchKind.video,
        query: 'flutter',
      );

      bloc.add(const FetchNextPage());
      await waitForFilterCondition(() => repository.pending.length == 1);

      final spoiler = ContentFilterRules.fromKeywords(['spoiler']);
      await saveFilterRules(rulesRepository, spoiler);
      await waitForFilterCondition(
        () => bloc.state.contentFilterRules == spoiler,
      );

      repository.pending
          .removeAt(0)
          .complete(
            Result.success(
              _page(1, [
                filterTestVideo('keep', 'Safe title'),
                filterTestVideo('hidden', 'Spoiler title'),
              ], totalPages: 1),
            ),
          );
      await settleFilterBloc();

      expect(bloc.state.pagingState.pages.single.map((v) => v.id), [
        'keep',
        'hidden',
      ]);
      expect(bloc.state.visiblePagingState.pages.single.map((v) => v.id), [
        'keep',
      ]);
      expect(bloc.state.consecutiveEmptyVisiblePages, 0);
    },
  );

  test(
    'drops a stale query response before applying rules to the new query',
    () async {
      final repository = _DeferredVideoSearchRepository();
      final spoiler = ContentFilterRules.fromKeywords(['spoiler']);
      final bloc = await searchBloc(
        repository,
        searchKind: SearchKind.video,
        query: 'flutter',
        rules: spoiler,
      );

      bloc.add(const FetchNextPage());
      await waitForFilterCondition(() => repository.pending.length == 1);

      bloc.add(
        ApplySearchOptions(
          filters: const [VideoDurationFilter()],
          sortOption: PhotoOrVideoSearchSort.pubdate,
        ),
      );
      await settleFilterBloc();
      // The new query waits for the in-flight request to finish.
      expect(repository.pending, hasLength(1));

      repository.pending
          .removeAt(0)
          .complete(
            Result.success(
              _page(1, [filterTestVideo('stale', 'Safe stale')], totalPages: 1),
            ),
          );
      await waitForFilterCondition(() => repository.pending.length == 1);

      repository.pending
          .removeAt(0)
          .complete(
            Result.success(
              _page(1, [
                filterTestVideo('fresh', 'Safe fresh'),
                filterTestVideo('hidden', 'Spoiler fresh'),
              ], totalPages: 1),
            ),
          );
      await settleFilterBloc();

      expect(repository.requestedPages, [1, 1]);
      expect(
        repository.queries.last.sortOption,
        PhotoOrVideoSearchSort.pubdate,
      );
      expect(bloc.state.pagingState.pages.single.map((v) => v.id), [
        'fresh',
        'hidden',
      ]);
      expect(bloc.state.visiblePagingState.pages.single.map((v) => v.id), [
        'fresh',
      ]);
    },
  );

  test('closing during auto-continue stops further source requests', () async {
    final repository = _DeferredVideoSearchRepository();
    final spoiler = ContentFilterRules.fromKeywords(['spoiler']);
    final bloc = await searchBloc(
      repository,
      searchKind: SearchKind.video,
      query: 'flutter',
      rules: spoiler,
    );
    addTearDown(() async {
      if (!bloc.isClosed) await bloc.close();
    });

    bloc.add(const FetchNextPage());
    await waitForFilterCondition(() => repository.pending.length == 1);
    repository.pending
        .removeAt(0)
        .complete(
          Result.success(
            _page(1, [filterTestVideo('h1', 'Spoiler one')], totalPages: 5),
          ),
        );
    await waitForFilterCondition(() => repository.pending.length == 1);

    await bloc.close();
    repository.pending
        .removeAt(0)
        .complete(
          Result.success(
            _page(2, [filterTestVideo('h2', 'Spoiler two')], totalPages: 5),
          ),
        );
    await settleFilterBloc();

    expect(repository.requestedPages, [1, 2]);
    expect(bloc.isClosed, isTrue);
  });

  Widget searchApp(SearchResultBloc<VideoModel> bloc) => localizedTestApp(
    locale: const Locale('en'),
    home: Scaffold(
      body: BlocProvider<SearchResultBloc<VideoModel>>.value(
        value: bloc,
        child: SearchResult<VideoModel>(
          scope: 'test.video',
          itemBuilder: (context, item, index) => Text(item.title),
        ),
      ),
    ),
  );

  Future<void> settleWidget(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<
    ({
      _PagedVideoSearchRepository repository,
      SearchResultBloc<VideoModel> bloc,
    })
  >
  pumpVideoSearch(
    WidgetTester tester, {
    required Map<int, List<VideoModel>> pages,
    required int totalPages,
    Set<int>? failOnce,
  }) async {
    final repository = _PagedVideoSearchRepository(
      pages: pages,
      totalPages: totalPages,
      failOnce: failOnce,
    );
    final rules = ContentFilterRules.fromKeywords(['spoiler']);
    await tester.runAsync(() => saveFilterRules(rulesRepository, rules));
    final bloc = SearchResultBloc<VideoModel>(
      searchContentsRepository: repository,
      query: 'flutter',
      sourceId: 'bilibili',
      searchKind: SearchKind.video,
      contentFilterRulesRepository: rulesRepository,
    );
    addTearDown(bloc.close);

    await tester.pumpWidget(searchApp(bloc));
    for (var i = 0; i < 20 && bloc.state.contentFilterRules != rules; i++) {
      await tester.pump();
    }
    expect(bloc.state.contentFilterRules, rules);
    await settleWidget(tester);
    return (repository: repository, bloc: bloc);
  }

  testWidgets('shows the source empty state when a search has no results', (
    tester,
  ) async {
    await pumpVideoSearch(tester, pages: const {}, totalPages: 1);

    expect(find.text('Nothing found'), findsOneWidget);
    expect(
      find.text('All results are hidden by your content filter rules.'),
      findsNothing,
    );
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets(
    'distinguishes filtered-empty results and offers no fake next page',
    (tester) async {
      await pumpVideoSearch(
        tester,
        pages: {
          1: [filterTestVideo('hidden', 'Spoiler title')],
        },
        totalPages: 1,
      );

      expect(
        find.text('All results are hidden by your content filter rules.'),
        findsOneWidget,
      );
      expect(find.text('Nothing found'), findsNothing);
      expect(find.text('Load more'), findsNothing);
      expect(find.text('Spoiler title'), findsNothing);
    },
  );

  testWidgets('offers continue loading after 5 hidden pages and loads page 6', (
    tester,
  ) async {
    final setup = await pumpVideoSearch(
      tester,
      pages: {
        for (var page = 1; page <= 5; page++)
          page: [filterTestVideo('h$page', 'Spoiler $page')],
        6: [filterTestVideo('keep', 'Safe title on page six')],
      },
      totalPages: 6,
    );

    expect(setup.repository.requestedPages, [1, 2, 3, 4, 5]);
    expect(
      find.text('All results are hidden by your content filter rules.'),
      findsOneWidget,
    );
    expect(find.text('Load more'), findsOneWidget);

    await tester.tap(find.text('Load more'));
    await settleWidget(tester);

    expect(setup.repository.requestedPages, [1, 2, 3, 4, 5, 6]);
    expect(find.text('Safe title on page six'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets(
    'offers retry for a failed hidden-page load and keeps raw progress',
    (tester) async {
      final setup = await pumpVideoSearch(
        tester,
        pages: {
          1: [filterTestVideo('h1', 'Spoiler one')],
          2: [filterTestVideo('keep', 'Safe title on page two')],
        },
        totalPages: 2,
        failOnce: {2},
      );

      expect(setup.repository.requestedPages, [1, 2]);
      expect(find.text('Failed to load. Try again later'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await settleWidget(tester);

      // Retry repeats the failed source page instead of restarting page one.
      expect(setup.repository.requestedPages, [1, 2, 2]);
      expect(find.text('Safe title on page two'), findsOneWidget);
    },
  );

  test(
    'creator results are kept even when the name matches a keyword',
    () async {
      final repository = _CreatorSearchRepository(const [
        CreatorProfile(id: 'alice', name: 'alice spoiler'),
      ]);
      final rules = ContentFilterRules.fromKeywords(['alice']);
      final bloc = await searchBloc(
        repository,
        searchKind: SearchKind.channel,
        query: 'alice',
        rules: rules,
      );

      bloc.add(const FetchNextPage());
      await settleFilterBloc();

      expect(bloc.state.visiblePagingState.pages.single.single.id, 'alice');
      expect(bloc.state.isFilteredEmpty, isFalse);
    },
  );
}

Page<VideoModel> _page(
  int number,
  List<VideoModel> data, {
  required int totalPages,
}) => Page<VideoModel>(data: data, number: number, totalPages: totalPages);

class _PagedVideoSearchRepository({
  required final Map<int, List<VideoModel>> pages,
  required final int totalPages,
  final Set<int>? failOnce,
}) extends FilterTestSearchRepository<VideoModel> {
  final List<int> requestedPages = [];

  @override
  Future<PagedResult<VideoModel>> search(SearchQuery searchQuery) async {
    final page = searchQuery.pageKey;
    requestedPages.add(page);
    if (failOnce?.remove(page) ?? false) {
      return Result.error(Exception('page $page failed'));
    }
    return Result.success(
      _page(page, pages[page] ?? const [], totalPages: totalPages),
    );
  }
}

class _DeferredVideoSearchRepository()
    extends FilterTestSearchRepository<VideoModel> {
  final List<SearchQuery> queries = [];
  final List<Completer<PagedResult<VideoModel>>> pending = [];

  List<int> get requestedPages => [for (final query in queries) query.pageKey];

  @override
  List<SortOption> get sortOptions => const [
    PhotoOrVideoSearchSort.totalrank,
    PhotoOrVideoSearchSort.pubdate,
  ];

  @override
  Future<PagedResult<VideoModel>> search(SearchQuery searchQuery) {
    queries.add(searchQuery);
    final completer = Completer<PagedResult<VideoModel>>();
    pending.add(completer);
    return completer.future;
  }
}

class _CreatorSearchRepository(final List<CreatorProfile> items)
    extends FilterTestSearchRepository<CreatorProfile> {
  @override
  Future<PagedResult<CreatorProfile>> search(SearchQuery searchQuery) async {
    return Result.success(
      Page<CreatorProfile>(data: items, number: 1, totalPages: 1),
    );
  }
}
