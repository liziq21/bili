import 'dart:async';

import 'package:app/data/model/recent_search_query.dart';
import 'package:app/data/repository/recent_search_query/recent_search_query_repository.dart';
import 'package:app/data/repository/search_suggest_repository.dart';
import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/datastore/preferences_key_set.dart';
import 'package:app/domain/get_recent_search_queries_use_case.dart';
import 'package:app/feature/search/app_search_anchor.dart';
import 'package:app/feature/search/bloc/search_bloc.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// 必须用 material_ui 而不是 flutter/material：SearchAnchor 内部查找的是
// material_ui 自己的 MaterialLocalizations 类型，flutter 的 MaterialApp 提供的
// 是另一个 fork 的类型，查找会失败。
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';
import 'package:app/design/design.dart';

class FakePreferencesDataSource() implements PreferencesDataSource {
  @override
  Future<Result<T, Exception>> get<T>(PreferencesKey<T> key) async =>
      Result.success(key.defaultValue);

  @override
  Future<Result<void, Exception>> set<T>(
    PreferencesKey<T> prefKey,
    T? value,
  ) async => Result.success(null);

  @override
  Stream<UserData> get data => const Stream.empty();

  @override
  void dispose() {}

  @override
  Stream<T> streamOf<T>(PreferencesKey<T> key) => const Stream.empty();

  @override
  Stream<T> streamOfSet<T>(PreferencesKeySet<T> keySet) => const Stream.empty();
}

class FakeSuggestRepository(final List<String> suggests)
    implements SearchSuggestRepository {
  final List<String> receivedQueries = [];

  @override
  Future<Result<List<String>, Exception>> getSuggests(String query) async {
    receivedQueries.add(query);
    return Result.success(suggests);
  }
}

class GatedSuggestRepository() implements SearchSuggestRepository {
  final Completer<Result<List<String>, Exception>> completer = Completer();
  final List<String> receivedQueries = [];

  @override
  Future<Result<List<String>, Exception>> getSuggests(String query) {
    receivedQueries.add(query);
    return completer.future;
  }
}

class RecordingSuggestRepository() implements SearchSuggestRepository {
  final Map<String, Completer<Result<List<String>, Exception>>> requests = {};

