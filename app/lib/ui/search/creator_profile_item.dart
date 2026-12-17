import 'dart:math' as math;

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/compact_count.dart';
import '../../l10n/creator_audience_count_resolver.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import '../creator_subscribe_button.dart';
import '../metadata_line.dart';

class const CreatorProfileItem({
  super.key,
  required final CreatorProfile creatorProfile,
  final String? sourceId,
  final Function()? onTap,
  final bool? isSubscribed,
  final VoidCallback? onToggleSubscribe,

  /// 网格分给这张卡片的宽度；用于给关注按钮留出上限，避免它把内容挤没。
  ///
  /// 直接使用时可以为 null，此时关注按钮按自然宽度排布。
  final double? availableWidth,
}) extends StatelessWidget {
  static const double _avatarDiameter = 44.0;

  /// 创作者网格的格子高度预算。
  ///
  /// 名称和统计行都固定单行（[MetadataLine] 放不下时丢字段而不是换行），
  /// 所以高度只随文字缩放变化；`cardWidth` 保留在签名里以匹配
  /// [SearchResult.itemExtentBuilder] 的契约。
  static double extent(BuildContext context, double cardWidth) {
    final textScaler = MediaQuery.textScalerOf(context);
    final nameLineHeight =
        textScaler.scale($styles.text.bodySmallBold.fontSize ?? 14) *
        ($styles.text.bodySmallBold.height ?? 1.643);
    final statsLineHeight =
        textScaler.scale($styles.text.bodySmall.fontSize ?? 14) *
        ($styles.text.bodySmall.height ?? 1.643);
    final textColumnHeight =
        nameLineHeight + $styles.insets.xxs + statsLineHeight;
    final rowHeight = math.max(_avatarDiameter, textColumnHeight);
    return (rowHeight + $styles.insets.xs * 2).ceilToDouble();
  }

  static String formatCount(int? count, [AppLocalizations? l10n]) {
    if (count == null) return '';
    if (l10n == null) return count < 10000 ? '$count' : '';
    return formatCompactCount(count, l10n);
  }

  @override
  Widget build(BuildContext context) {
    // `$styles.colors.*` below is read from a mutable static that `AppScaffold`
    // refreshes during its own build. Reading a global in `build()` registers no
    // InheritedWidget dependency, so nothing tells Flutter to rebuild this item
    // when the brightness flips: `AppScaffold` does rebuild (it reads
    // `Theme.of`), but it hands back the same child widget instance and
    // `Element.updateChild` short-circuits on an identical child, leaving the
    // whole route subtree on the previous palette. The dependency read is the
    // cheap opt-in — see `feature/video/video_screen.dart` for the long form.
    final colorScheme = Theme.of(context).colorScheme;

    final l10n = AppLocalizations.of(context);
    final formattedSubscribers = formatCount(creatorProfile.subscribers, l10n);
    final formattedVideos = formatCount(creatorProfile.videos, l10n);
    // 缺少 AppLocalizations 时整行统计一起省略，不单独渲染裸数字。
    final audienceCount = l10n == null || formattedSubscribers.isEmpty
        ? ''
        : (context.read<CreatorAudienceCountResolver?>() ??
                  fallbackCreatorAudienceCountResolver)
              .audienceCountLabel(
                context,
                sourceId: sourceId,
                count: formattedSubscribers,
              );

    // 字段顺序与优先级分开：显示顺序是「关注数 · 视频数 · 直播中 · UID」，
    // 窄卡片上先丢 UID 再丢视频数——UID 对读者最没有信息量，却最长，排在
    // 首位时会把后面的关注数整段挤掉（#682）。
    final statsParts = <MetadataPart>[
      if (audienceCount.isNotEmpty) MetadataPart(audienceCount, priority: 4),
      if (formattedVideos.isNotEmpty)
        MetadataPart(l10n?.videosCount(formattedVideos) ?? '', priority: 2),
      if (creatorProfile.isLive == true)
        MetadataPart(l10n?.liveNow ?? '', priority: 3),
      MetadataPart('@${creatorProfile.id}', priority: 1),
    ];

    final semanticStatsParts = <String?>[
      if (audienceCount.isNotEmpty) audienceCount,
      if (formattedVideos.isNotEmpty) l10n?.videosCount(formattedVideos),
      if (creatorProfile.isLive == true) l10n?.liveNow ?? '',
    ];
    final semanticStatsText = semanticStatsParts.isNotEmpty
        ? '${l10n?.commaSeparator ?? ','}${semanticStatsParts.whereType<String>().join(l10n?.commaSeparator ?? ',')}'
        : '';
    final semanticLabel =
        '${creatorProfile.name}, @${creatorProfile.id}$semanticStatsText';

    final showSubscribe = isSubscribed != null && onToggleSubscribe != null;

    // `excludeSemantics: true` drops the InkWell's tap action, so the same
    // callback has to be declared on the Semantics node as well.
    final handleTap = onTap != null
        ? () {
            HapticFeedback.lightImpact();
            onTap!();
          }
        : null;

    final content = Tooltip(
      message: creatorProfile.name,
      child: Semantics(
        button: true,
        enabled: onTap != null,
        label: semanticLabel,
        onTap: handleTap,
        excludeSemantics: true,
        child: InkWell(
          onTap: handleTap,
          child: Padding(
            padding: EdgeInsets.all($styles.insets.xs),
            child: Row(
              children: [
                _CreatorAvatar(
                  creatorProfile: creatorProfile,
                  colorScheme: colorScheme,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _CreatorInfo(
                    name: creatorProfile.name,
                    statsParts: statsParts,
                    separator: l10n?.spacedBullet ?? ' - ',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // 与视频卡片一样不带表面色与描边：整行直接落在页面背景上，只靠头像、
    // 名字与统计信息分组。此前这里的 `Card` 和右侧 chevron 让它看起来像
    // 另一套列表，和同页的视频结果不是一种东西。
    return Material(
      type: MaterialType.transparency,
      child: showSubscribe
          ? Row(
              children: [
                Expanded(child: content),
                _CreatorSubscribeAction(
                  isSubscribed: isSubscribed!,
                  onToggleSubscribe: onToggleSubscribe!,
                  availableWidth: availableWidth,
                ),
              ],
            )
          : content,
    );
  }
}

/// 创作者头像：有缩略图时解码后显示，否则用名字首字母占位。
class const _CreatorAvatar({
  required final CreatorProfile creatorProfile,
  required final ColorScheme colorScheme,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final thumbnailUrl = creatorProfile.thumbnailUrl;
    final hasThumbnail = thumbnailUrl != null && thumbnailUrl.isNotEmpty;
    return CircleAvatar(
      radius: CreatorProfileItem._avatarDiameter / 2,
      backgroundColor: colorScheme.primaryContainer,
      // ⚡ Bolt Optimization: Wrap provider with ResizeImage.resizeIfNeeded.
      // Avatar visual size is 44x44px. Capping decode resolution to 128x128px
      // avoids decoding high-res 1080p/4K network avatar images into full GPU RAM,
      // saving ~2MB-8MB RAM per item and reducing UI/Raster thread decode jank on scroll.
      backgroundImage: hasThumbnail
          ? ResizeImage.resizeIfNeeded(
              128,
              128,
              CachedNetworkImageProvider(thumbnailUrl),
            )
          : null,
      child: hasThumbnail
          ? null
          : Text(
              creatorProfile.name.isNotEmpty
                  ? creatorProfile.name[0].toUpperCase()
                  : '?',
              style: $styles.text.bodySmallBold.copyWith(
                color: colorScheme.onPrimaryContainer,
              ),
            ),
    );
  }
}

/// 头像右侧的名称与统计信息列。
class const _CreatorInfo({
  required final String name,
  required final List<MetadataPart> statsParts,
  required final String separator,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center, // 垂直完美居中
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: $styles.text.bodySmallBold,
        ),
        SizedBox(height: $styles.insets.xxs),
        MetadataLine(
          parts: statsParts,
          separator: separator,
          style: $styles.text.bodySmall.copyWith(
            color: $styles.colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// 行尾的关注按钮，宽度受卡片可用宽度限制，避免把内容挤没。
class const _CreatorSubscribeAction({
  required final bool isSubscribed,
  required final VoidCallback onToggleSubscribe,
  final double? availableWidth,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(right: $styles.insets.xs),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: availableWidth == null
              ? double.infinity
              : availableWidth! * 0.45,
        ),
        child: CreatorSubscribeButton(
          isSubscribed: isSubscribed,
          onPressed: onToggleSubscribe,
          compact: true,
        ),
      ),
    );
  }
}
