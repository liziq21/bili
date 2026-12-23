import 'dart:async';

import '../../../datastore/preferences_data_source.dart';
import '../../../domain/app_settings.dart' as settings;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../player/media_playback_controller.dart';

/// 长按临时加速的目标倍速。
const double kBoostRate = 2.0;

/// Backwards-compatible export for the player chip's rate list.
const kPlaybackRates = settings.kPlaybackRates;

/// 把倍速值格式成短标签：1.0 → "1x"，1.5 → "1.5x"，0.75 → "0.75x"。
String rateLabel(double rate) => settings.playbackRateLabel(rate);

/// 倍速按钮：显示当前倍速，点击弹底部选择器。
///
/// 选择后立即套用到播放器，并写入 preferences 记为默认倍速；
/// 无 PreferencesDataSource 注入（widget 测试单独使用）时只套用不记忆。
class const PlaybackSpeedChip({
  required final MediaPlaybackController controller,

  /// 命中盒的最小高度；null 时命中盒等于药丸本身的高度。
  ///
  /// 与 [QualityChip] 一致：紧凑控制行把它撑到 48dp，视觉尺寸不变（#1216）。
  final double? minTapTargetHeight,
  super.key,
}) extends StatefulWidget {
  @override
  State<PlaybackSpeedChip> createState() => _PlaybackSpeedChipState();
}

class _PlaybackSpeedChipState() extends State<PlaybackSpeedChip> {
  StreamSubscription<double>? _subscription;
  double _rate = 1.0;

  @override
  void initState() {
    super.initState();
    // 订阅前先取一次当前倍速：挂载时播放器可能已经不在默认倍速上。
    _rate = widget.controller.state.rate;
    // 只消费倍速；位置 tick 等无关字段变化不应重建本 chip。
    _subscription = widget.controller.states
        .select((state) => state.rate)
        .listen((rate) {
          if (!mounted) return;
          setState(() => _rate = rate);
        });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final currentText = rateLabel(_rate);
    final speedLabel = l10n?.playbackSpeed ?? 'Speed';
    // `excludeSemantics: true` drops the InkWell's tap action, so the same
    // callback has to be declared on the Semantics node as well.
    void openPicker() {
      HapticFeedback.lightImpact();
      _showSpeedPicker(context);
    }

    const borderRadius = BorderRadius.all(Radius.circular(12));
    final color = $styles.colors.scrim.withValues(alpha: 0.6);
    final pill = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Text(
        currentText,
        style: $styles.text.bodySmall.copyWith(color: $styles.colors.onScrim),
      ),
    );
    final minHeight = widget.minTapTargetHeight;

    return Tooltip(
      message: speedLabel,
      child: Semantics(
        button: true,
        label: '$speedLabel $currentText',
        onTap: openPicker,
        excludeSemantics: true,
        child: minHeight == null
            ? Material(
                color: color,
                shape: const RoundedRectangleBorder(borderRadius: borderRadius),
                child: InkWell(onTap: openPicker, child: pill),
              )
            : Material(
                type: MaterialType.transparency,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: minHeight,
                    minHeight: minHeight,
                  ),
                  child: InkWell(
                    onTap: openPicker,
                    customBorder: const RoundedRectangleBorder(
                      borderRadius: borderRadius,
                    ),
                    // 两个方向都按内容走：`Center` 会撑满可用空间，把药丸
                    // 居中到整段剩余宽度里（紧凑行里药丸与倍速之间会空出
                    // 50dp 以上），高度下限由外层 ConstrainedBox 保证。
                    child: Align(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Ink(
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: borderRadius,
                        ),
                        child: pill,
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  void _showSpeedPicker(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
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
                  l10n?.playbackSpeed ?? 'Speed',
                  style: $styles.text.bodySmallBold,
                ),
              ),
              for (final rate in kPlaybackRates)
                _optionTile(
                  sheetContext: sheetContext,
                  rate: rate,
                  selected: rate == _rate,
                ),
            ],
          ),
        );
      },
    );
  }

  /// 把选中倍速记为默认。无 PreferencesDataSource 注入时跳过。
  /// 一档倍速。选中态写进 [ListTile.selected]，读屏才能听出当前是哪一档；
  /// 标题颜色钉回普通文本色，保持只有对勾高亮的既有视觉。
  Widget _optionTile({
    required BuildContext sheetContext,
    required double rate,
    required bool selected,
  }) => ListTile(
    title: Text(rateLabel(rate)),
    selected: selected,
    selectedColor: $styles.colors.onSurface,
    trailing: selected
        ? Icon(AppIcons.check, color: $styles.colors.accentText)
        : null,
    onTap: () {
      HapticFeedback.selectionClick();
      widget.controller.setRate(rate);
      _persistRate(rate);
      Navigator.of(sheetContext).pop();
    },
  );

  void _persistRate(double rate) {
    try {
      context.read<PreferencesDataSource>().set(
        PreferencesKey.playbackRate,
        rate,
      );
    } catch (_) {}
  }
}

/// 长按 2x 的状态机：记录按住前的倍速，松开后恢复。
///
/// 单独存在是为了让手势回调可以被单元测试直接驱动，不必渲染
/// `Video`（真 `VideoController` 在有 libmpv 的环境会走原生 ffi）。
class BoostRateController(final MediaPlaybackController _controller)
    extends ChangeNotifier {
  bool _boosted = false;
  double? _rateBeforeBoost;

  /// 是否处于长按加速中（控制 "2x" 标记显隐）。
  bool get boosted => _boosted;

  /// 长按按下：切到 [kBoostRate]，记住松开后要恢复的倍速。
  void onLongPress() {
    HapticFeedback.mediumImpact();
    _rateBeforeBoost = _controller.state.rate;
    _controller.setRate(kBoostRate);
    _boosted = true;
    notifyListeners();
  }

  /// 长按松开：恢复按下前记住的倍速。
  ///
  /// [_rateBeforeBoost] 由 [onLongPress] 保证非空（[PlaybackState.rate] 有初值）。
  void onLongPressEnd() {
    _boosted = false;
    final previous = _rateBeforeBoost;
    if (previous != null) {
      _controller.setRate(previous);
    }
    notifyListeners();
  }
}
