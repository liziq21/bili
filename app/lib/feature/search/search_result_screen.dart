import 'dart:async';

import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/repository/local_library_repository.dart';
import '../../data/model/recent_search_query.dart';
import '../../data/repository/recent_search_query/recent_search_query_repository.dart';
import '../../data/repository/user_data/user_data_repository.dart';
import '../../database/app_database.dart';
import '../../datastore/preferences_data_source.dart';
import '../../design/design.dart';
import '../../domain/media_source_selection.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import '../../providers/media_sources_provider.dart';
import '../../routing/navigation_callbacks.dart';
import '../../ui/live_room_card.dart';
import '../../ui/media_source_save_feedback.dart';
import '../../ui/media_source_selector.dart';
import '../../ui/search/creator_profile_item.dart';
import '../../ui/video_actions_sheet.dart';
import '../../ui/video_card.dart';
import 'app_search_anchor.dart';
import 'bloc/search_bloc.dart';
import 'bloc/search_result_bloc.dart';
import 'common_widgets/active_filter_chips.dart';
import 'common_widgets/filter_bar.dart';
import 'common_widgets/sort_bar.dart';
import 'search_filter_preferences.dart';
import 'search_result.dart';
import 'search_result_type.dart';

class const SearchResultScreen({
  super.key,
  required final String query,
  final VoidCallback? onBackClick,
  final String? source,
  final VideoNavCallback? onVideo,
  final SpaceNavCallback? onSpace,
  final LiveNavCallback? onLive,

  /// 在结果页再次提交关键词或换源后替换当前结果页。
  ///
  /// 由路由层注入；为空时页面不自行导航。
  final ReplaceSearchResultCallback? onReplaceSearch,
}) extends StatefulWidget {
  @override
  State<SearchResultScreen> createState() => _SearchResultScreenState();
}

class _SearchResultScreenState() extends State<SearchResultScreen> {
  final _log = Logger('SearchResultScreen');
  PreferencesDataSource? _preferences;
  bool _restored = false;
  LocalLibraryRepository? _localLibrary;
  String? _sourceId;
  StreamSubscription<List<LocalSubscriptionEntity>>? _subscription;
  Set<String> _subscribedCreatorIds = const {};
  bool _subscriptionsLoaded = false;

  @override
  void initState() {
    super.initState();
    _recordRecentSearch();
    unawaited(_restoreOptions());
    _watchSubscriptions();
  }

  /// 最近搜索的写入挂在结果页挂载上，而不是某个具体入口：搜索 tab、结果页
  /// 顶部搜索框、建议项、历史项与深链最终都落到这里，漏接一处就不会丢记录。
  void _recordRecentSearch() {
    final query = widget.query.trim();
    if (query.isEmpty) return;
    final repository = context.read<RecentSearchQueryRepository?>();
    if (repository == null) return;
    // 不 await：记录历史不该等写库。写失败也不能变成未处理的异步错误。
    unawaited(
      repository.insertOrReplaceRecentSearch(query).onError((error, _) {
        // 历史只是辅助信息，记不上不该影响本次搜索。
      }),
    );
  }

  void _watchSubscriptions() {
    final repository = context.read<LocalLibraryRepository?>();
    final sourceId = widget.source;
    if (repository == null || sourceId == null) return;

    _localLibrary = repository;
    _sourceId = sourceId;
    _subscription = repository.watchSubscriptions().listen((subscriptions) {
      if (!mounted) return;
      setState(() {
        _subscriptionsLoaded = true;
        _subscribedCreatorIds = {
          for (final subscription in subscriptions)
            if (subscription.sourceId == sourceId) subscription.originalId,
        };
      });
    });
  }

