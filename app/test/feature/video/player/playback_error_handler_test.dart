import 'dart:async';

import 'package:app/feature/video/player/playback_error.dart';
import 'package:app/feature/video/player/playback_error_handler.dart';
import 'package:test/test.dart';

/// 记录延迟与回调的定时器，测试自己决定何时触发。
class _ScheduledRetry(final Duration delay, final void Function() _action)
    implements Timer {
  bool _active = true;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;

  @override
  void cancel() => _active = false;

  void fire() {
    if (!_active) return;
    _active = false;
    _action();
  }
}

/// 手动推进的定时器工厂。
class _Scheduler() {
  final List<_ScheduledRetry> scheduled = [];

  Timer call(Duration delay, void Function() action) {
    final timer = _ScheduledRetry(delay, action);
    scheduled.add(timer);
    return timer;
  }

  _ScheduledRetry get latest => scheduled.last;
}

/// [PlaybackErrorHandler] 的自动重试规则。
///
/// 这些规则原先只能在原生播放器的编排里间接观察：重试预算、退避延迟和
/// 「错误是否仍属于当前媒体」的校验都不该依赖真实定时器与播放器。
void main() {
  const policy = PlaybackRetryPolicy(
    maxRetries: 2,
    initialDelay: Duration(seconds: 1),
    backoffMultiplier: 2,
    maxDelay: Duration(seconds: 8),
  );

  late _Scheduler scheduler;
  late PlaybackErrorHandler handler;

  setUp(() {
    scheduler = _Scheduler();
    handler = PlaybackErrorHandler(
      policy: policy,
      timerFactory: scheduler.call,
    );
  });

  PlaybackErrorOutcome report(
    Object error, {
    bool canRetryStream = true,
    bool isCurrent = true,
    void Function()? retry,
  }) => handler.report(
    error,
    canRetryStream: canRetryStream,
    isStillCurrent: () => isCurrent,
    retry: retry ?? () {},
  );

  group('PlaybackErrorHandler classification', () {
    test('normalizes a raw player message into a categorized error', () {
      final outcome = report('connection refused while opening media');

      expect(outcome.error.category, PlaybackErrorCategory.network);
    });

    test('keeps an already categorized error as is', () {
      final error = MediaPlaybackException.fromMessage('decoder rejected');

      final outcome = report(error);

      expect(outcome.error, same(error));
    });
  });

  group('PlaybackErrorHandler retry scheduling', () {
    test('schedules a network failure with the policy delay', () {
      final outcome = report('connection timed out');

      expect(outcome.isRetrying, isTrue);
      expect(outcome.attempt, 1);
      expect(scheduler.scheduled, hasLength(1));
      expect(scheduler.latest.delay, const Duration(seconds: 1));
      expect(handler.isRetrying, isTrue);
    });

    test('does not schedule a failure that is not retryable', () {
      final outcome = report('decoder rejected the codec');

      expect(outcome.isRetrying, isFalse);
      expect(outcome.attempt, 0);
      expect(scheduler.scheduled, isEmpty);
      expect(handler.isRetrying, isFalse);
    });

    test('does not schedule without a stream to reopen', () {
      final outcome = report('connection timed out', canRetryStream: false);

      expect(outcome.isRetrying, isFalse);
      expect(scheduler.scheduled, isEmpty);
    });

    test('runs the retry once the delay elapses', () {
      var retries = 0;

      report('connection timed out', retry: () => retries++);
      scheduler.latest.fire();

      expect(retries, 1);
    });

    test('drops a retry whose media is no longer current', () {
      var retries = 0;

      report('connection timed out', isCurrent: false, retry: () => retries++);
      scheduler.latest.fire();

      expect(retries, 0);
    });

    test('marks itself retrying again when a scheduled retry fires', () {
      var retries = 0;
      report('connection timed out', retry: () => retries++);
      // 等待期间又来一次不可重试的错误：标志被清掉，但定时器仍在。
      report('decoder rejected the codec');
      expect(handler.isRetrying, isFalse);

      scheduler.latest.fire();

      expect(retries, 1);
      expect(handler.isRetrying, isTrue);
    });

    test('backs off for the second attempt', () {
      report('connection timed out');
      scheduler.latest.fire();

      final second = report('connection timed out again');

      expect(second.attempt, 2);
      expect(scheduler.latest.delay, const Duration(seconds: 2));
    });

    test('stops scheduling once the budget is spent', () {
      report('connection timed out');
      scheduler.latest.fire();
      report('connection timed out again');
      scheduler.latest.fire();

      final third = report('connection timed out a third time');

      expect(third.isRetrying, isFalse);
      expect(third.attempt, 2);
      expect(scheduler.scheduled, hasLength(2));
    });

    test('a newer error replaces the pending retry instead of stacking', () {
      report('connection timed out');
      final first = scheduler.latest;

      report('connection timed out again');

      expect(first.isActive, isFalse);
      expect(scheduler.scheduled, hasLength(2));
    });
  });

  group('PlaybackErrorHandler reset', () {
    test('clears the budget and the pending retry', () {
      report('connection timed out');
      final timer = scheduler.latest;

      handler.reset();

      expect(handler.attempt, 0);
      expect(handler.isRetrying, isFalse);
      expect(timer.isActive, isFalse);
    });

    test('starts the budget over after a reset', () {
      report('connection timed out');
      scheduler.latest.fire();
      handler.reset();

      final outcome = report('connection timed out again');

      expect(outcome.attempt, 1);
    });
  });
}
