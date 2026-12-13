import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/localization_file/app_localizations.dart';
import '../../../../main.dart';
import '../../bloc/video_bloc.dart';
import '../../player/media_playback_controller.dart';
import 'video_info_formatters.dart';

class const ChaptersSection({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final chapters = context.select<VideoBloc, List<VideoChapter>?>(
      (bloc) => bloc.state.videoDetail?.chapters,
    );
    if (chapters == null || chapters.isEmpty) {
      return const SizedBox.shrink();
    }
    final playbackController = context.read<MediaPlaybackController>();
    // 时长来自播放器，而不是 bloc；订阅 `states` 才能让「能否跳转」在源给出
    // 时长后翻转，避免把首帧的零时长一直当成不可跳转。
    // 只消费 `duration`：收窄并 `distinct()`，否则播放期间 position 每 tick
    // 都会重建整段章节列表。
    return StreamBuilder<Duration>(
      stream: playbackController.states
          .map((state) => state.duration)
          .distinct(),
      initialData: playbackController.state.duration,
      builder: (context, snapshot) {
        final canSeek = (snapshot.data ?? Duration.zero) > Duration.zero;
        return Container(
          margin: EdgeInsets.only(top: $styles.insets.md),
          padding: EdgeInsets.all($styles.insets.xs),
          decoration: BoxDecoration(
            color: $styles.colors.surface,
            borderRadius: BorderRadius.circular($styles.corners.md),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.chapters,
                style: $styles.text.labelDense.copyWith(
                  color: $styles.colors.onSurfaceStrong,
                ),
              ),
              const Gap(8),
              for (final chapter in chapters)
                _ChapterItem(
                  chapter: chapter,
                  playbackController: playbackController,
                  canSeek: canSeek,
                ),
            ],
          ),
        );
      },
    );
  }
}

class const _ChapterItem({
  required final VideoChapter chapter,
  required final MediaPlaybackController playbackController,
  required final bool canSeek,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final target = Duration(seconds: chapter.startSeconds);
    final formattedTime = formatVideoInfoDuration(chapter.startSeconds);
    final semanticLabel = '$formattedTime ${chapter.title}'.trim();
    // `excludeSemantics: true` drops the InkWell's tap action, so the same
    // callback has to be declared on the Semantics node as well.
    void jumpToChapter() {
      HapticFeedback.lightImpact();
      // 时长未知（媒体未打开）时不给跳转，否则会 seek 到无效位置。
      final duration = playbackController.state.duration;
      if (duration <= Duration.zero) return;
      playbackController.seek(target > duration ? duration : target);
    }

    final jumpHandler = canSeek ? jumpToChapter : null;

    return Tooltip(
      message: semanticLabel,
      child: Semantics(
        button: canSeek,
        enabled: canSeek,
        label: semanticLabel,
        onTap: jumpHandler,
        excludeSemantics: true,
        child: InkWell(
          onTap: jumpHandler,
          borderRadius: BorderRadius.circular($styles.corners.sm),
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: $styles.insets.xxs,
              horizontal: $styles.insets.xs,
            ),
            child: Row(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 44),
                  child: Text(
                    formattedTime,
                    maxLines: 1,
                    style: $styles.text.labelDenseSmall.copyWith(
                      color: $styles.colors.accentText,
                    ),
                  ),
                ),
                const Gap(8),
                Expanded(
                  child: Text(
                    chapter.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: $styles.text.bodyDense.copyWith(
                      color: $styles.colors.onSurface,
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

/// 合集入口：视频属于某个 UGC 合集时展示，点击进入远端播放列表页。
///
/// 合集是否存在完全由服务源决定：不支持合集的源（如 YouTube）返回 null，
