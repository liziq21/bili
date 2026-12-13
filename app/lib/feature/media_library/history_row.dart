import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import '../../ui/metadata_line.dart';
import '../../ui/video_card.dart';
import 'media_history_cubit.dart';

/// 单条历史：左缩略图 + 右标题 / 来源 / 时间
class const HistoryRow({
  super.key,
  required final MediaHistoryItem item,
  final MediaHistoryProgress? progress,
  required final double thumbWidth,
  required final VoidCallback? onTap,
  final VoidCallback? onLongPress,
  final String? sourceLabel,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final video = item.video;
    final duration = VideoCard.formatDuration(video.duration);
    final viewedAtLabel = _formatViewedAt(item.viewedAt, l10n);
    final progressLabel = _formatProgress(progress, l10n);
    final progressSemantics = switch (progressLabel) {
      final label? => [label],
      _ => const <String>[],
    };

    // `excludeSemantics: true` drops the InkWell's own actions, so tap and
    // long-press both have to be declared on the Semantics node as well.
    void handleTap() {
      HapticFeedback.lightImpact();
      onTap?.call();
    }

    final tapHandler = onTap == null ? null : handleTap;

    return Tooltip(
      message: video.title,
      child: Semantics(
        button: true,
        label: <String?>[
          if (sourceLabel != null && sourceLabel!.isNotEmpty) sourceLabel!,
          video.title,
          if (duration.isNotEmpty) l10n?.durationLabel(duration),
          ...progressSemantics,
          l10n?.watchedAt(viewedAtLabel),
        ].whereType<String>().join(l10n?.commaSeparator ?? ','),
        onTap: tapHandler,
        onLongPress: onLongPress,
        excludeSemantics: true,
        child: InkWell(
          onTap: tapHandler,
          onLongPress: onLongPress,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: $styles.insets.sm,
              vertical: $styles.insets.xs,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: _HistoryThumbnail(
                    url: video.thumbnailUrl,
                    width: thumbWidth,
                    duration: duration,
                  ),
                ),
                SizedBox(width: $styles.insets.sm),
                Expanded(
                  child: ExcludeSemantics(
                    child: _HistoryText(
                      video: video,
                      sourceLabel: sourceLabel,
                      viewedAtLabel: viewedAtLabel,
                      progressLabel: progressLabel,
                    ),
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

/// 16:9 缩略图，右下角挂时长角标。
class const _HistoryThumbnail({
  required final String? url,
  required final double width,
  required final String duration,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: ClipRRect(
          borderRadius: BorderRadius.circular($styles.corners.sm),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _thumbnail(url, colorScheme),
              if (duration.isNotEmpty)
                Positioned(
                  bottom: $styles.insets.xxs,
                  right: $styles.insets.xxs,
                  child: _DurationBadge(duration: duration),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _thumbnail(String? url, ColorScheme colorScheme) => switch (url) {
    final String value when value.isNotEmpty => CachedNetworkImage(
      imageUrl: value,
      memCacheWidth: 240,
      fit: BoxFit.cover,
      errorBuilder: (context, url, error) => _placeholder(colorScheme),
    ),
    _ => _placeholder(colorScheme),
  };

  Widget _placeholder(ColorScheme colorScheme) => Container(
    color: colorScheme.surfaceContainerHighest,
    child: Icon(AppIcons.movie, color: colorScheme.onSurfaceVariant),
  );
}

/// 缩略图右下角的时长角标：半透明 scrim 上放浅色时长。
class const _DurationBadge({required final String duration})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: $styles.insets.xxs, vertical: 1),
    decoration: BoxDecoration(
      color: $styles.colors.scrim.withValues(alpha: 0.75),
      borderRadius: BorderRadius.circular($styles.corners.sm),
    ),
    child: Text(
      duration,
      style: $styles.text.labelDenseSmall.copyWith(
        color: $styles.colors.onScrim,
      ),
    ),
  );
}

/// 标题 + 元信息行。
class const _HistoryText({
  required final VideoModel video,
  required final String? sourceLabel,
  required final String viewedAtLabel,
  required final String? progressLabel,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          video.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: $styles.text.title2.copyWith(
            fontWeight: FontWeight.w600,
            color: colorScheme.onSurface,
            height: 1.25,
          ),
        ),
        SizedBox(height: $styles.insets.xxs),
        MetadataLine(
          parts: _subtitleParts(
            video,
            sourceLabel: sourceLabel,
            viewedAt: viewedAtLabel,
            progressLabel: progressLabel,
          ),
          separator: l10n?.spacedDot ?? ' - ',
          style: $styles.text.metaDense.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// 副标题字段：来源 · 作者 · 播放进度 · 观看时间
///
/// 历史条目没有播放量（media 表无该列），播放量与上传时间都不适用于「回看」
/// 这个语境，因此只留来源、作者、播放进度与观看时间。
///
/// 优先级与显示顺序分开：一行放不下时先丢作者，再丢来源——作者名常常已经
/// 出现在标题里，而「已观看 00:12」和观看时间是这一页存在的理由，不能被
/// 省略号吃掉（#682）。
List<MetadataPart> _subtitleParts(
  VideoModel video, {
  required String? sourceLabel,
  required String viewedAt,
  required String? progressLabel,
}) {
  final creator = video.creatorProfileName;
  return [
    if (sourceLabel != null && sourceLabel.isNotEmpty)
      MetadataPart(sourceLabel, priority: 2),
    if (creator != null && creator.isNotEmpty)
      MetadataPart(creator, priority: 1),
    if (progressLabel != null) MetadataPart(progressLabel, priority: 4),
    MetadataPart(viewedAt, priority: 3),
  ];
}

/// Formats saved progress without requiring a duration in the media cache.
String? _formatProgress(
  MediaHistoryProgress? progress,
  AppLocalizations? l10n,
) {
  if (progress == null) return null;
  if (progress.completed) return l10n?.finishedWatching ?? 'Finished';
  final seconds = progress.progressSeconds;
  final formatted = VideoCard.formatDuration(seconds);
  if (formatted.isEmpty) return null;
  return l10n?.watchedDuration(formatted);
}

/// 观看时间的相对表述
///
/// 用相对表述而不是绝对日期：历史是「回看」场景，「昨天 / 3 天前」比
/// 「2026-10-02」更快传达新旧顺序。超过一周落到日期，跨年补上年份。
String _formatViewedAt(DateTime viewedAt, AppLocalizations? l10n) {
  // ⚡ Bolt Optimization: Instantiate system clock time once per row format.
  final now = DateTime.now();
  final difference = now.difference(viewedAt);
  if (difference.inMinutes < 1) return l10n?.justNow ?? 'Just now';
  if (difference.inHours < 1) {
    return l10n?.minutesAgo(difference.inMinutes) ?? 'Just now';
  }
  if (difference.inDays < 1) {
    return l10n?.hoursAgo(difference.inHours) ?? 'Earlier today';
  }
  if (difference.inDays < 7) {
    return l10n?.daysAgo(difference.inDays) ?? 'This week';
  }
  final sameYear = viewedAt.year == now.year;
  final month = viewedAt.month.toString().padLeft(2, '0');
  final day = viewedAt.day.toString().padLeft(2, '0');
  return sameYear ? '$month-$day' : '${viewedAt.year}-$month-$day';
}
