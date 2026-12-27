import 'dart:math' as math;

import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../main.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../ui/common/horizontal_wheel_scroll.dart';
import '../../../ui/common/rate_limit_retry.dart';
import '../../../ui/common/sliver_width_builder.dart';
import '../../../ui/common/utils/layout_breakpoints.dart';
import '../../../ui/live_room_card.dart';
import '../bloc/home_bloc.dart';
import '../../../ui/common/feed_status_view.dart';

/// 单个直播 Feed 区块。
///
/// 默认是横向卡片列表：直播通常只是首页里的一条推荐，下面还接着视频区块。
/// 传了 [LiveFeedSection.gridColumns] 则改用纵向网格——直播是页面唯一内容时
/// （例如只保留了直播标签），单行横向列表下面会留下一整屏空白，要横向滑动
/// 才能看到更多卡片。列数是上限，宽度不够时与视频网格一样减少列数。
class const LiveFeedSection({
  super.key,
  required final FeedSectionState<LiveRoomModel> section,
  required final ValueChanged<LiveRoomModel> onLiveTap,
  required final VoidCallback onRetry,
  final VoidCallback? onLoadMore,
  final int? gridColumns,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // 筛选栏的 chip 已经标出当前 Feed，区块头再写一次同一个标题属于重复
    // 信息；视频区块同样不挂区块头，两种 Feed 保持一致。
    if (section.isFailure) {
      // Raw rooms exist but every visible room is hidden and loading the next
      // page failed: retry that next page from the raw cursor, not page one.
      final retryNextPage =
          section.hasRawItems && section.pageKey > 0 && onLoadMore != null;
      return SliverToBoxAdapter(
        child: FeedStatusView.failure(
          title: section.title,
          onRetry: retryNextPage ? onLoadMore! : onRetry,
          error: section.error,
          retryScope: 'home.live.${section.id}',
        ),
      );
    }
    if (section.items.isEmpty && section.isLoadingMore) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: $styles.insets.md),
          child: Center(
            child: SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ),
      );
    }
    if (section.isEmpty) {
      if (section.hasRawItems) {
        final l10n = AppLocalizations.of(context)!;
        return SliverToBoxAdapter(
          child: FeedStatusView(
            icon: AppIcons.filter,
            message: l10n.feedFilteredEmpty,
            action: section.hasMore && onLoadMore != null
                ? TextButton(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      onLoadMore!();
                    },
                    child: Text(l10n.continueLoading),
                  )
                : null,
          ),
        );
      }
      return SliverToBoxAdapter(
        child: FeedStatusView.empty(title: section.title),
      );
    }
    final columns = gridColumns;
    final content = columns != null
        ? _buildGrid(context, columns)
        : _buildRow(context);
    // 刷新保留旧房间后失败态不再是 isFailure，没有这条提示用户会以为刷新成功。
    if (section.status != FeedStatus.failure) return content;
    return SliverMainAxisGroup(
      slivers: [
        content,
        SliverToBoxAdapter(child: _refreshRetryFooter(context)),
      ],
    );
  }

  Widget _buildRow(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SliverWidthBuilder(
      builder: (context, width) {
        final horizontalPadding = $styles.insets.sm;
        // 卡片宽度按列表内层可用宽度算：横向 ListView 的 padding 在卡片之外，
        // 用外层宽度算会让最右一张卡超出可视区。列数也由这段可用宽度定，
        // 一屏只放完整的卡，剩下的余量均分进卡片，右侧不会露出半张。
        final metrics = LayoutSize.fromWidth(width).liveGridMetrics(
          math.max(0, width - horizontalPadding * 2),
          spacing: $styles.insets.sm,
        );
        final cardWidth = metrics.cardWidth;
        final itemCount = section.isInitialLoading ? 3 : section.items.length;

        return SliverToBoxAdapter(
          child: SizedBox(
            height: LiveRoomCard.extent(context, cardWidth),
            child: HorizontalWheelScroll(
              builder: (context, controller) => ListView.separated(
                controller: controller,
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                itemCount: itemCount,
                separatorBuilder: (context, index) =>
                    SizedBox(width: $styles.insets.sm),
                itemBuilder: (context, index) => SizedBox(
                  width: cardWidth,
                  child: section.isInitialLoading
                      ? _skeleton(l10n?.feedLoadingFirstPage, index)
                      : LiveRoomCard(
                          liveRoom: section.items[index],
                          onTap: () => onLiveTap(section.items[index]),
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// 骨架本身没有语义，整段加载态只由第一张卡片承载实时区域。
  Widget _skeleton(String? loadingLabel, int index) {
    const skeleton = FeedSkeletonCard();
    if (index > 0) return skeleton;
    return FeedLoadingSemantics(label: loadingLabel, child: skeleton);
  }

  Widget _refreshRetryFooter(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: $styles.insets.md),
      child: Center(
        child: RetryCooldownInlineButton(
          rateLimited: isRateLimited(section.error),
          failure: section.error,
          onRetry: onRetry,
          label: l10n?.refreshFailedRetry ?? 'Failed to reload. Retry',
          scope: 'home.live.${section.id}',
        ),
      ),
    );
  }

  Widget _buildGrid(BuildContext context, int maxColumns) {
    final l10n = AppLocalizations.of(context);
    final spacing = $styles.insets.sm;
    return SliverPadding(
      padding: EdgeInsets.symmetric(
        horizontal: spacing,
        vertical: $styles.insets.xs,
      ),
      sliver: SliverWidthBuilder(
        builder: (context, width) {
          final available = math.max(0.0, width);
          // 与视频网格同一条规则：配置的列数是上限，窄屏上宁可少排一列。
          final columns = LayoutSize.fromWidth(available).adaptiveFeedColumns(
            available,
            maxColumns: maxColumns,
            spacing: spacing,
          );
          final cardWidth = math.max(
            0.0,
            (available - spacing * (columns - 1)) / columns,
          );
          return SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: spacing,
              crossAxisSpacing: spacing,
              mainAxisExtent: LiveRoomCard.extent(context, cardWidth),
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) => section.isInitialLoading
                  ? _skeleton(l10n?.feedLoadingFirstPage, index)
                  : LiveRoomCard(
                      liveRoom: section.items[index],
                      onTap: () => onLiveTap(section.items[index]),
                    ),
              childCount: section.isInitialLoading
                  ? columns * 2
                  : section.items.length,
            ),
          );
        },
      ),
    );
  }
}
