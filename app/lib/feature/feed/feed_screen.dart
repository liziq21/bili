import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../database/app_database.dart';
import '../../design/design.dart';
import '../../domain/feed_refresh_trigger.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../l10n/source_name_resolver.dart';
import '../../main.dart';
import '../../providers/media_sources_provider.dart';
import '../../routing/navigation_callbacks.dart';
import '../../ui/common/feed_status_view.dart';
import 'feed_cubit.dart';
import 'feed_entry_type.dart';
import 'widgets/feed_channel_header.dart';
import 'widgets/feed_entry_tile.dart';
import 'widgets/feed_refresh_status.dart';

/// 订阅动态页：已落库的订阅条目（视频、文章、图文）按「来源 + 频道」分组。
///
/// 条目按各自的内容类型展示与打开：视频进入应用内播放器，文章、图文与未知
/// 类型进入详情页（详情页负责展示摘要与原文链接并说明应用内能力边界），
/// 不会被当成视频。
///
/// 页面只读本地数据（[FeedCubit] 订阅两个 Drift 查询流），远端拉取由
/// [CrossSourceFeedLoader] 在进入页面、应用回到前台（受 5 分钟自动刷新冷却
/// 限制）、下拉刷新与应用栏刷新时逐来源完成，因此这里没有「加载更多」：条目
/// 不是分页来的，是增量落库来的。
///
/// 默认展示所有来源；应用栏的筛选只在页面内收窄时间线，不改变订阅关系，
/// 也不改变全局选中的来源。
class const FeedScreen({
  super.key,
  final SourceVideoNavCallback? onVideo,

  /// 打开非视频条目的详情页。为空时退回复制原文链接，点击不会落空。
  final ValueChanged<FeedEntryEntity>? onOpenEntry,
}) extends StatelessWidget {
  Future<void> _onRefresh(BuildContext context) =>
      context.read<FeedCubit>().refresh(trigger: FeedRefreshTrigger.manual);

  Future<void> _onEntryTap(BuildContext context, FeedEntryEntity entry) async {
    // 先标记已读再跳转：跳转会卸载页面，await 之后再取 messenger / cubit
    // 就晚了。标记失败不影响打开。
    final cubit = context.read<FeedCubit>();
    final messenger = ScaffoldMessenger.maybeOf(context);
    final copied = AppLocalizations.of(context)!.trackCopiedToClipboard;
    if (!entry.isRead) {
      unawaited(cubit.markEntryRead(entry));
    }
    // 只有视频有播放路径；文章、图文与未知类型进入详情页，不能把非视频 id
    // 当视频打开。
    if (FeedEntryKind.fromEntryType(entry.entryType).opensPlayer) {
      // 条目自带来源：统一时间线里它不一定等于全局选中的来源。
      onVideo?.call(entry.sourceId, entry.entryId);
      return;
    }

    final onOpenEntry = this.onOpenEntry;
    if (onOpenEntry != null) {
      onOpenEntry(entry);
      return;
    }

    // 没有详情页可推（例如只装配了播放回调的宿主）：与简介里的站外链接一致，
    // 复制链接交给用户，不在只读客户端里拉外部浏览器。写入失败时不提示成功。
    try {
      await Clipboard.setData(ClipboardData(text: entry.url));
    } on Object {
      return;
    }
    if (!context.mounted) return;
    messenger?.showSnackBar(
      SnackBar(content: Text(copied), duration: $styles.snackBarDuration),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final cubit = context.read<FeedCubit>();

    return _RefreshOnResume(
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: $styles.insets.sm,
          title: Text(l10n.feedTitle),
          actionsPadding: $styles.appBarActionPadding,
          actions: [
            // 筛选只收窄本页时间线，不改变全局选中的来源：统一 Feed 的
            // 来源切换不能复用「切换数据源」语义。
            BlocBuilder<FeedCubit, FeedState>(
              buildWhen: (previous, current) =>
                  previous.sourceFilter != current.sourceFilter ||
                  previous.availableSourceIds != current.availableSourceIds,
              builder: (context, state) {
                if (state.availableSourceIds.length < 2 &&
                    state.sourceFilter == null) {
                  return const SizedBox.shrink();
                }
                return _FeedSourceFilter(
                  sourceIds: state.availableSourceIds,
                  sourceFilter: state.sourceFilter,
                  onSelected: cubit.setSourceFilter,
                );
              },
            ),
            // 未读筛选与全来源「全部已读」：两者共用同一个状态，重建条件
            // 只关心未读数量与筛选开关。
            BlocBuilder<FeedCubit, FeedState>(
              buildWhen: (previous, current) =>
                  previous.unreadOnly != current.unreadOnly ||
                  previous.totalUnreadCount != current.totalUnreadCount,
              builder: (context, state) {
                final unreadOnly = state.unreadOnly;
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 角标是全局未读总数：来源筛选只收窄列表，不改变统计口径。
                    // `Badge.count` 不暴露 label，无法只给数字加语义；这里复刻
                    // 它的 `999+` 截断，让读屏播报「N 条未读」而不是裸数字。
                    // 开关自身的名称与动作留在 IconButton 上，不合并进角标。
                    Badge(
                      isLabelVisible: state.totalUnreadCount > 0,
                      label: Semantics(
                        label: l10n.feedUnreadCount(state.totalUnreadCount),
                        excludeSemantics: true,
                        child: Text(
                          state.totalUnreadCount > 999
                              ? '999+'
                              : '${state.totalUnreadCount}',
                        ),
                      ),
                      child: IconButton(
                        isSelected: unreadOnly,
                        tooltip: unreadOnly
                            ? l10n.feedShowAllEntries
                            : l10n.feedFilterUnreadOnly,
                        onPressed: () =>
                            cubit.setUnreadOnly(unreadOnly: !unreadOnly),
                        icon: const Icon(AppIcons.unreadFilter),
                        selectedIcon: const Icon(AppIcons.unreadFilterSelected),
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.feedMarkAllSourcesRead,
                      onPressed: state.totalUnreadCount == 0
                          ? null
                          : () => unawaited(cubit.markAllSourcesRead()),
                      icon: const Icon(AppIcons.markAllRead),
                    ),
                  ],
                );
              },
            ),
            if (cubit.canRefresh)
              // 桌面端没有下拉手势，必须给一个可见的刷新入口；刷新进行中
              // 换成进度并禁用，避免同一轮刷新被连点成多次请求。
              BlocBuilder<FeedCubit, FeedState>(
                buildWhen: (previous, current) =>
                    previous.isRefreshing != current.isRefreshing,
                builder: (context, state) => state.isRefreshing
                    ? Padding(
                        padding: EdgeInsets.all($styles.insets.sm),
                        child: SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colorScheme.primary,
                            // 按钮位置换成进度圈后动作名称会丢，读屏只剩一个
                            // 无名进度；补上与状态条一致的刷新动作名称。
                            semanticsLabel: l10n.feedRefreshInProgress,
                          ),
                        ),
                      )
                    : IconButton(
                        tooltip: l10n.feedRefresh,
                        onPressed: () => unawaited(_onRefresh(context)),
                        icon: const Icon(AppIcons.refresh),
                      ),
              ),
          ],
        ),
        body: Column(
          children: [
            if (cubit.canRefresh)
              BlocBuilder<FeedCubit, FeedState>(
                buildWhen: (previous, current) =>
                    previous.isRefreshing != current.isRefreshing ||
                    previous.refreshReport != current.refreshReport ||
                    previous.retryingSourceIds != current.retryingSourceIds ||
                    previous.lastRefreshAt != current.lastRefreshAt,
                builder: (context, state) => FeedRefreshStatus(
                  state: state,
                  sourceLabel: (sourceId) => _sourceName(context, sourceId),
                  onRetrySource: (sourceId) =>
                      unawaited(_onRetrySource(context, sourceId)),
                ),
              ),
            Expanded(child: _buildBody(context, cubit, colorScheme, l10n)),
          ],
        ),
      ),
    );
  }

  /// 单来源重试；仍然失败时给一条提示，成功则静默更新状态条。
  Future<void> _onRetrySource(BuildContext context, String sourceId) async {
    // 状态条可能在这一轮里重建，messenger 与文案必须在 await 之前取好。
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final cubit = context.read<FeedCubit>();
    await cubit.retrySource(sourceId);
    final stillFailing = cubit.state.failedSources.any(
      (outcome) => outcome.sourceId == sourceId,
    );
    if (!stillFailing) return;
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.feedRefreshRetryFailed)),
    );
  }

  Widget _buildBody(
    BuildContext context,
    FeedCubit cubit,
    ColorScheme colorScheme,
    AppLocalizations l10n,
  ) {
    return BlocBuilder<FeedCubit, FeedState>(
      // 刷新状态条自己的状态变化（isRefreshing / refreshReport / retrying）
      // 不该让列表把全部行重新摊平重建：只有列表内容或筛选/展开态变了才重建。
      buildWhen: (previous, current) =>
          previous.groups != current.groups ||
          previous.isLoading != current.isLoading ||
          previous.error != current.error ||
          previous.hasEntries != current.hasEntries ||
          previous.hasMoreEntries != current.hasMoreEntries ||
          previous.isLoadingMore != current.isLoadingMore ||
          previous.unreadOnly != current.unreadOnly ||
          previous.sourceFilter != current.sourceFilter ||
          previous.collapsedChannelIds != current.collapsedChannelIds,
      builder: (context, state) {
        if (state.isLoading) {
          return Center(
            child: CircularProgressIndicator(color: colorScheme.primary),
          );
        }
        if (state.hasError) {
          return FeedStatusView.failure(
            title: l10n.feedTitle,
            onRetry: () => _onRefresh(context),
          );
        }
        if (state.isEmpty) {
          // 未读筛选下没有内容，与「整个 Feed 为空」是两种状态：前者
          // 只说明都读完了，不提示用户去关注频道。
          final noUnread = state.unreadOnly && state.hasEntries;
          return RefreshIndicator(
            onRefresh: () => _onRefresh(context),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(height: $styles.insets.xxl),
                FeedStatusView(
                  icon: noUnread ? AppIcons.markAllRead : AppIcons.feed,
                  message: noUnread
                      ? l10n.feedNoUnreadTitle
                      : l10n.feedEmptyTitle,
                  description: noUnread
                      ? l10n.feedNoUnreadDescription
                      : l10n.feedEmptyDescription,
                ),
              ],
            ),
          );
        }

        final rows = _rowsFor(state);

        return RefreshIndicator(
          onRefresh: () => _onRefresh(context),
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.only(bottom: $styles.insets.lg),
            itemCount: rows.length,
            itemBuilder: (context, index) => switch (rows[index]) {
              _ChannelRow(:final group) => FeedChannelHeader(
                key: ValueKey(group.key),
                group: group,
                expanded: state.isExpanded(group.key),
                sourceName: state.sourceFilter == null
                    ? _sourceName(context, group.sourceId)
                    : null,
                onToggle: () {
                  HapticFeedback.selectionClick();
                  context.read<FeedCubit>().toggleChannel(group.key);
                },
                onMarkChannelRead: () =>
                    context.read<FeedCubit>().markChannelRead(group),
              ),
              _LoadMoreRow() => _LoadMoreButton(
                isLoading: state.isLoadingMore,
                onPressed: cubit.loadMore,
              ),
              _EntryRow(:final group, :final entry) => FeedEntryTile(
                key: ValueKey('${group.key}/${entry.entryId}'),
                entry: entry,
                onTap: () => unawaited(_onEntryTap(context, entry)),
                onToggleRead: () => unawaited(
                  entry.isRead
                      ? cubit.markEntryUnread(entry)
                      : cubit.markEntryRead(entry),
                ),
              ),
            },
          ),
        );
      },
    );
  }

  /// 来源名由来源包拥有、应用只做解析；未知来源退回目录里的 fallback 名。
  String _sourceName(BuildContext context, String sourceId) {
    final names =
        context.read<SourceNameResolver?>() ?? fallbackSourceNameResolver;
    final fallback =
        context.read<MediaSourceCatalog?>()?.find(sourceId)?.fallbackName ??
        sourceId;
    return names.sourceName(context, sourceId, fallback: fallback);
  }

  /// 展开的分组摊平成一份行列表，收起的分组只剩头部。
  ///
  /// 用扁平列表而不是「分组 → 子列表」的嵌套结构：收起时整组条目不进树，
  /// 列表也只为可见行建 widget，而不是先建出全部条目再隐藏。
  List<_FeedRow> _rowsFor(FeedState state) => [
    for (final group in state.groups) ...[
      _ChannelRow(group),
      if (state.isExpanded(group.key))
        for (final entry in group.entries) _EntryRow(group, entry),
    ],
    // 分页：还有下一页时列表末尾留一行入口，不自动加载——滚到一半时突然
    // 追加内容会把用户正在看的位置顶走。
    if (state.hasMoreEntries || state.isLoadingMore) const _LoadMoreRow(),
  ];
}

