import 'package:material_ui/material_ui.dart';

import '../../../domain/sleep_timer_action.dart';
import 'sleep_timer_controller.dart';

/// 让同一播放器的多个控制栏实例共享一份倒计时状态。
///
/// 全屏切换会重建整条控制栏，全屏控制层自动隐藏也会卸载它。倒计时若跟着
/// 按钮走，每次重建都会把定时器清掉；播放器在控制栏之外持有本作用域，
/// 重建后的按钮从这里取回同一个控制器。
class const SleepTimerScope({
  super.key,
  required final SleepTimerController controller,

  /// 持久化的默认到点行为，用作选择器的初始选中项。
  required final SleepTimerAction defaultAction,

  /// 用户从选择器启动计时后的回调，用于按行为申请通知权限。
  required final ValueChanged<SleepTimerAction> onTimerStarted,
  required super.child,
}) extends InheritedWidget {
  static SleepTimerScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SleepTimerScope>();

  @override
  bool updateShouldNotify(SleepTimerScope oldWidget) =>
      controller != oldWidget.controller ||
      defaultAction != oldWidget.defaultAction;
}
