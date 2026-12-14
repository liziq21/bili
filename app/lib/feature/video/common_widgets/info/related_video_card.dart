import 'dart:async';

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gap/gap.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/repository/video_detail_repository.dart';
import '../../../../design/design.dart';
import '../../../../l10n/localization_file/app_localizations.dart';
import '../../../../main.dart';
import '../../../../routing/router.dart';
import '../../../../player/media_playback_controller.dart';
import 'queue_add_controller.dart';
import 'video_info_formatters.dart';

class const RelatedVideoCard({super.key, required final VideoModel video})
    extends StatefulWidget {
  @override
  State<RelatedVideoCard> createState() => _RelatedVideoCardState();
}

class _RelatedVideoCardState() extends State<RelatedVideoCard> {
  bool _isAddingToQueue = false;
  final _log = Logger('RelatedVideoCard');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final video = widget.video;
    final queueAddController = context.queueAddController;

    return Container(
      margin: EdgeInsets.only(bottom: $styles.insets.xs),
      child: Material(
        color: $styles.colors.surface,
        borderRadius: BorderRadius.circular($styles.corners.md),
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          button: true,
          label:
              '${video.title}, ${video.creatorProfileName ?? ''} '
              '${formatVideoInfoCount(video.viewCount ?? 0, l10n)}',
          child: InkWell(
            onTap: _openVideo,
            child: Padding(
              padding: EdgeInsets.all($styles.insets.xxs),
              child: Row(
                children: [
                  _RelatedVideoThumbnail(video: video),
                  Gap($styles.insets.xs),
                  Expanded(
                    child: _RelatedVideoMetadata(video: video, l10n: l10n),
                  ),
                  if (queueAddController != null)
                    _RelatedVideoQueueButton(
                      isAdding: _isAddingToQueue,
                      onPressed: () =>
                          unawaited(_addToQueue(queueAddController, l10n)),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openVideo() {
    HapticFeedback.lightImpact();
    final source = context.read<MediaSource?>()?.id;
    context.navigateToVideo(widget.video.id, source: source);
  }

  Future<void> _addToQueue(
    QueueAddController controller,
    AppLocalizations l10n,
  ) async {
    unawaited(HapticFeedback.lightImpact());
    setState(() => _isAddingToQueue = true);
    final video = widget.video;
    final repository = context.read<VideoDetailRepository>();
    final playback = context.read<MediaPlaybackController>();
    final messenger = ScaffoldMessenger.of(context);
    var success = false;
    try {
      success = await controller.addVideoToQueue(
        video.id,
        repository,
        playback,
      );
      if (success) {
        playback.updateQueueItemMetadata(
          videoId: video.id,
          title: video.title,
          creatorName: video.creatorProfileName,
          thumbnailUrl: video.thumbnailUrl,
        );
      }
    } on Object catch (error, stackTrace) {
      // The controller contract reports expected failures as false; this path
      // covers an unexpected throw so the button cannot stay in loading state.
      _log.warning('Failed to add related video to queue', error, stackTrace);
    } finally {
      if (mounted) {
        setState(() => _isAddingToQueue = false);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              success ? l10n.addedToPlayQueue : l10n.addToQueueFailed,
            ),
            duration: $styles.snackBarDuration,
          ),
        );
      }
    }
  }
}

/// 缩略图与时长角标。
class const _RelatedVideoThumbnail({required final VideoModel video})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final thumbnailUrl = video.thumbnailUrl;
    final hasThumbnail = thumbnailUrl != null && thumbnailUrl.isNotEmpty;
    Widget placeholder() => Icon(
      AppIcons.playCircle,
      color: $styles.colors.onScrim.withValues(alpha: 0.7),
      size: 28,
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular($styles.corners.sm),
      child: Stack(
        children: [
          Container(
            width: 120,
            height: 68,
            color: $styles.colors.surfaceContainerHighest,
            // ⚡ Bolt Optimization: Replace un-cached, un-bounded Image.network
            // with CachedNetworkImage and memCacheWidth: 320.
            // Display size is 120x68px. Capping decode resolution to 320px
            // prevents decoding full 1080p/4K network thumbnail images into GPU RAM,
            // saving ~4MB-16MB RAM per item and eliminating raster thread decode jank during list scroll.
            child: hasThumbnail
                ? CachedNetworkImage(
                    imageUrl: thumbnailUrl,
                    memCacheWidth: 320,
                    fit: BoxFit.cover,
                    errorBuilder: (context, url, error) => placeholder(),
                  )
                : placeholder(),
          ),
          if (video.duration != null && video.duration! > 0)
            Positioned(
              right: 4,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: $styles.colors.scrim.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  formatVideoInfoDuration(video.duration),
                  style: $styles.text.labelDenseSmall.copyWith(
                    color: $styles.colors.onScrim,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 标题、UP 主与播放量。
class const _RelatedVideoMetadata({
  required final VideoModel video,
  required final AppLocalizations l10n,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        video.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: $styles.text.labelDense.copyWith(
          color: $styles.colors.onSurfaceStrong,
          height: 1.25,
        ),
      ),
      const Gap(4),
      Text(
        '${video.creatorProfileName ?? ''} ${l10n.dotSeparator} '
        '${formatVideoInfoCount(video.viewCount ?? 0, l10n)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: $styles.text.metaDense.copyWith(
          color: $styles.colors.onSurfaceVariant,
        ),
      ),
    ],
  );
}

/// 「加入播放队列」按钮；无 controller 时调用方不挂载本 widget。
class const _RelatedVideoQueueButton({
  required final bool isAdding,
  required final VoidCallback onPressed,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return IconButton(
      icon: isAdding
          ? SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: $styles.colors.accentText,
              ),
            )
          : const Icon(AppIcons.playlistAdd),
      tooltip: isAdding ? l10n.addingToQueue : l10n.addToPlayQueue,
      iconSize: 20,
      color: $styles.colors.accentText,
      onPressed: isAdding ? null : onPressed,
    );
  }
}
