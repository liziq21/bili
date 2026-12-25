import 'dart:async';

import 'package:app/data/repository/search_contents_repository.dart';
import 'package:app/domain/search_query_identity.dart';
import 'package:app/feature/search/bloc/search_result_bloc.dart';
import 'package:app/feature/search/search_result.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Page;
import 'package:model/model.dart';

import '../helpers/search_options.dart';

import 'package:app/design/design.dart';

// ignore_for_file: use_primary_constructors

class FakeEmptySearchContentsRepository
    implements SearchContentsRepository<VideoModel> {
  @override
  List<FilterGroup> get filters => const [];

  @override
  List<SortOption> get sortOptions => const [];

  @override
  Future<PagedResult<VideoModel>> search(SearchQuery searchQuery) async {
    return Result.success(Page<VideoModel>(data: [], number: 1, totalPages: 1));
  }
}

void main() {
  testWidgets('SearchResult renders empty state when search returns no items', (
    tester,
  ) async {
    final repository = FakeEmptySearchContentsRepository();
    final bloc = SearchResultBloc<VideoModel>(
      searchContentsRepository: repository,
      query: 'keyword',
      sourceId: 'bilibili',
      searchKind: SearchKind.video,
    );
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<SearchResultBloc<VideoModel>>.value(
          value: bloc,
          child: Scaffold(
            body: SearchResult<VideoModel>(
              scope: 'test.video',
              itemBuilder: (context, item, index) => Text(item.title),
            ),
          ),
        ),
      ),
    );

    bloc.add(const FetchNextPage());
    await tester.pump();

    expect(find.byIcon(AppIcons.searchOff), findsOneWidget);
    expect(find.text('Nothing found'), findsOneWidget);
  });

  test('bloc searches the keyword given at construction', () async {
    final repository = _RecordingSearchContentsRepository();
    final bloc = SearchResultBloc<VideoModel>(
      searchContentsRepository: repository,
      query: 'ign',
      sourceId: 'bilibili',
      searchKind: SearchKind.video,
    );
    addTearDown(bloc.close);

    bloc.add(const FetchNextPage());
    await Future<void>.delayed(Duration.zero);

    expect(repository.queries, hasLength(1));
    expect(repository.queries.single.query, 'ign');
    expect(repository.queries.single.pageKey, 1);
  });

  testWidgets('marks the previous results as stale while a new query loads', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();

    final repository = _ControlledSearchContentsRepository();
    final bloc = SearchResultBloc<VideoModel>(
      searchContentsRepository: repository,
      query: 'flutter',
      sourceId: 'bilibili',
      searchKind: SearchKind.video,
    );
    addTearDown(bloc.close);

    await tester.pumpWidget(_app(bloc));
    await tester.pump();
    expect(repository.completers, hasLength(1));
    repository.completers.single.complete(Result.success(_videoPage(['old'])));
    await tester.pump();
    await tester.pump();

    expect(find.text('old'), findsOneWidget);
    expect(find.text(_refreshingMessage), findsNothing);

    bloc.add(
      ApplySearchOptions(
        filters: bloc.state.filters,
        sortOption: TestSortOption.newest,
      ),
    );
    await tester.pump();
    await tester.pump();

    // 旧条目还在屏幕上，但必须明确标成「不是当前选择的结果」。
    expect(find.text('old'), findsOneWidget);
    expect(find.text(_refreshingMessage), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel(_refreshingMessage)),
      isSemantics(label: _refreshingMessage, isLiveRegion: true),
      reason: 'screen reader users need the stale state announced, not implied',
    );

    repository.completers.last.complete(Result.error(Exception('boom')));
    await tester.pump();
    await tester.pump();

    expect(find.text('old'), findsOneWidget);
    expect(find.text(_failedMessage), findsOneWidget);
    expect(find.text(_refreshingMessage), findsNothing);

    // 重试重跑新选择的第 1 页；成功后旧结果与标识一起消失。
    bloc.add(const FetchNextPage());
    await tester.pump();
    await tester.pump();
    expect(repository.completers, hasLength(3));
    expect(repository.queries.last.pageKey, 1);
    repository.completers.last.complete(Result.success(_videoPage(['fresh'])));
    await tester.pump();
    await tester.pump();

    expect(find.text('fresh'), findsOneWidget);
    expect(find.text('old'), findsNothing);
    expect(find.text(_failedMessage), findsNothing);
    handle.dispose();
  });

  testWidgets('keeps the stale notice visible above the scrolled results', (
    tester,
  ) async {
    final repository = _ControlledSearchContentsRepository();
    final bloc = SearchResultBloc<VideoModel>(
      searchContentsRepository: repository,
      query: 'flutter',
      sourceId: 'bilibili',
      searchKind: SearchKind.video,
    );
    addTearDown(bloc.close);

    await tester.pumpWidget(_app(bloc));
    await tester.pump();
    repository.completers.single.complete(
      Result.success(
        _videoPage([for (var index = 0; index < 30; index++) 'old-$index']),
      ),
    );
    await tester.pump();
    await tester.pump();

    // 滚到旧结果中间：改排序不会把列表带回顶部，提示条必须在视口内。
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pump();

    // 不能靠「首条已经不在树里」判断滚动：视口缓存会保留刚离屏的条目。
    final scrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(
      scrollable.position.pixels,
      greaterThan(0),
      reason: 'the old results must be scrolled before the notice is measured',
    );

    bloc.add(
      ApplySearchOptions(
        filters: bloc.state.filters,
        sortOption: TestSortOption.newest,
      ),
    );
    await tester.pump();
    await tester.pump();

    final results = tester.getRect(find.byType(SearchResult<VideoModel>));
    final refreshing = tester.getRect(find.text(_refreshingMessage));
    expect(refreshing.top, greaterThanOrEqualTo(results.top));
    expect(
      refreshing.top,
      lessThan(results.top + 60),
      reason: 'the notice stays pinned above the cards the user scrolled to',
    );

    repository.completers.last.complete(Result.error(Exception('boom')));
    await tester.pump();
    await tester.pump();

    final failed = tester.getRect(find.text(_failedMessage));
    expect(failed.top, greaterThanOrEqualTo(results.top));
    expect(failed.top, lessThan(results.top + 60));
  });
}

