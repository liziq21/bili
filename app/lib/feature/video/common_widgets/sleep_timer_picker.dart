import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../domain/sleep_timer_action.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../domain/app_settings.dart' as settings;
import '../../../ui/common/sleep_timer_duration_dialog.dart';
import 'sleep_timer_controller.dart';

/// 睡眠定时选择弹层：先选到点行为，再选时长；计时中额外提供「取消定时」。
///
/// 只承载选择交互，计时状态与通知权限由调用方处理，弹层不拥有控制器生命周期。
class const SleepTimerPicker({
  /// 正在计时的控制器；用于标记当前档位和显示「取消定时」。
  required final SleepTimerController timer,

  /// 打开弹层时选中的到点行为。
  required final SleepTimerAction pendingAction,

  /// 行为选项变化时回调，供调用方记住下次启动使用的行为。
  required final ValueChanged<SleepTimerAction> onActionSelected,

  /// 选定时长后回调，由调用方启动计时并申请权限。
  required final void Function(int minutes, SleepTimerAction action) onPick,

  /// 点击「取消定时」后回调。
  required final VoidCallback onCancel,
  super.key,
}) extends StatefulWidget {
  @override
  State<SleepTimerPicker> createState() => _SleepTimerPickerState();
}

class _SleepTimerPickerState() extends State<SleepTimerPicker> {
  late SleepTimerAction _pendingAction = widget.pendingAction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            // 与 Material ListTile 的固定内容内边距对齐，不随布局尺度缩放（R2.4）。
            padding: EdgeInsets.symmetric(
              horizontal: 16,
              vertical: $styles.insets.sm,
            ),
            child: Text(
              l10n?.sleepTimerTitle ?? 'Sleep timer',
              style: $styles.text.bodySmallBold,
            ),
          ),
          _groupLabel(
            l10n?.playerSleepTimerAction ?? 'When the sleep timer ends',
          ),
          for (final action in SleepTimerAction.values)
            _option(
              _actionLabel(l10n, action),
              selected: action == _pendingAction,
              onTap: () => _selectAction(action),
            ),
          _groupLabel(l10n?.sleepTimerDuration ?? 'Duration'),
          for (final minutes in settings.kSleepTimerMinutes)
            _option(
              l10n?.minutesValue('$minutes') ?? '$minutes min',
              selected:
                  minutes == widget.timer.selectedMinutes &&
                  widget.timer.action == _pendingAction,
              onTap: () => _pick(minutes),
            ),
          _customOption(),
          if (widget.timer.isActive)
            ListTile(
              title: Text(
                l10n?.cancelTimer ?? 'Cancel',
                style: TextStyle(color: $styles.colors.accentText),
              ),
              onTap: () {
                HapticFeedback.selectionClick();
                widget.onCancel();
                Navigator.of(context).pop();
              },
            ),
        ],
      ),
    );
  }

  void _selectAction(SleepTimerAction action) {
    setState(() => _pendingAction = action);
    widget.onActionSelected(action);
  }

  String _actionLabel(AppLocalizations? l10n, SleepTimerAction action) =>
      switch (action) {
        SleepTimerAction.pauseNow =>
          l10n?.sleepTimerActionNowLabel ?? 'Pause now',
        SleepTimerAction.afterCurrent =>
          l10n?.sleepTimerAfterCurrentTitle ?? 'After current video',
        SleepTimerAction.exitPlayer =>
          l10n?.sleepTimerActionExitPlayerLabel ?? 'Close player',
      };

  Widget _groupLabel(String text) => Padding(
    padding: EdgeInsets.only(top: $styles.insets.sm, left: $styles.insets.sm),
    child: Text(
      text,
      style: $styles.text.bodySmall.copyWith(
        color: $styles.colors.onSurfaceVariant,
      ),
    ),
  );

  Widget _option(
    String title, {
    required bool selected,
    required VoidCallback onTap,
  }) => ListTile(
    title: Text(title),
    // 选中态写进 ListTile.selected，读屏才能听出当前是哪一档；标题颜色钉回
    // 普通文本色，保持只有对勾高亮的既有视觉。
    selected: selected,
    selectedColor: $styles.colors.onSurface,
    trailing: selected
        ? Icon(AppIcons.check, color: $styles.colors.accentText)
        : null,
    onTap: () {
      HapticFeedback.selectionClick();
      onTap();
    },
  );

  Widget _customOption() {
    final l10n = AppLocalizations.of(context);
    final selectedMinutes = widget.timer.selectedMinutes;
    final selected =
        selectedMinutes != null &&
        !settings.kSleepTimerMinutes.contains(selectedMinutes) &&
        widget.timer.action == _pendingAction;
    return _option(
      selected
          ? (l10n?.sleepTimerCustomValue('$selectedMinutes') ??
                '$selectedMinutes min')
          : (l10n?.sleepTimerCustom ?? 'Custom'),
      selected: selected,
      onTap: () => unawaited(_showCustomDuration()),
    );
  }

  Future<void> _showCustomDuration() async {
    final l10n = AppLocalizations.of(context);
    final minutes = await showDialog<int>(
      context: context,
      builder: (_) => SleepTimerDurationDialog(
        title: l10n?.sleepTimerCustomTitle ?? 'Custom duration',
        minutesLabel: l10n?.sleepTimerMinutesHint ?? 'Minutes',
        invalidDurationMessage:
            l10n?.sleepTimerInvalidDuration ??
            'Enter a duration from 1 to 1440 minutes.',
        cancelLabel: l10n?.dialogCancel ?? 'Cancel',
        confirmLabel: l10n?.confirm ?? 'OK',
        minMinutes: settings.kMinSleepTimerMinutes,
        maxMinutes: settings.kMaxSleepTimerMinutes,
      ),
    );
    if (!mounted || minutes == null) return;
    _pick(minutes);
  }

  void _pick(int minutes) {
    widget.onPick(minutes, _pendingAction);
    Navigator.of(context).pop();
  }
}