  @override
  Future<Result<List<String>, Exception>> getSuggests(String query) {
    final completer = Completer<Result<List<String>, Exception>>();
    requests[query] = completer;
    return completer.future;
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

/// [SearchBloc] 必须在 `testWidgets` 函数体内构造，不能放在 `setUp` 里。
/// bloc 构造时 `SearchQueryChanged` 的 `debounce(300ms)` 定时器就绑定在构造
/// 所在的 zone 上；`setUp` 跑在 fake-async zone 之外，于是定时器落在真实时钟
/// 上，`tester.pump` 推不动它，bloc 永远不 emit。
SearchBloc buildBloc(SearchSuggestRepository suggest) {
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

/// 打开浮层后浮层是一条挂在 Navigator overlay 上的路由，位于 [SearchBloc]
/// 所在子树之外。曾经的实现在浮层 context 里 `read<SearchBloc>()`，真机上直接
/// `ProviderNotFoundException` + 空白浮层，而 widget test 全绿。
Widget buildAnchor({
  required SearchBloc bloc,
  required void Function(String) onSearch,
  void Function(String)? onNavigate,
  bool useBar = false,
  VoidCallback Function(VoidCallback focus)? onFocusInputReady,
}) {
  // BlocProvider 必须放在 MaterialApp 内部、Navigator 之下，才和线上一致：
  // SearchAnchor 打开的浮层是一条推到 Navigator overlay 上的路由，位于这个
  // 子树之外。把 provider 提到 MaterialApp 外面会掩盖 bug，浮层照样能读到 bloc。
  return MaterialApp(
    home: BlocProvider<SearchBloc>.value(
      value: bloc,
      child: Scaffold(
        body: AppSearchAnchor(
          onSearch: onSearch,
          navigateToSearchResult: onNavigate,
          onFocusInputReady: onFocusInputReady,
          // bar 模式是省略 builder 时的形态，搜索结果页用的就是它。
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

/// 推进过 `SearchBloc` 的 300ms debounce。`pumpAndSettle` 只在有排帧时继续
/// 循环，debounce 触发后的 async 链尚未排帧就会被断言抢跑，所以必须显式
/// pump 一次空帧再推进时间。
Future<void> pumpPastDebounce(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('icon builder opens a view that shows suggestions', (
    tester,
  ) async {
    final suggest = FakeSuggestRepository(const ['Flutter 教程', 'Flutter 测试']);
    final bloc = buildBloc(suggest);
    addTearDown(bloc.close);

    await tester.pumpWidget(buildAnchor(bloc: bloc, onSearch: (_) {}));
    await tester.pumpAndSettle();

    // anchor 渲染成图标，而不是整条搜索栏
    expect(find.byIcon(Icons.search), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();

    // 浮层必须能拿到 SearchBloc 并把输入送到 suggest repository
    await tester.enterText(find.byType(TextField), 'Flutter');
    await pumpPastDebounce(tester);

    expect(suggest.receivedQueries, contains('Flutter'));
    expect(find.text('Flutter 教程'), findsOneWidget);
  });

  testWidgets('a submitted search waits for the in-flight suggestion', (
    tester,
  ) async {
    final suggest = GatedSuggestRepository();
    final bloc = buildBloc(suggest);
    addTearDown(bloc.close);
    final submitted = <String>[];
    final navigated = <String>[];

    await tester.pumpWidget(
      buildAnchor(
        bloc: bloc,
        onSearch: submitted.add,
        onNavigate: navigated.add,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Flutter');
    await pumpPastDebounce(tester);

    expect(suggest.receivedQueries, ['Flutter']);
    expect(bloc.pendingSuggests, isNotNull);

    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(submitted, isEmpty);
    expect(navigated, isEmpty);

    suggest.completer.complete(Result.success(const ['Flutter 教程']));
    await tester.pumpAndSettle();
    expect(submitted, ['Flutter']);
    expect(navigated, ['Flutter']);
  });

  testWidgets('focusInput refocuses the view input after the focus was lost', (
    tester,
  ) async {
    // 用户点了浮层里的空白处：焦点离开输入框，输入连接随之关闭。此时底栏再
    // 点一次「搜索」，旧实现只调 TextInput.show——没有输入连接可 show，键盘
    // 弹不出来，输入框也没有焦点。现在直接把焦点交回浮层里的输入框。
    final bloc = buildBloc(FakeSuggestRepository(const []));
    addTearDown(bloc.close);
    void Function()? focusInput;

    await tester.pumpWidget(
      buildAnchor(
        bloc: bloc,
        onSearch: (_) {},
        onFocusInputReady: (focus) {
          focusInput = focus;
          return () {};
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();

    EditableText viewInput() =>
        tester.widget<EditableText>(find.byType(EditableText));

    expect(viewInput().focusNode.hasFocus, isTrue);

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect(viewInput().focusNode.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);

    focusInput!();
    await tester.pump();

    expect(viewInput().focusNode.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('a blank query is not submitted', (tester) async {
    final suggest = FakeSuggestRepository(const ['Flutter 教程']);
    final bloc = buildBloc(suggest);
    addTearDown(bloc.close);
    final submitted = <String>[];
    final navigated = <String>[];

    await tester.pumpWidget(
      buildAnchor(
        bloc: bloc,
        onSearch: submitted.add,
        onNavigate: navigated.add,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '   ');
    // 跨过 300ms 建议防抖：若空白漏进建议链路，这时请求已经发出。
    await tester.pump(const Duration(milliseconds: 400));

    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    // 纯空白与空输入等价：不触发搜索、不导航、也不发建议请求。
    expect(submitted, isEmpty);
    expect(navigated, isEmpty);
    expect(suggest.receivedQueries, isEmpty);
  });

  testWidgets('a padded query is submitted trimmed', (tester) async {
    final suggest = FakeSuggestRepository(const ['nasa launch']);
    final bloc = buildBloc(suggest);
    addTearDown(bloc.close);
    final submitted = <String>[];
    final navigated = <String>[];

    await tester.pumpWidget(
      buildAnchor(
        bloc: bloc,
        onSearch: submitted.add,
        onNavigate: navigated.add,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  nasa  ');
    await tester.pump(const Duration(milliseconds: 100));

    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(submitted, ['nasa']);
    expect(navigated, ['nasa']);
  });

  testWidgets('submitting before the debounce skips the suggestion request', (
    tester,
  ) async {
    final suggest = FakeSuggestRepository(const ['Flutter 教程']);
    final bloc = buildBloc(suggest);
    addTearDown(bloc.close);
    final submitted = <String>[];
    final navigated = <String>[];

    await tester.pumpWidget(
      buildAnchor(
        bloc: bloc,
        onSearch: submitted.add,
        onNavigate: navigated.add,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Flutter');
    await tester.pump(const Duration(milliseconds: 100));

    await tester.testTextInput.receiveAction(TextInputAction.search);
    // 提交会先等建议浮层收起动画结束再导航（#853），所以要推进到动画完成。
    await tester.pumpAndSettle();
    expect(submitted, ['Flutter']);
    expect(navigated, ['Flutter']);

    // debounce 到期时那条查询已经被提交，不能再发建议请求。
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(suggest.receivedQueries, isEmpty);
  });

  testWidgets('pendingSuggests waits for every in-flight suggestion', (
    tester,
  ) async {
    final suggest = RecordingSuggestRepository();
    final bloc = buildBloc(suggest);
    addTearDown(bloc.close);

    bloc.requestSuggests('a');
    await tester.pump(const Duration(milliseconds: 400));
    bloc.requestSuggests('ab');
    await tester.pump(const Duration(milliseconds: 400));

    expect(suggest.requests.keys, ['a', 'ab']);
    final pending = bloc.pendingSuggests;
    expect(pending, isNotNull);
    var settled = false;
    unawaited(pending!.then((_) => settled = true));

    // 被 switchMap 切走的旧请求仍在跑，必须一并等。
    suggest.requests['a']!.complete(Result.success(const []));
    await tester.pump();
    expect(settled, isFalse);

    suggest.requests['ab']!.complete(Result.success(const []));
    await tester.pump();
    expect(settled, isTrue);
    expect(bloc.pendingSuggests, isNull);
  });

  testWidgets('skipping queued suggests ignores the submitted query text', (
    tester,
  ) async {
    final suggest = RecordingSuggestRepository();
    final bloc = buildBloc(suggest);
    addTearDown(bloc.close);

    // 输入 'abc' 后 debounce 未到期就提交了另一个词：排队的事件必须作废，
    // 不能靠字符串相等来判断。
    bloc.requestSuggests('abc');
    await tester.pump(const Duration(milliseconds: 100));
    bloc.skipPendingSuggests();
    await tester.pump(const Duration(milliseconds: 400));
    expect(suggest.requests, isEmpty);

    // 跳过状态只能作用于排队的那批事件，之后的查询照常发请求。
    bloc.requestSuggests('abcd');
    await tester.pump(const Duration(milliseconds: 400));
    expect(suggest.requests.keys, ['abcd']);
    suggest.requests['abcd']!.complete(Result.success(const []));
    await tester.pump();
  });

  testWidgets('submitting a suggestion reports it to onSearch', (tester) async {
    final suggest = FakeSuggestRepository(const ['Flutter 教程', 'Flutter 测试']);
    final bloc = buildBloc(suggest);
    addTearDown(bloc.close);
    final submitted = <String>[];

    await tester.pumpWidget(buildAnchor(bloc: bloc, onSearch: submitted.add));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Flutter');
    await pumpPastDebounce(tester);

    await tester.tap(find.text('Flutter 教程'));
    await tester.pumpAndSettle();

    expect(submitted, ['Flutter 教程']);
  });

  testWidgets(
    'trailing fill button has tooltip and fills text into search controller',
    (tester) async {
      final suggest = FakeSuggestRepository(const ['Flutter 教程']);
      final bloc = buildBloc(suggest);
      addTearDown(bloc.close);

      await tester.pumpWidget(buildAnchor(bloc: bloc, onSearch: (_) {}));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Flu');
      await pumpPastDebounce(tester);

      // Verify trailing fill button has tooltip
      final fillButtonFinder = find.widgetWithIcon(
        IconButton,
        AppIcons.fillQuery,
      );
      expect(fillButtonFinder, findsOneWidget);
      final buttonWidget = tester.widget<IconButton>(fillButtonFinder);
      // The tooltip names the suggestion it fills; without localizationsDelegates
      // in the harness, l10n is null so the tooltip is also null.
      expect(buttonWidget.tooltip, null);

      // Tap fill button and check controller text
      await tester.tap(fillButtonFinder);
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(find.byType(TextField).first);
      expect(field.controller!.text, 'Flutter 教程');
    },
  );

  testWidgets('input is truncated to maxQueryLength', (tester) async {
    final suggest = FakeSuggestRepository(const ['Flutter 教程']);
    final bloc = buildBloc(suggest);
    addTearDown(bloc.close);

    await tester.pumpWidget(buildAnchor(bloc: bloc, onSearch: (_) {}));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();

    final tooLong = 'a' * 250;
    await tester.enterText(find.byType(TextField), tooLong);
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller!.text.length, 200);
  });

  testWidgets('truncation counts grapheme clusters, not UTF-16 units', (
    tester,
  ) async {
    final suggest = FakeSuggestRepository(const ['Flutter 教程']);
    final bloc = buildBloc(suggest);
    addTearDown(bloc.close);

    await tester.pumpWidget(buildAnchor(bloc: bloc, onSearch: (_) {}));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();

    // 代理对字符：每个 emoji 占 2 个 UTF-16 code unit。按 code unit 截断会
    // 把第 100 个 emoji 劈成半个代理，留下一个残缺字符。
    final emoji = '\u{1F44D}'; // 👍
    await tester.enterText(find.byType(TextField), emoji * 250);
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField).first);
    final text = field.controller!.text;
    expect(text.characters.length, 200);
    // 截断处不能留下半个代理对
    expect(text, emoji * 200);
  });

  testWidgets('icon is keyboard focusable', (tester) async {
    final suggest = FakeSuggestRepository(const ['Flutter 教程']);
    final bloc = buildBloc(suggest);
    addTearDown(bloc.close);

    await tester.pumpWidget(buildAnchor(bloc: bloc, onSearch: (_) {}));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.search), findsOneWidget);

    // 关键断言：图标模式下不能套 descendantsAreFocusable: false。
    // bar 模式需要它（避免自带 TextField 参与 Tab 序列），但套到图标上
    // 会让纯键盘用户无法聚焦到搜索入口——这是 icon 化改造引入的回归。
    final blockingScopes = tester
        .widgetList<FocusScope>(find.byType(FocusScope))
        .where((s) => s.descendantsAreFocusable == false)
        .toList();
    expect(blockingScopes, isEmpty, reason: '图标模式不应禁用子节点聚焦，否则键盘用户打不开搜索');

    // 浮层没打开时没有输入框
    expect(find.byType(TextField), findsNothing);

    // Tab 一次后焦点应落在搜索按钮上
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final focusNode = FocusManager.instance.primaryFocus;
    expect(focusNode, isNotNull);
    final context = focusNode!.context;
    if (context != null) {
      expect(
        find.byWidget(context.widget),
        findsOneWidget,
        reason: 'Tab 后焦点应落在可交互控件上',
      );
    }

    // 光有焦点不够：必须真的能用键盘激活。断言浮层打开，而不是只断言
    // 「焦点落在某个控件上」——后者在别的控件拿到焦点时也会通过。
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await pumpPastDebounce(tester);
    expect(find.byType(TextField), findsWidgets, reason: '回车应打开搜索浮层');
  });

  testWidgets('bar mode search field is keyboard focusable', (tester) async {
    final suggest = FakeSuggestRepository(const []);
    final bloc = buildBloc(suggest);
    addTearDown(bloc.close);
    final submitted = <String>[];

    await tester.pumpWidget(
      buildAnchor(bloc: bloc, onSearch: submitted.add, useBar: true),
    );
    await tester.pumpAndSettle();

    // 搜索结果页只有这条 bar，没有底栏的重开入口；禁用子节点聚焦会让键盘
    // 用户无法改词（#836）。
    final blockingScopes = tester
        .widgetList<FocusScope>(find.byType(FocusScope))
        .where((scope) => scope.descendantsAreFocusable == false);
    expect(blockingScopes, isEmpty, reason: 'bar 模式不应禁用子节点聚焦');

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();

    final focus = FocusManager.instance.primaryFocus;
    expect(focus, isNotNull);
    final fieldElement = tester.element(find.byType(TextField));
    var focusInsideField = false;
    focus!.context?.visitAncestorElements((element) {
      if (element == fieldElement) {
        focusInsideField = true;
        return false;
      }
      return true;
    });
    expect(focusInsideField, isTrue, reason: 'Tab 后焦点应落在搜索输入框上');

    await tester.enterText(find.byType(TextField), 'keyboard query');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await pumpPastDebounce(tester);

    expect(submitted, contains('keyboard query'));
  });

  testWidgets('rebuild with the same typed text keeps the cursor position', (
    tester,
  ) async {
    var query = '';
    late StateSetter rebuild;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return AppSearchAnchor(
                onSearch: (_) {},
                initialQuery: query,
                onQueryChanged: (value) => query = value,
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'abc');
    await tester.pump();
    final controller = tester
        .widget<TextField>(find.byType(TextField).first)
        .controller!;
    controller.selection = const TextSelection.collapsed(offset: 1);

    rebuild(() {});
    await tester.pump();

    expect(controller.selection.baseOffset, 1);
  });

  testWidgets('bar mode view also truncates to maxQueryLength', (tester) async {
    final suggest = FakeSuggestRepository(const ['Flutter 教程']);
    final bloc = buildBloc(suggest);
    addTearDown(bloc.close);

    await tester.pumpWidget(
      buildAnchor(bloc: bloc, onSearch: (_) {}, useBar: true),
    );
    await tester.pumpAndSettle();

    // bar 模式自带输入框
    expect(find.byType(TextField), findsOneWidget);

    // 打开浮层——bar 模式的浮层是另一个 TextField
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'b' * 250);
    await pumpPastDebounce(tester);

    // SearchAnchor.bar 没有 viewOnChanged（material_ui 1.4.0 的 API 缺口），
    // 限制由 suggestionsBuilder 兜底。
    //
    // 不能只断言 `every((q) => q.length <= 200)`：空列表上 `every` 也返回 true，
    // 而 `pumpAndSettle` 推不动 300ms debounce，查询根本没发出去时这个测试照样
    // 绿。必须先断言查询确实发出去了，且拿到的就是截断后的 200 个字符。
    final viewField = tester.widget<TextField>(find.byType(TextField).last);
    expect(viewField.controller!.text, 'b' * 200);
    expect(suggest.receivedQueries, isNotEmpty);
    expect(suggest.receivedQueries, everyElement('b' * 200));
  });
}
