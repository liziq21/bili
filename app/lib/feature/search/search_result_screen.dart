import 'dart:async';

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/repository/local_library_repository.dart';
import '../../data/repository/recent_search_query/recent_search_query_repository.dart';
import '../../database/app_database.dart';
import '../../datastore/preferences_data_source.dart';
import '../../design/design.dart';
import '../live/widgets/live_cover_badges.dart';
import '../../l10n/compact_count.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import '../../routing/navigation_callbacks.dart';
import '../../routing/router.dart';
import '../../ui/search/creator_profile_item.dart';
import '../../ui/video_actions_sheet.dart';
import '../../ui/video_card.dart';
import 'app_search_anchor.dart';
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final backTooltip = l10n?.back ?? 'Back';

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

    return DefaultTabController(
      length: tabs.isEmpty ? 1 : tabs.length,
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 8.0,
          title: Padding(
            padding: const EdgeInsets.fromLTRB(0.0, 8.0, 0.0, 8.0),
            child: AppSearchAnchor(
              initialQuery: widget.query,
              // 默认 SearchBar 最大宽度 800：1280 宽窗口里搜索框与右侧筛选
              // 图标之间会空出近 400px。这里放开上限让搜索框铺满标题区。
              barConstraints: const BoxConstraints(
                minHeight: 56.0,
                maxWidth: double.infinity,
              ),
              onSearch: (newQuery) {
                if (newQuery.isEmpty || newQuery == widget.query) return;
                // 替换当前结果页而不是再压一层：否则「返回」先落到上一个查询
                // 词的结果页，要按两次才回到 Search tab（#806）。
                context.replaceSearchResult(newQuery, source: widget.source);
              },
            ),
          ),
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
  ) {
    final sourceId = _sourceId;
    return VideoCard(
      videoInfoBase: videoInfoBase,
      onTap: () => widget.onVideo?.call(videoInfoBase.id),
      onMorePressed: sourceId == null
          ? null
          : () => VideoActionsSheet.show(
              context,
              sourceId: sourceId,
              video: videoInfoBase,
            ),
    );
  }

  Widget _buildCreatorProfileItem(
    BuildContext context,
    CreatorProfile creatorProfile,
    int index,
  ) => CreatorProfileItem(
    creatorProfile: creatorProfile,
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
  ) => _LiveRoomResultCard(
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
          itemExtentBuilder: videoCardExtent,
          itemBuilder: _buildVideoItem,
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
    return Padding(
      // 网格已经在 body 上有 8px 内边距，这里不再叠加，否则排序/筛选
      // 会比卡片多缩进 8px。
      padding: EdgeInsets.zero,
      child: Row(
        children: [
          if (state.sortOption.isNotEmpty) ...[
            SortBar(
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
      itemAspectRatio: 3.5,
      itemBuilder: _buildCreatorProfileItem,
    );
  }

  Widget _liveRoomResultView(BuildContext context) {
    final bloc = context.read<SearchResultBloc<LiveRoomModel>?>();
    if (bloc == null) return const SizedBox.shrink();
    return SearchResult<LiveRoomModel>(
      scope: _resultScope(SearchResultType.live),
      maxCrossAxisExtent: 280.0,
      maxColumns: 4,
      itemAspectRatio: 0.9,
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

class const _LiveRoomResultCard({
  required final LiveRoomModel liveRoom,
  final VoidCallback? onTap,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final streamerName =
        liveRoom.creatorProfileName ?? (l10n?.unknownStreamer ?? 'Unknown');
    final viewerCount = liveRoom.viewerCount;
    // 直播状态与观看人数必须进语义标签：角标是 ExcludeSemantics 的画布产物，
    // 读屏用户否则只会听到标题与主播名（#902 / LIZ-300）。
    final semanticLabel = <String?>[
      if (liveRoom.isLive) l10n?.liveNow,
      liveRoom.title,
      l10n?.streamerLabel(streamerName),
      if (l10n != null && viewerCount != null)
        '${formatCompactCount(viewerCount, l10n)} ${l10n.liveViewers}',
    ].whereType<String>().join(l10n?.commaSeparator ?? ',');

    // `excludeSemantics: true` drops the InkWell's tap action, so the same
    // callback has to be declared on the Semantics node as well.
    final handleTap = onTap == null
        ? null
        : () {
            HapticFeedback.lightImpact();
            onTap!();
          };

    return Material(
      elevation: 1.0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular($styles.corners.md),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Tooltip(
        message: liveRoom.title,
        child: Semantics(
          button: onTap != null,
          label: semanticLabel,
          onTap: handleTap,
          excludeSemantics: true,
          child: InkWell(
            onTap: handleTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 缩略图吃掉单元格的剩余高度：网格单元宽度由列数决定，
                // 固定 16:9 会在宽卡片底部留下大片空白。
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      switch (liveRoom.thumbnailUrl) {
                        final String url when url.isNotEmpty =>
                          CachedNetworkImage(
                            imageUrl: url,
                            memCacheWidth: 320,
                            fit: BoxFit.cover,
                            errorBuilder: (context, url, error) => Container(
                              color: $styles.colors.surfaceContainerHighest,
                              child: Icon(
                                AppIcons.liveTv,
                                color: $styles.colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        _ => Container(
                          color: $styles.colors.surfaceContainerHighest,
                          child: Icon(
                            AppIcons.liveTv,
                            color: $styles.colors.onSurfaceVariant,
                          ),
                        ),
                      },
                      // 与首页直播卡片同一套角标：搜索结果此前只有封面和标题，
                      // 正在直播的房间与已结束的录像看起来完全一样。
                      if (liveRoom.isLive ||
                          (l10n != null && viewerCount != null))
                        Positioned(
                          left: $styles.insets.xs,
                          right: $styles.insets.xs,
                          top: $styles.insets.xs,
                          child: LiveCoverBadges(
                            isLive: liveRoom.isLive,
                            liveLabel: l10n?.liveNow ?? 'LIVE',
                            viewerCountLabel:
                                l10n != null && viewerCount != null
                                ? formatCompactCount(viewerCount, l10n)
                                : null,
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all($styles.insets.xs),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        liveRoom.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: $styles.text.bodySmallBold.copyWith(
                          color: $styles.colors.onSurfaceStrong,
                        ),
                      ),
                      SizedBox(height: $styles.insets.xxs),
                      Text(
                        streamerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: $styles.text.bodySmall.copyWith(
                          color: $styles.colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
