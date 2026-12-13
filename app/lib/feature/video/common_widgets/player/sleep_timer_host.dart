part of '../video_player.dart';

/// 在控制栏之外持有睡眠定时器，让倒计时跨全屏切换与自动隐藏存活。
class const _SleepTimerHost({
  required final MediaPlaybackController controller,
  required final VoidCallback? onExit,
  required final Widget child,
}) extends StatefulWidget {
  @override
  State<_SleepTimerHost> createState() => _SleepTimerHostState();
}

class _SleepTimerHostState() extends State<_SleepTimerHost> {
  late final SleepTimerController _timer;
  SleepTimerNotifier? _notifier;
  SleepTimerAction _defaultAction = SleepTimerAction.pauseNow;
  bool _userStarted = false;
  bool _permissionRequested = false;

  /// 本播放器独占的提醒 id，叠加播放器时互不影响。
  final int _notificationId = allocateSleepTimerNotificationId();

  @override
  void initState() {
    super.initState();
    _timer = SleepTimerController(
      widget.controller,
      onEndingSoon: _notifyEndingSoon,
      onExitPlayer: widget.onExit,
      onCanceled: _cancelNotification,
    );
    try {
      _notifier = context.read<SleepTimerNotifier>();
    } on Object catch (_) {}
    unawaited(_restoreDefault());
  }

  Future<void> _notifyEndingSoon() async {
    await _notifier?.notifyEndingSoon(id: _notificationId);
  }

  void _cancelNotification() {
    unawaited(_notifier?.cancel(id: _notificationId));
  }

  Future<void> _restoreDefault() async {
    final PreferencesDataSource preferences;
    try {
      preferences = context.read<PreferencesDataSource>();
    } on Object catch (_) {
      return;
    }
    final loaded = await PlayerSettings.load(preferences);
    if (!mounted) return;
    setState(() => _defaultAction = loaded.sleepTimerDefaultAction);
    if (_userStarted ||
        !isValidSleepTimerMinutes(loaded.sleepTimerDefaultMinutes)) {
      return;
    }
    _timer.start(
      loaded.sleepTimerDefaultMinutes,
      action: loaded.sleepTimerDefaultAction,
    );
    _requestPermission(loaded.sleepTimerDefaultAction);
  }

  /// 只有会真正停播的行为才申请通知权限；`afterCurrent` 不发提醒。
  void _requestPermission(SleepTimerAction action) {
    if (_permissionRequested || action == SleepTimerAction.afterCurrent) {
      return;
    }
    _permissionRequested = true;
    unawaited(_notifier?.requestPermission());
  }

  void _handleTimerStarted(SleepTimerAction action) {
    _userStarted = true;
    _requestPermission(action);
  }

  @override
  void dispose() {
    _timer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SleepTimerScope(
    controller: _timer,
    defaultAction: _defaultAction,
    onTimerStarted: _handleTimerStarted,
    child: widget.child,
  );
}
