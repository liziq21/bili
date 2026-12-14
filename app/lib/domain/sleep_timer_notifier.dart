/// 睡眠定时器的系统提醒。
///
/// 与 `FeedUpdateNotifier` 分开：订阅更新有阈值、去重和点击跳转，睡眠定时器
/// 只有一句「即将停止播放」。拆开也避免定时器的一次提醒改写订阅更新的计数基线。
abstract interface class SleepTimerNotifier() {
  /// 申请通知权限。只在定时器会真正停播时调用，避免启动即弹系统框。
  Future<void> requestPermission();

  /// 倒计时进入最后一分钟时提醒一次。
  Future<void> notifyEndingSoon({int id = defaultSleepTimerNotificationId});

  /// 撤掉「即将停止播放」提醒：定时器被取消、重设或离开播放器时调用。
  Future<void> cancel({int id = defaultSleepTimerNotificationId});
}

/// 单条提醒的默认 id；每个计时会话应当用 [allocateSleepTimerNotificationId]
/// 领一个自己的 id，叠加两个播放器时取消其一不会撤掉另一个的提醒。
const defaultSleepTimerNotificationId = 1;

int _nextNotificationId = defaultSleepTimerNotificationId + 1;

int allocateSleepTimerNotificationId() => _nextNotificationId++;
