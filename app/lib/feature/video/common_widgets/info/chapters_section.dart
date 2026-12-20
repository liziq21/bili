import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/localization_file/app_localizations.dart';
import '../../../../main.dart';
import '../../bloc/video_bloc.dart';
import '../../../../player/media_playback_controller.dart';
import 'video_info_formatters.dart';

class const ChaptersSection({super.key}) extends StatefulWidget {
  @override
  State<ChaptersSection> createState() => _ChaptersSectionState();
}

class _ChaptersSectionState() extends State<ChaptersSection> {
  MediaPlaybackController? _playbackController;
  Stream<Duration>? _durations;

  /// 派生流按控制器实例缓存：每次 build 新建会让 StreamBuilder 退订重订，
  /// 父级任何 rebuild 都会白白重放一次订阅。
  Stream<Duration> _durationsOf(MediaPlaybackController playbackController) {
    if (!identical(playbackController, _playbackController)) {
      _playbackController = playbackController;
      // 时长来自播放器，而不是 bloc；订阅 `states` 才能让「能否跳转」在源
      // 给出时长后翻转，避免把首帧的零时长一直当成不可跳转。
      // 只消费 `duration`：收窄并 `distinct()`，否则播放期间 position 每
      // tick 都会重建整段章节列表。
      _durations = playbackController.states
          .map((state) => state.duration)
          .distinct();
    }
    return _durations!;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final chapters = context.select<VideoBloc, List<VideoChapter>?>(
      (bloc) => bloc.state.videoDetail?.chapters,
    );
    if (chapters == null || chapters.isEmpty) {
      return const SizedBox.shrink();
    }
    // 依赖而不是 read：控制器实例被替换时本组件要重建，才能切换到新的流。
    // 没有章节时不解析控制器——此时不需要它，也不该要求上层提供。
    final playbackController = context.watch<MediaPlaybackController>();
    final durations = _durationsOf(playbackController);
    return StreamBuilder<Duration>(
      // 换控制器时重建：旧播放器的时长快照不能带到新实例上，否则要等新
      // 播放器下一次上报状态，章节会短暂停留在上一个媒体的可跳转状态。
      key: ValueKey(playbackController),
      stream: durations,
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
