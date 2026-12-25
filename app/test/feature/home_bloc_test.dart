import 'dart:async';

import 'package:app/data/repository/user_data/user_data_repository.dart';
import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/feature/home/bloc/home_bloc.dart';
import 'package:app/feature/home/home_config.dart';
import 'package:app/feature/home/home_screen.dart';
import 'package:app/data/repository/feed_repository.dart';
import 'package:app/domain/data_source_config.dart';
import 'package:app/domain/effective_source_capabilities.dart';
import 'package:app/domain/feed_load_manager.dart';
import 'package:app/domain/product_feature.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:data/data.dart' hide Page;
import 'package:data/data.dart' as data show Page;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

// ignore: use_primary_constructors
class MockUserDataRepository implements UserDataRepository {
  // ignore: use_primary_constructors
  new()
    : _currentData = const UserData(),
      _controller = StreamController<UserData>() {
    _controller.add(_currentData);
  }

  final StreamController<UserData> _controller;
  UserData _currentData;

  @override
  Stream<UserData> get data => _controller.stream;

  void emitData(UserData userData) {
    _currentData = userData;
    _controller.add(_currentData);
  }

  @override
  Future<Result<void, Exception>> setSourceId(String sourceId) async {
    _currentData = _currentData.copyWith(sourceId: sourceId);
    _controller.add(_currentData);
    return const Result.success(null);
  }

  @override
  Future<Result<void, Exception>> setDynamicColorPreference(
    bool useDynamicColor,
  ) async {
    return const Result.success(null);
  }

  @override
  Future<Result<void, Exception>> setThemeConfig(
    ThemeConfig themeConfig,
  ) async {
    return const Result.success(null);
  }

  @override
  Future<Result<void, Exception>> setFontScale(double fontScale) async {
    return const Result.success(null);
  }

  void dispose() {
    _controller.close();
  }
}

/// 可控的视频 Feed 数据源，避免测试发起真实网络请求
class FakeVideoFeed({
  @override required final String id,
  @override required final String title,
  required final int pages,
  final bool failure = false,
  final Exception? error,

  /// 只有第二页及以后才返回的错误，用于模拟翻页链不可达。
  final Exception? nextPageError,
}) implements VideoFeedRemoteDataSource {
  int fetchCount = 0;
  final List<int?> requestedPages = [];

  @override
  bool get isRanked => false;

  @override
  String get sourceId => 'fake';

  @override
  Future<Result<data.Page<VideoModel>, Exception>> fetchFeed({
    int? pageKey,
  }) async {
    fetchCount++;
    requestedPages.add(pageKey);
    final error = this.error;
    if (error != null) return Result.error(error);
    if (failure) return Result.error(Exception('boom'));
    final page = pageKey ?? 1;
    if (page > 1 && nextPageError != null) return Result.error(nextPageError!);
    return Result.success(
      data.Page<VideoModel>(
        number: page,
        totalPages: pages,
        data: [
          VideoModel(
            id: '$id-$page',
            title: '$title 第 $page 页',
            url: 'https://example.com/$id/$page',
          ),
        ],
      ),
    );
  }
}

/// 可控的直播 Feed 数据源
class FakeLiveFeed({
  @override required final String id,
  @override required final String title,
}) implements LiveRoomFeedRemoteDataSource {
  @override
  String get sourceId => 'fake';

  @override
  Future<Result<data.Page<LiveRoomModel>, Exception>> fetchFeed({
    int? pageKey,
  }) async {
    return Result.success(
      data.Page<LiveRoomModel>(
        number: pageKey ?? 1,
        totalPages: 1,
        data: const [
          LiveRoomModel(
            id: 230023,
            title: '测试直播间',
            url: 'https://example.com/live/230023',
            isLive: true,
            creatorProfileName: '主播',
          ),
        ],
      ),
    );
  }
}

final class _GatedFeedLoadManager() implements FeedLoadManager {
  final gates = <Completer<FeedLoadResult>>[];

  @override
  Future<FeedLoadResult> load({required String sourceId}) {
    final gate = Completer<FeedLoadResult>();
    gates.add(gate);
    return gate.future;
  }

  void completeNext() => gates.last.complete(const FeedLoadResult());
}

class ControlledVideoFeed({
  @override required final String id,
  @override required final String title,
}) implements VideoFeedRemoteDataSource {
  final requests = <Completer<Result<data.Page<VideoModel>, Exception>>>[];

  @override
  bool get isRanked => false;

  @override
  String get sourceId => 'fake';

  @override
  Future<Result<data.Page<VideoModel>, Exception>> fetchFeed({int? pageKey}) {
    final request = Completer<Result<data.Page<VideoModel>, Exception>>();
    requests.add(request);
    return request.future;
  }

  void completeRequest(
    int index,
    String itemId, {
    int number = 1,
    int totalPages = 1,
  }) {
    requests[index].complete(
      Result.success(
        data.Page<VideoModel>(
          number: number,
          totalPages: totalPages,
          data: [
            VideoModel(
              id: itemId,
              title: itemId,
              url: 'https://example.com/$itemId',
            ),
          ],
        ),
      ),
    );
  }

  void failRequest(int index) {
    requests[index].complete(Result.error(Exception('boom')));
  }

  void failRateLimited(int index) {
    requests[index].complete(Result.error(const FakeRateLimited()));
  }
}

class ControlledLiveFeed({
  @override required final String id,
  @override required final String title,
}) implements LiveRoomFeedRemoteDataSource {
  final requests = <Completer<Result<data.Page<LiveRoomModel>, Exception>>>[];

  @override
  String get sourceId => 'fake';

  @override
  Future<Result<data.Page<LiveRoomModel>, Exception>> fetchFeed({
    int? pageKey,
  }) {
    final request = Completer<Result<data.Page<LiveRoomModel>, Exception>>();
    requests.add(request);
    return request.future;
  }

  void completeRequest(int index, int roomId) {
    requests[index].complete(
      Result.success(
        data.Page<LiveRoomModel>(
          number: 1,
          totalPages: 1,
          data: [
            LiveRoomModel(
              id: roomId,
              title: '直播间 $roomId',
              url: 'https://example.com/live/$roomId',
              isLive: true,
              creatorProfileName: '主播',
            ),
          ],
        ),
      ),
    );
  }

  void failRequest(int index) {
    requests[index].complete(Result.error(Exception('boom')));
  }
}

class const FakeRateLimited() implements RateLimitedFailure {
  @override
  String toString() => 'rate limited';
}

class const FakeLiveRoomSearch() implements LiveRoomSearchRemoteDataSource {
  @override
  String get sourceId => 'fake';

  @override
  List<FilterGroup> get filters => const [];

