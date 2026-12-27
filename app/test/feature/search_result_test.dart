import 'dart:async';

import 'package:app/data/repository/search_contents_repository.dart';
import 'package:app/domain/search_query_identity.dart';
import 'package:app/feature/search/bloc/search_result_bloc.dart';
import 'package:app/feature/search/search_result.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/l10n/localization_file/app_localizations_en.dart';
import 'package:app/l10n/localization_file/app_localizations_zh.dart';
import 'package:app/ui/common/rate_limit_retry.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/semantics.dart';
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
    final bloc = _videoBloc(repository);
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
    final bloc = _videoBloc(repository);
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

  testWidgets(
    'refresh failure on a single-page result offers a retry in the stale notice',
    (tester) async {
      final handle = tester.ensureSemantics();
      final (repository, bloc) = _newControlledSearch();
      final l10n = AppLocalizationsEn();

      await _pumpFailedSortRefresh(
        tester,
        repository,
        bloc,
        error: Exception('boom'),
      );

      expect(find.text('old'), findsOneWidget);
      expect(find.text(_failedMessage), findsOneWidget);
      expect(bloc.state.pagingState.hasNextPage, isFalse);
      // 尾部错误格只在 hasNextPage 为真时渲染；最后一页时只有提示条这一处入口。
      final retry = find.widgetWithText(TextButton, l10n.refreshFailedRetry);
      expect(retry, findsOneWidget);
      expect(
        tester
            .getSemantics(retry)
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue,
        reason: 'screen reader users must be able to activate the retry',
      );
      expect(
        tester.getRect(retry).bottom,
        lessThanOrEqualTo(tester.getRect(find.text('old')).top),
        reason: 'the retry sits in the pinned notice above the old results',
      );

      await _retryStaleNotice(tester, repository, retry);

      expect(find.text('fresh'), findsOneWidget);
      expect(find.text('old'), findsNothing);
      expect(find.text(_failedMessage), findsNothing);
      expect(
        find.widgetWithText(TextButton, l10n.refreshFailedRetry),
        findsNothing,
      );
      handle.dispose();
    },
  );

  testWidgets(
    'refresh failure with more pages keeps the notice retry above the results',
    (tester) async {
      final (repository, bloc) = _newControlledSearch();
      final l10n = AppLocalizationsEn();

      // 多页旧结果：尾部错误格在列表末尾，不滚动不可见。
      await _pumpFailedSortRefresh(
        tester,
        repository,
        bloc,
        error: Exception('boom'),
        totalPages: 2,
        titles: [for (var index = 0; index < 30; index++) 'old-$index'],
      );

      expect(find.text(_failedMessage), findsOneWidget);
      expect(bloc.state.pagingState.hasNextPage, isTrue);
      final retry = find.widgetWithText(TextButton, l10n.refreshFailedRetry);
      expect(retry, findsOneWidget);
      expect(
        tester.getRect(retry).bottom,
        lessThanOrEqualTo(tester.getRect(find.text('old-0')).top),
        reason: 'the retry stays pinned above the long list of old results',
      );

      await _retryStaleNotice(tester, repository, retry);
      expect(find.text('fresh'), findsOneWidget);
    },
  );

  testWidgets(
    'a rate-limited refresh failure keeps the notice retry behind the cooldown',
    (tester) async {
      resetAllRateLimitCooldowns();
      addTearDown(resetAllRateLimitCooldowns);
      final (repository, bloc) = _newControlledSearch();
      final l10n = AppLocalizationsEn();
      final base = rateLimitRetryBaseCooldown.inSeconds;

      await _pumpFailedSortRefresh(
        tester,
        repository,
        bloc,
        error: _RateLimitedFailure(),
        totalPages: 2,
        titles: [for (var index = 0; index < 30; index++) 'old-$index'],
      );

      final countdown = find.text(l10n.retryInSeconds(base));
      expect(countdown, findsOneWidget);
      expect(find.text(l10n.refreshFailedRetry), findsNothing);
      expect(find.text(_failedMessage), findsOneWidget);

      await tester.tap(countdown, warnIfMissed: false);
      await tester.pump();
      expect(repository.completers, hasLength(2));

      await tester.pump(rateLimitRetryBaseCooldown);
      final retry = find.widgetWithText(TextButton, l10n.refreshFailedRetry);
      expect(retry, findsOneWidget);

      await _tapAndExpectFirstPageRequest(tester, repository, retry);

      // 冷却结束后重试又被拒：提示条保持失败语义，冷却按连击翻倍，期间不再发请求。
      repository.completers.last.complete(Result.error(_RateLimitedFailure()));
      await tester.pump();
      await tester.pump();

      final nextCountdown = find.text(l10n.retryInSeconds(base * 2));
      expect(nextCountdown, findsOneWidget);
      expect(find.text(_failedMessage), findsOneWidget);
      expect(find.text('old-0'), findsOneWidget);

      // 尾部入口也在重试同一个首屏，必须继承顶部的 30s 连续限流冷却。
      // 倒计时仍在运行，避免 pumpAndSettle 无限推进帧直至超时。
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -4000));
      await tester.pump();
      await tester.pump();
      final sharedCountdowns = find.text(l10n.retryInSeconds(base * 2));
      expect(sharedCountdowns, findsNWidgets(2));
      await tester.tap(sharedCountdowns.last, warnIfMissed: false);
      await tester.pump();
      expect(repository.completers, hasLength(3));

      await tester.tap(nextCountdown.first, warnIfMissed: false);
      await tester.pump();
      expect(repository.completers, hasLength(3));
      // 卸载以释放倒计时 Timer。
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'the stale notice retry fits across locales, text scales and viewports',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;
      final l10nByLocale = {
        const Locale('en'): AppLocalizationsEn(),
        const Locale('zh'): AppLocalizationsZh(),
      };

      for (final entry in l10nByLocale.entries) {
        for (final textScale in const [1.0, 2.0]) {
          for (final size in const [Size(360, 640), Size(1024, 768)]) {
            tester.view.physicalSize = size;
            final (repository, bloc) = _newControlledSearch();

            await _pumpFailedSortRefresh(
              tester,
              repository,
              bloc,
              error: Exception('boom'),
              locale: entry.key,
              textScale: textScale,
            );

            final scenario = '${entry.key} ${textScale}x $size';
            expect(tester.takeException(), isNull, reason: scenario);
            final retry = find.widgetWithText(
              TextButton,
              entry.value.refreshFailedRetry,
            );
            expect(retry, findsOneWidget, reason: scenario);

            await _tapAndExpectFirstPageRequest(tester, repository, retry);
            expect(tester.takeException(), isNull, reason: scenario);

            repository.completers.last.complete(
              Result.success(_videoPage(['fresh'])),
            );
            await tester.pump();
            await tester.pump();
            expect(tester.takeException(), isNull, reason: scenario);
            await tester.pumpWidget(const SizedBox());
          }
        }
      }
    },
  );
}

