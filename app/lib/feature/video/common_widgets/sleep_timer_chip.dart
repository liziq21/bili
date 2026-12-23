import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../datastore/preferences_data_source.dart';
import '../../../domain/app_settings.dart' as settings;
import '../../../domain/sleep_timer_action.dart';
import '../../../domain/sleep_timer_notifier.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../design/design.dart';
import '../../../main.dart';
import '../../../player/media_playback_controller.dart';
import 'sleep_timer_controller.dart';
import 'sleep_timer_picker.dart';
import 'sleep_timer_scope.dart';

/// Backwards-compatible export for the player chip's duration list.
const kSleepTimerMinutes = settings.kSleepTimerMinutes;

/// 睡眠定时按钮：未启动时显示「定时」，启动后显示剩余时间或待生效标记。
///
/// 点击弹底部选择器：先选到点行为，再选时长；启动后额外提供「取消定时」。
/// 播放器通过 [SleepTimerScope] 提供共享控制器；没有作用域时（例如单独测试
/// 这个按钮）由按钮自己创建并释放控制器，并自行恢复默认档位。
class const SleepTimerChip({
  super.key,
  required final MediaPlaybackController controller,

  /// 到点行为为「关闭播放器」时调用。缺省时不离开页面，只暂停播放。
  final VoidCallback? onExit,

  /// 以菜单项形态出现（播放器溢出菜单），复用同一个选择器与计时状态。
  ///
  /// 菜单项点击后由 [MenuAnchor] 先关闭菜单，本组件再弹出时长选择器，
  /// 因此两种形态共享同一份状态机，不复制逻辑（#1216）。
  final bool asMenuItem = false,
}) extends StatefulWidget {
  @override
  State<SleepTimerChip> createState() => _SleepTimerChipState();
}

class _SleepTimerChipState() extends State<SleepTimerChip> {
  /// 当前使用的控制器：来自作用域，或由本按钮创建。
  SleepTimerController? _timer;
  SleepTimerController? _ownedTimer;
  SleepTimerScope? _scope;
  PreferencesDataSource? _preferences;
  SleepTimerNotifier? _notifier;

  /// 自建控制器时本按钮独占的提醒 id；走作用域时由播放器分配。
  final int _notificationId = allocateSleepTimerNotificationId();

  /// 菜单项形态下的弹层挂载点（菜单关闭后仍存活）。
  BuildContext? _sheetHost;
  bool _userSelected = false;
  bool _permissionRequested = false;
  bool _restoredDefault = false;

