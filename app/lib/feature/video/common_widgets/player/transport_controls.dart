part of '../video_player.dart';

/// 播放传输控制：上一个 / 播放暂停 / 下一个 / 循环模式 / 队列。
///
/// 播放按钮在播放结束后切换为「重播」，让内嵌播放器在没有进度条拖动
/// 的情况下也能重播（#888）。队列序号不在这里重复显示——队列面板标题
/// 已经给出条目数（#737）。
///
/// 上一个 / 下一个 / 循环模式只在播放队列真正驱动播放时出现：单条视频没有
/// 可切换的条目，这三个按钮既没有作用，又会占掉控制行本就紧张的水平空间
/// （#1219）。队列入口常驻，空队列也要能打开面板看清状态。
///
/// 只订阅播放状态与队列，位置更新不会重建这一簇。
///
/// 只返回按钮本身，不画行底色：这一簇既可能独占一行，也可能与次要控制并排
/// （#1144），行容器由调用方提供。
class const _TransportControls({
  required final MediaPlaybackController controller,
  final int unavailableCount = 0,

  /// 循环模式按钮是否留在本簇里。
  ///
  /// 紧凑控制行把它收进溢出菜单（#1216），主行只保留传输与队列入口。
  final bool includeQueueMode = true,
}) extends StatefulWidget {
  @override
  State<_TransportControls> createState() => _TransportControlsState();
}

class _TransportControlsState() extends State<_TransportControls> {
  StreamSubscription<(int, PlaybackQueueMode, bool, bool)>? _subscription;
  StreamSubscription<List<PlaybackQueueItem>>? _queueSubscription;
  PlaybackState? _state;
  bool _queueActive = false;

  @override
  void initState() {
    super.initState();
    _state = widget.controller.state;
    _queueActive = widget.controller.isQueueActive;
    _queueSubscription = widget.controller.queueItemStates.listen((_) {
      if (!mounted) return;
      setState(() => _queueActive = widget.controller.isQueueActive);
    });
    // 只消费队列与播放开关；位置 tick 等无关字段变化不应重建控制条。
    _subscription = widget.controller.states
        .select(
          (state) => (
            state.queueLength,
            state.queueMode,
            state.isPlaying,
            state.isCompleted,
          ),
        )
        .listen((_) {
          if (!mounted) return;
          setState(() => _state = widget.controller.state);
        });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _queueSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = _state;
    final queueActive = _queueActive;
    final currentQueueMode = state?.queueMode ?? PlaybackQueueMode.none;

    return Row(
      // 并排放进 Wrap 时必须按内容宽度收缩，不能把整行宽度占满。
      mainAxisSize: MainAxisSize.min,
      children: [
        if (queueActive)
          IconButton(
            tooltip: l10n?.previousItem ?? 'Previous',
            iconSize: 22,
            color: $styles.colors.onSurfaceVariant,
            onPressed: () {
              HapticFeedback.lightImpact();
              widget.controller.previous();
            },
            icon: Icon(AppIcons.skipPrevious),
          ),
        IconButton(
          tooltip: _playTooltip(l10n, state),
          iconSize: 28,
          color: $styles.colors.onSurface,
          onPressed: () {
            HapticFeedback.lightImpact();
            final playing = state?.isPlaying ?? false;
            final completed = state?.isCompleted ?? false;
            unawaited(
              playing && !completed
                  ? widget.controller.pause()
                  : widget.controller.play(),
            );
          },
          icon: Icon(_playIcon(state)),
        ),
        if (queueActive) ...[
          IconButton(
            tooltip: l10n?.nextItem ?? 'Next',
            iconSize: 22,
            color: $styles.colors.onSurfaceVariant,
            onPressed: () {
              HapticFeedback.lightImpact();
              widget.controller.next();
            },
            icon: Icon(AppIcons.skipNext),
          ),
          if (widget.includeQueueMode) ...[
            Gap($styles.insets.xs),
            IconButton(
              tooltip: _queueModeTooltip(l10n, currentQueueMode),
              iconSize: 20,
              color: $styles.colors.onSurfaceVariant,
              onPressed: () {
                HapticFeedback.lightImpact();
                widget.controller.setQueueMode(
                  _nextQueueMode(currentQueueMode),
                );
              },
              icon: Icon(_queueModeIcon(currentQueueMode)),
            ),
          ],
        ],
        IconButton(
          tooltip: l10n?.playbackQueue ?? 'Playback queue',
          iconSize: 20,
          color: $styles.colors.onSurfaceVariant,
          onPressed: () => showPlaybackQueueSheet(
            context,
            controller: widget.controller,
            unavailableCount: widget.unavailableCount,
          ),
          icon: const Icon(AppIcons.queue),
        ),
      ],
    );
  }

  String _playTooltip(AppLocalizations? l10n, PlaybackState? state) {
    if (state?.isCompleted ?? false) return l10n?.replay ?? 'Replay';
    if (state?.isPlaying ?? false) return l10n?.pause ?? 'Pause';
    return l10n?.play ?? 'Play';
  }

  IconData _playIcon(PlaybackState? state) {
    if (state?.isCompleted ?? false) return AppIcons.replay;
    if (state?.isPlaying ?? false) return AppIcons.pause;
    return AppIcons.play;
  }
}

PlaybackQueueMode _nextQueueMode(PlaybackQueueMode current) {
  switch (current) {
    case PlaybackQueueMode.none:
      return PlaybackQueueMode.single;
    case PlaybackQueueMode.single:
      return PlaybackQueueMode.loop;
    case PlaybackQueueMode.loop:
      return PlaybackQueueMode.none;
  }
}

String _queueModeTooltip(AppLocalizations? l10n, PlaybackQueueMode mode) {
  switch (mode) {
    case PlaybackQueueMode.none:
      return l10n?.loopOff ?? 'Loop off';
    case PlaybackQueueMode.single:
      return l10n?.loopOne ?? 'Loop one';
    case PlaybackQueueMode.loop:
      return l10n?.loopQueue ?? 'Loop queue';
  }
}

IconData _queueModeIcon(PlaybackQueueMode mode) {
  switch (mode) {
    case PlaybackQueueMode.none:
      return AppIcons.repeatOff;
    case PlaybackQueueMode.single:
      return AppIcons.repeatOne;
    case PlaybackQueueMode.loop:
      return AppIcons.repeatQueue;
  }
}
