import 'dart:math' as math;

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../l10n/compact_count.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../ui/common/horizontal_wheel_scroll.dart';
import '../../../ui/common/utils/layout_breakpoints.dart';
import '../bloc/home_bloc.dart';
import 'feed_status_view.dart';

/// 单个直播 Feed 区块。
///
/// 默认是横向卡片列表：直播通常只是首页里的一条推荐，下面还接着视频区块。
/// 传了 [LiveFeedSection.gridColumns] 则改用与视频网格同列数的纵向网格——
/// 直播是页面唯一内容时（例如只保留了直播标签），单行横向列表下面会留下一整
/// 屏空白，要横向滑动才能看到更多卡片。
class const LiveFeedSection({
  super.key,
  required final FeedSectionState<LiveRoomModel> section,
  required final ValueChanged<LiveRoomModel> onLiveTap,
  required final VoidCallback onRetry,
  final int? gridColumns,
}) extends StatelessWidget {
  /// 直播卡片高度：封面 16:9 + 两行文字，随字体缩放而变化
  ///
  /// 文字高度必须取字体令牌的真实行高（`fontSize * height`）。早先按
  /// `fontSize * 1.5` 估算，而 `bodySmall` / `bodySmallBold` 的实际行高是
  /// 23/14 ≈ 1.643，每行少算 2px；两行文字靠 `Flexible` 挤进不足的高度里，
  /// 放大字号时下半截字形被裁掉。末尾 `ceilToDouble` 与视频卡片的
  /// `videoCardExtent` 一致，避免亚像素误差再次挤掉文字。
  static double cardExtent(BuildContext context, double cardWidth) {
    final textScaler = MediaQuery.textScalerOf(context);
    // 两行文字都是单行（maxLines: 1），行高由令牌的 height 比例决定。
    final titleLineHeight =
        ($styles.text.bodySmallBold.fontSize ?? 14) *
        ($styles.text.bodySmallBold.height ?? 1.643);
    final streamerLineHeight =
        ($styles.text.bodySmall.fontSize ?? 14) *
        ($styles.text.bodySmall.height ?? 1.643);

    return (cardWidth * 9 / 16 +
            textScaler.scale(titleLineHeight) +
            textScaler.scale(streamerLineHeight) +
            $styles.insets.xs * 2 +
            $styles.insets.xxs)
        .ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    // 筛选栏的 chip 已经标出当前 Feed，区块头再写一次同一个标题属于重复
    // 信息；视频区块同样不挂区块头，两种 Feed 保持一致。
    if (section.isFailure) {
      return SliverToBoxAdapter(
        child: FeedStatusView.failure(
          title: section.title,
          onRetry: onRetry,
          error: section.error,
          retryScope: 'home.live.${section.id}',
        ),
      );
    }
    if (section.isEmpty) {
      return SliverToBoxAdapter(
        child: FeedStatusView.empty(title: section.title),
      );
    }
    final columns = gridColumns;
    if (columns != null) return _buildGrid(context, columns);
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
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
            height: cardExtent(context, cardWidth),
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
                      ? const FeedSkeletonCard()
                      : _LiveRoomCard(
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

  /// 纵向网格的列数下限与视频网格一致，两种区块切换时卡片对齐；宽度足够时
  /// 按 [_gridTargetCardWidth] 继续加列，直播卡片不会被拉成一面封面墙。
  static const double _gridTargetCardWidth = 320;

  Widget _buildGrid(BuildContext context, int minColumns) {
    final spacing = $styles.insets.sm;
    return SliverPadding(
      padding: EdgeInsets.symmetric(
        horizontal: spacing,
        vertical: $styles.insets.xs,
      ),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final available = math.max(0.0, constraints.crossAxisExtent);
          final columns = math.max(
            minColumns,
            math.max(1, (available / _gridTargetCardWidth).ceil()),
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
              mainAxisExtent: cardExtent(context, cardWidth),
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) => section.isInitialLoading
                  ? const FeedSkeletonCard()
                  : _LiveRoomCard(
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

class const _LiveRoomCard({
  required final LiveRoomModel liveRoom,
  required final VoidCallback onTap,
}) extends StatelessWidget {
  Widget _thumbnailPlaceholder(ColorScheme colorScheme) => Container(
    color: colorScheme.surfaceContainerHighest,
    child: Icon(AppIcons.liveTv, color: colorScheme.onSurfaceVariant),
  );

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final streamerName =
        liveRoom.creatorProfileName ?? (l10n?.unknownStreamer ?? 'Unknown');
    final viewerCount = liveRoom.viewerCount;
    final semanticLabel = <String?>[
      if (liveRoom.isLive) l10n?.liveNow,
      liveRoom.title,
      l10n?.streamerLabel(streamerName),
      if (l10n != null && viewerCount != null)
        '${formatCompactCount(viewerCount, l10n)} ${l10n.liveViewers}',
    ].whereType<String>().join(l10n?.commaSeparator ?? ',');

    // ⚡ Bolt Optimization: Replace Card wrapper with a direct Material widget.
    // Eliminates redundant Card element node allocations and unifies surface background,
    // rounded corner clipping, and border stroke painting into a single canvas pass.
    // 不带投影：卡片下方露出的那截灰带正是投影被列表裁掉一半后的残留，
    // 边框已经足以把卡片和背景分开。
    return Material(
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular($styles.corners.md),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      // 封面是不透明的 Container，不裁剪时会盖住卡片的圆角：顶部两个圆角
      // 被画成直角，只有文字区露出的底部圆角还在。
      clipBehavior: Clip.antiAlias,
      child: Tooltip(
        message: liveRoom.title,
        child: Semantics(
          button: true,
          label: semanticLabel,
          child: InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              onTap();
            },
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        switch (liveRoom.thumbnailUrl) {
                          final String url when url.isNotEmpty =>
                            CachedNetworkImage(
                              imageUrl: url,
                              memCacheWidth: 320,
                              fit: BoxFit.cover,
                              errorBuilder: (context, url, error) =>
                                  _thumbnailPlaceholder(colorScheme),
                            ),
                          _ => _thumbnailPlaceholder(colorScheme),
                        },
                        // 直播卡片此前与视频卡片同构，封面上的时长/角标都是上游
                        // 烧进图里的，应用无法移除。这里补上应用自己绘制的
                        // LIVE 标识和观看人数，让「正在直播」成为卡片上最显眼
                        // 的信息（#869 / LIZ-282）。
                        //
                        // 两个角标放在同一个 Wrap 里而不是各自 Positioned：
                        // 放大字号后二者总宽可能超过窄封面，独立定位会互相
                        // 遮挡；Wrap 让放不下的那个换行，两者始终可读。
                        if (liveRoom.isLive ||
                            (l10n != null && viewerCount != null))
                          Positioned(
                            left: $styles.insets.xs,
                            right: $styles.insets.xs,
                            top: $styles.insets.xs,
                            child: Wrap(
                              spacing: $styles.insets.xs,
                              runSpacing: $styles.insets.xxs,
                              alignment: liveRoom.isLive
                                  ? WrapAlignment.spaceBetween
                                  : WrapAlignment.end,
                              children: [
                                if (liveRoom.isLive)
                                  _LiveNowPill(l10n?.liveNow ?? 'LIVE'),
                                if (l10n != null && viewerCount != null)
                                  _ViewerCountPill(
                                    formatCompactCount(viewerCount, l10n),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.all($styles.insets.xs),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Flexible(
                            child: Text(
                              liveRoom.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: $styles.text.bodySmallBold.copyWith(
                                color: colorScheme.onSurface,
                              ),
                            ),
                          ),
                          Flexible(
                            child: Text(
                              liveRoom.creatorProfileName ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: $styles.text.bodySmall.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 封面左上角的「直播中」标识：红点 + 文案，压在 [AppColors.scrim] 上。
class const _LiveNowPill(final String label) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return _CoverPill(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 6,
            height: 6,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: $styles.colors.accentFill,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: $styles.text.bodySmall.copyWith(
                color: $styles.colors.onScrim,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 封面右上角的观看人数：人形图标 + 紧凑计数。
class const _ViewerCountPill(final String count) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return _CoverPill(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(AppIcons.viewers, size: 12, color: $styles.colors.onScrim),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              count,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: $styles.text.bodySmall.copyWith(
                color: $styles.colors.onScrim,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 封面角标的共同外壳：恒深底 + 浅色前景，保证压在任意封面上都可读。
class const _CoverPill({required final Widget child}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: $styles.colors.scrim,
        borderRadius: BorderRadius.circular($styles.corners.sm),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: $styles.insets.xs,
          vertical: $styles.insets.xxs,
        ),
        child: child,
      ),
    );
  }
}
