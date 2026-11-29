import 'package:app/data/repository/search_contents_repository.dart';
import 'package:app/feature/search/bloc/search_result_bloc.dart';
import 'package:app/feature/search/search_result.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Page;
import 'package:model/model.dart';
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
    );
    addTearDown(bloc.close);

    bloc.add(const FetchNextPage());
    await Future<void>.delayed(Duration.zero);

    expect(repository.queries, hasLength(1));
    expect(repository.queries.single.query, 'ign');
    expect(repository.queries.single.pageKey, 1);
  });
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
