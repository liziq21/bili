import 'package:app/domain/feed_update_notifier.dart';
import 'package:model/model.dart';

typedef FeedNotificationCall = ({
  int currentCount,
  int threshold,
  int lastNotifiedCount,
});

/// 记录每次通知参数的最小 [FeedUpdateNotifier] 替身。
///
/// 只承载两个测试文件共用的记录与空实现；通知决策放到具名子类里，
/// 让调用点直接看出要的是「按阈值回推」还是「恒定不通知」。
abstract class RecordingFeedUpdateNotifier() implements FeedUpdateNotifier {
  final calls = <FeedNotificationCall>[];

  @override
  bool get isSupported => true;

  @override
  Stream<void> get feedOpened => const Stream.empty();

  @override
  Future<Result<void, Exception>> initialize() async =>
      const Result.success(null);

  @override
  Future<Result<bool, Exception>> requestPermission() async =>
      const Result.success(true);

  @override
  Future<void> dispose() async {}

  void record({
    required int currentCount,
    required int threshold,
    required int lastNotifiedCount,
  }) {
    calls.add((
      currentCount: currentCount,
      threshold: threshold,
      lastNotifiedCount: lastNotifiedCount,
    ));
  }
}

/// 达到阈值时把 baseline 前推到当前数量，否则保持不变。
///
/// [result] 非 null 时直接返回它，用来复现权限或插件失败。
final class ThresholdFeedUpdateNotifier({final Result<int, Exception>? result})
    extends RecordingFeedUpdateNotifier {
  @override
  Future<Result<int, Exception>> notifyIfThresholdReached({
    required int currentCount,
    required int threshold,
    required int lastNotifiedCount,
  }) async {
    record(
      currentCount: currentCount,
      threshold: threshold,
      lastNotifiedCount: lastNotifiedCount,
    );
    return result ??
        Result.success(
          currentCount - lastNotifiedCount >= threshold
              ? currentCount
              : lastNotifiedCount,
        );
  }
}

/// 恒定返回上次通知数：模拟此刻不会通知的来源。
final class SilentFeedUpdateNotifier() extends RecordingFeedUpdateNotifier {
  @override
  Future<Result<int, Exception>> notifyIfThresholdReached({
    required int currentCount,
    required int threshold,
    required int lastNotifiedCount,
  }) async {
    record(
      currentCount: currentCount,
      threshold: threshold,
      lastNotifiedCount: lastNotifiedCount,
    );
    return Result.success(lastNotifiedCount);
  }
}