/// 应用回到前台时补一次自动增量刷新。
///
/// 订阅动态分支被 `StatefulShellRoute.indexedStack` 保留：从其他分支切回时
/// `FeedCubit` 不会重建，构造函数里的首次加载也不会再跑。切换分支本身不代表
/// 数据已经过期，因此这里**不**监听可见性——短时间内反复切换不该放大请求量
/// （#1172）。只有应用从后台回到前台才触发，频率与并发由 [FeedCubit] 的冷却
/// 与在途合并统一处理，这个 Widget 不维护自己的计时状态。
class const _RefreshOnResume({required final Widget child})
    extends StatefulWidget {
  @override
  State<_RefreshOnResume> createState() => _RefreshOnResumeState();
}

class _RefreshOnResumeState()
    extends State<_RefreshOnResume>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 回到前台时补一次检查。
  ///
  /// 只在这一刻拉一次，不排任何定时任务：产品边界是「前台更新 + 手动刷新」，
  /// 后台轮询不在范围内。是否真的发请求由 [FeedCubit] 按自动刷新冷却决定；
  /// 在途刷新由 [FeedCubit.refresh] 合并成一次。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    unawaited(
      context.read<FeedCubit>().refresh(trigger: FeedRefreshTrigger.appResumed),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 列表中的一行：频道头部、一条条目，或末尾的「加载更多」入口
