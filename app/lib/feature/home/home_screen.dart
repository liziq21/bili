import 'package:data/data.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_scaffold.dart' show $styles;
import '../../data/repository/local_library_repository.dart';
import '../../design/design.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../l10n/source_name_resolver.dart';
import '../../providers/media_sources_provider.dart';
import '../../routing/navigation_callbacks.dart';
import '../../ui/media_source_selector.dart';
import '../../ui/video_actions_sheet.dart';
import 'bloc/home_bloc.dart';
import 'feed_title_resolver.dart';
import '../../ui/common/feed_status_view.dart';
import 'widgets/home_filter_tabs.dart';
import 'widgets/live_feed_section.dart';
import 'widgets/video_feed_section.dart';

class const HomeScreen({
  super.key,
  final LiveNavCallback? onLive,
  final VideoNavCallback? onVideo,
  final VoidCallback? onSettings,
  final FeedTitleResolver feedTitleResolver = fallbackFeedTitleResolver,
  final VoidCallback? onDiscoverySettings,
}) extends StatelessWidget {
  void _onFilterSelected(BuildContext context, HomeFilter filter) {
    context.read<HomeBloc>().add(FilterSelected(filter.id));
  }

  /// Feed 标签的展示文案：数据层标题只是回退，显示文案跟随当前 locale。
  String _feedTitle(
    BuildContext context,
    String sourceId,
    String feedId,
    String fallback,
  ) => feedTitleResolver.resolve(
    context,
    sourceId: sourceId,
    feedId: feedId,
    fallback: fallback,
  );

  Future<void> _onRefresh(BuildContext context) async {
    final bloc = context.read<HomeBloc>()..add(FeedsRequested(refresh: true));
    try {
      await bloc.stream.firstWhere((state) => !state.isRefreshing);
    } on StateError {
      // The bloc can close while this route is being disposed.
    }
  }

  @override
  Widget build(BuildContext context) {
    final sources = context.mediaSourceDefinitions;
    final activeSource = context.read<MediaSource>();
    final definition = context.read<MediaSourceCatalog?>()?.find(
      activeSource.id,
    );
    final sourceName =
        (context.read<SourceNameResolver?>() ?? fallbackSourceNameResolver)
            .sourceName(
              context,
              activeSource.id,
              fallback: definition?.fallbackName ?? activeSource.id,
            );

    return Scaffold(
      // 直接给 Scaffold 一个真 `AppBar`，不再用 `PreferredSize` 包一层：
      // 自造的 preferredSize 只报了 `kToolbarHeight`，漏掉状态栏高度，
      // `Scaffold.appBarMaxHeight` 因此在 Android 上比真实高度矮一截。
      appBar: AppBar(
        titleSpacing: $styles.insets.sm,
        // tab 是导航，放进顶栏后列表不再为它留一整行常驻高度。只有 tab 集合
        // 与选中项变化才重建这一行：Feed 分页与刷新照旧不牵动顶栏。
        title: BlocSelector<HomeBloc, HomeState, _HomeTabs>(
          selector: _HomeTabs.fromState,
          builder: (context, tabs) => tabs.filters.isEmpty
              ? const SizedBox.shrink()
              : HomeFilterTabs(
                  filters: [
                    for (final filter in tabs.filters)
                      HomeFilter(
                        id: filter.id,
                        rawId: filter.rawId,
                        label: _feedTitle(
                          context,
                          activeSource.id,
                          filter.rawId,
                          filter.label,
                        ),
                        kind: filter.kind,
                        configId: filter.configId,
                      ),
                  ],
                  activeFilterId: tabs.activeFilterId,
                  onSelected: (filter) => _onFilterSelected(context, filter),
                ),
        ),
        // 应用栏右侧：数据源切换紧挨设置入口。搜索走底栏第二项，直播间与
        // 创作者空间直达是按 ID 跳的调试入口，日常路径里没有使用价值。
        actionsPadding: $styles.appBarActionPadding,
        actions: [
          MediaSourceSelector(
            sources: sources,
            activeSourceId: activeSource.id,
            onSourceChanged: (sourceId) =>
                context.read<HomeBloc>().add(ServiceSourceChanged(sourceId)),
          ),
          IconButton(
            icon: const Icon(AppIcons.settings),
            tooltip: AppLocalizations.of(context)!.navSettings,
            onPressed: () {
              HapticFeedback.lightImpact();
              onSettings?.call();
            },
          ),
        ],
      ),
      body: BlocBuilder<HomeBloc, HomeState>(
        builder: (context, state) {
          final content = CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: _buildContentSlivers(context, state, sourceName),
          );
          // 空态没有可刷新的内容：下拉只会转一圈，什么也不会变。
          if (state.activeFilter == null) return content;
          return RefreshIndicator(
            onRefresh: () => _onRefresh(context),
            child: content,
          );
        },
      ),
    );
  }

  /// 结构性空态：该来源没有首页 Feed，重试不会让内容出现。
  ///
  /// 这个分支只表达「这个数据源不提供首页推荐」，不是一次可以重试的失败；
  /// 挂重试按钮会给出一个点了没有任何反应的死控件。切换来源的入口在顶栏。
  Widget _noHomeFeed(BuildContext context, String sourceName) {
    final l10n = AppLocalizations.of(context)!;
    return SliverFillRemaining(
      hasScrollBody: false,
      child: FeedStatusView(
        icon: AppIcons.inbox,
        message: l10n.sourceNoRecommendations(sourceName),
        description: l10n.sourceNoHomeFeed,
      ),
    );
  }

  /// 来源有 Feed，但配置里把标签页全隐藏了：同样没有可重试的东西，
  /// 要改的是「设置 → 发现」，所以文案指过去并给一个直达按钮。
  Widget _noVisibleTabs(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final openDiscoverySettings = onDiscoverySettings;
    return SliverFillRemaining(
      hasScrollBody: false,
      child: FeedStatusView(
        icon: AppIcons.inbox,
        message: l10n.homeAllTabsHidden,
        description: l10n.homeAllTabsHiddenHint,
        action: openDiscoverySettings == null
            ? null
            : FilledButton.tonalIcon(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  openDiscoverySettings();
                },
                icon: const Icon(AppIcons.settings),
                label: Text(l10n.homeAllTabsHiddenAction),
              ),
      ),
    );
  }

  List<Widget> _buildContentSlivers(
    BuildContext context,
    HomeState state,
    String sourceName,
  ) {
    if (state.videoSections.isEmpty && state.liveSections.isEmpty) {
      return [_noHomeFeed(context, sourceName)];
    }

    final filter = state.activeFilter;
    if (filter == null) return [_noVisibleTabs(context)];

    final liveSections = [
      for (final section in state.visibleLiveSections)
        section.copyWith(
          title: _feedTitle(context, state.sourceId, section.id, section.title),
        ),
    ];
    final videoSections = [
      for (final section in state.visibleVideoSections)
        section.copyWith(
          title: _feedTitle(context, state.sourceId, section.id, section.title),
        ),
    ];

    // 选中项没有对应区块（配置刚变、区块还没回来）时也按空态处理。
    if (liveSections.isEmpty && videoSections.isEmpty) {
      return [_noVisibleTabs(context)];
    }

    return [
      for (final section in liveSections)
        // key 按区块：切换筛选项时换的是另一个 Feed，重试冷却要跟着换，
        // 不能沿用上一个 Feed 的倒计时。
        LiveFeedSection(
          key: ValueKey(section.id),
          section: section,
          // 直播是页面唯一内容时排成纵向网格：单行横向列表下面会留下一整屏
          // 空白，得横向滑动才看得到更多。和视频区块同时出现时仍是横向一条，
          // 不然一屏里两种网格会互相争高度。
          gridColumns: videoSections.isEmpty
              ? state.homeConfig.gridColumnsFor(
                  portrait:
                      MediaQuery.orientationOf(context) == Orientation.portrait,
                )
              : null,
          onLiveTap: (liveRoom) => onLive?.call('${liveRoom.id}'),
          onRetry: () => context.read<HomeBloc>().add(
            FeedsRequested(
              retry: state.retryFilterFor(HomeFilterKind.liveFeed, section.id),
            ),
          ),
          onLoadMore: () =>
              context.read<HomeBloc>().add(FeedNextPageRequested(section.id)),
        ),
      for (final section in videoSections)
        VideoFeedSection(
          key: ValueKey(section.id),
          section: section,
          homeConfig: state.homeConfig,
          onVideoTap: (video) => onVideo?.call(video.id),
          onMorePressed: (video) {
            final repository = context.read<LocalLibraryRepository>();
            final sourceId = context.read<MediaSource>().id;
            VideoActionsSheet.show(
              context,
              video: video,
              watchSaved: () =>
                  repository.watchInWatchLater(sourceId, video.id),
              onSetSaved: (saved) => repository.setWatchLater(
                sourceId: sourceId,
                video: video,
                saved: saved,
              ),
            );
          },
          onRetry: () => context.read<HomeBloc>().add(
            FeedsRequested(
              retry: state.retryFilterFor(HomeFilterKind.videoFeed, section.id),
            ),
          ),
          onLoadMore: () =>
              context.read<HomeBloc>().add(FeedNextPageRequested(section.id)),
        ),
    ];
  }
}

/// 顶栏 tab 行的渲染数据：tab 集合与选中项，标签保持数据层原样。
///
/// 单独取值是为了让 [BlocSelector] 只在「tab 集合或选中项变了」时重建顶栏；
/// 直接选 `HomeState` 会让翻页、刷新、加载更多每次都重建整行。标签的本地化
/// 留在 builder 里做，否则换语言时 `HomeState` 没有新事件，顶栏会停在旧文案。
@immutable
final class const _HomeTabs({
  required final List<HomeFilter> filters,
  required final String activeFilterId,
}) extends Equatable {
  factory fromState(HomeState state) {
    final active = state.activeFilter;
    if (active == null) {
      return const _HomeTabs(filters: [], activeFilterId: '');
    }
    return _HomeTabs(filters: state.filters, activeFilterId: active.id);
  }

  @override
  List<Object?> get props => [filters, activeFilterId];
}
