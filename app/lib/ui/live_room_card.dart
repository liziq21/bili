import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/design.dart';
import '../feature/live/widgets/live_cover_badges.dart';
import '../l10n/compact_count.dart';
import '../l10n/localization_file/app_localizations.dart';
import '../main.dart';

/// 全应用统一的直播卡片。
///
/// 首页直播区块与搜索结果直播页共用这一份：封面 16:9、左上「直播中」、
/// 右上观看人数，下方标题与主播名。卡片自带表面色与描边，封面裁进圆角。
class const LiveRoomCard({
  super.key,
  required final LiveRoomModel liveRoom,
  final VoidCallback? onTap,
}) extends StatelessWidget {
  /// 卡片在给定宽度下需要的高度：封面 16:9 + 两行文字，随字体缩放而变化。
  ///
  /// 文字高度取字体令牌的真实行高（`fontSize * height`），不是
  /// `fontSize * 1.5` 的估算：`bodySmall` / `bodySmallBold` 的实际行高是
  /// 23/14 ≈ 1.643，按估算每行少算 2px，两行文字靠 `Flexible` 挤进不足的
  /// 高度里，放大字号时下半截字形会被裁掉。末尾 `ceilToDouble` 与
  /// `videoCardExtent` 一致，避免亚像素误差再次挤掉文字。
  static double extent(BuildContext context, double cardWidth) {
    final textScaler = MediaQuery.textScalerOf(context);
    // Text scales the font size before applying TextStyle.height, so scale
    // each font size first; scaling the already-multiplied line height is
    // wrong under nonlinear text scalers.
    final titleLineHeight =
        textScaler.scale($styles.text.bodySmallBold.fontSize ?? 14) *
        ($styles.text.bodySmallBold.height ?? 1.643);
    final streamerLineHeight =
        textScaler.scale($styles.text.bodySmall.fontSize ?? 14) *
        ($styles.text.bodySmall.height ?? 1.643);

    return (cardWidth * 9 / 16 +
            titleLineHeight +
            streamerLineHeight +
            $styles.insets.xs * 2 +
            $styles.insets.xxs)
        .ceilToDouble();
  }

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
          button: onTap != null,
          label: semanticLabel,
          child: InkWell(
            onTap: onTap == null
                ? null
                : () {
                    HapticFeedback.lightImpact();
                    onTap!();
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
                        // 上游把时长/角标烧进封面图里，应用无法移除；这里补上
                        // 自己绘制的 LIVE 标识和观看人数，让「正在直播」成为
                        // 卡片上最显眼的信息（#869 / LIZ-282）。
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
                              streamerName,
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
