import 'package:app/data/model/recent_search_query.dart';
import 'package:app/feature/search/app_search_anchor.dart';
import 'package:app/feature/search/bloc/search_bloc.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
// SearchAnchor 内部查找的是 material_ui 自己的 MaterialLocalizations 类型，
// flutter 的 MaterialApp 提供的是另一个 fork 的类型，查找会失败。
import 'package:material_ui/material_ui.dart';
import 'package:app/design/design.dart';

import 'search_anchor_test_support.dart';

Widget buildAnchor({
  required SearchBloc bloc,
  required void Function(String) onSearch,
  bool useBar = false,
  List<RecentSearchQuery> recentSearchQuery = const [],
  void Function(String)? onDeleteRecentSearch,
  void Function()? onClearRecentSearch,
  String initialQuery = '',
}) {
  return MaterialApp(
    home: BlocProvider<SearchBloc>.value(
      value: bloc,
      child: Scaffold(
        body: AppSearchAnchor(
          onSearch: onSearch,
          initialQuery: initialQuery,
          recentSearchQuery: recentSearchQuery,
          onDeleteRecentSearch: onDeleteRecentSearch,
          onClearRecentSearch: onClearRecentSearch,
          builder: useBar
              ? null
              : (context, controller) => IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: controller.openView,
                ),
        ),
      ),
    ),
  );
}

/// 不带 [SearchBloc] 的 anchor：验证数据源不支持建议时历史仍然可用。
Widget buildAnchorWithoutBloc({
  required void Function(String) onSearch,
  List<RecentSearchQuery> recentSearchQuery = const [],
  void Function(String)? onDeleteRecentSearch,
  void Function()? onClearRecentSearch,
}) {
  return MaterialApp(
    home: Scaffold(
      body: AppSearchAnchor(
        onSearch: onSearch,
        recentSearchQuery: recentSearchQuery,
        onDeleteRecentSearch: onDeleteRecentSearch,
        onClearRecentSearch: onClearRecentSearch,
        builder: (context, controller) => IconButton(
          icon: const Icon(Icons.search),
          onPressed: controller.openView,
        ),
      ),
    ),
  );
}