const _refreshingMessage = 'Refreshing - showing the previous results';
const _failedMessage = 'Reload failed - showing the previous results';

Widget _app(
  SearchResultBloc<VideoModel> bloc, {
  Locale locale = const Locale('en'),
  double textScale = 1,
}) => MaterialApp(
  locale: locale,
  localizationsDelegates: const [
    ...AppLocalizations.localizationsDelegates,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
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

SearchResultBloc<VideoModel> _videoBloc(
  _ControlledSearchContentsRepository repository,
) => SearchResultBloc<VideoModel>(
  searchContentsRepository: repository,
  query: 'flutter',
  sourceId: 'bilibili',
  searchKind: SearchKind.video,
);

/// 新建受控搜索仓库与 bloc，并在用例结束时释放。
(_ControlledSearchContentsRepository, SearchResultBloc<VideoModel>)
_newControlledSearch() {
  final repository = _ControlledSearchContentsRepository();
  final bloc = _videoBloc(repository);
  addTearDown(bloc.close);
  return (repository, bloc);
}

/// 点击提示条重试，确认请求回到第 1 页。
Future<void> _tapAndExpectFirstPageRequest(
  WidgetTester tester,
  _ControlledSearchContentsRepository repository,
  Finder retry,
) async {
  await tester.tap(retry);
  await tester.pump();
  await tester.pump();

  expect(repository.completers, hasLength(3));
  expect(repository.queries.last.pageKey, 1);
  expect(repository.queries.last.sortOption, TestSortOption.newest);
}

/// 点击提示条重试，确认请求回到第 1 页并让新首屏成功返回。
Future<void> _retryStaleNotice(
  WidgetTester tester,
  _ControlledSearchContentsRepository repository,
  Finder retry,
) async {
  await _tapAndExpectFirstPageRequest(tester, repository, retry);

  repository.completers.last.complete(Result.success(_videoPage(['fresh'])));
  await tester.pump();
  await tester.pump();
}

/// 首屏成功 → 改排序 → 首屏刷新失败；返回时旧结果仍在屏幕上。
Future<void> _pumpFailedSortRefresh(
  WidgetTester tester,
  _ControlledSearchContentsRepository repository,
  SearchResultBloc<VideoModel> bloc, {
  required Exception error,
  int totalPages = 1,
  List<String> titles = const ['old'],
  Locale locale = const Locale('en'),
  double textScale = 1,
}) async {
  await tester.pumpWidget(_app(bloc, locale: locale, textScale: textScale));
  await tester.pump();
  repository.completers.single.complete(
    Result.success(_videoPage(titles, totalPages: totalPages)),
  );
  await tester.pump();
  await tester.pump();

  bloc.add(
    ApplySearchOptions(
      filters: bloc.state.filters,
      sortOption: TestSortOption.newest,
    ),
  );
  await tester.pump();
  await tester.pump();

  repository.completers.last.complete(Result.error(error));
  await tester.pump();
  await tester.pump();
}

Page<VideoModel> _videoPage(List<String> titles, {int totalPages = 1}) =>
    Page<VideoModel>(
      data: [
        for (final title in titles)
          VideoModel(id: title, title: title, url: 'https://$title'),
      ],
      number: 1,
      totalPages: totalPages,
    );

class _RateLimitedFailure() implements RateLimitedFailure;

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