  /// 下一次启动计时使用的到点行为；由持久化默认值初始化。
  SleepTimerAction _pendingAction = SleepTimerAction.pauseNow;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = SleepTimerScope.maybeOf(context);
    final timer = scope?.controller ?? (_ownedTimer ??= _createOwnTimer());
    if (!identical(timer, _timer)) {
      _timer?.removeListener(_handleTimerChanged);
      _timer = timer..addListener(_handleTimerChanged);
    }
    _scope = scope;
    if (scope != null) {
      if (!_userSelected) _pendingAction = _initialAction(scope.defaultAction);
      return;
    }
    // 没有作用域时（单独使用本按钮）自行恢复默认档位，只做一次。
    if (!_restoredDefault) {
      _restoredDefault = true;
      unawaited(_restoreDefaultTimer());
    }
  }

  SleepTimerController _createOwnTimer() {
    try {
      _preferences = context.read<PreferencesDataSource>();
    } on Object catch (_) {}
    try {
      _notifier = context.read<SleepTimerNotifier>();
    } on Object catch (_) {}
    return SleepTimerController(
      widget.controller,
      onEndingSoon: _notifyEndingSoon,
      onExitPlayer: widget.onExit,
      onCanceled: () => unawaited(_notifier?.cancel(id: _notificationId)),
    );
  }

  /// 计时在跑时沿用它自己的到点行为。菜单项形态每次展开都会重建本州（菜单
  /// 关闭即卸载），只看偏好默认值会勾错行为，改时长时还会把原行为改掉。
  SleepTimerAction _initialAction(SleepTimerAction fallback) {
    final timer = _timer;
    if (timer != null && timer.isActive) return timer.action;
    return fallback;
  }

  void _handleTimerChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _notifyEndingSoon() async {
    await _notifier?.notifyEndingSoon(id: _notificationId);
  }

  Future<void> _restoreDefaultTimer() async {
    final preferences = _preferences;
    if (preferences == null) return;
    final loaded = await settings.PlayerSettings.load(preferences);
    if (!mounted) return;
    if (!_userSelected) {
      _pendingAction = _initialAction(loaded.sleepTimerDefaultAction);
    }
    if (_userSelected ||
        !settings.isValidSleepTimerMinutes(loaded.sleepTimerDefaultMinutes)) {
      return;
    }
    _timer!.start(
      loaded.sleepTimerDefaultMinutes,
      action: loaded.sleepTimerDefaultAction,
    );
    _requestPermission(loaded.sleepTimerDefaultAction);
  }

  /// 只有会真正停播的行为才申请通知权限；`afterCurrent` 不发提醒。
  void _requestPermission(SleepTimerAction action) {
    final scope = _scope;
    if (scope != null) {
      scope.onTimerStarted(action);
      return;
    }
    if (_permissionRequested || action == SleepTimerAction.afterCurrent) {
      return;
    }
    _permissionRequested = true;
    unawaited(_notifier?.requestPermission());
  }

  @override
  void dispose() {
    _timer?.removeListener(_handleTimerChanged);
    _ownedTimer?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final active = _timer!.isActive;
    final label = _timer!.pendingAfterCurrent
        ? (l10n?.afterCurrentItem ?? 'After current')
        : active
        ? _formatRemaining(_timer!.remaining!)
        : (l10n?.timer ?? 'Timer');
    final timerTitle = l10n?.sleepTimerTitle ?? 'Sleep timer';
    // `excludeSemantics: true` drops the InkWell's tap action, so the same
    // callback has to be declared on the Semantics node as well.
    void openPicker() {
      HapticFeedback.lightImpact();
      _userSelected = true;
      _showPicker();
    }

    if (widget.asMenuItem) {
      // 菜单项的回调在菜单关闭之后才执行，那时本州已经卸载、context 失效；
      // 弹层的挂载点必须趁还挂着时取好（Navigator 活得比菜单长）。
      _sheetHost = Navigator.of(context).context;
      return MenuItemButton(
        leadingIcon: Icon(
          AppIcons.timer,
          color: $styles.colors.onSurfaceVariant,
        ),
        onPressed: openPicker,
        child: Text(
          l10n?.sleepTimerMenuLabel(label, timerTitle) ?? '$timerTitle $label',
        ),
      );
    }

    return Tooltip(
      message: timerTitle,
      child: Semantics(
        button: true,
        label: '$timerTitle $label',
        onTap: openPicker,
        excludeSemantics: true,
        child: Material(
          color: active
              ? $styles.colors.accentFill.withValues(alpha: 0.9)
              : $styles.colors.scrim.withValues(alpha: 0.6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: InkWell(
            onTap: openPicker,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Text(
                label,
                style: $styles.text.bodySmall.copyWith(
                  color: active
                      ? $styles.colors.onAccentFill
                      : $styles.colors.onScrim,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatRemaining(Duration remaining) {
    final minutes = remaining.inMinutes
        .remainder(60)
        .toString()
        .padLeft(2, '0');
    final seconds = remaining.inSeconds
        .remainder(60)
        .toString()
        .padLeft(2, '0');
    return '$minutes:$seconds';
  }

  void _showPicker() {
    // 菜单项形态下本组件可能已经随菜单关闭而卸载，挂载点用展开时缓存的
    // Navigator context；它也失效时才退回自身 context。
    final host = _sheetHost;
    showModalBottomSheet<void>(
      context: host != null && host.mounted ? host : context,
      builder: (_) => SleepTimerPicker(
        timer: _timer!,
        pendingAction: _pendingAction,
        onActionSelected: (action) => _pendingAction = action,
        onPick: _pick,
        onCancel: () {
          if (!_canDriveTimer) return;
          _userSelected = true;
          _timer!.cancel();
        },
      ),
    );
  }

  /// 弹层挂在 Navigator 上，可能比 chip 甚至播放器活得更久：控制栏重建会先
  /// 销毁 chip，页面退出会先销毁 [SleepTimerScope] 的持有者，而弹层（含自定义
  /// 时长对话框）仍在树里。控制器释放后不能再驱动，未释放时取消与选档仍应生效。
  bool get _canDriveTimer => !(_timer?.isDisposed ?? true);

  void _pick(int minutes, SleepTimerAction action) {
    if (!_canDriveTimer) return;
    _userSelected = true;
    _pendingAction = action;
    _timer!.start(minutes, action: action);
    _requestPermission(action);
  }
}
