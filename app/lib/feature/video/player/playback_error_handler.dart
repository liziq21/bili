import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';

import 'playback_error.dart';

/// 一次播放错误分类后的处理结果。
@immutable
class const PlaybackErrorOutcome({
  /// 归一化后的错误，UI 与日志都消费它。
  required final MediaPlaybackException error,

  /// 是否已排入一次自动重试。
  final bool isRetrying = false,

  /// 本次错误用掉的重试次数；未重试时为 0。
  final int attempt = 0,
}) extends Equatable {
  @override
  List<Object?> get props => [error, isRetrying, attempt];
}

/// 延迟执行一次动作并允许取消。
///
/// 默认实现就是 [Timer]；测试注入手动触发的版本，自动重试因此不必等真实时间。
typedef RetryTimerFactory = Timer Function(
  Duration delay,
  void Function() action,
);

/// 播放错误的分类、重试预算与代际校验。
///
/// 播放器以事件流异步报错，重试只在「错误仍属于同一次播放」时才允许触发。
/// 这段判断原先和播放器生命周期挤在同一个类里，无法脱离原生播放器验证。
final class PlaybackErrorHandler({
  /// 自动重试配置。只有网络错误会自动重试，其余留给用户手动处理。
  required final PlaybackRetryPolicy policy,
  final RetryTimerFactory? timerFactory,
}) {
  final RetryTimerFactory _timerFactory = timerFactory ?? Timer.new;
  Timer? _timer;
  int _attempt = 0;
  bool _isRetrying = false;

  /// 已用掉的重试次数，从 1 开始；未重试时为 0。
  int get attempt => _attempt;

  /// 是否已排入或正在执行一次自动重试。
  bool get isRetrying => _isRetrying;

  /// 分类 [error]，必要时排入一次自动重试。
  ///
  /// [canRetryStream] 为 false 表示当前没有可重开的媒体；[isStillCurrent]
  /// 在定时器触发时校验错误仍属于同一次播放，换媒体或换条目后旧定时器不得
  /// 重开新条目。
  PlaybackErrorOutcome report(
    Object error, {
    required bool canRetryStream,
    required bool Function() isStillCurrent,
    required void Function() retry,
  }) {
    final playbackError = error is MediaPlaybackException
        ? error
        : MediaPlaybackException.fromMessage(error.toString());
    final canRetry =
        canRetryStream &&
        policy.shouldAutomaticallyRetry(playbackError) &&
        _attempt < policy.maxRetries;
    if (!canRetry) {
      _isRetrying = false;
      // 预算用尽时仍要报出已用次数：界面据此显示「重试 2/2」。
      return PlaybackErrorOutcome(error: playbackError, attempt: _attempt);
    }

    _timer?.cancel();
    final attempt = ++_attempt;
    final delay = policy.delayForRetry(attempt);
    _isRetrying = true;
    _timer = _timerFactory(delay, () {
      _timer = null;
      if (!isStillCurrent()) return;
      // 等待期间可能又报来一次不可重试的错误，那会把标志清掉但留下定时器；
      // 重试真正开始时必须重新标记，否则播放恢复后错误遮罩不会被清。
      _isRetrying = true;
      retry();
    });
    return PlaybackErrorOutcome(
      error: playbackError,
      isRetrying: true,
      attempt: attempt,
    );
  }

  /// 取消等待中的重试并清零预算。
  ///
  /// 播放恢复、用户手动重试或换媒体后调用：新会话不该继承上一次的重试预算。
  void reset() {
    _timer?.cancel();
    _timer = null;
    _attempt = 0;
    _isRetrying = false;
  }
}
