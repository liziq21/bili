import 'dart:async';

import 'package:app/data/repository/search_contents_repository.dart';
import 'package:app/domain/content_filter_rules.dart';
import 'package:app/domain/content_filter_rules_repository.dart';
import 'package:app/domain/search_query_identity.dart';
import 'package:app/feature/search/bloc/search_result_bloc.dart';
import 'package:app/feature/search/search_result.dart';
import 'package:bilibili/bilibili.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Page;
import 'package:model/model.dart';

import '../../helpers/localized_app.dart';
import '../../helpers/preferences_fakes.dart';

void main() {
  late ContentFilterRulesRepository rulesRepository;

  setUp(() {
    rulesRepository = ContentFilterRulesRepository(useInMemoryPreferences());
  });

  Future<void> applyRules(ContentFilterRules rules) async {
    final result = await rulesRepository.save(rules);
    expect(result.isSuccess(), isTrue);
  }

  Future<SearchResultBloc<VideoModel>> videoBloc(
    SearchContentsRepository<VideoModel> repository, {
    ContentFilterRules rules = ContentFilterRules.empty,
  }) async {
    if (rules.isActive) await applyRules(rules);
    final bloc = SearchResultBloc<VideoModel>(
      searchContentsRepository: repository,
      query: 'flutter',
      sourceId: 'bilibili',
      searchKind: SearchKind.video,
      contentFilterRulesRepository: rulesRepository,
    );
    addTearDown(bloc.close);
    await _waitFor(() => bloc.state.contentFilterRules == rules);
    return bloc;
  }

  test(
    'hides matching items while keeping deduped raw pages as cache',
    () async {
      final repository = _PagedVideoSearchRepository(
        pages: {
          1: [_video('keep', 'Safe title'), _video('hidden', 'Spoiler title')],
        },
        totalPages: 1,
      );
      final bloc = await videoBloc(
        repository,
        rules: ContentFilterRules.fromKeywords(['spoiler']),
      );

      bloc.add(const FetchNextPage());
      await _settle();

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
      expect(repository.requestedPages, [1]);
    },
  );

  test(
    'auto-continues through 5 empty visible pages then waits to continue',
    () async {
      final repository = _PagedVideoSearchRepository(
        pages: {
          for (var page = 1; page <= 5; page++)
            page: [_video('h$page', 'Spoiler $page')],
          6: [_video('keep', 'Safe after five hidden pages')],
          7: [_video('later', 'Later safe page')],
        },
        totalPages: 7,
      );
      final bloc = await videoBloc(
        repository,
        rules: ContentFilterRules.fromKeywords(['spoiler']),
      );

      bloc.add(const FetchNextPage());
      await _waitFor(() => repository.requestedPages.length == 5);
      await _settle();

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
      await _settle();

      expect(repository.requestedPages, [1, 2, 3, 4, 5, 6]);
      expect(bloc.state.visiblePagingState.pages.last.single.id, 'keep');
      expect(bloc.state.consecutiveEmptyVisiblePages, 0);
      expect(bloc.state.pagingState.hasNextPage, isTrue);
    },
  );

  test('stops at the source end when every page is hidden', () async {
    final repository = _PagedVideoSearchRepository(
      pages: {
        1: [_video('h1', 'Spoiler one')],
        2: [_video('h2', 'Spoiler two')],
      },
      totalPages: 2,
    );
    final bloc = await videoBloc(
      repository,
      rules: ContentFilterRules.fromKeywords(['spoiler']),
    );

    bloc.add(const FetchNextPage());
    await _waitFor(() => repository.requestedPages.length == 2);
    await _settle();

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
      final repository = _PagedVideoSearchRepository(
        pages: {
          1: [_video('h1', 'Spoiler one')],
          2: [_video('keep', 'Safe page two')],
          3: [_video('later', 'Safe page three')],
        },
        totalPages: 3,
        failOnce: {2},
      );
      final bloc = await videoBloc(
        repository,
        rules: ContentFilterRules.fromKeywords(['spoiler']),
      );

      bloc.add(const FetchNextPage());
      await _waitFor(() => repository.requestedPages.length == 2);
      await _settle();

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
      await _settle();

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
      final repository = _PagedVideoSearchRepository(
        pages: {
          1: [_video('a', 'Spoiler A'), _video('b', 'Safe B')],
          2: [_video('b', 'Safe B'), _video('c', 'Spoiler C')],
        },
        totalPages: 2,
      );
      final bloc = await videoBloc(
        repository,
        rules: ContentFilterRules.fromKeywords(['spoiler']),
      );

      bloc.add(const FetchNextPage());
      await _settle();
      expect(bloc.state.visiblePagingState.pages.single.map((v) => v.id), [
        'b',
      ]);

      bloc.add(const FetchNextPage());
      await _settle();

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
    final repository = _PagedVideoSearchRepository(
      pages: {
        1: [_video('keep', 'Safe title'), _video('hidden', 'Spoiler title')],
      },
      totalPages: 1,
    );
    final bloc = await videoBloc(repository);

    bloc.add(const FetchNextPage());
    await _settle();
    expect(bloc.state.visiblePagingState.pages.single.map((v) => v.id), [
      'keep',
      'hidden',
    ]);
    expect(repository.requestedPages, [1]);

    // Adding rules hides already-loaded items without asking the source again.
    final spoiler = ContentFilterRules.fromKeywords(['spoiler']);
    await applyRules(spoiler);
    await _waitFor(() => bloc.state.contentFilterRules == spoiler);
    expect(bloc.state.visiblePagingState.pages.single.map((v) => v.id), [
      'keep',
    ]);
    expect(repository.requestedPages, [1]);

    // Removing rules restores hidden items from the raw cache.
    await applyRules(ContentFilterRules.empty);
    await _waitFor(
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
      final bloc = await videoBloc(repository);

      bloc.add(const FetchNextPage());
      await _waitFor(() => repository.pending.length == 1);

      final spoiler = ContentFilterRules.fromKeywords(['spoiler']);
      await applyRules(spoiler);
      await _waitFor(() => bloc.state.contentFilterRules == spoiler);

      repository.pending
          .removeAt(0)
          .complete(
            Result.success(
              _page(1, [
                _video('keep', 'Safe title'),
                _video('hidden', 'Spoiler title'),
              ], totalPages: 1),
            ),
          );
      await _settle();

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
      final bloc = await videoBloc(repository, rules: spoiler);

      bloc.add(const FetchNextPage());
      await _waitFor(() => repository.pending.length == 1);

      bloc.add(
        ApplySearchOptions(
          filters: const [VideoDurationFilter()],
          sortOption: PhotoOrVideoSearchSort.pubdate,
        ),
      );
      await _settle();
      // The new query waits for the in-flight request to finish.
      expect(repository.pending, hasLength(1));

      repository.pending
          .removeAt(0)
          .complete(
            Result.success(
              _page(1, [_video('stale', 'Safe stale')], totalPages: 1),
            ),
          );
      await _waitFor(() => repository.pending.length == 1);

      repository.pending
          .removeAt(0)
          .complete(
            Result.success(
              _page(1, [
                _video('fresh', 'Safe fresh'),
                _video('hidden', 'Spoiler fresh'),
              ], totalPages: 1),
            ),
          );
      await _settle();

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
    final bloc = await videoBloc(repository, rules: spoiler);
    addTearDown(() async {
      if (!bloc.isClosed) await bloc.close();
    });

    bloc.add(const FetchNextPage());
    await _waitFor(() => repository.pending.length == 1);
    repository.pending
        .removeAt(0)
        .complete(
          Result.success(
            _page(1, [_video('h1', 'Spoiler one')], totalPages: 5),
          ),
        );
    await _waitFor(() => repository.pending.length == 1);

    await bloc.close();
    repository.pending
        .removeAt(0)
        .complete(
          Result.success(
            _page(2, [_video('h2', 'Spoiler two')], totalPages: 5),
          ),
        );
    await _settle();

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

  Future<void> waitForRulesOnWidget(
    WidgetTester tester,
    SearchResultBloc<VideoModel> bloc,
    ContentFilterRules rules,
  ) async {
    for (var i = 0; i < 20 && bloc.state.contentFilterRules != rules; i++) {
      await tester.pump();
    }
    expect(bloc.state.contentFilterRules, rules);
  }

  testWidgets('shows the source empty state when a search has no results', (
    tester,
  ) async {
    final repository = _PagedVideoSearchRepository(
      pages: const {},
      totalPages: 1,
    );
    final rules = ContentFilterRules.fromKeywords(['spoiler']);
    await tester.runAsync(() => applyRules(rules));
    final bloc = SearchResultBloc<VideoModel>(
      searchContentsRepository: repository,
      query: 'flutter',
      sourceId: 'bilibili',
      searchKind: SearchKind.video,
      contentFilterRulesRepository: rulesRepository,
    );
    addTearDown(bloc.close);

    await tester.pumpWidget(searchApp(bloc));
    await waitForRulesOnWidget(tester, bloc, rules);
    await settleWidget(tester);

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
      final repository = _PagedVideoSearchRepository(
        pages: {
          1: [_video('hidden', 'Spoiler title')],
        },
        totalPages: 1,
      );
      final rules = ContentFilterRules.fromKeywords(['spoiler']);
      await tester.runAsync(() => applyRules(rules));
      final bloc = SearchResultBloc<VideoModel>(
        searchContentsRepository: repository,
        query: 'flutter',
        sourceId: 'bilibili',
        searchKind: SearchKind.video,
        contentFilterRulesRepository: rulesRepository,
      );
      addTearDown(bloc.close);

      await tester.pumpWidget(searchApp(bloc));
      await waitForRulesOnWidget(tester, bloc, rules);
      await settleWidget(tester);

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
    final repository = _PagedVideoSearchRepository(
      pages: {
        for (var page = 1; page <= 5; page++)
          page: [_video('h$page', 'Spoiler $page')],
        6: [_video('keep', 'Safe title on page six')],
      },
      totalPages: 6,
    );
    final rules = ContentFilterRules.fromKeywords(['spoiler']);
    await tester.runAsync(() => applyRules(rules));
    final bloc = SearchResultBloc<VideoModel>(
      searchContentsRepository: repository,
      query: 'flutter',
      sourceId: 'bilibili',
      searchKind: SearchKind.video,
      contentFilterRulesRepository: rulesRepository,
    );
    addTearDown(bloc.close);

    await tester.pumpWidget(searchApp(bloc));
    await waitForRulesOnWidget(tester, bloc, rules);
    await settleWidget(tester);

    expect(repository.requestedPages, [1, 2, 3, 4, 5]);
    expect(
      find.text('All results are hidden by your content filter rules.'),
      findsOneWidget,
    );
    expect(find.text('Load more'), findsOneWidget);

    await tester.tap(find.text('Load more'));
    await settleWidget(tester);

    expect(repository.requestedPages, [1, 2, 3, 4, 5, 6]);
    expect(find.text('Safe title on page six'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets(
    'offers retry for a failed hidden-page load and keeps raw progress',
    (tester) async {
      final repository = _PagedVideoSearchRepository(
        pages: {
          1: [_video('h1', 'Spoiler one')],
          2: [_video('keep', 'Safe title on page two')],
        },
        totalPages: 2,
        failOnce: {2},
      );
      final rules = ContentFilterRules.fromKeywords(['spoiler']);
      await tester.runAsync(() => applyRules(rules));
      final bloc = SearchResultBloc<VideoModel>(
        searchContentsRepository: repository,
        query: 'flutter',
        sourceId: 'bilibili',
        searchKind: SearchKind.video,
        contentFilterRulesRepository: rulesRepository,
      );
      addTearDown(bloc.close);

      await tester.pumpWidget(searchApp(bloc));
      await waitForRulesOnWidget(tester, bloc, rules);
      await settleWidget(tester);

      expect(repository.requestedPages, [1, 2]);
      expect(find.text('Failed to load. Try again later'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await settleWidget(tester);

      // Retry repeats the failed source page instead of restarting page one.
      expect(repository.requestedPages, [1, 2, 2]);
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
      await applyRules(rules);
      final bloc = SearchResultBloc<CreatorProfile>(
        searchContentsRepository: repository,
        query: 'alice',
        sourceId: 'bilibili',
        searchKind: SearchKind.channel,
        contentFilterRulesRepository: rulesRepository,
      );
      addTearDown(bloc.close);
      await _waitFor(() => bloc.state.contentFilterRules == rules);

      bloc.add(const FetchNextPage());
      await _settle();

      expect(bloc.state.visiblePagingState.pages.single.single.id, 'alice');
      expect(bloc.state.isFilteredEmpty, isFalse);
    },
  );
}

VideoModel _video(String id, String title) =>
    VideoModel(id: id, title: title, url: 'https://example.com/$id');

Page<VideoModel> _page(
  int number,
  List<VideoModel> data, {
  required int totalPages,
}) => Page<VideoModel>(data: data, number: number, totalPages: totalPages);

Future<void> _settle() async {
  for (var i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<void> _waitFor(bool Function() condition) async {
  for (var i = 0; i < 200; i++) {
    if (condition()) return;
    await Future<void>.delayed(Duration.zero);
  }
  fail('Condition was not met');
}

class _PagedVideoSearchRepository({
  required final Map<int, List<VideoModel>> pages,
  required final int totalPages,
  final Set<int>? failOnce,
}) implements SearchContentsRepository<VideoModel> {
  final List<int> requestedPages = [];

  @override
  List<FilterGroup> get filters => const [];

  @override
  List<SortOption> get sortOptions => const [];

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
    implements SearchContentsRepository<VideoModel> {
  final List<SearchQuery> queries = [];
  final List<Completer<PagedResult<VideoModel>>> pending = [];

  List<int> get requestedPages => [for (final query in queries) query.pageKey];

  @override
  List<FilterGroup> get filters => const [];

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

class const _CreatorSearchRepository(final List<CreatorProfile> items)
    implements SearchContentsRepository<CreatorProfile> {
  @override
  List<FilterGroup> get filters => const [];

  @override
  List<SortOption> get sortOptions => const [];

  @override
  Future<PagedResult<CreatorProfile>> search(SearchQuery searchQuery) async {
    return Result.success(
      Page<CreatorProfile>(data: items, number: 1, totalPages: 1),
    );
  }
}
