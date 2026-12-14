import 'dart:async';

import 'package:data/data.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:model/model.dart';

import '../../../data/repository/user_data/user_data_repository.dart';
import '../../../datastore/preferences_data_source.dart';
import '../../../domain/feed_load_manager.dart';
import '../home_config.dart';
import 'feed_section_state.dart';

export 'feed_section_state.dart';

part 'home_event.dart';
part 'home_state.dart';

class HomeBloc({
  required final UserDataRepository userDataRepository,
  required final PreferencesDataSource? preferences,
  required final MediaSource source,
  final FeedLoadManager? feedLoadManager,
}) extends Bloc<HomeEvent, HomeState> {
  this
    : _userDataRepository = userDataRepository,
      _preferences = preferences,
      _source = source,
      _feedLoadManager = feedLoadManager,
      super(HomeState(sourceId: source.id, homeConfig: HomeConfig({}))) {
    on<ServiceSourceChanged>(_onServiceSourceChanged);
    on<HomeConfigChanged>(_onHomeConfigChanged);
    on<FeedsRequested>(_onFeedsRequested);
    on<FilterSelected>(_onFilterSelected);
    on<FeedNextPageRequested>(_onFeedNextPageRequested);

    _configSubscription = _preferences
        ?.streamOf(PreferencesKey.homeConfig)
        .listen((_) => add(HomeConfigChanged()));

    add(FeedsRequested());
  }

  final UserDataRepository _userDataRepository;
  final PreferencesDataSource? _preferences;
  final MediaSource _source;
  final FeedLoadManager? _feedLoadManager;
  final _log = Logger('HomeBloc');
  final Map<String, int> _videoRequestVersions = {};
  final Map<String, int> _liveRequestVersions = {};
  int _nextRequestVersion = 0;
  StreamSubscription<String>? _configSubscription;

  Future<void> _onServiceSourceChanged(
    ServiceSourceChanged event,
    Emitter<HomeState> emit,
  ) async {
    if (event.sourceId == state.sourceId) return;
    _log.info('Changing service source to: ${event.sourceId}');
    await _userDataRepository.setSourceId(event.sourceId);
  }

  /// 设置页写入配置后刷新首页 tab 列表，否则要重启 App 才能看到改动。
  Future<void> _onHomeConfigChanged(
    HomeConfigChanged event,
    Emitter<HomeState> emit,
  ) async {
    final preferences = _preferences;
    if (preferences == null) return;
    final homeConfig = await HomeConfig.load(preferences, sources: [_source]);
    if (emit.isDone) return;
    emit(state.copyWith(homeConfig: homeConfig));
  }

  Future<void> _onFilterSelected(
    FilterSelected event,
    Emitter<HomeState> emit,
  ) async {
    if (event.filterId == state.filterId) return;
    emit(state.copyWith(filterId: event.filterId));
  }

  Future<void> _onFeedsRequested(
    FeedsRequested event,
    Emitter<HomeState> emit,
  ) async {
    final source = _source;
    final homeConfig = switch (_preferences) {
      final preferences? => await HomeConfig.load(
        preferences,
        sources: [source],
      ),
      null => HomeConfig({}),
    };
    if (emit.isDone) return;

    final videoFeeds = source.capabilities.feeds.videos;
    final liveFeeds = source.capabilities.feeds.liveRooms;

    emit(
      state.copyWith(
        homeConfig: homeConfig,
        isRefreshing: event.refresh,
        videoSections: [
          for (final feed in videoFeeds)
            FeedSectionState<VideoModel>(
              id: feed.id,
              title: feed.title,
              status: FeedStatus.loading,
              ranked: feed.isRanked,
            ),
        ],
        liveSections: [
          for (final feed in liveFeeds)
            FeedSectionState<LiveRoomModel>(
              id: feed.id,
              title: feed.title,
              status: FeedStatus.loading,
            ),
        ],
      ),
    );

    // 启动与下拉刷新都走这里：先拉远端订阅增量落库，再读首页 Feed。
    // 失败不影响首页：Feed 加载是增强，不能让它挡住推荐流。
    await _loadSubscriptions(source.id);

    await Future.wait([
      for (final feed in videoFeeds)
        _fetchVideoPage(feed, emit, sourceId: source.id, pageKey: 1),
      for (final feed in liveFeeds)
        _fetchLivePage(feed, emit, sourceId: source.id, pageKey: 1),
    ]);

    if (state.isRefreshing) emit(state.copyWith(isRefreshing: false));
  }

  Future<void> _loadSubscriptions(String sourceId) async {
    final manager = _feedLoadManager;
    if (manager == null) return;
    try {
      await manager.load(sourceId: sourceId);
    } on Object catch (error, stackTrace) {
      _log.warning('Failed to load subscription feed', error, stackTrace);
    }
  }

  Future<void> _onFeedNextPageRequested(
    FeedNextPageRequested event,
    Emitter<HomeState> emit,
  ) async {
    final source = _source;

    final section = state.videoSections
        .where((section) => section.id == event.feedId)
        .firstOrNull;
    if (section == null || !section.hasMore || section.isLoadingMore) return;

    final feed = source.capabilities.feeds.videos
        .where((feed) => feed.id == event.feedId)
        .firstOrNull;
    if (feed == null) return;

    emit(
      _replaceVideoSection(
        section.copyWith(status: FeedStatus.loadingMore, clearError: true),
      ),
    );
    await _fetchVideoPage(
      feed,
      emit,
      sourceId: source.id,
      pageKey: section.pageKey + 1,
    );
  }

  Future<void> _fetchVideoPage(
    VideoFeedRemoteDataSource feed,
    Emitter<HomeState> emit, {
    required String sourceId,
    required int pageKey,
  }) async {
    final requestVersion = ++_nextRequestVersion;
    _videoRequestVersions[feed.id] = requestVersion;
    final result = await feed.fetchFeed(pageKey: pageKey);
    if (emit.isDone ||
        _videoRequestVersions[feed.id] != requestVersion ||
        _source.id != sourceId) {
      return;
    }
    final current = state.videoSections
        .where((section) => section.id == feed.id)
        .firstOrNull;
    if (current == null) return;

    emit(_replaceVideoSection(_merge(current, result, pageKey: pageKey)));
  }

  Future<void> _fetchLivePage(
    LiveRoomFeedRemoteDataSource feed,
    Emitter<HomeState> emit, {
    required String sourceId,
    required int pageKey,
  }) async {
    final requestVersion = ++_nextRequestVersion;
    _liveRequestVersions[feed.id] = requestVersion;
    final result = await feed.fetchFeed(pageKey: pageKey);
    if (emit.isDone ||
        _liveRequestVersions[feed.id] != requestVersion ||
        _source.id != sourceId) {
      return;
    }
    final current = state.liveSections
        .where((section) => section.id == feed.id)
        .firstOrNull;
    if (current == null) return;

    emit(_replaceLiveSection(_merge(current, result, pageKey: pageKey)));
  }

  FeedSectionState<T> _merge<T>(
    FeedSectionState<T> section,
    Result<Page<T>, Exception> result, {
    required int pageKey,
  }) {
    return switch (result) {
      Success(:final success) => section.copyWith(
        status: FeedStatus.success,
        items: pageKey <= 1
            ? success.data
            : [...section.items, ...success.data],
        pageKey: pageKey,
        hasMore: pageKey < success.totalPages,
        clearError: true,
      ),
      Error(:final error) => () {
        _log.warning('Failed to load feed ${section.id}', error);
        return section.copyWith(status: FeedStatus.failure, error: error);
      }(),
    };
  }

  @override
  Future<void> close() async {
    await _configSubscription?.cancel();
    return super.close();
  }

  HomeState _replaceVideoSection(FeedSectionState<VideoModel> section) {
    return state.copyWith(
      videoSections: [
        for (final item in state.videoSections)
          if (item.id == section.id) section else item,
      ],
    );
  }

  HomeState _replaceLiveSection(FeedSectionState<LiveRoomModel> section) {
    return state.copyWith(
      liveSections: [
        for (final item in state.liveSections)
          if (item.id == section.id) section else item,
      ],
    );
  }
}
