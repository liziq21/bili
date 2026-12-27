import 'dart:async';

import 'package:data/data.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:model/model.dart';

import '../../../data/repository/user_data/user_data_repository.dart';
import '../../../datastore/preferences_data_source.dart';
import '../../../domain/content_filter_rules.dart';
import '../../../domain/content_filter_rules_repository.dart';
import '../../../domain/effective_source_capabilities.dart';
import '../../../domain/feed_load_manager.dart';
import '../../../domain/paged_request.dart';
import '../home_config.dart';
import 'feed_section_state.dart';

export 'feed_section_state.dart';

part 'home_event.dart';
part 'home_state.dart';

class HomeBloc({
  required final UserDataRepository userDataRepository,
  required final PreferencesDataSource? preferences,
  required final MediaSource source,
  required final EffectiveSourceCapabilities effective,
  final FeedLoadManager? feedLoadManager,
}) extends Bloc<HomeEvent, HomeState> {
  this
    : _userDataRepository = userDataRepository,
      _preferences = preferences,
      _source = source,
      _effective = effective,
      _feedLoadManager = feedLoadManager,
      super(HomeState(sourceId: source.id, homeConfig: HomeConfig({}))) {
    on<ServiceSourceChanged>(_onServiceSourceChanged);
    on<HomeConfigChanged>(_onHomeConfigChanged);
    on<FeedsRequested>(_onFeedsRequested);
    on<FilterSelected>(_onFilterSelected);
    on<FeedNextPageRequested>(_onFeedNextPageRequested);
    on<ContentFilterRulesChanged>(_onContentFilterRulesChanged);

    _configSubscription = _preferences
        ?.streamOf(PreferencesKey.homeConfig)
        .listen((_) => add(HomeConfigChanged()));
    final prefs = _preferences;
    _filterSubscription = prefs == null
        ? null
        : ContentFilterRulesRepository(prefs)
              .watch()
              .listen((rules) => add(ContentFilterRulesChanged(rules)));

    add(FeedsRequested());
  }

  final UserDataRepository _userDataRepository;
  final PreferencesDataSource? _preferences;
  final MediaSource _source;
  final EffectiveSourceCapabilities _effective;
  final FeedLoadManager? _feedLoadManager;
  final _log = Logger('HomeBloc');

  /// 每个 Feed 区块各自的请求世代。视频流与直播流可能用同一个 feedId，
  /// 所以要按 (kind, feedId) 分开，不能只按 id 计。
  final Map<(HomeFilterKind, String), RequestGeneration> _generations = {};
  StreamSubscription<String>? _configSubscription;
  StreamSubscription<ContentFilterRules>? _filterSubscription;

  RequestGeneration _generationOf(HomeFilterKind kind, String feedId) =>
      _generations.putIfAbsent((kind, feedId), RequestGeneration.new);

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
    // 隐藏当前 tab 或改主 tab 会把选中项换成另一个 Feed，它可能还没加载过。
    await _loadActiveFeed(emit, refresh: false);
  }

  Future<void> _onFilterSelected(
    FilterSelected event,
    Emitter<HomeState> emit,
  ) async {
    if (event.filterId == state.filterId) return;
    emit(state.copyWith(filterId: event.filterId));
    // 切到还没加载过的 Feed 才发请求；切回已加载的 Feed 直接用保留的数据。
    await _loadActiveFeed(emit, refresh: false);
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
    final contentFilterRules = switch (_preferences) {
      final preferences? => await ContentFilterRulesRepository(
        preferences,
      ).load(),
      null => ContentFilterRules.empty,
    };
    if (emit.isDone) return;

    final videoFeeds = _effective.videoFeeds;
    final liveFeeds = _effective.liveFeeds;
    final previousVideo = {
      for (final section in state.videoSections) section.id: section,
    };
    final previousLive = {
      for (final section in state.liveSections) section.id: section,
    };

    // 区块先全部就位（tab 由区块推导），但只有选中那个会发请求：首页一次
    // 只展示一个 Feed，其余等用户切过去再加载（#1266）。
    emit(
      state.copyWith(
        homeConfig: homeConfig,
        contentFilterRules: contentFilterRules,
        isRefreshing: event.refresh,
        videoSections: [
          for (final feed in videoFeeds)
            _applyRules(
              (previousVideo[feed.id] ??
                      FeedSectionState<VideoModel>(
                        id: feed.id,
                        title: feed.title,
                        ranked: feed.isRanked,
                      ))
                  .copyWith(title: feed.title),
              contentFilterRules,
              (video) => video.title,
            ),
        ],
        liveSections: [
          for (final feed in liveFeeds)
            _applyRules(
              (previousLive[feed.id] ??
                      FeedSectionState<LiveRoomModel>(
                        id: feed.id,
                        title: feed.title,
                      ))
                  .copyWith(title: feed.title),
              contentFilterRules,
              (room) => room.title,
            ),
        ],
      ),
    );

    // 订阅增量可能很慢，期间用户还能切 tab；先锁定这次要重置的那个 Feed，
    // 否则切换后会去刷新另一个 tab。用户点重试同样锁定自己那个区块。
    final target = event.retry ?? (event.refresh ? state.activeFilter : null);
    if (event.refresh && target != null) _resetRefreshTarget(target, emit);

    // 订阅增量是独立的后台任务：首页推荐首屏不等待它，失败只留在订阅
    // 刷新日志里，不能把首页首屏变成错误态（ADR-0005 D8）。同一来源的
    // 并发加载由 FeedLoadCoordinator 合并，不会因此重复请求。
    unawaited(_loadSubscriptions(source.id));

    await _loadActiveFeed(
      emit,
      refresh: event.refresh,
      userRetry: event.retry != null,
      target: target,
    );
    if (emit.isDone) return;

    if (state.isRefreshing) emit(state.copyWith(isRefreshing: false));
  }

  /// 刷新在等订阅增量之前就重置目标区块：作废在途请求、清空续页标志，
  /// 否则等待窗口里回来的旧续页仍会追加到即将被替换的列表上。
  void _resetRefreshTarget(HomeFilter filter, Emitter<HomeState> emit) {
    _generationOf(filter.kind, filter.rawId).begin();
    switch (filter.kind) {
      case HomeFilterKind.videoFeed:
        final section = state.videoSections
            .where((section) => section.id == filter.rawId)
            .firstOrNull;
        if (section == null) return;
        emit(_replaceVideoSection(_resetForRefresh(section)));
      case HomeFilterKind.liveFeed:
        final section = state.liveSections
            .where((section) => section.id == filter.rawId)
            .firstOrNull;
        if (section == null) return;
        emit(_replaceLiveSection(_resetForRefresh(section)));
    }
  }

  FeedSectionState<T> _resetForRefresh<T>(FeedSectionState<T> section) =>
      section.copyWith(
        status: FeedStatus.loading,
        pageKey: 0,
        hasMore: false,
        consecutiveEmptyVisiblePages: 0,
        clearError: true,
      );

  /// Recomputes visible items from the raw loaded items with the latest rules.
  FeedSectionState<T> _applyRules<T>(
    FeedSectionState<T> section,
    ContentFilterRules rules,
    String? Function(T) titleOf,
  ) => section.copyWith(
    items: rules.filter(section.allItems, titleOf),
    rawItems: section.allItems,
    consecutiveEmptyVisiblePages: 0,
  );

  /// Rules changed in storage: recompute visible items from loaded raw data.
  /// No new source request is fired here; the user can continue from the UI.
  void _onContentFilterRulesChanged(
    ContentFilterRulesChanged event,
    Emitter<HomeState> emit,
  ) {
    final rules = event.rules;
    if (rules == state.contentFilterRules) return;
    emit(
      state.copyWith(
        contentFilterRules: rules,
        videoSections: [
          for (final section in state.videoSections)
            _applyRules(section, rules, (video) => video.title),
        ],
        liveSections: [
          for (final section in state.liveSections)
            _applyRules(section, rules, (room) => room.title),
        ],
      ),
    );
  }

  /// 加载当前选中 Feed 的第一页。
  ///
  /// [refresh] 为真时无论区块状态都重新取首屏（下拉刷新只重置目标流）；
  /// 否则只补还没加载过或上次失败的区块，切换 tab 不会重复请求。
  /// [userRetry] 为真表示用户主动点了重试，失败的首页要重新拉；自动切换
  /// tab、改配置或启动加载只补从未加载过的区块，免得绕过限流冷却重发。
  Future<void> _loadActiveFeed(
    Emitter<HomeState> emit, {
    required bool refresh,
    bool userRetry = false,
    HomeFilter? target,
  }) async {
    final filter = target ?? state.activeFilter;
    if (filter == null) return;
    final source = _source;

    switch (filter.kind) {
      case HomeFilterKind.videoFeed:
        final feed = _effective.videoFeeds
            .where((feed) => feed.id == filter.rawId)
            .firstOrNull;
        final section = state.videoSections
            .where((section) => section.id == filter.rawId)
            .firstOrNull;
        if (feed == null ||
            section == null ||
            !_shouldLoad(section, refresh, userRetry)) {
          return;
        }
        emit(
          _replaceVideoSection(
            // 清空续页标志是刷新的语义：重置游标，失败时 footer 才能区分
            // 「刷新失败（重取首屏）」与「续页失败（重试下一页）」。
            section.copyWith(
              status: FeedStatus.loading,
              pageKey: 0,
              hasMore: false,
              consecutiveEmptyVisiblePages: 0,
              clearError: true,
            ),
          ),
        );
        await _fetchVideoPage(feed, emit, sourceId: source.id, pageKey: 1);
      case HomeFilterKind.liveFeed:
        final feed = _effective.liveFeeds
            .where((feed) => feed.id == filter.rawId)
            .firstOrNull;
        final section = state.liveSections
            .where((section) => section.id == filter.rawId)
            .firstOrNull;
        if (feed == null ||
            section == null ||
            !_shouldLoad(section, refresh, userRetry)) {
          return;
        }
        emit(
          _replaceLiveSection(
            section.copyWith(
              status: FeedStatus.loading,
              pageKey: 0,
              hasMore: false,
              consecutiveEmptyVisiblePages: 0,
              clearError: true,
            ),
          ),
        );
        await _fetchLivePage(feed, emit, sourceId: source.id, pageKey: 1);
    }
  }

  bool _shouldLoad<T>(
    FeedSectionState<T> section,
    bool refresh,
    bool userRetry,
  ) {
    // 刷新总是重新取首屏：它会开启新世代，把在途的首屏或续页请求作废。
    if (refresh) return true;
    if (section.status == FeedStatus.initial) return true;
    if (!userRetry || section.status != FeedStatus.failure) return false;
    // pageKey 为 0 说明第一页还没成功过（首屏或刷新失败），重试要重取首屏；
    // 续页失败保留了游标，交给 footer 重试下一页。
    return section.pageKey == 0;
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
    if (section != null) {
      // 首屏加载或刷新进行中时不能续页：那会把请求世代推进一格，让马上返回的
      // 首屏响应变成过期数据，列表停在刷新前的旧条目上。
      if (!_canRequestNextPage(section)) return;
      final feed = _effective.videoFeeds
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
      return;
    }

    final liveSection = state.liveSections
        .where((section) => section.id == event.feedId)
        .firstOrNull;
    if (liveSection == null || !_canRequestNextPage(liveSection)) return;
    final liveFeed = _effective.liveFeeds
        .where((feed) => feed.id == event.feedId)
        .firstOrNull;
    if (liveFeed == null) return;

    emit(
      _replaceLiveSection(
        liveSection.copyWith(status: FeedStatus.loadingMore, clearError: true),
      ),
    );
    await _fetchLivePage(
      liveFeed,
      emit,
      sourceId: source.id,
      pageKey: liveSection.pageKey + 1,
    );
  }

  bool _canRequestNextPage(FeedSectionState<Object> section) =>
      section.status != FeedStatus.loading &&
      section.status != FeedStatus.initial &&
      section.hasMore &&
      !section.isLoadingMore;

  Future<void> _fetchVideoPage(
    VideoFeedRemoteDataSource feed,
    Emitter<HomeState> emit, {
    required String sourceId,
    required int pageKey,
  }) async {
    final generation = _generationOf(HomeFilterKind.videoFeed, feed.id).begin();
    final result = await feed.fetchFeed(pageKey: pageKey);
    if (emit.isDone ||
        _source.id != sourceId ||
        !_generationOf(
          HomeFilterKind.videoFeed,
          feed.id,
        ).isCurrent(generation)) {
      return;
    }
    final merged = _mergeSectionPage(
      sections: state.videoSections,
      feedId: feed.id,
      result: result,
      pageKey: pageKey,
      titleOf: (video) => video.title,
    );
    if (merged == null) return;
    await _emitMergedAndContinue(
      merged: merged,
      emit: emit,
      replace: _replaceVideoSection,
      pageKey: pageKey,
      fetchNext: (nextPageKey) =>
          _fetchVideoPage(feed, emit, sourceId: sourceId, pageKey: nextPageKey),
    );
  }

  Future<void> _fetchLivePage(
    LiveRoomFeedRemoteDataSource feed,
    Emitter<HomeState> emit, {
    required String sourceId,
    required int pageKey,
  }) async {
    final generation = _generationOf(HomeFilterKind.liveFeed, feed.id).begin();
    final result = await feed.fetchFeed(pageKey: pageKey);
    if (emit.isDone ||
        _source.id != sourceId ||
        !_generationOf(
          HomeFilterKind.liveFeed,
          feed.id,
        ).isCurrent(generation)) {
      return;
    }
    final merged = _mergeSectionPage(
      sections: state.liveSections,
      feedId: feed.id,
      result: result,
      pageKey: pageKey,
      titleOf: (room) => room.title,
    );
    if (merged == null) return;
    await _emitMergedAndContinue(
      merged: merged,
      emit: emit,
      replace: _replaceLiveSection,
      pageKey: pageKey,
      fetchNext: (nextPageKey) =>
          _fetchLivePage(feed, emit, sourceId: sourceId, pageKey: nextPageKey),
    );
  }

  /// Merges one source page into the matching section, or null when the
  /// section disappeared while the request was in flight.
  FeedSectionState<T>? _mergeSectionPage<T>({
    required List<FeedSectionState<T>> sections,
    required String feedId,
    required Result<Page<T>, Exception> result,
    required int pageKey,
    required String? Function(T) titleOf,
  }) {
    final current = sections
        .where((section) => section.id == feedId)
        .firstOrNull;
    if (current == null) return null;
    return _merge(
      current,
      result,
      pageKey: pageKey,
      rules: state.contentFilterRules,
      titleOf: titleOf,
    );
  }

  /// Emits the merged page and, when this page has no visible items but more
  /// source pages exist under the per-operation bound, continues from the raw
  /// page cursor automatically.
  Future<void> _emitMergedAndContinue<T>({
    required FeedSectionState<T> merged,
    required Emitter<HomeState> emit,
    required HomeState Function(FeedSectionState<T>) replace,
    required int pageKey,
    required Future<void> Function(int pageKey) fetchNext,
  }) async {
    emit(replace(merged));
    if (emit.isDone || merged.status != FeedStatus.success) return;
    if (!shouldAutoContinueEmptyVisiblePage(
      hasVisibleItems: merged.hasVisibleItems,
      hasNextPage: merged.hasMore,
      consecutiveEmptyVisiblePages: merged.consecutiveEmptyVisiblePages,
    )) {
      return;
    }
    emit(
      replace(
        merged.copyWith(status: FeedStatus.loadingMore, clearError: true),
      ),
    );
    await fetchNext(pageKey + 1);
  }

  FeedSectionState<T> _merge<T>(
    FeedSectionState<T> section,
    Result<Page<T>, Exception> result, {
    required int pageKey,
    required ContentFilterRules rules,
    required String? Function(T) titleOf,
  }) {
    return switch (result) {
      Success(:final success) => () {
        final rawItems = pageKey <= 1
            ? success.data
            : [...section.allItems, ...success.data];
        final pageVisibleEmpty = rules.filter(success.data, titleOf).isEmpty;
        final consecutive = pageVisibleEmpty
            ? (pageKey <= 1 ? 1 : section.consecutiveEmptyVisiblePages + 1)
            : 0;
        return section.copyWith(
          status: FeedStatus.success,
          items: rules.filter(rawItems, titleOf),
          rawItems: rawItems,
          consecutiveEmptyVisiblePages: consecutive,
          pageKey: pageKey,
          hasMore: hasNextSourcePage(
            pageKey: pageKey,
            totalPages: success.totalPages,
          ),
          clearError: true,
        );
      }(),
      Error(:final error) => () {
        _log.warning('Failed to load feed ${section.id}', error);
        if (error is PaginationChainBrokenFailure && pageKey > 1) {
          // 续页令牌已不可达：同一页重试永远不会成功，所以结束这条链而不是
          // 落到可重试的 failure 状态。已加载条目保留，刷新（重取首屏）会
          // 重建链。
          return section.copyWith(
            status: FeedStatus.success,
            hasMore: false,
            clearError: true,
          );
        }
        return section.copyWith(status: FeedStatus.failure, error: error);
      }(),
    };
  }

  @override
  Future<void> close() async {
    await _configSubscription?.cancel();
    await _filterSubscription?.cancel();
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