void main() {
  group('mergeSuggestions', () {
    test('returns suggestions first, then history, deduped', () {
      final result = mergeSuggestions(
        query: 'flutter',
        suggests: ['flutter tutorial', 'flutter test', 'flutter web'],
        history: [
          RecentSearchQuery(query: 'flutter web', queriedDate: DateTime.now()),
          RecentSearchQuery(
            query: 'dart tutorial',
            queriedDate: DateTime.now(),
          ),
        ],
      );

      expect(result, [
        'flutter tutorial',
        'flutter test',
        'flutter web',
        'dart tutorial',
      ]);
    });

    test('does not include the current query itself', () {
      final result = mergeSuggestions(
        query: 'flutter',
        suggests: ['flutter', 'flutter tutorial'],
        history: [
          RecentSearchQuery(query: 'flutter', queriedDate: DateTime.now()),
        ],
      );

      expect(result, ['flutter tutorial']);
    });

    test('dedupes case-insensitively, keeps first occurrence casing', () {
      final result = mergeSuggestions(
        query: 'flutter',
        suggests: ['FlUtTeR tutorial'],
        history: [
          RecentSearchQuery(
            query: 'FLUTTER TUTORIAL',
            queriedDate: DateTime.now(),
          ),
        ],
      );

      // 输入给的是同一个词的大小写变体，去重后只保留建议词那一份原文。
      expect(result, ['FlUtTeR tutorial']);
    });

    test('trims whitespace before dedup', () {
      final result = mergeSuggestions(
        query: 'flutter',
        suggests: ['  flutter tutorial  '],
        history: [
          RecentSearchQuery(
            query: 'flutter tutorial',
            queriedDate: DateTime.now(),
          ),
        ],
      );

      expect(result, ['flutter tutorial']);
    });

    test('trims the query before filtering it out', () {
      final result = mergeSuggestions(
        query: '  flutter  ',
        suggests: ['flutter', 'flutter tutorial'],
        history: const [],
      );

      expect(result, ['flutter tutorial']);
    });

    test('handles empty inputs gracefully', () {
      final result = mergeSuggestions(query: '', suggests: [], history: []);
      expect(result, []);
    });

    test('preserves order: suggests first, then history', () {
      final result = mergeSuggestions(
        query: 'flutter',
        suggests: ['a', 'b'],
        history: [
          RecentSearchQuery(query: 'c', queriedDate: DateTime.now()),
          RecentSearchQuery(query: 'a', queriedDate: DateTime.now()),
          RecentSearchQuery(query: 'd', queriedDate: DateTime.now()),
        ],
      );

      expect(result, ['a', 'b', 'c', 'd']);
    });
  });

  group('AppSearchAnchor initial query', () {
    testWidgets('bar shows the query the result page was opened with', (
      tester,
    ) async {
      // Given 结果页带着关键词打开搜索栏。
      await tester.pumpWidget(
        buildAnchor(
          bloc: buildSearchAnchorBloc(FakeSuggestRepository(const [])),
          onSearch: (_) {},
          useBar: true,
          initialQuery: 'linux',
        ),
      );
      await tester.pump();

      // Then 输入框回显该关键词，而不是只剩占位提示。
      expect(find.text('linux'), findsOneWidget);
    });

    testWidgets('bar picks up a new query when the widget is updated', (
      tester,
    ) async {
      // Given 结果页已经渲染过一次。
      Widget build(String query) => buildAnchor(
        bloc: buildSearchAnchorBloc(FakeSuggestRepository(const [])),
        onSearch: (_) {},
        useBar: true,
        initialQuery: query,
      );
      await tester.pumpWidget(build('linux'));
      await tester.pump();

      // When 用另一个关键词重新打开结果页。
      await tester.pumpWidget(build('dart'));
      await tester.pump();

      // Then 输入框跟着换成新关键词。
      expect(find.text('dart'), findsOneWidget);
      expect(find.text('linux'), findsNothing);
    });
  });

  group('AppSearchAnchor history interactions', () {
    late List<String> deletedQueries;
    late bool cleared;
    late List<RecentSearchQuery> history;

    setUp(() {
      deletedQueries = [];
      cleared = false;
      history = [
        RecentSearchQuery(query: 'flutter', queriedDate: DateTime.now()),
        RecentSearchQuery(query: 'dart', queriedDate: DateTime.now()),
        RecentSearchQuery(query: 'widget testing', queriedDate: DateTime.now()),
      ];
    });

    testWidgets('empty query shows history list with clear button', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildAnchorWithoutBloc(
          onSearch: (_) {},
          recentSearchQuery: history,
          onDeleteRecentSearch: deletedQueries.add,
          onClearRecentSearch: () => cleared = true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();

      expect(find.text('Recent searches'), findsOneWidget);
      expect(find.text('Clear all search history'), findsOneWidget);
      expect(find.text('flutter'), findsOneWidget);
      expect(find.text('dart'), findsOneWidget);
      expect(find.text('widget testing'), findsOneWidget);
    });

    testWidgets('empty query with no history shows empty state', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildAnchorWithoutBloc(
          onSearch: (_) {},
          onDeleteRecentSearch: deletedQueries.add,
          onClearRecentSearch: () => cleared = true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();

      expect(find.text('No search history yet'), findsOneWidget);
      expect(find.text('Clear all search history'), findsNothing);
    });

    testWidgets('tap history item searches', (tester) async {
      final searches = <String>[];

      await tester.pumpWidget(
        buildAnchorWithoutBloc(
          onSearch: searches.add,
          recentSearchQuery: history,
          onDeleteRecentSearch: deletedQueries.add,
          onClearRecentSearch: () => cleared = true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();

      await tester.tap(find.text('dart'));
      await tester.pumpAndSettle();

      expect(searches, ['dart']);
    });

    testWidgets('long press history item deletes it', (tester) async {
      await tester.pumpWidget(
        buildAnchorWithoutBloc(
          onSearch: (_) {},
          recentSearchQuery: history,
          onDeleteRecentSearch: deletedQueries.add,
          onClearRecentSearch: () => cleared = true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();

      await tester.longPress(find.text('dart'));
      await tester.pumpAndSettle();

      expect(deletedQueries, ['dart']);
    });

    testWidgets('deleting a row drops it from the already open overlay', (
      tester,
    ) async {
      // 浮层是 overlay 上的一条独立路由，父页面重建不会重建它；删掉的词必须
      // 从浮层里消失，而不是留到用户重开浮层才更新。
      Widget anchorWith(List<RecentSearchQuery> recent) =>
          buildAnchorWithoutBloc(
            onSearch: (_) {},
            recentSearchQuery: recent,
            onDeleteRecentSearch: deletedQueries.add,
            onClearRecentSearch: () => cleared = true,
          );

      await tester.pumpWidget(anchorWith(history));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();
      expect(find.text('dart'), findsOneWidget);

      await tester.longPress(find.text('dart'));
      await tester.pumpAndSettle();
      expect(deletedQueries, ['dart']);

      // 仓库的 watch 流把新快照推回页面，页面重建 anchor。
      await tester.pumpWidget(
        anchorWith([
          for (final item in history)
            if (item.query != 'dart') item,
        ]),
      );
      await tester.pumpAndSettle();

      expect(find.text('dart'), findsNothing);
      expect(find.text('flutter'), findsOneWidget);
      expect(find.text('widget testing'), findsOneWidget);
    });

    testWidgets('clearing history empties the already open overlay', (
      tester,
    ) async {
      Widget anchorWith(List<RecentSearchQuery> recent) =>
          buildAnchorWithoutBloc(
            onSearch: (_) {},
            recentSearchQuery: recent,
            onDeleteRecentSearch: deletedQueries.add,
            onClearRecentSearch: () => cleared = true,
          );

      await tester.pumpWidget(anchorWith(history));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Clear all search history'));
      await tester.pumpAndSettle();
      expect(cleared, isTrue);

      await tester.pumpWidget(anchorWith(const []));
      await tester.pumpAndSettle();

      expect(find.text('flutter'), findsNothing);
      expect(find.text('No search history yet'), findsOneWidget);
      expect(find.text('Clear all search history'), findsNothing);
    });

    testWidgets('clear button clears all history', (tester) async {
      await tester.pumpWidget(
        buildAnchorWithoutBloc(
          onSearch: (_) {},
          recentSearchQuery: history,
          onDeleteRecentSearch: deletedQueries.add,
          onClearRecentSearch: () => cleared = true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Clear all search history'));
      await tester.pumpAndSettle();

      expect(cleared, isTrue);
    });

    testWidgets('fill button puts the item into the controller', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildAnchorWithoutBloc(
          onSearch: (_) {},
          recentSearchQuery: history,
          onDeleteRecentSearch: deletedQueries.add,
          onClearRecentSearch: () => cleared = true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();

      // 第二行的填入按钮（第一行对应 flutter）
      final fillButtons = find.widgetWithIcon(IconButton, AppIcons.fillQuery);
      expect(fillButtons, findsNWidgets(3));

      await tester.tap(fillButtons.at(1));
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'dart');
      // 填入不等于搜索
      expect(deletedQueries, isEmpty);
    });

    testWidgets('no delete when onDeleteRecentSearch is null', (tester) async {
      await tester.pumpWidget(
        buildAnchorWithoutBloc(
          onSearch: (_) {},
          recentSearchQuery: history,
          onClearRecentSearch: () => cleared = true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();

      await tester.longPress(find.text('dart'));
      await tester.pumpAndSettle();

      expect(deletedQueries, isEmpty);
    });

    testWidgets('non-empty query merges suggestions with history, deduped', (
      tester,
    ) async {
      final suggestRepo = FakeSuggestRepository(const [
        'flutter tutorial',
        'flutter test',
        'dart async',
      ]);
      final bloc = buildSearchAnchorBloc(suggestRepo);
      addTearDown(bloc.close);

      await tester.pumpWidget(
        buildAnchor(
          bloc: bloc,
          onSearch: (_) {},
          recentSearchQuery: history,
          onDeleteRecentSearch: deletedQueries.add,
          onClearRecentSearch: () => cleared = true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();

      // 'flutter' 是历史项且等于当前输入，被过滤；'dart' 与建议词的
      // 'dart async' 不重复，应保留在尾部。
      await tester.enterText(find.byType(TextField), 'flutter');
      await pumpPastSearchDebounce(tester);

      expect(find.text('flutter tutorial'), findsOneWidget);
      expect(find.text('flutter test'), findsOneWidget);
      expect(find.text('dart async'), findsOneWidget);
      // 当前输入本身不重复出现
      final tiles = tester.widgetList<ListTile>(find.byType(ListTile));
      expect(
        tiles.where((tile) => (tile.title as Text).data == 'flutter').length,
        0,
      );
    });

    testWidgets('history items remain tappable when there is no SearchBloc', (
      tester,
    ) async {
      final searches = <String>[];

      await tester.pumpWidget(
        buildAnchorWithoutBloc(
          onSearch: searches.add,
          recentSearchQuery: history,
          onDeleteRecentSearch: deletedQueries.add,
          onClearRecentSearch: () => cleared = true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'flut');
      await pumpPastSearchDebounce(tester);

      // 没有 bloc 也要把历史列出来，且能点开搜索
      expect(find.text('flutter'), findsOneWidget);
      await tester.tap(find.text('flutter'));
      await tester.pumpAndSettle();

      expect(searches, ['flutter']);
    });
  });
}
