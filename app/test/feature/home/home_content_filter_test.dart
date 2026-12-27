import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/domain/content_filter_rules.dart';
import 'package:app/domain/content_filter_rules_repository.dart';
import 'package:app/domain/data_source_config.dart';
import 'package:app/domain/effective_source_capabilities.dart';
import 'package:app/feature/home/bloc/home_bloc.dart';
import 'package:app/feature/home/home_config.dart';
import 'package:app/feature/home/widgets/live_feed_section.dart';
import 'package:app/feature/home/widgets/video_feed_section.dart';
import 'package:data/data.dart' hide Page;
import 'package:data/data.dart' as data show Page;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';

import '../../helpers/content_filter_test_support.dart';
import '../../helpers/localized_app.dart';
import '../../helpers/media_source_fakes.dart';
import '../../helpers/preferences_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PreferencesDataSource preferences;

  setUp(() {
    preferences = useInMemoryPreferences();
  });

  HomeBloc buildBloc(_FilterMediaSource source) => HomeBloc(
    userDataRepository: RecordingUserDataRepository(),
    preferences: preferences,
    source: source,
    effective: resolveEffectiveSourceCapabilities(
      sourceId: source.id,
      capabilities: source.capabilities,
      config: DataSourceConfig(),
    ),
  );

  Future<({_PagedVideoFeed feed, HomeBloc bloc})> startVideoFeed({
    required Map<int, List<VideoModel>> pages,
    required int totalPages,
    Set<int>? failOnce,
    ContentFilterRules rules = ContentFilterRules.empty,
  }) async {
    final feed = _PagedVideoFeed(
      pages: pages,
      totalPages: totalPages,
      failOnce: failOnce,
    );
    final source = _FilterMediaSource(id: 'bilibili', videoFeeds: [feed]);
    if (rules.isActive) {
      await saveFilterRules(ContentFilterRulesRepository(preferences), rules);
    }
    final bloc = buildBloc(source);
    addTearDown(bloc.close);
    return (feed: feed, bloc: bloc);
  }

  Future<({_PagedLiveFeed feed, HomeBloc bloc})> startLiveFeed({
    required Map<int, List<LiveRoomModel>> pages,
    required int totalPages,
    required ContentFilterRules rules,
  }) async {
    final feed = _PagedLiveFeed(pages: pages, totalPages: totalPages);
    final source = _FilterMediaSource(
      id: 'bilibili',
      videoFeeds: const [],
      liveFeeds: [feed],
    );
    await saveFilterRules(ContentFilterRulesRepository(preferences), rules);
    final bloc = buildBloc(source);
    addTearDown(bloc.close);
    return (feed: feed, bloc: bloc);
  }

  Future<FeedSectionState<VideoModel>> waitForVideoSection(
    HomeBloc bloc,
    bool Function(FeedSectionState<VideoModel> section) condition,
  ) async {
    await waitForFilterCondition(
      () =>
          bloc.state.videoSections.isNotEmpty &&
          condition(bloc.state.videoSections.single),
    );
    return bloc.state.videoSections.single;
  }

  Future<FeedSectionState<LiveRoomModel>> waitForLiveSection(
    HomeBloc bloc,
    bool Function(FeedSectionState<LiveRoomModel> section) condition,
  ) async {
    await waitForFilterCondition(
      () =>
          bloc.state.liveSections.isNotEmpty &&
          condition(bloc.state.liveSections.single),
    );
    return bloc.state.liveSections.single;
  }

  void expectCappedHiddenPages<T>(
    FeedSectionState<T> section,
    List<int> requestedPages,
  ) {
    expect(requestedPages, [1, 2, 3, 4, 5]);
    expect(section.items, isEmpty);
    expect(section.allItems, hasLength(5));
    expect(section.hasRawItems, isTrue);
    expect(section.hasMore, isTrue);
    expect(section.isFilteredEmpty, isTrue);
    expect(section.consecutiveEmptyVisiblePages, kMaxConsecutiveEmptyPages);
  }

  FeedSectionState<T> filteredEmptySection<T>({
    required String id,
    required String title,
    required List<T> rawItems,
    required int pageKey,
  }) => FeedSectionState<T>(
    id: id,
    title: title,
    status: FeedStatus.success,
    items: const [],
    rawItems: rawItems,
    pageKey: pageKey,
    hasMore: true,
  );

  FeedSectionState<T> failedHiddenSection<T>({
    required String id,
    required String title,
    required List<T> rawItems,
  }) => FeedSectionState<T>(
    id: id,
    title: title,
    status: FeedStatus.failure,
    items: const [],
    rawItems: rawItems,
    pageKey: 1,
    hasMore: true,
    error: Exception('page failed'),
  );

  Future<FeedSectionState<T>> waitForCappedSection<T>({
    required Future<FeedSectionState<T>> Function(
      bool Function(FeedSectionState<T>),
    )
    waitSection,
    required List<int> requestedPages,
  }) async {
    await waitForFilterCondition(() => requestedPages.length == 5);
    final capped = await waitSection(
      (s) => s.status == FeedStatus.success && s.pageKey == 5,
    );
    expectCappedHiddenPages(capped, requestedPages);
    return capped;
  }

  Future<FeedSectionState<T>> continueCappedSection<T>({
    required List<FeedSectionState<T>> Function(HomeState) sectionsOf,
    required HomeBloc bloc,
    required String nextPageKey,
    required List<int> requestedPages,
  }) async {
    bloc.add(FeedNextPageRequested(nextPageKey));
    await waitForFilterCondition(
      () =>
          requestedPages.length == 6 &&
          sectionsOf(bloc.state).single.items.isNotEmpty,
    );
    return sectionsOf(bloc.state).single;
  }

  final spoiler = ContentFilterRules.fromKeywords(['spoiler']);

  test('filters the first page with rules loaded from preferences', () async {
    final setup = await startVideoFeed(
      pages: {
        1: [
          filterTestVideo('keep', 'Safe title'),
          filterTestVideo('hidden', 'Spoiler title'),
        ],
      },
      totalPages: 1,
      rules: spoiler,
    );
    final section = await waitForVideoSection(
      setup.bloc,
      (s) =>
          s.status == FeedStatus.success &&
          setup.bloc.state.contentFilterRules == spoiler,
    );

    expect(section.items.map((v) => v.id), ['keep']);
    expect(section.allItems.map((v) => v.id), ['keep', 'hidden']);
    expect(section.hasRawItems, isTrue);
    expect(setup.feed.requestedPages, [1]);
  });

  test('rule changes recompute visible items from the raw cache', () async {
    final setup = await startVideoFeed(
      pages: {
        1: [
          filterTestVideo('keep', 'Safe title'),
          filterTestVideo('hidden', 'Spoiler title'),
        ],
      },
      totalPages: 1,
    );
    final bloc = setup.bloc;
    final initial = await waitForVideoSection(
      bloc,
      (s) => s.status == FeedStatus.success,
    );
    expect(initial.items, hasLength(2));

    await saveFilterRules(ContentFilterRulesRepository(preferences), spoiler);
    await waitForFilterCondition(
      () =>
          bloc.state.contentFilterRules == spoiler &&
          bloc.state.videoSections.single.items.length == 1,
    );

    expect(bloc.state.videoSections.single.items.single.id, 'keep');
    expect(bloc.state.videoSections.single.allItems, hasLength(2));
    expect(setup.feed.requestedPages, [1]);

    await saveFilterRules(
      ContentFilterRulesRepository(preferences),
      ContentFilterRules.empty,
    );
    await waitForFilterCondition(
      () => bloc.state.videoSections.single.items.length == 2,
    );

    expect(bloc.state.videoSections.single.items, hasLength(2));
    expect(setup.feed.requestedPages, [1]);
  });

  test(
    'auto-continues 5 hidden pages then waits for explicit continue',
    () async {
      final setup = await startVideoFeed(
        pages: fiveHiddenPagesThenSafe(),
        totalPages: 7,
        rules: spoiler,
      );
      final feed = setup.feed;
      final bloc = setup.bloc;
      await waitForCappedSection<VideoModel>(
        waitSection: (condition) => waitForVideoSection(bloc, condition),
        requestedPages: feed.requestedPages,
      );
      final continued = await continueCappedSection(
        sectionsOf: (state) => state.videoSections,
        bloc: bloc,
        nextPageKey: 'recommend',
        requestedPages: feed.requestedPages,
      );
      expect(feed.requestedPages, [1, 2, 3, 4, 5, 6]);
      expect(continued.items.single.id, 'keep');
      expect(continued.pageKey, 6);
      expect(continued.hasMore, isTrue);
      expect(continued.consecutiveEmptyVisiblePages, 0);
    },
  );

  test('stops when the source ends while every page is hidden', () async {
    final setup = await startVideoFeed(
      pages: {
        1: [filterTestVideo('h1', 'Spoiler one')],
        2: [filterTestVideo('h2', 'Spoiler two')],
      },
      totalPages: 2,
      rules: spoiler,
    );
    final feed = setup.feed;
    await waitForFilterCondition(() => feed.requestedPages.length == 2);
    final section = await waitForVideoSection(
      setup.bloc,
      (s) => s.status == FeedStatus.success && s.pageKey == 2,
    );

    expect(feed.requestedPages, [1, 2]);
    expect(section.items, isEmpty);
    expect(section.allItems, hasLength(2));
    expect(section.hasMore, isFalse);
    expect(section.isFilteredEmpty, isTrue);
    expect(section.consecutiveEmptyVisiblePages, 2);
  });

  test(
    'keeps raw items after a hidden-page failure and retries that page',
    () async {
      final setup = await startVideoFeed(
        pages: hiddenFailurePages(),
        totalPages: 3,
        failOnce: {2},
        rules: spoiler,
      );
      final feed = setup.feed;
      final bloc = setup.bloc;
      await waitForFilterCondition(() => feed.requestedPages.length == 2);
      final failed = await waitForVideoSection(
        bloc,
        (s) => s.status == FeedStatus.failure,
      );

      expect(feed.requestedPages, [1, 2]);
      expect(failed.items, isEmpty);
      expect(failed.allItems.single.id, 'h1');
      expect(failed.pageKey, 1);
      expect(failed.hasMore, isTrue);
      expect(failed.error, isNotNull);

      bloc.add(FeedNextPageRequested('recommend'));
      await waitForFilterCondition(
        () =>
            feed.requestedPages.length == 3 &&
            bloc.state.videoSections.single.status == FeedStatus.success,
      );

      final recovered = bloc.state.videoSections.single;
      expect(feed.requestedPages, [1, 2, 2]);
      expect(recovered.items.single.id, 'keep');
      expect(recovered.pageKey, 2);
      expect(recovered.hasMore, isTrue);
      expect(recovered.error, isNull);
      expect(recovered.consecutiveEmptyVisiblePages, 0);
    },
  );

  test(
    'live feed filters rooms and auto-continues capped hidden pages',
    () async {
      final setup = await startLiveFeed(
        pages: {
          for (var page = 1; page <= 5; page++)
            page: [filterTestRoom(page, 'Spoiler room $page')],
          6: [filterTestRoom(6, 'Safe room six')],
        },
        totalPages: 6,
        rules: spoiler,
      );
      final feed = setup.feed;
      final bloc = setup.bloc;
      await waitForCappedSection<LiveRoomModel>(
        waitSection: (condition) => waitForLiveSection(bloc, condition),
        requestedPages: feed.requestedPages,
      );
      final continued = await continueCappedSection(
        sectionsOf: (state) => state.liveSections,
        bloc: bloc,
        nextPageKey: 'recommend_live',
        requestedPages: feed.requestedPages,
      );
      expect(feed.requestedPages, [1, 2, 3, 4, 5, 6]);
      expect(continued.items.single.id, 6);
      expect(continued.items.single.title, 'Safe room six');
      expect(continued.hasMore, isFalse);
    },
  );

  Widget videoSection({
    required FeedSectionState<VideoModel> section,
    VoidCallback? onRetry,
    VoidCallback? onLoadMore,
  }) => VideoFeedSection(
    section: section,
    homeConfig: HomeConfig({}),
    onVideoTap: (_) {},
    onRetry: onRetry ?? () {},
    onLoadMore: onLoadMore ?? () {},
  );

  Widget liveSection({
    required FeedSectionState<LiveRoomModel> section,
    VoidCallback? onRetry,
    VoidCallback? onLoadMore,
  }) => LiveFeedSection(
    section: section,
    onLiveTap: (_) {},
    onRetry: onRetry ?? () {},
    onLoadMore: onLoadMore ?? () {},
  );

  Future<void> pumpSliver(WidgetTester tester, Widget sliver) async {
    await tester.pumpWidget(
      localizedTestApp(
        home: Scaffold(body: CustomScrollView(slivers: [sliver])),
      ),
    );
    await tester.pump();
  }

  testWidgets('video feed shows filtered empty state with continue entry', (
    tester,
  ) async {
    var loadMoreCalls = 0;
    await pumpSliver(
      tester,
      videoSection(
        section: filteredEmptySection<VideoModel>(
          id: 'recommend',
          title: '推荐视频',
          rawItems: [filterTestVideo('hidden', 'Spoiler title')],
          pageKey: 1,
        ),
        onLoadMore: () => loadMoreCalls++,
      ),
    );

    expect(find.text('该推荐流的内容均已被关键词过滤规则隐藏。'), findsOneWidget);
    expect(find.text('继续加载'), findsOneWidget);
    expect(find.text('没有更多了'), findsNothing);

    await tester.tap(find.text('继续加载'));
    await tester.pump();

    expect(loadMoreCalls, 1);
  });

  testWidgets('video feed keeps source empty state separate from filtering', (
    tester,
  ) async {
    await pumpSliver(
      tester,
      videoSection(
        section: const FeedSectionState<VideoModel>(
          id: 'recommend',
          title: '推荐视频',
          status: FeedStatus.success,
        ),
      ),
    );

    expect(find.text('该推荐流的内容均已被关键词过滤规则隐藏。'), findsNothing);
    expect(find.text('继续加载'), findsNothing);
    expect(find.textContaining('推荐视频'), findsWidgets);
  });

  testWidgets(
    'video and live feeds retry the next raw page when hidden loading fails',
    (tester) async {
      final cases =
          <
            ({
              String label,
              Widget Function(VoidCallback onRetry, VoidCallback onLoadMore)
              build,
            })
          >[
            (
              label: 'video',
              build: (onRetry, onLoadMore) => videoSection(
                section: failedHiddenSection<VideoModel>(
                  id: 'recommend',
                  title: '推荐视频',
                  rawItems: [filterTestVideo('hidden', 'Spoiler title')],
                ),
                onRetry: onRetry,
                onLoadMore: onLoadMore,
              ),
            ),
            (
              label: 'live',
              build: (onRetry, onLoadMore) => liveSection(
                section: failedHiddenSection<LiveRoomModel>(
                  id: 'recommend_live',
                  title: '推荐直播',
                  rawItems: [filterTestRoom(1, 'Spoiler room')],
                ),
                onRetry: onRetry,
                onLoadMore: onLoadMore,
              ),
            ),
          ];
      for (final slot in cases) {
        var loadMoreCalls = 0;
        var retryCalls = 0;
        await pumpSliver(
          tester,
          slot.build(() => retryCalls++, () => loadMoreCalls++),
        );

        await tester.tap(find.text('重试'));
        await tester.pump(const Duration(milliseconds: 20));

        expect(loadMoreCalls, 1, reason: slot.label);
        expect(retryCalls, 0, reason: slot.label);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  testWidgets('live feed shows filtered empty state and continue entry', (
    tester,
  ) async {
    var loadMoreCalls = 0;
    await pumpSliver(
      tester,
      liveSection(
        section: filteredEmptySection<LiveRoomModel>(
          id: 'recommend_live',
          title: '推荐直播',
          rawItems: [filterTestRoom(1, 'Spoiler room')],
          pageKey: 5,
        ),
        onLoadMore: () => loadMoreCalls++,
      ),
    );

    expect(find.text('该推荐流的内容均已被关键词过滤规则隐藏。'), findsOneWidget);
    await tester.tap(find.text('继续加载'));
    await tester.pump();
    expect(loadMoreCalls, 1);
  });

  test('live feed hides only matching titles and keeps raw rooms', () async {
    final setup = await startLiveFeed(
      pages: {
        1: [filterTestRoom(1, 'Safe room'), filterTestRoom(2, 'Spoiler room')],
      },
      totalPages: 1,
      rules: spoiler,
    );
    final section = await waitForLiveSection(
      setup.bloc,
      (s) => s.status == FeedStatus.success,
    );

    expect(section.items.map((room) => room.id), [1]);
    expect(section.allItems.map((room) => room.id), [1, 2]);
    expect(section.hasMore, isFalse);
  });
}

class _PagedVideoFeed({
  required final Map<int, List<VideoModel>> pages,
  required final int totalPages,
  final Set<int>? failOnce,
}) implements VideoFeedRemoteDataSource {
  @override
  final String id = 'recommend';

  @override
  final String title = '推荐视频';

  @override
  bool get isRanked => false;

  @override
  String get sourceId => 'bilibili';

  final List<int> requestedPages = [];

  @override
  Future<Result<data.Page<VideoModel>, Exception>> fetchFeed({
    int? pageKey,
  }) async {
    final page = pageKey ?? 1;
    requestedPages.add(page);
    if (failOnce?.remove(page) ?? false) {
      return Result.error(Exception('page $page failed'));
    }
    return Result.success(
      data.Page<VideoModel>(
        number: page,
        totalPages: totalPages,
        data: pages[page] ?? const [],
      ),
    );
  }
}

class _PagedLiveFeed({
  required final Map<int, List<LiveRoomModel>> pages,
  required final int totalPages,
}) implements LiveRoomFeedRemoteDataSource {
  @override
  final String id = 'recommend_live';

  @override
  final String title = '推荐直播';

  @override
  String get sourceId => 'bilibili';

  final List<int> requestedPages = [];

  @override
  Future<Result<data.Page<LiveRoomModel>, Exception>> fetchFeed({
    int? pageKey,
  }) async {
    final page = pageKey ?? 1;
    requestedPages.add(page);
    return Result.success(
      data.Page<LiveRoomModel>(
        number: page,
        totalPages: totalPages,
        data: pages[page] ?? const [],
      ),
    );
  }
}

class _FilterMediaSource({
  @override required final String id,
  required final List<VideoFeedRemoteDataSource> videoFeeds,
  final List<LiveRoomFeedRemoteDataSource> liveFeeds = const [],
}) implements MediaSource {
  @override
  late final SourceCapabilities capabilities = SourceCapabilities(
    feeds: FeedCapabilities(videos: videoFeeds, liveRooms: liveFeeds),
  );

  @override
  Future<void> close() async {}
}
