import 'package:app/data/model/recent_search_query.dart';
import 'package:app/data/repository/recent_search_query/recent_search_query_repository.dart';
import 'package:app/data/repository/search_suggest_repository.dart';
import 'package:app/domain/get_recent_search_queries_use_case.dart';
import 'package:app/feature/search/bloc/search_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model/model.dart';

import '../../helpers/preferences_fakes.dart';

class FakeSuggestRepository(final List<String> suggests)
    implements SearchSuggestRepository {
  final List<String> receivedQueries = [];

  @override
  Future<Result<List<String>, Exception>> getSuggests(String query) async {
    receivedQueries.add(query);
    return Result.success(suggests);
  }
}

class const FakeRecentSearchQueryRepository()
    implements RecentSearchQueryRepository {
  @override
  Stream<List<RecentSearchQuery>> getRecentSearchQueries(int limit) =>
      const Stream.empty();

  @override
  Future<void> insertOrReplaceRecentSearch(String searchQuery) async {}

  @override
  Future<void> clearRecentSearchQueries() async {}

  @override
  Future<void> deleteOldSearchQueries(int retentionDays) async {}

  @override
  Future<void> deleteRecentSearchQuery(String query) async {}
}

/// 构造 SearchBloc 必须发生在 testWidgets 函数体内，不能放进 setUp。
///
/// SearchQueryChanged 的 debounce 定时器绑定在构造所在的 zone 上；
/// setUp 在 fake-async zone 外执行时，tester.pump 无法推进该定时器。
SearchBloc buildSearchAnchorBloc(SearchSuggestRepository suggest) {
  final recent = FakeRecentSearchQueryRepository();
  return SearchBloc(
    searchSuggestRepository: suggest,
    recentSearchQueryRepository: recent,
    getRentSearchQueriesUseCase: GetRecentSearchQueriesUseCase(
      recentSearchQueryRepository: recent,
    ),
    preferences: FakePreferencesDataSource(),
  );
}

/// 推进 SearchBloc 的 300ms debounce。
///
/// pumpAndSettle 只在有排帧时继续循环；debounce 触发后的 async 链尚未排帧
/// 就会被断言抢跑，因此先 pump 一帧，再推进时间并 settle。
Future<void> pumpPastSearchDebounce(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}
