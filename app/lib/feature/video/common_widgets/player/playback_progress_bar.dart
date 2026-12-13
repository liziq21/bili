part of '../video_player.dart';

/// 内嵌播放器底部的进度条：当前时间 / 可拖动进度 / 总时长（#665）。
///
/// 自己订阅 [MediaPlaybackController.states]，让位置更新只重建这一行，不牵动
/// 整条控制栏。
///
/// 拖动期间由 [_dragMilliseconds] 接管显示，松手后继续由
/// [_pendingSeekMilliseconds] 接管，直到播放器回报的位置追到目标附近：seek
/// 是异步的，立刻放开会让滑块先跳回旧位置再跳回来。换片（时长变化）时旧目标
/// 直接丢弃，避免把上一段的目标 seek 到新媒体上。
class const _PlaybackProgressBar({
  required final MediaPlaybackController controller,
}) extends StatefulWidget {
  @override
  State<_PlaybackProgressBar> createState() => _PlaybackProgressBarState();
}

class _PlaybackProgressBarState() extends State<_PlaybackProgressBar> {
  /// seek 后位置回报与目标的允许偏差；播放器按关键帧对齐，不会精确落在目标上。
  static const _seekSettleTolerance = Duration(seconds: 1);

  /// seek 迟迟没有回报时放弃保持目标位置，回到播放器的真实位置。
  static const _seekSettleTimeout = Duration(seconds: 3);

  late PlaybackState _state = widget.controller.state;
  StreamSubscription<PlaybackState>? _subscription;
  Timer? _settleTimer;
  double? _dragMilliseconds;
  double? _pendingSeekMilliseconds;
  Duration? _dragDuration;

  @override
  void initState() {
    super.initState();
    _subscription = widget.controller.states.listen(_onState);
  }

  @override
  void dispose() {
    _settleTimer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  void _onState(PlaybackState state) {
    if (!mounted) return;
    setState(() {
      _state = state;
      if (_pendingSeekMilliseconds == null) return;
      // 时长变了说明换了媒体：旧拖动目标对新媒体没有意义。
      if (_dragDuration != null && state.duration != _dragDuration) {
        _clearSeek();
        return;
      }
      final drift = (state.position.inMilliseconds - _pendingSeekMilliseconds!)
          .abs();
      if (drift <= _seekSettleTolerance.inMilliseconds) _clearSeek();
    });
  }

  void _clearSeek() {
    _dragMilliseconds = null;
    _pendingSeekMilliseconds = null;
    _dragDuration = null;
    _settleTimer?.cancel();
    _settleTimer = null;
  }

  void _onDragStart(double value) {
    setState(() {
      _dragMilliseconds = value;
      _dragDuration = _state.duration;
    });
  }

  void _onDragEnd(double value) {
    if (_dragDuration != null && _state.duration != _dragDuration) {
      setState(_clearSeek);
      return;
    }
    setState(() => _pendingSeekMilliseconds = value);
    _settleTimer?.cancel();
    _settleTimer = Timer(
      _seekSettleTimeout,
      () => mounted ? setState(_clearSeek) : null,
    );
    unawaited(widget.controller.seek(Duration(milliseconds: value.round())));
  }

  @override
  Widget build(BuildContext context) {
    final total = _state.duration.inMilliseconds.toDouble();
    final playable = total > 0;
    final position =
        (_dragMilliseconds ??
                _pendingSeekMilliseconds ??
                _state.position.inMilliseconds.toDouble())
            .clamp(0.0, playable ? total : 0.0);
    // 等宽数字：时间从 0:09 走到 0:10 时标签宽度不变，滑块不会被挤动。
    // bodySmall 自带的 fontFeatures 要保留（copyWith 是替换而不是追加）。
    final labelStyle = $styles.text.bodySmall.copyWith(
      color: $styles.colors.onSurfaceVariant,
      fontFeatures: [
        ...?$styles.text.bodySmall.fontFeatures,
        const FontFeature.tabularFigures(),
      ],
    );
    return Row(
      children: [
        ExcludeSemantics(
          child: Text(_formatPosition(position), style: labelStyle),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 2,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: MergeSemantics(
              child: Semantics(
                label: AppLocalizations.of(context)!.progress,
                child: Slider(
                  value: position,
                  max: playable ? total : 1,
                  onChanged: playable ? _onDragStart : null,
                  onChangeEnd: playable ? _onDragEnd : null,
                  semanticFormatterCallback: _formatPosition,
                ),
              ),
            ),
          ),
        ),
        ExcludeSemantics(
          child: Text(_formatPosition(total), style: labelStyle),
        ),
      ],
    );
  }
}

/// `m:ss`（不足一小时）或 `h:mm:ss`。
String _formatPosition(double milliseconds) {
  final seconds = math.max(0, (milliseconds / 1000).floor());
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final twoDigitSeconds = (seconds % 60).toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:$twoDigitSeconds';
  }
  return '$minutes:$twoDigitSeconds';
}