const _refreshingMessage = 'Refreshing - showing the previous results';
const _failedMessage = 'Reload failed - showing the previous results';

Widget _app(SearchResultBloc<VideoModel> bloc) => MaterialApp(
  localizationsDelegates: const [
    ...AppLocalizations.localizationsDelegates,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: BlocProvider<SearchResultBloc<VideoModel>>.value(
    value: bloc,
    child: Scaffold(
      body: SearchResult<VideoModel>(
        scope: 'test.video',
        itemBuilderWithWidth: (context, item, index, width) => Text(item.title),
      ),
    ),
  ),
);

Page<VideoModel> _videoPage(List<String> titles) => Page<VideoModel>(
  data: [
    for (final title in titles)
      VideoModel(id: title, title: title, url: 'https://$title'),
  ],
  number: 1,
  totalPages: 1,
);

/// 每次请求都由测试决定何时返回，用于观察「刷新中/刷新失败」时的界面。
class _ControlledSearchContentsRepository
    implements SearchContentsRepository<VideoModel> {
  final List<SearchQuery> queries = [];
  final List<Completer<PagedResult<VideoModel>>> completers = [];

  @override
  List<FilterGroup> get filters => [
    SingleFilterGroup(
      key: 'duration',
      label: 'Duration',
      options: TestFilterOption.values,
    ),
  ];

  @override
  List<SortOption> get sortOptions => TestSortOption.values;

  @override
  Future<PagedResult<VideoModel>> search(SearchQuery searchQuery) {
    queries.add(searchQuery);
    final completer = Completer<PagedResult<VideoModel>>();
    completers.add(completer);
    return completer.future;
  }
}

class _RecordingSearchContentsRepository
    implements SearchContentsRepository<VideoModel> {
  final List<SearchQuery> queries = [];

  @override
  List<FilterGroup> get filters => const [];

  @override
  List<SortOption> get sortOptions => const [];

  @override
  Future<PagedResult<VideoModel>> search(SearchQuery searchQuery) async {
    queries.add(searchQuery);
    return Result.success(Page<VideoModel>(data: [], number: 1, totalPages: 1));
  }
}
