part of '../video_player.dart';

/// 播放传输控制：上一个 / 播放暂停 / 下一个 / 循环模式 / 队列。
///
/// 播放按钮在播放结束后切换为「重播」，让内嵌播放器在没有进度条拖动
/// 的情况下也能重播（#888）。队列序号不在这里重复显示——队列面板标题
/// 已经给出条目数（#737）。
///
/// 只订阅播放状态与队列，位置更新不会重建这一簇。
class const _TransportControls({
  required final MediaPlaybackController controller,
  final int unavailableCount = 0,
}) extends StatefulWidget {
  @override
  State<_TransportControls> createState() => _TransportControlsState();
}

class _TransportControlsState() extends State<_TransportControls> {
  StreamSubscription<(int, PlaybackQueueMode, bool, bool)>? _subscription;
  StreamSubscription<List<PlaybackQueueItem>>? _queueSubscription;
  PlaybackState? _state;
  List<PlaybackQueueItem> _queueItems = const [];

  @override
  void initState() {
    super.initState();
    _state = widget.controller.state;
    _queueItems = widget.controller.queueItems;
    _queueSubscription = widget.controller.queueItemStates.listen((items) {
      if (!mounted) return;
      setState(() => _queueItems = items);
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
    final queueActive =
        _queueItems.isNotEmpty || (state != null && state.queueLength > 0);
    final currentQueueMode = state?.queueMode ?? PlaybackQueueMode.none;

    return Container(
      color: $styles.colors.surface,
      padding: EdgeInsets.symmetric(
        horizontal: $styles.insets.sm,
        vertical: $styles.insets.xs,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: l10n?.previousItem ?? 'Previous',
            iconSize: 22,
            color: $styles.colors.onSurfaceVariant,
            onPressed: queueActive
                ? () {
                    HapticFeedback.lightImpact();
                    widget.controller.previous();
                  }
                : null,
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
          IconButton(
            tooltip: l10n?.nextItem ?? 'Next',
            iconSize: 22,
            color: $styles.colors.onSurfaceVariant,
            onPressed: queueActive
                ? () {
                    HapticFeedback.lightImpact();
                    widget.controller.next();
                  }
                : null,
            icon: Icon(AppIcons.skipNext),
          ),
          Gap($styles.insets.xs),
          IconButton(
            tooltip: _queueModeTooltip(l10n, currentQueueMode),
            iconSize: 20,
            color: $styles.colors.onSurfaceVariant,
            onPressed: queueActive
                ? () {
                    HapticFeedback.lightImpact();
                    widget.controller.setQueueMode(
                      _nextQueueMode(currentQueueMode),
                    );
                  }
                : null,
            icon: Icon(_queueModeIcon(currentQueueMode)),
          ),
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
      ),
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
}
