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

import '../../helpers/localized_app.dart';
import '../../helpers/media_source_fakes.dart';
import '../../helpers/preferences_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PreferencesDataSource preferences;

  setUp(() {
    preferences = useInMemoryPreferences();
  });

  Future<void> applyRules(ContentFilterRules rules) async {
    final result = await ContentFilterRulesRepository(preferences).save(rules);
    expect(result.isSuccess(), isTrue);
  }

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

  test('filters the first page with rules loaded from preferences', () async {
    final feed = _PagedVideoFeed(
      pages: {
        1: [_video('keep', 'Safe title'), _video('hidden', 'Spoiler title')],
      },
      totalPages: 1,
    );
    final source = _FilterMediaSource(id: 'bilibili', videoFeeds: [feed]);
    final rules = ContentFilterRules.fromKeywords(['spoiler']);
    await applyRules(rules);

    final bloc = buildBloc(source);
    addTearDown(bloc.close);
    await _waitFor(
      () =>
          bloc.state.videoSections.isNotEmpty &&
          bloc.state.videoSections.single.status == FeedStatus.success &&
          bloc.state.contentFilterRules == rules,
    );

    final section = bloc.state.videoSections.single;
    expect(section.items.map((v) => v.id), ['keep']);
    expect(section.allItems.map((v) => v.id), ['keep', 'hidden']);
    expect(section.hasRawItems, isTrue);
    expect(feed.requestedPages, [1]);
  });

  test('rule changes recompute visible items from the raw cache', () async {
    final feed = _PagedVideoFeed(
      pages: {
        1: [_video('keep', 'Safe title'), _video('hidden', 'Spoiler title')],
      },
      totalPages: 1,
    );
    final source = _FilterMediaSource(id: 'bilibili', videoFeeds: [feed]);
    final bloc = buildBloc(source);
    addTearDown(bloc.close);
    await _waitFor(
      () =>
          bloc.state.videoSections.isNotEmpty &&
          bloc.state.videoSections.single.status == FeedStatus.success,
    );
    expect(bloc.state.videoSections.single.items, hasLength(2));

    final spoiler = ContentFilterRules.fromKeywords(['spoiler']);
    await applyRules(spoiler);
    await _waitFor(
      () =>
          bloc.state.contentFilterRules == spoiler &&
          bloc.state.videoSections.single.items.length == 1,
    );

    expect(bloc.state.videoSections.single.items.single.id, 'keep');
    expect(bloc.state.videoSections.single.allItems, hasLength(2));
    expect(feed.requestedPages, [1]);

    await applyRules(ContentFilterRules.empty);
    await _waitFor(() => bloc.state.videoSections.single.items.length == 2);

    expect(bloc.state.videoSections.single.items, hasLength(2));
    expect(feed.requestedPages, [1]);
  });

  test(
    'auto-continues 5 hidden pages then waits for explicit continue',
    () async {
      final feed = _PagedVideoFeed(
        pages: {
          for (var page = 1; page <= 5; page++)
            page: [_video('h$page', 'Spoiler $page')],
          6: [_video('keep', 'Safe after five hidden pages')],
          7: [_video('later', 'Later safe page')],
        },
        totalPages: 7,
      );
      final source = _FilterMediaSource(id: 'bilibili', videoFeeds: [feed]);
      await applyRules(ContentFilterRules.fromKeywords(['spoiler']));

      final bloc = buildBloc(source);
      addTearDown(bloc.close);
      await _waitFor(() => feed.requestedPages.length == 5);
      await _waitFor(
        () =>
            bloc.state.videoSections.isNotEmpty &&
            bloc.state.videoSections.single.status == FeedStatus.success &&
            bloc.state.videoSections.single.pageKey == 5,
      );

      final capped = bloc.state.videoSections.single;
      expect(feed.requestedPages, [1, 2, 3, 4, 5]);
      expect(capped.items, isEmpty);
      expect(capped.allItems, hasLength(5));
      expect(capped.hasRawItems, isTrue);
      expect(capped.isFilteredEmpty, isTrue);
      expect(capped.hasMore, isTrue);
      expect(capped.consecutiveEmptyVisiblePages, kMaxConsecutiveEmptyPages);

      bloc.add(FeedNextPageRequested('recommend'));
      await _waitFor(
        () =>
            feed.requestedPages.length == 6 &&
            bloc.state.videoSections.single.items.isNotEmpty,
      );

      final continued = bloc.state.videoSections.single;
      expect(feed.requestedPages, [1, 2, 3, 4, 5, 6]);
      expect(continued.items.single.id, 'keep');
      expect(continued.pageKey, 6);
      expect(continued.hasMore, isTrue);
      expect(continued.consecutiveEmptyVisiblePages, 0);
    },
  );

  test('stops when the source ends while every page is hidden', () async {
    final feed = _PagedVideoFeed(
      pages: {
        1: [_video('h1', 'Spoiler one')],
        2: [_video('h2', 'Spoiler two')],
      },
      totalPages: 2,
    );
    final source = _FilterMediaSource(id: 'bilibili', videoFeeds: [feed]);
    await applyRules(ContentFilterRules.fromKeywords(['spoiler']));

    final bloc = buildBloc(source);
    addTearDown(bloc.close);
    await _waitFor(() => feed.requestedPages.length == 2);
    await _waitFor(
      () =>
          bloc.state.videoSections.isNotEmpty &&
          bloc.state.videoSections.single.status == FeedStatus.success &&
          bloc.state.videoSections.single.pageKey == 2,
    );

    final section = bloc.state.videoSections.single;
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
      final feed = _PagedVideoFeed(
        pages: {
          1: [_video('h1', 'Spoiler one')],
          2: [_video('keep', 'Safe page two')],
          3: [_video('later', 'Safe page three')],
        },
        totalPages: 3,
        failOnce: {2},
      );
      final source = _FilterMediaSource(id: 'bilibili', videoFeeds: [feed]);
      await applyRules(ContentFilterRules.fromKeywords(['spoiler']));

      final bloc = buildBloc(source);
      addTearDown(bloc.close);
      await _waitFor(() => feed.requestedPages.length == 2);
      await _waitFor(
        () =>
            bloc.state.videoSections.isNotEmpty &&
            bloc.state.videoSections.single.status == FeedStatus.failure,
      );

      final failed = bloc.state.videoSections.single;
      expect(feed.requestedPages, [1, 2]);
      expect(failed.items, isEmpty);
      expect(failed.allItems.single.id, 'h1');
      expect(failed.pageKey, 1);
      expect(failed.hasMore, isTrue);
      expect(failed.error, isNotNull);

      bloc.add(FeedNextPageRequested('recommend'));
      await _waitFor(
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
      final liveFeed = _PagedLiveFeed(
        pages: {
          for (var page = 1; page <= 5; page++)
            page: [_room(page, 'Spoiler room $page')],
          6: [_room(6, 'Safe room six')],
        },
        totalPages: 6,
      );
      final source = _FilterMediaSource(
        id: 'bilibili',
        videoFeeds: const [],
        liveFeeds: [liveFeed],
      );
      await applyRules(ContentFilterRules.fromKeywords(['spoiler']));

      final bloc = buildBloc(source);
      addTearDown(bloc.close);
      await _waitFor(() => liveFeed.requestedPages.length == 5);
      await _waitFor(
        () =>
            bloc.state.liveSections.isNotEmpty &&
            bloc.state.liveSections.single.status == FeedStatus.success &&
            bloc.state.liveSections.single.pageKey == 5,
      );

      final capped = bloc.state.liveSections.single;
      expect(liveFeed.requestedPages, [1, 2, 3, 4, 5]);
      expect(capped.items, isEmpty);
      expect(capped.allItems, hasLength(5));
      expect(capped.hasMore, isTrue);
      expect(capped.isFilteredEmpty, isTrue);

      bloc.add(FeedNextPageRequested('recommend_live'));
      await _waitFor(
        () =>
            liveFeed.requestedPages.length == 6 &&
            bloc.state.liveSections.single.items.isNotEmpty,
      );

      final continued = bloc.state.liveSections.single;
      expect(liveFeed.requestedPages, [1, 2, 3, 4, 5, 6]);
      expect(continued.items.single.id, 6);
      expect(continued.items.single.title, 'Safe room six');
      expect(continued.hasMore, isFalse);
    },
  );

  testWidgets('video feed shows filtered empty state with continue entry', (
    tester,
  ) async {
    var loadMoreCalls = 0;
    final video = _video('hidden', 'Spoiler title');
    await tester.pumpWidget(
      localizedTestApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              VideoFeedSection(
                section: FeedSectionState<VideoModel>(
                  id: 'recommend',
                  title: '推荐视频',
                  status: FeedStatus.success,
                  items: const [],
                  rawItems: [video],
                  pageKey: 1,
                  hasMore: true,
                ),
                homeConfig: HomeConfig({}),
                onVideoTap: (_) {},
                onRetry: () {},
                onLoadMore: () => loadMoreCalls++,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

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
    await tester.pumpWidget(
      localizedTestApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              VideoFeedSection(
                section: const FeedSectionState<VideoModel>(
                  id: 'recommend',
                  title: '推荐视频',
                  status: FeedStatus.success,
                ),
                homeConfig: HomeConfig({}),
                onVideoTap: (_) {},
                onRetry: () {},
                onLoadMore: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('该推荐流的内容均已被关键词过滤规则隐藏。'), findsNothing);
    expect(find.text('继续加载'), findsNothing);
    expect(find.textContaining('推荐视频'), findsWidgets);
  });

  testWidgets(
    'video feed retries the next raw page when hidden loading fails',
    (tester) async {
      var loadMoreCalls = 0;
      var retryCalls = 0;
      await tester.pumpWidget(
        localizedTestApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                VideoFeedSection(
                  section: FeedSectionState<VideoModel>(
                    id: 'recommend',
                    title: '推荐视频',
                    status: FeedStatus.failure,
                    items: const [],
                    rawItems: [_video('hidden', 'Spoiler title')],
                    pageKey: 1,
                    hasMore: true,
                    error: Exception('page failed'),
                  ),
                  homeConfig: HomeConfig({}),
                  onVideoTap: (_) {},
                  onRetry: () => retryCalls++,
                  onLoadMore: () => loadMoreCalls++,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('重试'));
      await tester.pump();

      expect(loadMoreCalls, 1);
      expect(retryCalls, 0);
    },
  );

  testWidgets('live feed shows filtered empty state and continue entry', (
    tester,
  ) async {
    var loadMoreCalls = 0;
    await tester.pumpWidget(
      localizedTestApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              LiveFeedSection(
                section: FeedSectionState<LiveRoomModel>(
                  id: 'recommend_live',
                  title: '推荐直播',
                  status: FeedStatus.success,
                  items: const [],
                  rawItems: [_room(1, 'Spoiler room')],
                  pageKey: 5,
                  hasMore: true,
                ),
                onLiveTap: (_) {},
                onRetry: () {},
                onLoadMore: () => loadMoreCalls++,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('该推荐流的内容均已被关键词过滤规则隐藏。'), findsOneWidget);
    await tester.tap(find.text('继续加载'));
    await tester.pump();
    expect(loadMoreCalls, 1);
  });

  testWidgets('live feed retries the next raw page when hidden loading fails', (
    tester,
  ) async {
    var loadMoreCalls = 0;
    var retryCalls = 0;
    await tester.pumpWidget(
      localizedTestApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              LiveFeedSection(
                section: FeedSectionState<LiveRoomModel>(
                  id: 'recommend_live',
                  title: '推荐直播',
                  status: FeedStatus.failure,
                  items: const [],
                  rawItems: [_room(1, 'Spoiler room')],
                  pageKey: 1,
                  hasMore: true,
                  error: Exception('page failed'),
                ),
                onLiveTap: (_) {},
                onRetry: () => retryCalls++,
                onLoadMore: () => loadMoreCalls++,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(loadMoreCalls, 1);
    expect(retryCalls, 0);
  });

  test('live feed hides only matching titles and keeps raw rooms', () async {
    final liveFeed = _PagedLiveFeed(
      pages: {
        1: [_room(1, 'Safe room'), _room(2, 'Spoiler room')],
      },
      totalPages: 1,
    );
    final source = _FilterMediaSource(
      id: 'bilibili',
      videoFeeds: const [],
      liveFeeds: [liveFeed],
    );
    await applyRules(ContentFilterRules.fromKeywords(['spoiler']));

    final bloc = buildBloc(source);
    addTearDown(bloc.close);
    await _waitFor(
      () =>
          bloc.state.liveSections.isNotEmpty &&
          bloc.state.liveSections.single.status == FeedStatus.success,
    );

    final section = bloc.state.liveSections.single;
    expect(section.items.map((room) => room.id), [1]);
    expect(section.allItems.map((room) => room.id), [1, 2]);
    expect(section.hasMore, isFalse);
  });
}

VideoModel _video(String id, String title) =>
    VideoModel(id: id, title: title, url: 'https://example.com/$id');

LiveRoomModel _room(int id, String title) => LiveRoomModel(
  id: id,
  title: title,
  url: 'https://example.com/live/$id',
  isLive: true,
  creatorProfileName: 'Creator',
);

Future<void> _waitFor(bool Function() condition) async {
  for (var i = 0; i < 300; i++) {
    if (condition()) return;
    await Future<void>.delayed(Duration.zero);
  }
  fail('Condition was not met');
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