  Future<void> _toggleSubscription(CreatorProfile creator) async {
    final repository = _localLibrary;
    final sourceId = _sourceId;
    if (repository == null || sourceId == null) return;

    try {
      await repository.setSubscription(
        sourceId: sourceId,
        creator: creator,
        subscribed: !_subscribedCreatorIds.contains(creator.id),
      );
    } on Exception catch (error, stackTrace) {
      _log.warning('Failed to toggle subscription', error, stackTrace);
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n?.operationFailedRetry ?? 'Operation failed'),
        ),
      );
    }
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  Future<void> _restoreOptions() async {
    try {
      _preferences = context.read<PreferencesDataSource>();
    } on Object catch (_) {
      // 测试或独立使用时没有偏好设置 provider，按默认筛选渲染即可。
    }

    final bloc = context.read<SearchResultBloc<VideoModel>?>();
    if (bloc != null) {
      final selection = await SearchFilterPreferences.load(
        preferences: _preferences,
        sourceId: widget.source,
        defaults: bloc.defaultFilters,
        sortOptions: bloc.defaultSortOptions,
      );
      if (selection !=
          SearchFilterSelection(
            filters: bloc.state.filters,
            sortOption: bloc.state.currentSort,
          )) {
        bloc.add(
          ApplySearchOptions(
            filters: selection.filters,
            sortOption: selection.sortOption,
          ),
        );
      }
    }

    if (mounted) setState(() => _restored = true);
  }

  Future<void> _applyVideoOptions(
    List<FilterGroup> filters,
    SortOption? sortOption,
  ) async {
    final bloc = context.read<SearchResultBloc<VideoModel>?>();
    bloc?.add(ApplySearchOptions(filters: filters, sortOption: sortOption));
    await SearchFilterPreferences.save(
      preferences: _preferences,
      sourceId: widget.source,
      filters: filters,
      sortOption: sortOption,
    );
  }

  Future<void> _changeSource(String sourceId) async {
    // 换源会重建结果页，先取好 messenger 与文案；失败提示由本页负责。
    final messenger = ScaffoldMessenger.maybeOf(context);
    final failureMessage = AppLocalizations.of(context)!.operationFailedRetry;
    final result = await persistMediaSourceSelection(
      repository: context.read<UserDataRepository?>(),
      sourceId: sourceId,
    );
    if (result != MediaSourceSelectionResult.saved) {
      if (messenger != null && messenger.mounted) {
        showMediaSourceSaveFailure(messenger, failureMessage);
      }
      return;
    }
    if (!mounted) return;
    widget.onReplaceSearch?.call(widget.query, source: sourceId);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final backTooltip = l10n?.back ?? 'Back';
    final sources =
        context.read<MediaSourceCatalog?>()?.definitions ?? const [];
    final activeSourceId = widget.source;
    final recentRepository = context.read<RecentSearchQueryRepository?>();
    final recentQueries = context.select<SearchBloc?, List<RecentSearchQuery>>(
      (bloc) => bloc?.state.recentSearchQueries ?? const [],
    );

    void deleteRecentSearch(String query) {
      if (recentRepository == null) return;
      unawaited(
        recentRepository.deleteRecentSearchQuery(query).onError((error, _) {
          // 历史只是辅助信息，删除失败不打断当前结果页。
        }),
      );
    }

    void clearRecentSearches() {
      if (recentRepository == null) return;
      unawaited(
        recentRepository.clearRecentSearchQueries().onError((error, _) {
          // 同上。
        }),
      );
    }

    final tabs = <Tab>[];
    final views = <Widget>[];
    if (context.read<SearchResultBloc<VideoModel>?>() != null) {
      tabs.add(Tab(text: SearchResultType.video.label(l10n)));
      views.add(_videoResultView(context));
    }
    if (context.read<SearchResultBloc<CreatorProfile>?>() != null) {
      tabs.add(Tab(text: SearchResultType.channel.label(l10n)));
      views.add(_creatorProfileResultView(context));
    }
    if (context.read<SearchResultBloc<LiveRoomModel>?>() != null) {
      tabs.add(Tab(text: SearchResultType.live.label(l10n)));
      views.add(_liveRoomResultView(context));
    }

    // 标题区高度预算必须和搜索栏 + 上下内边距一致：默认 toolbarHeight 56
    // 减去 16 只剩 40，而 SearchBar 的最小高度是 56，二者会互相挤压。
    const searchBarHeight = 56.0;
    const titleVerticalPadding = 8.0;

    return DefaultTabController(
      length: tabs.isEmpty ? 1 : tabs.length,
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: searchBarHeight + titleVerticalPadding * 2,
          titleSpacing: 8.0,
          title: Padding(
            padding: const EdgeInsets.symmetric(vertical: titleVerticalPadding),
            child: AppSearchAnchor(
              initialQuery: widget.query,
              recentSearchQuery: recentQueries,
              onDeleteRecentSearch: recentRepository == null
                  ? null
                  : deleteRecentSearch,
              onClearRecentSearch: recentRepository == null
                  ? null
                  : clearRecentSearches,
              // 默认 SearchBar 最大宽度 800：1280 宽窗口里搜索框与右侧筛选
              // 图标之间会空出近 400px。这里放开上限让搜索框铺满标题区。
              barConstraints: const BoxConstraints(
                minHeight: searchBarHeight,
                maxWidth: double.infinity,
              ),
              onSearch: (newQuery) {
                if (newQuery.isEmpty || newQuery == widget.query) return;
                // 替换当前结果页而不是再压一层：否则「返回」先落到上一个查询
                // 词的结果页，要按两次才回到 Search tab（#806）。
                widget.onReplaceSearch?.call(newQuery, source: widget.source);
              },
            ),
          ),
          actionsPadding: $styles.appBarActionPadding,
          actions: [
            // 结果页固定了一个来源；换源后按同一个关键词重新请求，并替换当前
            // 路由，避免返回时回到旧来源的结果页。
            if (sources.length > 1 && activeSourceId != null)
              MediaSourceSelector(
                sources: sources,
                activeSourceId: activeSourceId,
                onSourceChanged: (sourceId) =>
                    unawaited(_changeSource(sourceId)),
              ),
          ],
          bottom: tabs.isEmpty
              ? null
              : TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  // 与结果网格的 8px 内容内边距对齐；默认 AppBar 底部的 16
                  // 会让标签比卡片向右偏 8px。
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tabs: tabs,
                  onTap: (_) => HapticFeedback.selectionClick(),
                ),
          leading: widget.onBackClick != null
              ? IconButton(
                  icon: const Icon(AppIcons.back),
                  tooltip: backTooltip,
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    widget.onBackClick?.call();
                  },
                )
              : null,
        ),
        body: !_restored
            ? Center(
                child: CircularProgressIndicator(
                  color: $styles.colors.accentFill,
                ),
              )
            : Padding(
                padding: const EdgeInsets.all(8.0),
                child: tabs.isEmpty
                    ? const SizedBox.shrink()
                    : TabBarView(children: views),
              ),
      ),
    );
  }

  Widget _buildVideoItem(
    BuildContext context,
    VideoModel videoInfoBase,
    int index,
    double itemWidth,
  ) {
    final sourceId = _sourceId;
    return VideoCard(
      compact: itemWidth < VideoCard.feedCompactWidth,
      videoInfoBase: videoInfoBase,
      onTap: () => widget.onVideo?.call(videoInfoBase.id),
      onMorePressed: sourceId == null
          ? null
          : () {
              final repository = context.read<LocalLibraryRepository>();
              VideoActionsSheet.show(
                context,
                video: videoInfoBase,
                watchSaved: () =>
                    repository.watchInWatchLater(sourceId, videoInfoBase.id),
                onSetSaved: (saved) => repository.setWatchLater(
                  sourceId: sourceId,
                  video: videoInfoBase,
                  saved: saved,
                ),
              );
            },
    );
  }

  Widget _buildCreatorProfileItem(
    BuildContext context,
    CreatorProfile creatorProfile,
    int index,
    double itemWidth,
  ) => CreatorProfileItem(
    creatorProfile: creatorProfile,
    availableWidth: itemWidth,
    sourceId: _sourceId,
    onTap: () => widget.onSpace?.call(creatorProfile.id),
    isSubscribed: _subscriptionsLoaded
        ? _subscribedCreatorIds.contains(creatorProfile.id)
        : null,
    onToggleSubscribe: _localLibrary == null
        ? null
        : () => unawaited(_toggleSubscription(creatorProfile)),
  );

  Widget _buildLiveRoomItem(
    BuildContext context,
    LiveRoomModel liveRoom,
    int index,
  ) => LiveRoomCard(
    liveRoom: liveRoom,
    onTap: widget.onLive == null
        ? null
        : () => widget.onLive!('${liveRoom.id}'),
  );

  /// 冷却按「来源 + 结果端点」分组：限流是上游的，切 tab 往返不能重置。
  String _resultScope(SearchResultType type) =>
      '${widget.source ?? ''}.${type.name}';

  Widget _videoResultView(BuildContext context) {
    final bloc = context.read<SearchResultBloc<VideoModel>>();
    return BlocBuilder<
      SearchResultBloc<VideoModel>,
      SearchResultState<VideoModel>
    >(
      builder: (context, state) => _ResultBody(
        toolbar: _toolbar(context, bloc, state),
        child: SearchResult<VideoModel>(
          scope: _resultScope(SearchResultType.video),
          maxCrossAxisExtent: 240.0,
          maxColumns: 5,
          gridSpacing: 0,
          itemExtentBuilder: (context, itemWidth) =>
              videoCardExtent(context, itemWidth),
          itemBuilderWithWidth: _buildVideoItem,
        ),
      ),
    );
  }

  Widget _toolbar(
    BuildContext context,
    SearchResultBloc<VideoModel> bloc,
    SearchResultState<VideoModel> state,
  ) {
    if (state.filters.isEmpty && state.sortOption.isEmpty) {
      return const SizedBox.shrink();
    }
    // The shared label widgets are source-agnostic; the result page owns the
    // source scope. A missing source renders the neutral labels.
    final sourceId = widget.source ?? '';
    return Padding(
      // 网格已经在 body 上有 8px 内边距，这里不再叠加，否则排序/筛选
      // 会比卡片多缩进 8px。
      padding: EdgeInsets.zero,
      child: Row(
        children: [
          if (state.sortOption.isNotEmpty) ...[
            SortBar(
              sourceId: sourceId,
              sortOptions: state.sortOption,
              current: state.currentSort,
              // 用 bloc 当前状态而不是本次 build 捕获的值：连改排序与筛选时，
              // 未变化的维度要取用户刚选的值，不能回退到旧状态。
              onChanged: (sort) => unawaited(
                _applyVideoOptions(
                  bloc.state.filters,
                  sort ?? bloc.state.currentSort,
                ),
              ),
            ),
            SizedBox(width: $styles.insets.xs),
          ],
          // 已应用的筛选以可移除 chip 的形式留在头部：横向滚动而不是换行，
          // 窄窗口下多个筛选也不会把排序下拉与漏斗图标挤走。
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ActiveFilterChips(
                sourceId: sourceId,
                filters: state.filters,
                defaults: bloc.defaultFilters,
                onChanged: (filters) => unawaited(
                  _applyVideoOptions(filters, bloc.state.currentSort),
                ),
              ),
            ),
          ),
          if (state.filters.isNotEmpty)
            FilterBar(
              sourceId: sourceId,
              filters: state.filters,
              defaults: bloc.defaultFilters,
              onChanged: (filters) => unawaited(
                _applyVideoOptions(filters, bloc.state.currentSort),
              ),
            ),
        ],
      ),
    );
  }

  Widget _creatorProfileResultView(BuildContext context) {
    final bloc = context.read<SearchResultBloc<CreatorProfile>?>();
    if (bloc == null) return const SizedBox.shrink();
    return SearchResult<CreatorProfile>(
      scope: _resultScope(SearchResultType.channel),
      maxCrossAxisExtent: 400.0,
      itemExtentBuilder: CreatorProfileItem.extent,
      itemBuilderWithWidth: _buildCreatorProfileItem,
    );
  }

  Widget _liveRoomResultView(BuildContext context) {
    final bloc = context.read<SearchResultBloc<LiveRoomModel>?>();
    if (bloc == null) return const SizedBox.shrink();
    return SearchResult<LiveRoomModel>(
      scope: _resultScope(SearchResultType.live),
      maxCrossAxisExtent: 280.0,
      maxColumns: 4,
      itemExtentBuilder: LiveRoomCard.extent,
      itemBuilder: _buildLiveRoomItem,
    );
  }
}

class const _ResultBody({
  required final Widget toolbar,
  required final Widget child,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Column(
    children: [
      toolbar,
      Expanded(child: child),
    ],
  );
}