sealed class const _FeedRow();

final class _ChannelRow(final FeedChannelGroup group) extends _FeedRow;

final class _EntryRow(final FeedChannelGroup group, final FeedEntryEntity entry)
    extends _FeedRow;

/// 列表末尾的「加载更多」入口。
final class const _LoadMoreRow() extends _FeedRow;

class const _LoadMoreButton({
  required final bool isLoading,
  required final VoidCallback onPressed,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: $styles.insets.md,
        vertical: $styles.insets.sm,
      ),
      child: Center(
        child: isLoading
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : TextButton(onPressed: onPressed, child: Text(l10n.feedLoadMore)),
      ),
    );
  }
}

const _allSources = '__all__';

/// 统一 Feed 的来源筛选：只收窄本页时间线，不改变全局选中的来源。
class const _FeedSourceFilter({
  required final List<String> sourceIds,
  required final String? sourceFilter,
  required final ValueChanged<String?> onSelected,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final names =
        context.read<SourceNameResolver?>() ?? fallbackSourceNameResolver;
    final catalog = context.read<MediaSourceCatalog?>();
    String labelFor(String sourceId) => names.sourceName(
      context,
      sourceId,
      fallback: catalog?.find(sourceId)?.fallbackName ?? sourceId,
    );

    return PopupMenuButton<String>(
      tooltip: l10n.feedFilterBySource,
      icon: const Icon(AppIcons.filter),
      initialValue: sourceFilter ?? _allSources,
      onSelected: (value) => onSelected(value == _allSources ? null : value),
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          value: _allSources,
          child: Text(l10n.feedFilterAll),
        ),
        for (final sourceId in sourceIds)
          PopupMenuItem<String>(
            value: sourceId,
            child: Text(labelFor(sourceId)),
          ),
      ],
    );
  }
}