  @override
  List<SortOption> get sortOptions => const [];

  @override
  Future<Result<data.Page<LiveRoomModel>, Exception>> searchLiveRoom(
    String query, {
    int? pageKey,
  }) async => Result.success(
    data.Page<LiveRoomModel>(number: 1, totalPages: 1, data: const []),
  );
}

class FakeMediaSource({
  @override required final String id,
  final List<VideoFeedRemoteDataSource> videoFeedDataSources = const [],
  final List<LiveRoomFeedRemoteDataSource> liveRoomFeedDataSources = const [],
  final LiveRoomSearchRemoteDataSource? liveRoomSearchDataSource,
}) implements MediaSource {
  @override
  late final SourceCapabilities capabilities = SourceCapabilities(
    search: SearchCapabilities(liveRooms: liveRoomSearchDataSource),
    feeds: FeedCapabilities(
      videos: videoFeedDataSources,
      liveRooms: liveRoomFeedDataSources,
    ),
  );

  @override
  Future<void> close() async {}
}

String _fallbackName(MediaSource source) => switch (source.id) {
  'bilibili' => 'Bilibili',
  'youtube' => 'YouTube',
  _ => source.id,
};

EffectiveSourceCapabilities _effectiveOf(MediaSource source) =>
    resolveEffectiveSourceCapabilities(
      sourceId: source.id,
      capabilities: source.capabilities,
      config: DataSourceConfig(),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockUserDataRepository mockUserDataRepository;
  late PreferencesDataSource preferences;
  late FakeVideoFeed biliVideoFeed;
  late List<MediaSource> mediaSources;

  HomeBloc buildBloc({
    FeedLoadManager? feedLoadManager,
    DataSourceConfig? config,
  }) => HomeBloc(
    userDataRepository: mockUserDataRepository,
    preferences: preferences,
    source: mediaSources.first,
    effective: config == null
        ? _effectiveOf(mediaSources.first)
        : resolveEffectiveSourceCapabilities(
            sourceId: mediaSources.first.id,
            capabilities: mediaSources.first.capabilities,
            config: config,
          ),
    feedLoadManager: feedLoadManager,
  );

  test(
    'a disabled feed is not fetched even when HomeConfig lists it',
    () async {
      final feed = FakeVideoFeed(id: 'recommend', title: '推荐', pages: 1);
      mediaSources = [
        FakeMediaSource(id: 'bilibili', videoFeedDataSources: [feed]),
      ];
      final bloc = buildBloc(
        config: DataSourceConfig().withFeedEnabled(
          sourceId: 'bilibili',
          kind: FeedKind.videos,
          feedId: 'recommend',
          enabled: false,
        ),
      );
      addTearDown(bloc.close);

      await pumpEventQueue();

      expect(feed.fetchCount, 0);
      expect(bloc.state.videoSections, isEmpty);
    },
  );

  Widget buildScreen(HomeBloc bloc, {VoidCallback? onDiscoverySettings}) =>
      Provider<MediaSourceCatalog>.value(
        value: MediaSourceCatalog([
          for (final source in mediaSources)
            MediaSourceDefinition(
              id: source.id,
              fallbackName: _fallbackName(source),
              create: () => source,
            ),
        ]),
        child: Provider<MediaSource>.value(
          value: mediaSources.first,
          child: MaterialApp(
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: BlocProvider<HomeBloc>.value(
              value: bloc,
              child: HomeScreen(
                onLive: (_) {},
                onVideo: (_) {},
                onSettings: () {},
                onDiscoverySettings: onDiscoverySettings,
              ),
            ),
          ),
        ),
      );

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    preferences = PreferencesDataSource(
      sharedPreferences: SharedPreferencesAsync(),
    );
    mockUserDataRepository = MockUserDataRepository();
    biliVideoFeed = FakeVideoFeed(id: 'recommend', title: '推荐视频', pages: 2);
    mediaSources = [
      FakeMediaSource(
        id: 'bilibili',
        videoFeedDataSources: [biliVideoFeed],
        liveRoomFeedDataSources: [
          FakeLiveFeed(id: 'recommend_live', title: '推荐直播'),
        ],
        liveRoomSearchDataSource: const FakeLiveRoomSearch(),
      ),
      FakeMediaSource(
        id: 'youtube',
        videoFeedDataSources: [
          FakeVideoFeed(id: 'trending', title: '时下热门', pages: 1),
        ],
      ),
    ];
  });

  tearDown(() {
    mockUserDataRepository.dispose();
    preferences.dispose();
  });

  group('HomeBloc Tests', () {
    test(
      'renders the active feed without waiting for the subscription refresh',
      () async {
        // Given a home screen whose subscription refresh never answers.
        final feed = ControlledVideoFeed(id: 'recommend', title: 'Video');
        mediaSources = [
          FakeMediaSource(id: 'bilibili', videoFeedDataSources: [feed]),
        ];
        final manager = _GatedFeedLoadManager();
        final bloc = buildBloc(feedLoadManager: manager);
        addTearDown(bloc.close);

        // When the first page of the active feed arrives.
        while (manager.gates.isEmpty) {
          await pumpEventQueue();
        }
        while (feed.requests.isEmpty) {
          await pumpEventQueue();
        }
        feed.completeRequest(0, 'one');

        // Then the section renders while the subscription refresh is still in
        // flight: a slow or failing refresh cannot block the first paint
        // (ADR-0005 D8).
        final state = await bloc.stream.firstWhere(
          (state) => state.videoSections.first.items.isNotEmpty,
        );
        expect(state.videoSections.first.items.single.id, 'one');
        expect(manager.gates.single.isCompleted, isFalse);
      },
    );

    test('Loads only the feed of the selected tab on start', () async {
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await expectLater(
        bloc.stream.firstWhere(
          (state) =>
              state.videoSections.isNotEmpty &&
              state.videoSections.first.status == FeedStatus.success,
        ),
        completes,
      );
      await pumpEventQueue();

      expect(bloc.state.videoSections.first.items, hasLength(1));
      expect(bloc.state.videoSections.first.hasMore, isTrue);
      // 首页一次只展示一个 Feed：未选中的直播 tab 不发起请求（#1266）。
      expect(bloc.state.liveSections.first.status, FeedStatus.initial);
      expect(bloc.state.liveSections.first.items, isEmpty);
    });

    test(
      'Loads a tab when selected and keeps it loaded on the way back',
      () async {
        final first = ControlledVideoFeed(id: 'first', title: '推荐');
        final second = ControlledVideoFeed(id: 'second', title: '热门');
        mediaSources = [
          FakeMediaSource(
            id: 'bilibili',
            videoFeedDataSources: [first, second],
          ),
        ];
        final bloc = buildBloc();
        addTearDown(bloc.close);

        while (first.requests.isEmpty) {
          await pumpEventQueue();
        }
        first.completeRequest(0, 'one');
        await pumpEventQueue();
        expect(second.requests, isEmpty);

        bloc.add(FilterSelected(HomeState.videoFilterId('second')));
        while (second.requests.isEmpty) {
          await pumpEventQueue();
        }
        second.completeRequest(0, 'two');
        await bloc.stream.firstWhere(
          (state) => state.videoSections.last.items.isNotEmpty,
        );

        bloc.add(FilterSelected(HomeState.videoFilterId('first')));
        await pumpEventQueue();

        expect(bloc.state.activeFilter?.rawId, 'first');
        expect(bloc.state.visibleVideoSections.single.items.single.id, 'one');
        // 切回已加载的 tab 不再发请求，也不丢已加载的数据。
        expect(first.requests, hasLength(1));
        expect(second.requests, hasLength(1));

        bloc.add(FilterSelected(HomeState.videoFilterId('second')));
        await pumpEventQueue();

        expect(bloc.state.visibleVideoSections.single.items.single.id, 'two');
        expect(second.requests, hasLength(1));
      },
    );

    test('Refresh refetches only the selected feed', () async {
      final first = ControlledVideoFeed(id: 'first', title: '推荐');
      final second = ControlledVideoFeed(id: 'second', title: '热门');
      mediaSources = [
        FakeMediaSource(id: 'bilibili', videoFeedDataSources: [first, second]),
      ];
      final bloc = buildBloc();
      addTearDown(bloc.close);

      while (first.requests.isEmpty) {
        await pumpEventQueue();
      }
      first.completeRequest(0, 'one');
      await pumpEventQueue();

      bloc.add(FilterSelected(HomeState.videoFilterId('second')));
      while (second.requests.isEmpty) {
        await pumpEventQueue();
      }
      second.completeRequest(0, 'two');
      await pumpEventQueue();

      final refreshed = bloc.stream.firstWhere((state) => !state.isRefreshing);
      bloc.add(FeedsRequested(refresh: true));
      while (second.requests.length < 2) {
        await pumpEventQueue();
      }
      second.completeRequest(1, 'two-refreshed');
      await refreshed;

      expect(second.requests, hasLength(2));
      expect(first.requests, hasLength(1));
      expect(
        bloc.state.visibleVideoSections.single.items.single.id,
        'two-refreshed',
      );
      expect(bloc.state.videoSections.first.items.single.id, 'one');
    });

    test('Loads the persisted home grid configuration on start', () async {
      final configured = HomeConfig(
        {},
        gridColumnsPortrait: 4,
        gridColumnsLandscape: 3,
      );
      await configured.save(preferences);

      final bloc = buildBloc();
      addTearDown(bloc.close);

      await bloc.stream.firstWhere(
        (state) =>
            state.videoSections.isNotEmpty &&
            state.videoSections.first.status == FeedStatus.success,
      );

      expect(bloc.state.homeConfig, configured);
    });

    test('Appends the next page for a video feed', () async {
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await bloc.stream.firstWhere(
        (state) =>
            state.videoSections.isNotEmpty &&
            state.videoSections.first.status == FeedStatus.success,
      );

      bloc.add(FeedNextPageRequested('recommend'));
      await bloc.stream.firstWhere(
        (state) => state.videoSections.first.items.length == 2,
      );

      expect(bloc.state.videoSections.first.pageKey, 2);
      expect(bloc.state.videoSections.first.hasMore, isFalse);
    });

    test('ends the chain when a next page loses its token', () async {
      final feed = FakeVideoFeed(
        id: 'recommend',
        title: '推荐视频',
        pages: 3,
        nextPageError: const PaginationChainBrokenFailure(
          resource: 'youtube.discovery-feed',
          page: 2,
        ),
      );
      mediaSources = [
        FakeMediaSource(id: 'bilibili', videoFeedDataSources: [feed]),
      ];
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await bloc.stream.firstWhere(
        (state) =>
            state.videoSections.isNotEmpty &&
            state.videoSections.first.status == FeedStatus.success,
      );
      expect(bloc.state.videoSections.first.hasMore, isTrue);

      bloc.add(FeedNextPageRequested('recommend'));
      await bloc.stream.firstWhere(
        (state) => state.videoSections.first.hasMore == false,
      );

      // 链不可达：第一页保留，结束这条链，而不是落到可重试的失败状态。
      final section = bloc.state.videoSections.first;
      expect(section.items, hasLength(1));
      expect(section.status, FeedStatus.success);
      expect(section.error, isNull);
      expect(section.isFailure, isFalse);

      // 主动刷新重新请求首屏，重建一条可继续的分页链。
      bloc.add(FeedsRequested(refresh: true));
      await bloc.stream.firstWhere(
        (state) =>
            !state.isRefreshing &&
            state.videoSections.isNotEmpty &&
            state.videoSections.first.hasMore,
      );
      expect(bloc.state.videoSections.first.items, hasLength(1));
      // 第 2 页只请求一次（没有同页重试），刷新只重取第 1 页。
      expect(feed.requestedPages, [1, 2, 1]);
    });

    test('Marks a section as failed when the feed request fails', () async {
      mediaSources = [
        FakeMediaSource(
          id: 'bilibili',
          videoFeedDataSources: [
            FakeVideoFeed(
              id: 'recommend',
              title: '推荐视频',
              pages: 1,
              failure: true,
            ),
          ],
        ),
      ];
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await bloc.stream.firstWhere(
        (state) =>
            state.videoSections.isNotEmpty &&
            state.videoSections.first.status == FeedStatus.failure,
      );

      expect(bloc.state.videoSections.first.isFailure, isTrue);
    });

    testWidgets('Never shows the pagination footer under a failure', (
      tester,
    ) async {
      // The footer used to render whenever `hasMore` was false, which includes
      // a feed that failed to load: it printed "no more items" beneath the
      // error message, stating a load result that never happened.
      mediaSources = [
        FakeMediaSource(
          id: 'bilibili',
          videoFeedDataSources: [
            FakeVideoFeed(
              id: 'recommend',
              title: '推荐视频',
              pages: 1,
              failure: true,
            ),
          ],
        ),
      ];
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await tester.pumpWidget(buildScreen(bloc));
      await tester.pumpAndSettle();

      expect(find.text('没有更多了'), findsNothing);
      expect(find.text('继续加载'), findsNothing);
    });

    testWidgets('selecting the live feed names it once, in the filter bar', (
      tester,
    ) async {
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await tester.pumpWidget(buildScreen(bloc));
      await tester.pumpAndSettle();

      bloc.add(FilterSelected(HomeState.liveFilterId('recommend_live')));
      await tester.pumpAndSettle();

      // The chip is the only place the active live feed is named; the section
      // header used to repeat it directly above the card.
      expect(find.text('推荐直播'), findsOneWidget);
      expect(find.text('测试直播间'), findsOneWidget);
    });

    test('keeps the route source when persisted user data changes', () async {
      final bloc = buildBloc();
      addTearDown(bloc.close);

      mockUserDataRepository.emitData(const UserData(sourceId: 'youtube'));
      await pumpEventQueue();

      expect(bloc.state.sourceId, 'bilibili');
    });

    test(
      'ServiceSourceChanged event triggers repository setSourceId',
      () async {
        final bloc = buildBloc();
        addTearDown(bloc.close);
        final userData = mockUserDataRepository.data.firstWhere(
          (data) => data.sourceId == 'youtube',
        );

        bloc.add(ServiceSourceChanged('youtube'));

        await userData;
        expect(bloc.state.sourceId, 'bilibili');
      },
    );

    test('FilterSelected narrows the visible sections', () async {
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await bloc.stream.firstWhere(
        (state) =>
            state.videoSections.isNotEmpty &&
            state.videoSections.first.status == FeedStatus.success,
      );

      final liveFilterId = HomeState.liveFilterId('recommend_live');
      bloc.add(FilterSelected(liveFilterId));
      await bloc.stream.firstWhere((state) => state.filterId == liveFilterId);

      expect(bloc.state.visibleVideoSections, isEmpty);
      expect(bloc.state.visibleLiveSections, hasLength(1));
    });

    test('Namespaces filter IDs while preserving raw feed IDs', () {
      final state = HomeState(
        sourceId: 'test',
        homeConfig: HomeConfig.defaults(),
        videoSections: const [
          FeedSectionState<VideoModel>(id: 'shared', title: '视频'),
        ],
        liveSections: const [
          FeedSectionState<LiveRoomModel>(id: 'shared', title: '直播'),
        ],
      );

      // 只有两个真实 Feed：筛选项即 Feed，聚合项与本地功能占位项都已移除。
      // 命名空间前缀的契约不变——两个 Feed 的 rawId 同为 'shared'，
      // 前缀保证 video:shared 与 live:shared 是两个不同的筛选项。
      expect(state.filters.map((filter) => filter.id).toSet(), {
        'video:shared',
        'live:shared',
      });
      expect(
        state
            .copyWith(filterId: HomeState.videoFilterId('shared'))
            .visibleVideoSections
            .single
            .id,
        'shared',
      );
      expect(
        state
            .copyWith(filterId: HomeState.liveFilterId('shared'))
            .visibleLiveSections
            .single
            .id,
        'shared',
      );
    });

    test('a filtered-out video tab does not capture its live sibling', () {
      final state = HomeState(
        sourceId: 'test',
        homeConfig: HomeConfig({
          'test': HomeSourceConfig(const [
            HomeTabConfig(id: 'shared', label: '视频', isVisible: false),
            HomeTabConfig(id: 'shared:live', label: '直播', sortOrder: 1),
          ]),
        }),
        liveSections: const [
          FeedSectionState<LiveRoomModel>(id: 'shared', title: '直播'),
        ],
      );

      expect(state.filters.single.id, HomeState.liveFilterId('shared'));
      expect(state.filters.single.label, '直播');
      expect(state.visibleLiveSections.single.id, 'shared');
    });

    test('Consumes configured tab visibility, order, and main tab', () {
      final state = HomeState(
        sourceId: 'test',
        homeConfig: HomeConfig({
          'test': HomeSourceConfig([
            const HomeTabConfig(
              id: 'popular',
              label: 'Popular configured',
              sortOrder: 2,
            ),
            const HomeTabConfig(
              id: 'ranking',
              label: 'Ranking configured',
              sortOrder: 1,
            ),
            const HomeTabConfig(
              id: 'live',
              label: 'Live configured',
              isVisible: false,
            ),
          ], mainTabId: 'popular'),
        }),
        videoSections: const [
          FeedSectionState<VideoModel>(id: 'popular', title: 'Popular'),
          FeedSectionState<VideoModel>(id: 'ranking', title: 'Ranking'),
        ],
        liveSections: const [
          FeedSectionState<LiveRoomModel>(id: 'live', title: 'Live'),
        ],
      );

      expect(state.filters.map((filter) => filter.id), [
        HomeState.videoFilterId('ranking'),
        HomeState.videoFilterId('popular'),
      ]);
      expect(state.filters.map((filter) => filter.label), [
        'Ranking configured',
        'Popular configured',
      ]);
      expect(state.activeFilter?.id, HomeState.videoFilterId('popular'));
      expect(state.visibleVideoSections.single.id, 'popular');
      expect(state.visibleLiveSections, isEmpty);
    });

    test(
      'Consumes generated IDs for repeated feeds beyond the first duplicate',
      () {
        final state = HomeState(
          sourceId: 'test',
          homeConfig: HomeConfig({
            'test': HomeSourceConfig(const [
              HomeTabConfig(id: 'shared', label: 'First'),
              HomeTabConfig(id: 'shared:video', label: 'Second', sortOrder: 1),
              HomeTabConfig(id: 'shared:video2', label: 'Third', sortOrder: 2),
            ]),
          }),
          videoSections: const [
            FeedSectionState<VideoModel>(id: 'shared', title: 'First'),
            FeedSectionState<VideoModel>(id: 'shared', title: 'Second'),
            FeedSectionState<VideoModel>(id: 'shared', title: 'Third'),
          ],
        );

        expect(state.filters.map((filter) => filter.label), [
          'First',
          'Second',
          'Third',
        ]);
      },
    );

    test('Refresh with a source with no feeds emits refreshing then not refreshing', () async {
      mediaSources = [FakeMediaSource(id: 'empty')];
      final bloc = buildBloc();
      addTearDown(bloc.close);

      // The bloc requests its first page in the constructor. Let that
      // non-refresh emission finish before observing the explicit refresh.
      await pumpEventQueue();

      final expectation = expectLater(
        bloc.stream.map((state) => state.isRefreshing),
        emitsInOrder([isTrue, isFalse]),
      );
      bloc.add(FeedsRequested(refresh: true));
      await expectation;
    });

    test('Discards a stale first page after a refresh', () async {
      final videoFeed = ControlledVideoFeed(id: 'recommend', title: '视频');
      mediaSources = [
        FakeMediaSource(id: 'bilibili', videoFeedDataSources: [videoFeed]),
      ];
      final bloc = buildBloc();
      addTearDown(bloc.close);

      while (videoFeed.requests.isEmpty) {
        await pumpEventQueue();
      }
      bloc.add(FeedsRequested(refresh: true));
      while (videoFeed.requests.length < 2) {
        await pumpEventQueue();
      }

      final refreshComplete = bloc.stream.firstWhere(
        (state) =>
            !state.isRefreshing &&
            state.videoSections.firstOrNull?.isEmpty == false,
      );
      videoFeed.completeRequest(1, 'new-video');
      await refreshComplete;

      videoFeed.completeRequest(0, 'old-video');
      await pumpEventQueue();

      expect(bloc.state.videoSections.single.items.single.id, 'new-video');
    });

    test('Refresh discards the next page that was still in flight', () async {
      final feed = ControlledVideoFeed(id: 'recommend', title: '视频');
      mediaSources = [
        FakeMediaSource(id: 'bilibili', videoFeedDataSources: [feed]),
      ];
      final bloc = buildBloc();
      addTearDown(bloc.close);

      while (feed.requests.isEmpty) {
        await pumpEventQueue();
      }
      feed.completeRequest(0, 'first', totalPages: 2);
      await bloc.stream.firstWhere(
        (state) => state.videoSections.first.hasMore,
      );

      bloc.add(FeedNextPageRequested('recommend'));
      while (feed.requests.length < 2) {
        await pumpEventQueue();
      }

      final refreshed = bloc.stream.firstWhere((state) => !state.isRefreshing);
      bloc.add(FeedsRequested(refresh: true));
      while (feed.requests.length < 3) {
        await pumpEventQueue();
      }
      feed.completeRequest(2, 'refreshed');
      await refreshed;

      feed.completeRequest(1, 'stale-page-two', number: 2);
      await pumpEventQueue();

      // 刷新开启了新世代：旧续页即使晚到也不能追加到新首屏后面。
      expect(bloc.state.videoSections.single.items.map((item) => item.id), [
        'refreshed',
      ]);
    });

    test('Retrying a failed first page reloads the feed', () async {
      final feed = ControlledVideoFeed(id: 'recommend', title: '视频');
      mediaSources = [
        FakeMediaSource(id: 'bilibili', videoFeedDataSources: [feed]),
      ];
      final bloc = buildBloc();
      addTearDown(bloc.close);

      while (feed.requests.isEmpty) {
        await pumpEventQueue();
      }
      feed.failRequest(0);
      await bloc.stream.firstWhere(
        (state) => state.videoSections.first.isFailure,
      );

      bloc.add(
        FeedsRequested(
          retry: bloc.state.retryFilterFor(
            HomeFilterKind.videoFeed,
            'recommend',
          ),
        ),
      );
      while (feed.requests.length < 2) {
        await pumpEventQueue();
      }
      feed.completeRequest(1, 'retried');
      await bloc.stream.firstWhere(
        (state) => state.videoSections.first.status == FeedStatus.success,
      );

      expect(bloc.state.videoSections.single.items.single.id, 'retried');
    });

    test(
      'retries the feed the user tapped even after switching away',
      () async {
        final first = ControlledVideoFeed(id: 'first', title: '推荐');
        final second = ControlledVideoFeed(id: 'second', title: '热门');
        mediaSources = [
          FakeMediaSource(
            id: 'bilibili',
            videoFeedDataSources: [first, second],
          ),
        ];
        final bloc = buildBloc();
        addTearDown(bloc.close);

        while (first.requests.isEmpty) {
          await pumpEventQueue();
        }
        first.failRequest(0);
        await bloc.stream.firstWhere(
          (state) => state.videoSections.first.status == FeedStatus.failure,
        );
        final retry = bloc.state.retryFilterFor(
          HomeFilterKind.videoFeed,
          'first',
        );

        bloc.add(FilterSelected(HomeState.videoFilterId('second')));
        while (second.requests.isEmpty) {
          await pumpEventQueue();
        }
        bloc.add(FeedsRequested(retry: retry));
        while (first.requests.length < 2) {
          await pumpEventQueue();
        }
        first.completeRequest(1, 'retried');
        await bloc.stream.firstWhere(
          (state) =>
              state.videoSections
                  .firstWhere((section) => section.id == 'first')
                  .status ==
              FeedStatus.success,
        );

        // 重试跟着点击时的区块走，不能因为切走就落到当前选中的 tab 上。
        expect(second.requests, hasLength(1));
        expect(
          bloc.state.videoSections
              .firstWhere((section) => section.id == 'first')
              .items
              .single
              .id,
          'retried',
        );
      },
    );

    test('startup load does not retry a tab that failed meanwhile', () async {
      final first = ControlledVideoFeed(id: 'first', title: '推荐');
      final second = ControlledVideoFeed(id: 'second', title: '热门');
      mediaSources = [
        FakeMediaSource(id: 'bilibili', videoFeedDataSources: [first, second]),
      ];
      final manager = _GatedFeedLoadManager();
      final bloc = buildBloc(feedLoadManager: manager);
      addTearDown(bloc.close);

      while (manager.gates.isEmpty) {
        await pumpEventQueue();
      }
      // 订阅增量还卡着，用户切到另一个 tab 且首屏被限流。
      bloc.add(FilterSelected(HomeState.videoFilterId('second')));
      while (second.requests.isEmpty) {
        await pumpEventQueue();
      }
      second.failRateLimited(0);
      await bloc.stream.firstWhere(
        (state) => state.videoSections.last.status == FeedStatus.failure,
      );

      manager.completeNext();
      await pumpEventQueue();

      // 启动事件恢复后只补从未加载过的区块，不能绕过冷却重发被拒的请求。
      expect(second.requests, hasLength(1));
      expect(bloc.state.videoSections.last.error, isA<RateLimitedFailure>());
    });

    test('does not start the next page while a refresh is loading', () async {
      final feed = ControlledVideoFeed(id: 'recommend', title: '视频');
      mediaSources = [
        FakeMediaSource(id: 'bilibili', videoFeedDataSources: [feed]),
      ];
      final bloc = buildBloc();
      addTearDown(bloc.close);

      while (feed.requests.isEmpty) {
        await pumpEventQueue();
      }
      feed.completeRequest(0, 'first', totalPages: 5);
      await bloc.stream.firstWhere(
        (state) => state.videoSections.first.hasMore,
      );

      final refreshed = bloc.stream.firstWhere((state) => !state.isRefreshing);
      bloc.add(FeedsRequested(refresh: true));
      while (feed.requests.length < 2) {
        await pumpEventQueue();
      }

      bloc.add(FeedNextPageRequested('recommend'));
      await pumpEventQueue();

      // 刷新还没回来时点「继续加载」会把世代推进一格，让首屏响应作废。
      expect(feed.requests, hasLength(2));

      feed.completeRequest(1, 'refreshed');
      await refreshed;

      expect(bloc.state.videoSections.single.items.map((item) => item.id), [
        'refreshed',
      ]);
    });

    test(
      'refreshes the tab the pull started on when switching tabs mid-refresh',
      () async {
        final first = ControlledVideoFeed(id: 'first', title: '推荐');
        final second = ControlledVideoFeed(id: 'second', title: '热门');
        mediaSources = [
          FakeMediaSource(
            id: 'bilibili',
            videoFeedDataSources: [first, second],
          ),
        ];
        final manager = _GatedFeedLoadManager();
        final bloc = buildBloc(feedLoadManager: manager);
        addTearDown(bloc.close);

        while (manager.gates.isEmpty) {
          await pumpEventQueue();
        }
        manager.completeNext();
        while (first.requests.isEmpty) {
          await pumpEventQueue();
        }
        first.completeRequest(0, 'one');
        await bloc.stream.firstWhere(
          (state) => state.videoSections.first.items.isNotEmpty,
        );

        bloc.add(FeedsRequested(refresh: true));
        while (manager.gates.length < 2) {
          await pumpEventQueue();
        }
        // 订阅增量还没落地时切到另一个 tab。
        bloc.add(FilterSelected(HomeState.videoFilterId('second')));
        while (second.requests.isEmpty) {
          await pumpEventQueue();
        }

        manager.completeNext();
        while (first.requests.length < 2) {
          await pumpEventQueue();
        }
        first.completeRequest(1, 'refreshed');
        await bloc.stream.firstWhere(
          (state) => state.videoSections.first.items.single.id == 'refreshed',
        );

        expect(first.requests, hasLength(2));
        expect(second.requests, hasLength(1));
        expect(bloc.state.videoSections.first.items.single.id, 'refreshed');
      },
    );

    test(
      'keeps the old items and marks the section retryable when refresh fails',
      () async {
        final feed = ControlledVideoFeed(id: 'recommend', title: '视频');
        mediaSources = [
          FakeMediaSource(id: 'bilibili', videoFeedDataSources: [feed]),
        ];
        final bloc = buildBloc();
        addTearDown(bloc.close);

        while (feed.requests.isEmpty) {
          await pumpEventQueue();
        }
        feed.completeRequest(0, 'one', totalPages: 3);
        await bloc.stream.firstWhere(
          (state) => state.videoSections.first.items.isNotEmpty,
        );

        final refreshed = bloc.stream.firstWhere(
          (state) => !state.isRefreshing,
        );
        bloc.add(FeedsRequested(refresh: true));
        while (feed.requests.length < 2) {
          await pumpEventQueue();
        }
        feed.failRequest(1);
        await refreshed;

        final section = bloc.state.videoSections.single;
        expect(section.items.single.id, 'one');
        expect(section.status, FeedStatus.failure);
        // 刷新开始就清空续页标志，footer 据此给「重取首屏」而不是「加载更多」。
        expect(section.pageKey, 0);
        expect(section.hasMore, isFalse);
      },
    );

    test(
      'drops a next page that lands while the refresh waits for subscriptions',
      () async {
        final feed = ControlledVideoFeed(id: 'recommend', title: '视频');
        mediaSources = [
          FakeMediaSource(id: 'bilibili', videoFeedDataSources: [feed]),
        ];
        final manager = _GatedFeedLoadManager();
        final bloc = buildBloc(feedLoadManager: manager);
        addTearDown(bloc.close);

        while (manager.gates.isEmpty) {
          await pumpEventQueue();
        }
        manager.completeNext();
        while (feed.requests.isEmpty) {
          await pumpEventQueue();
        }
        feed.completeRequest(0, 'one', totalPages: 3);
        await bloc.stream.firstWhere(
          (state) => state.videoSections.first.hasMore,
        );

        bloc.add(FeedNextPageRequested('recommend'));
        while (feed.requests.length < 2) {
          await pumpEventQueue();
        }
        bloc.add(FeedsRequested(refresh: true));
        // 等刷新已经重置目标：这之前回来的续页属于上一个会话。
        await bloc.stream.firstWhere(
          (state) => state.videoSections.first.status == FeedStatus.loading,
        );
        feed.completeRequest(1, 'stale');
        await pumpEventQueue();

        expect(bloc.state.videoSections.single.items.map((item) => item.id), [
          'one',
        ]);

        while (manager.gates.length < 2) {
          await pumpEventQueue();
        }
        manager.completeNext();
        while (feed.requests.length < 3) {
          await pumpEventQueue();
        }
        feed.completeRequest(2, 'refreshed');
        await bloc.stream.firstWhere(
          (state) => state.videoSections.single.items.single.id == 'refreshed',
        );
      },
    );

    test('keeps a tab whose next page failed intact on the way back', () async {
      final first = ControlledVideoFeed(id: 'first', title: '推荐');
      final second = ControlledVideoFeed(id: 'second', title: '热门');
      mediaSources = [
        FakeMediaSource(id: 'bilibili', videoFeedDataSources: [first, second]),
      ];
      final bloc = buildBloc();
      addTearDown(bloc.close);

      while (first.requests.isEmpty) {
        await pumpEventQueue();
      }
      first.completeRequest(0, 'one', totalPages: 3);
      await bloc.stream.firstWhere(
        (state) => state.videoSections.first.hasMore,
      );

      bloc.add(FeedNextPageRequested('first'));
      while (first.requests.length < 2) {
        await pumpEventQueue();
      }
      first.failRequest(1);
      await bloc.stream.firstWhere(
        (state) => state.videoSections.first.status == FeedStatus.failure,
      );

      bloc.add(FilterSelected(HomeState.videoFilterId('second')));
      while (second.requests.isEmpty) {
        await pumpEventQueue();
      }
      bloc.add(FilterSelected(HomeState.videoFilterId('first')));
      await pumpEventQueue();

      final section = bloc.state.videoSections.first;
      expect(first.requests, hasLength(2));
      expect(section.items.single.id, 'one');
      expect(section.pageKey, 1);
      expect(section.hasMore, isTrue);
    });

    test('does not auto-retry a rate-limited tab on the way back', () async {
      final first = ControlledVideoFeed(id: 'first', title: '推荐');
      final second = ControlledVideoFeed(id: 'second', title: '热门');
      mediaSources = [
        FakeMediaSource(id: 'bilibili', videoFeedDataSources: [first, second]),
      ];
      final bloc = buildBloc();
      addTearDown(bloc.close);

      while (first.requests.isEmpty) {
        await pumpEventQueue();
      }
      first.failRateLimited(0);
      await bloc.stream.firstWhere(
        (state) => state.videoSections.first.status == FeedStatus.failure,
      );

      bloc.add(FilterSelected(HomeState.videoFilterId('second')));
      while (second.requests.isEmpty) {
        await pumpEventQueue();
      }
      bloc.add(FilterSelected(HomeState.videoFilterId('first')));
      await pumpEventQueue();

      // 切回来不能绕过冷却重发被拒的请求，失败态与错误对象都要保留。
      expect(first.requests, hasLength(1));
      expect(bloc.state.videoSections.first.error, isA<RateLimitedFailure>());
    });

    test('keeps video and live feeds that share a feed id apart', () async {
      final videoFeed = ControlledVideoFeed(id: 'shared', title: '视频');
      final liveFeed = ControlledLiveFeed(id: 'shared', title: '直播');
      mediaSources = [
        FakeMediaSource(
          id: 'bilibili',
          videoFeedDataSources: [videoFeed],
          liveRoomFeedDataSources: [liveFeed],
        ),
      ];
      final bloc = buildBloc();
      addTearDown(bloc.close);

      while (videoFeed.requests.isEmpty) {
        await pumpEventQueue();
      }
      // 直播 tab 与视频 tab 用同一个 feedId：请求世代必须按 kind 分开，
      // 否则后发的直播请求会把在途的视频响应当成过期数据丢掉。
      bloc.add(FilterSelected(HomeState.liveFilterId('shared')));
      while (liveFeed.requests.isEmpty) {
        await pumpEventQueue();
      }

      liveFeed.completeRequest(0, 2);
      await pumpEventQueue();
      videoFeed.completeRequest(0, 'video');
      await pumpEventQueue();

      expect(bloc.state.liveSections.single.items.single.id, 2);
      expect(bloc.state.videoSections.single.items.single.id, 'video');
    });
  });

  group('HomeScreen Widget Tests', () {
    testWidgets('Renders the active source and its feed sections', (
      tester,
    ) async {
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await tester.pumpWidget(buildScreen(bloc));
      await tester.pumpAndSettle();

      expect(find.text('Bilibili'), findsWidgets);

      // 筛选项即 Feed：只有真实提供的两个，没有聚合项也没有本地功能占位项。
      expect(find.text('全部推荐'), findsNothing);
      expect(find.text('推荐视频'), findsOneWidget);
      expect(find.text('推荐直播'), findsOneWidget);

      // 一次只展示一个 Feed：默认选中筛选栏里的第一项，列表里不再重复区块标题。
      expect(
        bloc.state.visibleVideoSections.length +
            bloc.state.visibleLiveSections.length,
        1,
      );
    });

    testWidgets('App bar holds the settings entry for the route source', (
      tester,
    ) async {
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await tester.pumpWidget(buildScreen(bloc));
      await tester.pumpAndSettle();
      expect(find.text('Bilibili'), findsWidgets);
      expect(find.byTooltip('设置'), findsOneWidget);
      // The by-ID entries (live room, creator space) and the search icon are
      // gone from the app bar, so neither the source having live support nor
      // not having it may bring them back.
      expect(find.byTooltip('直达直播间'), findsNothing);
      expect(find.byTooltip('访问创作者空间'), findsNothing);
      expect(find.byTooltip('搜索'), findsNothing);

      expect(find.byTooltip('设置'), findsOneWidget);
    });

    testWidgets('Never offers filters the source does not implement', (
      tester,
    ) async {
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await tester.pumpWidget(buildScreen(bloc));
      await tester.pumpAndSettle();

      // 本地功能（收藏 / 下载 / 订阅 / 历史）在仓内没有对应实现，不该出现在
      // 筛选栏里：点开只能得到「暂未开放」，那不是筛选项该有的形态。
      // 观看历史走底部导航的「我的」页。
      for (final label in const ['我的收藏', '已下载', '订阅更新', '观看历史']) {
        expect(find.text(label), findsNothing);
      }
      // 筛选项数量与真实 Feed 数量一致，不多不少。
      expect(find.byType(FilterChip), findsNWidgets(bloc.state.filters.length));
    });

    testWidgets('Pull to refresh re-fetches the feeds', (tester) async {
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await tester.pumpWidget(buildScreen(bloc));
      await tester.pumpAndSettle();

      final fetchCountBeforeRefresh = biliVideoFeed.fetchCount;
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 300),
        1000,
      );
      await tester.pumpAndSettle();

      expect(biliVideoFeed.fetchCount, greaterThan(fetchCountBeforeRefresh));
    });

    testWidgets('Offers a retry footer when pull-to-refresh fails', (
      tester,
    ) async {
      final feed = ControlledVideoFeed(id: 'recommend', title: '推荐视频');
      mediaSources = [
        FakeMediaSource(id: 'bilibili', videoFeedDataSources: [feed]),
      ];
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await tester.pumpWidget(buildScreen(bloc));
      await tester.pump();
      while (feed.requests.isEmpty) {
        await tester.pump();
      }
      feed.completeRequest(0, 'one');
      await tester.pumpAndSettle();

      bloc.add(FeedsRequested(refresh: true));
      while (feed.requests.length < 2) {
        await tester.pump();
      }
      feed.failRequest(1);
      await tester.pumpAndSettle();

      // 旧内容还在，但不能沉默地把「刷新失败」显示成「没有更多了」。
      expect(bloc.state.videoSections.single.items.single.id, 'one');
      expect(find.text('加载失败，重试'), findsOneWidget);
    });

    testWidgets('Offers a retry footer when a live refresh fails', (
      tester,
    ) async {
      final live = ControlledLiveFeed(id: 'live', title: '直播');
      mediaSources = [
        FakeMediaSource(id: 'bilibili', liveRoomFeedDataSources: [live]),
      ];
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await tester.pumpWidget(buildScreen(bloc));
      await tester.pump();
      bloc.add(FilterSelected(HomeState.liveFilterId('live')));
      await tester.pump();
      while (live.requests.isEmpty) {
        await tester.pump();
      }
      live.completeRequest(0, 1);
      await tester.pumpAndSettle();

      bloc.add(FeedsRequested(refresh: true));
      while (live.requests.length < 2) {
        await tester.pump();
      }
      live.failRequest(1);
      await tester.pumpAndSettle();

      // 旧房间还在，失败必须可见，否则用户会以为刷新成功。
      expect(bloc.state.liveSections.single.items.single.id, 1);
      expect(find.text('加载失败，重试'), findsOneWidget);
    });

    testWidgets('Names rate limiting instead of a network error', (
      tester,
    ) async {
      // 限流不是断网：让用户去检查网络只会白折腾，重试还要先冷静一会儿。
      mediaSources = [
        FakeMediaSource(
          id: 'bilibili',
          videoFeedDataSources: [
            FakeVideoFeed(
              id: 'recommend',
              title: '推荐视频',
              pages: 1,
              error: const FakeRateLimited(),
            ),
          ],
        ),
      ];
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await tester.pumpWidget(buildScreen(bloc));
      await tester.pumpAndSettle();

      expect(find.text('操作过快，请稍后再试'), findsOneWidget);
      expect(find.text('请检查网络连接后重试'), findsNothing);
    });

    testWidgets('Does not offer a retry when the source has no home feed', (
      tester,
    ) async {
      // 该来源不提供首页 Feed 是结构性状态，重试不会让内容出现；按钮点了
      // 没有任何反馈，属于误导性的死控件。
      mediaSources = [FakeMediaSource(id: 'youtube')];
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await tester.pumpWidget(buildScreen(bloc));
      await tester.pumpAndSettle();

      expect(find.text('YouTube 暂无可用推荐'), findsOneWidget);
      expect(find.text('该数据源未提供首页 Feed'), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.text('重试'), findsNothing);
      // 下拉刷新同样只能转一圈：没有 Feed 可拉。
      expect(find.byType(RefreshIndicator), findsNothing);
    });

    testWidgets(
      'Points at the real settings entry and offers a direct action',
      (tester) async {
        // 全部隐藏与「源没有 Feed」是两回事：前者改设置就能恢复，文案不能
        // 说成数据源不提供首页。设置入口在「设置 → 发现」，不是不存在的
        // 「首页设置」，所以空态还要给一个直达按钮。
        final configured = HomeConfig({
          'bilibili': HomeSourceConfig(const [
            HomeTabConfig(id: 'recommend', label: '推荐视频', isVisible: false),
            HomeTabConfig(
              id: 'recommend_live',
              label: '推荐直播',
              isVisible: false,
            ),
          ]),
        });
        await configured.save(preferences);
        final bloc = buildBloc();
        addTearDown(bloc.close);

        var openedDiscoverySettings = 0;
        await tester.pumpWidget(
          buildScreen(
            bloc,
            onDiscoverySettings: () => openedDiscoverySettings++,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('标签页已全部隐藏'), findsOneWidget);
        expect(find.text('到设置里的「发现」中重新显示标签页'), findsOneWidget);
        expect(find.text('在首页设置中重新显示标签页'), findsNothing);
        expect(find.text('该数据源未提供首页 Feed'), findsNothing);
        expect(find.text('重试'), findsNothing);
        expect(find.byType(RefreshIndicator), findsNothing);

        await tester.tap(find.text('打开发现设置'));
        await tester.pumpAndSettle();
        expect(openedDiscoverySettings, 1);
      },
    );

    testWidgets('Omits the direct action when no settings callback is wired', (
      tester,
    ) async {
      final configured = HomeConfig({
        'bilibili': HomeSourceConfig(const [
          HomeTabConfig(id: 'recommend', label: '推荐视频', isVisible: false),
        ]),
      });
      await configured.save(preferences);
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await tester.pumpWidget(buildScreen(bloc));
      await tester.pumpAndSettle();

      expect(find.text('标签页已全部隐藏'), findsOneWidget);
      expect(find.text('打开发现设置'), findsNothing);
    });

    test(
      'Follows tab configuration changes saved by the settings page',
      () async {
        final bloc = buildBloc();
        addTearDown(bloc.close);

        await bloc.stream.firstWhere(
          (state) =>
              state.videoSections.isNotEmpty &&
              state.videoSections.first.status == FeedStatus.success,
        );
        expect(bloc.state.activeFilter, isNotNull);

        final hidden = HomeConfig({
          'bilibili': HomeSourceConfig(const [
            HomeTabConfig(id: 'recommend', label: '推荐视频', isVisible: false),
          ]),
        });
        await hidden.save(preferences);
        await bloc.stream.firstWhere((state) => state.filters.isEmpty);

        expect(bloc.state.activeFilter, isNull);

        final visible = HomeConfig({
          'bilibili': HomeSourceConfig(const [
            HomeTabConfig(id: 'recommend', label: '推荐视频'),
          ]),
        });
        await visible.save(preferences);
        await bloc.stream.firstWhere((state) => state.filters.isNotEmpty);

        expect(
          bloc.state.activeFilter?.id,
          HomeState.videoFilterId('recommend'),
        );
      },
    );

    testWidgets(
      'Shows a tab re-enabled in the settings page without a restart',
      (tester) async {
        final hidden = HomeConfig({
          'bilibili': HomeSourceConfig(const [
            HomeTabConfig(id: 'recommend', label: '推荐视频', isVisible: false),
            HomeTabConfig(
              id: 'recommend_live',
              label: '推荐直播',
              isVisible: false,
            ),
          ]),
        });
        await hidden.save(preferences);
        final bloc = buildBloc();
        addTearDown(bloc.close);

        await tester.pumpWidget(buildScreen(bloc));
        await tester.pumpAndSettle();
        expect(find.text('标签页已全部隐藏'), findsOneWidget);

        final visible = HomeConfig({
          'bilibili': HomeSourceConfig(const [
            HomeTabConfig(id: 'recommend', label: 'Re-enabled tab'),
          ]),
        });
        await tester.runAsync(() => visible.save(preferences));
        await tester.pumpAndSettle();

        expect(find.text('标签页已全部隐藏'), findsNothing);
        expect(find.text('Re-enabled tab'), findsOneWidget);
      },
    );

    testWidgets('Hides a tab disabled in the settings page without a restart', (
      tester,
    ) async {
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await tester.pumpWidget(buildScreen(bloc));
      await tester.pumpAndSettle();
      expect(find.text('推荐视频'), findsOneWidget);

      final hidden = HomeConfig({
        'bilibili': HomeSourceConfig(const [
          HomeTabConfig(id: 'recommend', label: '推荐视频', isVisible: false),
          HomeTabConfig(id: 'recommend_live', label: '推荐直播', isVisible: false),
        ]),
      });
      await tester.runAsync(() => hidden.save(preferences));
      await tester.pumpAndSettle();

      expect(find.text('推荐视频'), findsNothing);
      expect(find.text('标签页已全部隐藏'), findsOneWidget);
    });

    testWidgets('Keeps pull to refresh while a tab has content', (
      tester,
    ) async {
      final bloc = buildBloc();
      addTearDown(bloc.close);

      await tester.pumpWidget(buildScreen(bloc));
      await tester.pumpAndSettle();

      expect(find.byType(RefreshIndicator), findsOneWidget);
    });
  });
}
