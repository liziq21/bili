import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../domain/sleep_timer_action.dart';
import '../player/media_playback_controller.dart';

/// 睡眠定时器状态机：倒计时归零时按 [SleepTimerAction] 停播。
///
/// 单独存在是为了让倒计时逻辑可以被单元测试直接驱动，不必渲染 UI。
/// 生命周期归播放器所有，控制栏重建不会打断倒计时，见 [SleepTimerScope]。
class SleepTimerController(
  final MediaPlaybackController _controller, {

  /// 剩余时间进入最后一分钟时回调一次；总时长不超过一分钟时不回调。
  final Future<void> Function()? onEndingSoon,

  /// [SleepTimerAction.exitPlayer] 到点时回调，用于关闭播放器。
  final VoidCallback? onExitPlayer,

  /// 定时器被取消、重设或释放时回调，用于撤掉已经发出的提醒。
  final VoidCallback? onCanceled,
}) extends ChangeNotifier {
  this {
    // 队列可能已经播到中间，从当前序号起算，避免把「同一条播完」误判成换条。
    _queueIndex = _controller.state.currentIndex;
    _queueLength = _controller.state.queueLength;
    _queueGeneration = _controller.state.queueGeneration;
    _subscription = _controller.states.listen(_onState);
  }

  Timer? _timer;
  StreamSubscription<PlaybackState>? _subscription;

  /// 剩余时间，未启动时为 null。
  Duration? _remaining;

  Duration? get remaining => _remaining;

  /// 启动时选中的档位（分钟），用于弹窗标记当前项。
  int? _selectedMinutes;

  int? get selectedMinutes => _selectedMinutes;

  /// 启动时选择的归零行为，用于弹窗标记当前项。
  SleepTimerAction get action => _action;
  SleepTimerAction _action = SleepTimerAction.pauseNow;

  /// 计时已归零、但要等当前这条播完才真正停。
  bool get pendingAfterCurrent => _pendingStop;
  bool _pendingStop = false;

  /// 最近一次读到的队列序号，用来判定「要进下一条了」。
  int _queueIndex = 0;

  /// 最近一次读到的队列长度，用来区分「换条」与「队列内删条目」。
  int _queueLength = 0;

  /// 最近一次读到的队列身份，用来判定队列是否被换掉。
  int _queueGeneration = 0;

  /// 本次倒计时的总时长，用来判断是否值得发「最后一分钟」提醒。
  Duration _total = Duration.zero;

  bool _warned = false;

  /// 是否正在计时或等待生效。
  bool get isActive => _timer != null || _pendingStop;

  /// 按分钟启动倒计时。
  void start(
    int minutes, {
    SleepTimerAction action = SleepTimerAction.pauseNow,
  }) {
    cancel();
    _selectedMinutes = minutes;
    _action = action;
    _total = Duration(minutes: minutes);
    _remaining = _total;
    notifyListeners();
    _timer = Timer.periodic(const Duration(seconds: 1), _tick);
  }

  void _tick(Timer timer) {
    final remaining = _remaining;
    if (remaining == null) {
      timer.cancel();
      return;
    }
    final next = remaining - const Duration(seconds: 1);
    _maybeWarnEndingSoon(next);
    if (next <= Duration.zero) {
      // 到点：不清档位标记，让弹窗显示上次选择。
      _remaining = null;
      timer.cancel();
      _timer = null;
      switch (_action) {
        case SleepTimerAction.pauseNow:
          unawaited(_pause());
        case SleepTimerAction.afterCurrent:
          _armAfterCurrent();
        case SleepTimerAction.exitPlayer:
          // 先等暂停落地再关页面：页面一关，控制器随之释放，暂停可能丢。
          unawaited(_pauseThenExit());
      }
      notifyListeners();
      return;
    }
    _remaining = next;
    notifyListeners();
  }

  Future<void> _pause() async {
    try {
      await _controller.pause();
    } on Object catch (_) {
      // 暂停失败不打断定时器流程；关闭页面的动作仍然继续。
    }
  }

  Future<void> _pauseThenExit() async {
    await _pause();
    onExitPlayer?.call();
  }

  /// 剩余时间进入最后一分钟时提醒一次。
  ///
  /// 总时长本来就不到一分钟时立刻提醒没有意义，故只在 [_total] 更长时触发。
  /// `afterCurrent` 到点并不会立刻停播，提醒「一分钟后停止」会是假消息。
  void _maybeWarnEndingSoon(Duration next) {
    if (_warned ||
        _action == SleepTimerAction.afterCurrent ||
        _total <= const Duration(minutes: 1) ||
        next > const Duration(minutes: 1) ||
        next <= Duration.zero) {
      return;
    }
    // 越过最后一分钟这一刻就定性：暂停期间不补发。倒计时照走，恢复播放时
    // 剩余可能已不足一分钟，那时再说「一分钟后停止」就是假消息。
    _warned = true;
    final state = _controller.state;
    if (!state.isPlaying && !state.isBuffering) return;
    unawaited(onEndingSoon?.call() ?? Future<void>.value());
  }

  /// 进入「等这条播完」的等待，并以归零这一刻的播放状态为基准。
  void _armAfterCurrent() {
    final state = _controller.state;
    // 归零时这条已经播完、或根本没有可等的条目：直接生效，
    // 别留下会停下一次播放的标记。
    if (state.queueLength == 0 || _isLastItemFinished(state)) {
      unawaited(_pause());
      return;
    }
    _queueIndex = state.currentIndex;
    _queueLength = state.queueLength;
    _queueGeneration = state.queueGeneration;
    _pendingStop = true;
  }

  /// 「播完这条再停」的收尾判定。
  ///
  /// 队列前进时停住，不再进入下一条；最后一条自然播完、或队列被换掉时结束
  /// 等待。只在 [PlaybackState.isCompleted] 或换条时才动作，用户手动暂停
  /// 不会被误当成播完。
  void _onState(PlaybackState state) {
    if (!_pendingStop) {
      _queueIndex = state.currentIndex;
      _queueLength = state.queueLength;
      _queueGeneration = state.queueGeneration;
      return;
    }
    // 队列被换掉（含切到单条播放）：等的那条已经不在了，定时到此结束。
    // 留着标记会把新队列的第一条也立刻暂停。队列内增删条目不算换队列。
    if (state.queueGeneration != _queueGeneration) {
      _settleAfterCurrent(pause: false);
      return;
    }
    // 队列被清空：没有「这条」可等了。
    if (state.queueLength == 0) {
      _settleAfterCurrent(pause: false);
      return;
    }
    if (state.currentIndex != _queueIndex) {
      // 删掉当前条之前的条目会让序号整体前移，当前这条并没有换：按新序号继续等。
      if (state.currentIndex < _queueIndex &&
          state.queueLength < _queueLength) {
        _queueIndex = state.currentIndex;
        _queueLength = state.queueLength;
        return;
      }
      _settleAfterCurrent();
      return;
    }
    _queueIndex = state.currentIndex;
    _queueLength = state.queueLength;
    // 最后一条自然播完：队列不会再有下一条，定时到此为止。
    if (_isLastItemFinished(state)) _settleAfterCurrent();
  }

  /// 当前这条是否已播完、且后面没有下一条。
  bool _isLastItemFinished(PlaybackState state) =>
      state.isCompleted && state.currentIndex >= state.queueLength - 1;

  /// 结束「播完这条再停」的等待：清掉待生效标记，避免残留标记停下一次播放。
  void _settleAfterCurrent({bool pause = true}) {
    _pendingStop = false;
    if (pause) unawaited(_pause());
    notifyListeners();
  }

  /// 取消计时。档位标记与待生效标记一并清掉，与「未启动」状态对齐。
  void cancel() {
    final hadState = isActive || _warned;
    _timer?.cancel();
    _timer = null;
    _remaining = null;
    _selectedMinutes = null;
    _pendingStop = false;
    _action = SleepTimerAction.pauseNow;
    _total = Duration.zero;
    _warned = false;
    if (hadState) onCanceled?.call();
    notifyListeners();
  }

  /// 控制器是否已释放。弹层挂在 Navigator 上，可能比持有本控制器的 widget
  /// 活得更久，回调据此避免再驱动一个已释放的控制器。
  bool get isDisposed => _disposed;
  bool _disposed = false;

  @override
  void dispose() {
    final hadState = isActive || _warned;
    _timer?.cancel();
    unawaited(_subscription?.cancel());
    if (hadState) onCanceled?.call();
    _disposed = true;
    super.dispose();
  }
}
