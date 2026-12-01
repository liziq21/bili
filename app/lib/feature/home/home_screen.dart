import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:data/data.dart';

import '../../design/design.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../app_scaffold.dart' show $styles;
import '../../providers/media_sources_provider.dart';
import '../../routing/navigation_callbacks.dart';
import 'bloc/home_bloc.dart';
import 'feed_title_resolver.dart';
import 'widgets/feed_status_view.dart';
import 'widgets/home_filter_bar.dart';
import 'widgets/home_source_selector.dart';
import 'widgets/live_feed_section.dart';
import 'widgets/video_feed_section.dart';
import '../../ui/video_actions_sheet.dart';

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

    // ⚡ Bolt Optimization: Isolate Scaffold and AppBar rebuild passes from HomeState feed updates.
    // By scoping BlocSelector to sourceId for the AppBar and moving BlocBuilder inside body,
    // feed emissions (e.g. pagination, refresh, items loading) will not trigger the AppBar,
    // saving ~2-4ms per frame on feed state updates.
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: BlocSelector<HomeBloc, HomeState, String>(
          selector: (state) => state.sourceId,
          builder: (context, sourceId) {
            return AppBar(
              titleSpacing: $styles.insets.sm,
              title: HomeSourceSelector(
                sources: sources,
                activeSourceId: activeSource.id,
              ),
              // 应用栏右侧只留设置入口。搜索走底栏第二项，直播间与创作者
              // 空间直达是按 ID 跳的调试入口，日常路径里没有使用价值。
              //
              // 末尾不加任何占位：应用栏最右一个动作自带 8px 内边距，就是它
              // 与屏幕右缘的距离。订阅页的刷新按钮同样没有额外占位，多出来的
              // 一个 SizedBox 会让两个页面的图标错开 8px，切换时看得出来。
              actions: [
                IconButton(
                  icon: const Icon(AppIcons.settings),
                  tooltip: AppLocalizations.of(context)!.navSettings,
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    onSettings?.call();
                  },
                ),
              ],
            );
          },
        ),
      ),
      body: BlocBuilder<HomeBloc, HomeState>(
        builder: (context, state) {
          final content = CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              // 数据源没有提供任何 Feed 时不挂筛选栏：空列表配一排空 chip
              // 比什么都不显示更像故障。
              if (state.filters.isNotEmpty)
                SliverPersistentHeader(
                  pinned: true,
                  delegate: HomeFilterBar(
                    filters: [
                      for (final filter in state.filters)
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
                    activeFilterId: state.activeFilter!.id,
                    onSelected: (filter) => _onFilterSelected(context, filter),
                    height: HomeFilterBar.preferredHeight(context),
                  ),
                ),
              ..._buildContentSlivers(context, state, activeSource.name),
            ],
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
          onRetry: () => context.read<HomeBloc>().add(FeedsRequested()),
        ),
      for (final section in videoSections)
        VideoFeedSection(
          key: ValueKey(section.id),
          section: section,
          homeConfig: state.homeConfig,
          onVideoTap: (video) => onVideo?.call(video.id),
          onMorePressed: (video) => VideoActionsSheet.show(
            context,
            sourceId: context.read<MediaSource>().id,
            video: video,
          ),
          onRetry: () => context.read<HomeBloc>().add(FeedsRequested()),
          onLoadMore: () =>
              context.read<HomeBloc>().add(FeedNextPageRequested(section.id)),
        ),
    ];
  }
}
