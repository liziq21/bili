import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../ui/common/sliver_width_builder.dart';
import '../../../ui/common/utils/layout_breakpoints.dart';
import '../../../ui/video_card.dart';
import '../bloc/home_bloc.dart';
import '../../../ui/common/rate_limit_retry.dart';
import '../home_config.dart';
import '../../../ui/common/feed_status_view.dart';

/// 单个视频 Feed 区块（响应式网格 + 加载更多）
class const VideoFeedSection({
  super.key,
  required final FeedSectionState<VideoModel> section,
  required final HomeConfig homeConfig,
  required final ValueChanged<VideoModel> onVideoTap,
  final ValueChanged<VideoModel>? onMorePressed,
  required final VoidCallback onRetry,
  required final VoidCallback onLoadMore,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // 筛选项已经标出当前是哪个 Feed，列表里再放一次区块标题是重复信息；
    // 翻页入口也按设计稿收到列表末尾居中，不挂在区块头上。
    return SliverMainAxisGroup(
      slivers: [
        SliverPadding(
          // 横向只留 [insets.xs]：卡片自己还有一圈同宽的内缩，两者相加才是页面
          // 留白（16），与筛选项、标题行对齐。间距若和卡片内缩各算一份，相邻
          // 两张卡之间会空出 32——封面之间、上下两行之间都太散。
          padding: EdgeInsets.symmetric(
            horizontal: $styles.insets.xs,
            vertical: $styles.insets.xs,
          ),
          sliver: SliverWidthBuilder(builder: _buildSliver),
        ),
        // 只有真的列出了条目才谈得上「还有没有下一页」：骨架屏、失败与空列表
        // 之下挂一条「没有更多了」是在陈述一个并不存在的加载结果。
        if (!section.isInitialLoading &&
            !section.isReloading &&
            !section.isFailure &&
            !section.isEmpty)
          SliverToBoxAdapter(
            child: _FeedFooter(
              section: section,
              onRetry: onRetry,
              onLoadMore: onLoadMore,
            ),
          ),
      ],
    );
  }

  Widget _buildSliver(BuildContext context, double width) {
    final l10n = AppLocalizations.of(context);
    if (section.isFailure) {
      // Raw items exist but every visible item is hidden and loading the next
      // page failed: retry that next page from the raw cursor, not page one.
      final retryNextPage = section.hasRawItems && section.pageKey > 0;
      return SliverToBoxAdapter(
        child: FeedStatusView.failure(
          title: section.title,
          onRetry: retryNextPage ? onLoadMore : onRetry,
          error: section.error,
          retryScope: 'home.video.${section.id}',
        ),
      );
    }
    if (section.isEmpty) {
      if (section.hasRawItems) {
        return SliverToBoxAdapter(
          child: _FilteredFeedEmpty(
            hasMore: section.hasMore,
            onLoadMore: onLoadMore,
          ),
        );
      }
      return SliverToBoxAdapter(
        child: FeedStatusView.empty(title: section.title),
      );
    }

    final columns = LayoutSize.fromWidth(width).adaptiveFeedColumns(
      width,
      maxColumns: homeConfig.gridColumnsFor(
        portrait: MediaQuery.orientationOf(context) == Orientation.portrait,
      ),
    );
    final cardWidth = width / columns;

    return SliverGrid(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        // 格子之间不再另留间距：每张卡片自己四周内缩 [insets.xs]，
        // 两张相邻卡片的封面之间自然就是 16。
        mainAxisSpacing: 0,
        crossAxisSpacing: 0,
        mainAxisExtent: videoCardExtent(context, cardWidth),
      ),
      delegate: SliverChildBuilderDelegate((context, index) {
        if (section.isInitialLoading) {
          // 骨架与真卡片占同一个盒子，加载态换成内容时不会跳。
          final skeleton = Padding(
            padding: EdgeInsets.all($styles.insets.xs),
            child: const FeedSkeletonCard(),
          );
          if (index > 0) return skeleton;
          // 骨架本身没有语义，整段加载态由一个实时区域播报。
          return FeedLoadingSemantics(
            label: l10n?.feedLoadingFirstPage,
            child: skeleton,
          );
        }
        final video = section.items[index];
        return VideoCard(
          compact: cardWidth < VideoCard.feedCompactWidth,
          rank: section.ranked ? index + 1 : null,
          videoInfoBase: video,
          onTap: () => onVideoTap(video),
          onMorePressed: onMorePressed == null
              ? null
              : () => onMorePressed!(video),
        );
      }, childCount: section.isInitialLoading ? columns : section.items.length),
    );
  }
}

/// Feed 列表末尾的同步状态提示
///
/// 翻页入口与「已到底」提示合并成一处居中文案：独立按钮会占掉一整行高度，
/// 而这两条信息都只在列表末尾出现一次。
class const _FeedFooter({
  required final FeedSectionState<VideoModel> section,
  required final VoidCallback onRetry,
  required final VoidCallback onLoadMore,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    if (section.isLoadingMore) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: $styles.insets.md),
        child: Center(
          child: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: colorScheme.primary,
            ),
          ),
        ),
      );
    }

    final l10n = AppLocalizations.of(context);

    // 下拉刷新失败时旧列表还在，不能落到「没有更多了」或续页入口上：那会让
    // 用户以为刷新成功了。
    if (section.status == FeedStatus.failure && !section.hasMore) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: $styles.insets.md),
        child: Center(
          child: _refreshRetry(
            l10n?.refreshFailedRetry ?? 'Failed to reload. Retry',
          ),
        ),
      );
    }

    final label = section.hasMore
        ? (l10n?.continueLoading ?? 'Load more')
        : (l10n?.noMoreItems ?? 'No more items');
    return Padding(
      padding: EdgeInsets.symmetric(vertical: $styles.insets.md),
      child: Center(
        child: section.hasMore
            ? _loadMore(context, label)
            : Text(
                label,
                style: $styles.text.bodySmall.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
      ),
    );
  }

  /// 翻页入口
  ///
  /// 上一页被限流时，列表还在（`isFailure` 为假），按钮却会立刻再发一次同样
  /// 被拒的请求；这里和首屏失败一样先冷静一段时间。
  Widget _loadMore(BuildContext context, String label) {
    if (!isRateLimited(section.error)) {
      return TextButton(
        onPressed: () {
          HapticFeedback.lightImpact();
          onLoadMore();
        },
        child: Text(label),
      );
    }
    return RetryCooldownInlineButton(
      rateLimited: true,
      failure: section.error,
      onRetry: onLoadMore,
      label: label,
      scope: 'home.video.${section.id}',
    );
  }

  /// 刷新失败后的重试入口，与首屏/续页共用同一份限流冷却。
  Widget _refreshRetry(String label) {
    if (!isRateLimited(section.error)) {
      return TextButton(onPressed: onRetry, child: Text(label));
    }
    return RetryCooldownInlineButton(
      rateLimited: true,
      failure: section.error,
      onRetry: onRetry,
      label: label,
      scope: 'home.video.${section.id}',
    );
  }
}

/// 可见条目被本地过滤规则全部隐藏时的空态。
///
/// 与来源本身为空的空态区分；来源仍有下一页时提供继续加载入口，不宣告结束。
class const _FilteredFeedEmpty({
  required final bool hasMore,
  required final VoidCallback onLoadMore,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return FeedStatusView(
      icon: AppIcons.filter,
      message: l10n.feedFilteredEmpty,
      action: hasMore
          ? TextButton(
              onPressed: () {
                HapticFeedback.lightImpact();
                onLoadMore();
              },
              child: Text(l10n.continueLoading),
            )
          : null,
    );
  }
}
