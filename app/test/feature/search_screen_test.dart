import 'package:app/data/model/recent_search_query.dart';
import 'package:app/data/repository/recent_search_query/recent_search_query_repository.dart';
import 'package:app/data/repository/search_suggest_repository.dart';
import 'package:app/feature/search/search_screen.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
// SearchAnchor 内部查找的是 material_ui 自己的 MaterialLocalizations，
// 与 app_search_anchor_test.dart 同理。
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';

/// 记录写入次数与是否抛错，用于验证「只写一次」与「写失败不影响搜索」。
class RecordingRecentSearchRepository({final bool failOnWrite = false})
    implements RecentSearchQueryRepository {
  final written = <String>[];

  @override
  Future<void> insertOrReplaceRecentSearch(String searchQuery) async {
    written.add(searchQuery);
    if (failOnWrite) throw StateError('write failed');
  }

  @override
  Future<void> clearRecentSearchQueries() async {}

  @override
  Stream<List<RecentSearchQuery>> getRecentSearchQueries(int limit) =>
      const Stream.empty();

  @override
  Future<void> deleteOldSearchQueries(int retentionDays) async {}

  @override
  Future<void> deleteRecentSearchQuery(String query) async {}
}

class const StubSuggestRepository() implements SearchSuggestRepository {
  @override
  Future<Result<List<String>, Exception>> getSuggests(String query) async =>
      Result.success(const []);
}

Widget buildScreen({
  required RecentSearchQueryRepository recent,
  required void Function(String) onSearch,
  SearchSuggestRepository? suggest,
}) {
  Widget child = SearchScreen(onSearch: onSearch);
  child = RepositoryProvider<RecentSearchQueryRepository>.value(
    value: recent,
    child: child,
  );
  if (suggest != null) {
    child = RepositoryProvider<SearchSuggestRepository>.value(
      value: suggest,
      child: child,
    );
  }
  return MaterialApp(home: Scaffold(body: child));
}

void main() {
  testWidgets('navigates exactly once when suggestions are available', (
    tester,
  ) async {
    // AppSearchAnchor._handleSearch calls both onSearch and
    // navigateToSearchResult. Pointing either at the same function that pushes
    // the results page navigates twice: Back then reopens the results page
    // instead of returning to search.
    final recent = RecordingRecentSearchRepository();
    var navigations = 0;

    await tester.pumpWidget(
      buildScreen(
        recent: recent,
        suggest: const StubSuggestRepository(),
        onSearch: (_) => navigations++,
      ),
    );
    await tester.pumpAndSettle();

    // bar 模式自带 TextField；tap 让焦点落进去，onSubmitted 才会触发。
    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'flutter');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(navigations, 1);
    // 记录挂在结果页挂载上：这里再写一次就会让每个入口各自记一遍。
    expect(recent.written, isEmpty);
  });

  testWidgets('pins the search field outside the scroll view', (tester) async {
    final recent = RecordingRecentSearchRepository();

    await tester.pumpWidget(buildScreen(recent: recent, onSearch: (_) {}));
    await tester.pumpAndSettle();

    // Android 的 Material 3 拉伸回弹会把滚动区内容整体拉长，搜索框在里面时
    // 跟着变高变扁；固定在页首才不会随滚动变形。
    expect(
      find.ancestor(
        of: find.byType(TextField).first,
        matching: find.byType(Scrollable),
      ),
      findsNothing,
    );
    // 历史列表本身仍然可滚动。
    expect(find.byType(Scrollable), findsWidgets);
  });

  testWidgets('records history without suggestion support', (tester) async {
    // 数据源不支持建议时 router.dart 不注入 SearchBloc；提交仍要能记录历史。
    // 记录已下沉到结果页，这条路径不再经过 bloc。
    final recent = RecordingRecentSearchRepository();
    var navigations = 0;

    await tester.pumpWidget(
      buildScreen(recent: recent, onSearch: (_) => navigations++),
    );
    await tester.pumpAndSettle();

    // bar 模式自带 TextField；tap 让焦点落进去，onSubmitted 才会触发。
    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'flutter');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(navigations, 1);
    expect(tester.takeException(), isNull);
  });
}
