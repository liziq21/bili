import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../main.dart';
import '../player/brightness_service.dart';
import '../../../player/media_playback_controller.dart';
import 'playback_speed_chip.dart';

/// 播放器手势层：在画面上接管水平快进、两侧垂直滑动与长按加速。
///
/// 单独存在是为了让手势回调可以被 widget 测试直接驱动（暴露
/// [gestureHandlers]），不必渲染原生 `Video`；同时把快进目标时间与
/// 音量/亮度的指示浮层集中在本组件内渲染。
///
/// 手势职责划分：
/// - 水平拖动：快进/快退，松手才 seek，拖动中显示目标时间浮层
/// - 右半侧垂直拖动：音量，向下拉减小
/// - 左半侧垂直拖动：屏幕亮度（经 [BrightnessService]），向下拉减小
/// - 长按：临时 2x，由 [BoostRateController] 承载
/// - 双击：右半屏快进、左半屏快退，步长 [kDoubleTapSeekDelta]
/// - 单击：交给 [onTap]（全屏下用来唤出 / 收起控制层），为 null 时不注册

/// 双击快进 / 快退的步长。
const Duration kDoubleTapSeekDelta = Duration(seconds: 10);

/// 一次全屏水平拖动最多给出的触觉刻度数。
///
/// 整屏扫过约两倍时长（见 `_onHorizontalDragStart`），钳制后等于扫过整条
/// 时间线，因此刻度取 `时长 / 该值`。固定 1s 刻度在 10 分钟视频上意味着
/// 一次全屏拖动最多 600 次振动，用户感到的是持续蜂鸣而不是进度；按比例
/// 取刻度让长短视频一次拖动都只给约 10 次反馈。
const int kSeekHapticTicksPerSwipe = 10;

/// 水平拖动触觉反馈的进度刻度。
///
/// 触觉只跟随该刻度的变化，同一刻度内的毫秒级目标变化不重复振动；实际
/// seek 目标仍保留毫秒精度，不受该刻度影响。时长未知或极短时至少取 1ms，
/// 避免 0 刻度导致除零。
Duration seekHapticStep(Duration duration) {
  final stepMs = duration.inMilliseconds ~/ kSeekHapticTicksPerSwipe;
  return Duration(milliseconds: stepMs > 0 ? stepMs : 1);
}

/// 返回 [target] 落在第几个 [step] 刻度上。
int seekHapticTick(Duration target, Duration step) {
  final stepMs = step.inMilliseconds;
  return stepMs > 0 ? target.inMilliseconds ~/ stepMs : 0;
}

/// 垂直拖动所控制的播放器属性。
enum PlayerVerticalControl() {
  brightness,
  volume,
}

/// 根据画面左右位置选择垂直拖动控制的属性。
PlayerVerticalControl playerVerticalControlFor({
  required double localX,
  required double width,
}) => localX >= width / 2
    ? PlayerVerticalControl.volume
    : PlayerVerticalControl.brightness;

/// 根据水平拖动距离计算快进浮层和最终 seek 使用的目标时间。
///
/// [durationPerPixel] 由画面宽度和媒体时长计算，单位：秒/像素。
/// 返回值会被钳制在 [0, duration] 区间内。
Duration calculatePlayerSeekTarget({
  required Duration base,
  required double deltaX,
  required double durationPerPixel,
  required Duration duration,
}) {
  final deltaSec = deltaX * durationPerPixel;
  final targetSec = (base.inSeconds + deltaSec).clamp(0, duration.inSeconds);
  return Duration(seconds: targetSec.round());
}

/// 将 [Duration] 格式化为 H:MM:SS 或 MM:SS 供浮层显示。
String formatPlayerTimestamp(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

class const PlayerGestureLayer({
  super.key,
  required final MediaPlaybackController controller,
  required final BrightnessService brightnessService,
  required final BoostRateController boost,
  final bool seekEnabled = true,
  final bool volumeEnabled = true,
  final bool brightnessEnabled = true,
  final bool boostEnabled = true,
  final VoidCallback? onTap,

  /// 鼠标双击画面时的回调（桌面端用来进出全屏）。
  ///
  /// 与触摸双击的快进/快退共用同一个识别器：手势竞技场分不出设备，这里按
  /// 最近一次按下事件的指针类型，用于在同一个双击识别器里区分设备。
  final VoidCallback? onDoubleTapScreen,
  required final Widget child,
}) extends StatefulWidget {
  @override
  State<PlayerGestureLayer> createState() => _PlayerGestureLayerState();
}

class _PlayerGestureLayerState() extends State<PlayerGestureLayer> {
  /// 快进拖动中的目标位置，不在拖动时为 null。
  Duration? _seekTarget;

  /// 快进拖动起点（画面位置与时间）。
  Offset? _seekStart;
  Duration? _seekBase;
  double _seekPerPixel = 0;

  /// 本次拖动使用的触觉刻度，起拖时按媒体时长定下。
  Duration _hapticStep = const Duration(milliseconds: 1);

  /// 上次触发触觉反馈的刻度。
  ///
  /// 反馈绑定到 [_hapticStep] 刻度，而不是毫秒级目标：同一刻度内的毫秒
  /// 变化不重复振动，只有目标跨越到新刻度时才给一次轻反馈。
  int? _lastSeekHapticTick;

  /// 垂直拖动状态。isVolume 为 true 调音量，false 调亮度。
  _VerticalDrag? _vertical;

  /// 上次读到的窗口亮度，拖动起点。
  double _brightness = 0.5;

  /// 双击后的快进 / 快退提示增量，非 null 时渲染浮层。
  Duration? _skipHint;

  /// 收起提示浮层的定时器。
  Timer? _skipHintTimer;

  /// 最近一次按下的指针设备类型，用于区分触摸双击与鼠标双击。
  PointerDeviceKind? _lastPointerKind;

  /// 当前按下的触点，用于识别双指同时按下（双指全屏）。
  final Set<int> _activePointers = {};

  @override
  void initState() {
    super.initState();
    _refreshBrightness();
  }

  Future<void> _refreshBrightness() async {
    final value = await widget.brightnessService.getBrightness();
    if (!mounted) return;
    // -1 与 null 都表示跟随系统或读取失败，用中性值做起拖点。
    if (value != null && value >= 0) {
      _brightness = value;
    }
  }

  /// 整屏水平拖动约扫过两倍时长，长短视频手感一致。
  double _seekRateFor(Duration duration) {
    final width = context.size?.width ?? 1;
    final durationMs = duration.inMilliseconds;
    return durationMs > 0 ? (durationMs / width) * 2 : 400.0;
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    if (!widget.seekEnabled) return;
    final state = widget.controller.state;
    _seekBase = state.position;
    _seekStart = details.localPosition;
    // 起点所在刻度视为已反馈，起拖时不会立刻振动。
    _hapticStep = seekHapticStep(state.duration);
    _lastSeekHapticTick = seekHapticTick(state.position, _hapticStep);
    _seekPerPixel = _seekRateFor(state.duration);
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (!widget.seekEnabled) return;
    final base = _seekBase;
    if (base == null || _seekStart == null) return;
    final dx = details.localPosition.dx - _seekStart!.dx;
    final targetMs = base.inMilliseconds + dx * _seekPerPixel;
    final duration = widget.controller.state.duration;
    final clamped = Duration(
      milliseconds: targetMs.round().clamp(0, duration.inMilliseconds),
    );
    // 时长可能在起拖之后才到达：速率与刻度一起按当前时长刷新，并以当前
    // 目标为新基准重新起算位移，避免改变灵敏度时目标跳变；上一目标（尚无
    // 目标时取起拖位置）所在刻度参与比较，使本次更新跨越的刻度仍能反馈。
    final step = seekHapticStep(duration);
    if (step != _hapticStep) {
      _hapticStep = step;
      _lastSeekHapticTick = seekHapticTick(_seekTarget ?? base, step);
      _seekPerPixel = _seekRateFor(duration);
      _seekBase = clamped;
      _seekStart = details.localPosition;
    }
    if (clamped == _seekTarget) return;
    // 触觉只跟随刻度：一次更新跨越多个刻度也只反馈一次，
    // 停在边界外的重复更新不会持续振动。
    final tick = seekHapticTick(clamped, _hapticStep);
    if (tick != _lastSeekHapticTick) {
      _lastSeekHapticTick = tick;
      HapticFeedback.selectionClick();
    }
    setState(() => _seekTarget = clamped);
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (!widget.seekEnabled) return;
    final target = _seekTarget;
    _seekBase = null;
    _seekStart = null;
    _lastSeekHapticTick = null;
    setState(() => _seekTarget = null);
    if (target != null) {
      // 拖动中的刻度反馈已经表达了进度变化；松手再补一次 impact 会与最后
      // 一个刻度的反馈紧挨着，用户感知上是重复振动，故此处不再额外反馈。
      widget.controller.seek(target);
    }
  }

  void _onVerticalDragStart(DragStartDetails details) {
    final width = context.size?.width ?? 1;
    final isVolume = details.localPosition.dx >= width / 2;
    if ((isVolume && !widget.volumeEnabled) ||
        (!isVolume && !widget.brightnessEnabled)) {
      _vertical = null;
      return;
    }
    if (isVolume) {
      _vertical = _VerticalDrag(
        isVolume: true,
        value: widget.controller.state.volume,
      );
    } else {
      _vertical = _VerticalDrag(isVolume: false, value: _brightness);
    }
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    final vertical = _vertical;
    if (vertical == null) return;
    final height = context.size?.height ?? 1;
    // 向下拖（正 dy）减小，与「下拉降低」的直觉一致。
    final delta = -details.delta.dy / height;
    final value = (vertical.value + delta).clamp(0.0, 1.0);
    if (value != vertical.value) {
      vertical.value = value;
      if (vertical.isVolume) {
        widget.controller.setVolume(value);
      } else {
        widget.brightnessService.setBrightness(value);
        _brightness = value;
      }
      HapticFeedback.selectionClick();
      setState(() {});
    }
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    if (_vertical case final vertical?) {
      if (!vertical.isVolume) {
        // 亮度跟随系统时不留在 0：拖到最低附近恢复跟随系统，避免锁死最暗。
        if (vertical.value <= 0.02) {
          widget.brightnessService.setBrightness(null);
          _brightness = 0.5;
        }
      }
    }
    setState(() => _vertical = null);
  }

  /// 双击：触摸右半屏快进、左半屏快退；鼠标双击交给 [PlayerGestureLayer.onDoubleTapScreen]。
  ///
  /// 分界取画面中线，与垂直拖动的左右分区同一条线，避免同一手势里出现两套
  /// 空间约定。时长未知（尚未打开媒体）时只给提示不 seek。
  void _onDoubleTapDown(TapDownDetails details) {
    if (_lastPointerKind == PointerDeviceKind.mouse) {
      widget.onDoubleTapScreen?.call();
      return;
    }
    if (!widget.seekEnabled) return;

    final width = context.size?.width ?? 1;
    final forward = details.localPosition.dx >= width / 2;
    final delta = forward ? kDoubleTapSeekDelta : -kDoubleTapSeekDelta;
    final state = widget.controller.state;
    final duration = state.duration;
    if (duration > Duration.zero) {
      final targetMs = (state.position.inMilliseconds + delta.inMilliseconds)
          .clamp(0, duration.inMilliseconds)
          .toInt();
      widget.controller.seek(Duration(milliseconds: targetMs));
    }
    HapticFeedback.mediumImpact();
    _showSkipHint(delta);
  }

  /// 浮层只闪一下，不阻塞后续手势。
  void _showSkipHint(Duration delta) {
    _skipHintTimer?.cancel();
    setState(() => _skipHint = delta);
    _skipHintTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      setState(() => _skipHint = null);
    });
  }

  /// 双指全屏：第二根手指按下即触发，不等待抬起。
  void _onPointerDown(PointerDownEvent event) {
    _lastPointerKind = event.kind;
    _activePointers.add(event.pointer);
    if (_activePointers.length != 2) return;
    // 抬起后再按已经是新手势，清空避免第三根手指误触。
    _activePointers.clear();
    widget.onDoubleTapScreen?.call();
  }

  void _onPointerUp(PointerEvent event) =>
      _activePointers.remove(event.pointer);

  @override
  void dispose() {
    _skipHintTimer?.cancel();
    super.dispose();
  }

  /// 暴露给 widget 测试直接驱动：不经过手势竞技场也能验证状态机。
  PlayerGestureHandlers get gestureHandlers => PlayerGestureHandlers(
    onHorizontalDragStart: _onHorizontalDragStart,
    onHorizontalDragUpdate: _onHorizontalDragUpdate,
    onHorizontalDragEnd: _onHorizontalDragEnd,
    onVerticalDragStart: _onVerticalDragStart,
    onVerticalDragUpdate: _onVerticalDragUpdate,
    onVerticalDragEnd: _onVerticalDragEnd,
    onDoubleTapDown: _onDoubleTapDown,
  );
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Stack(
          children: [
            Positioned.fill(
              child: Listener(
                onPointerDown: _onPointerDown,
                onPointerUp: _onPointerUp,
                onPointerCancel: _onPointerUp,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: widget.seekEnabled
                      ? _onHorizontalDragStart
                      : null,
                  onHorizontalDragUpdate: widget.seekEnabled
                      ? _onHorizontalDragUpdate
                      : null,
                  onHorizontalDragEnd: widget.seekEnabled
                      ? _onHorizontalDragEnd
                      : null,
                  onVerticalDragStart: _onVerticalDragStart,
                  onVerticalDragUpdate: _onVerticalDragUpdate,
                  onVerticalDragEnd: _onVerticalDragEnd,
                  onTap: widget.onTap,
                  onLongPress: widget.boostEnabled
                      ? widget.boost.onLongPress
                      : null,
                  onLongPressEnd: widget.boostEnabled
                      ? (_) => widget.boost.onLongPressEnd()
                      : null,
                  onDoubleTapDown: _onDoubleTapDown,
                  child: widget.child,
                ),
              ),
            ),
            if (_seekTarget != null)
              Positioned.fill(
                child: _SeekIndicator(
                  target: _seekTarget!,
                  position: widget.controller.state.position,
                  duration: widget.controller.state.duration,
                ),
              ),
            if (_vertical != null)
              Positioned.fill(child: _VerticalIndicator(vertical: _vertical!)),
            if (_skipHint != null)
              Positioned.fill(child: _SkipHint(delta: _skipHint!)),
          ],
        );
      },
    );
  }
}

/// 垂直拖动的可变状态：拖动中持续改写 [value]，松手前不落库。
class _VerticalDrag {
  // value 需在拖动中改写，primary constructor 只能生成 final 字段。
  // ignore: use_primary_constructors, unnecessary_type_name_in_constructor
  _VerticalDrag({required this.isVolume, required this.value});

  final bool isVolume;
  double value;
}

/// 快进目标时间浮层：显示增量与落点时间。
class const _SeekIndicator({
  required final Duration target,
  required final Duration position,
  required final Duration duration,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final delta = target - position;
    final sign = delta.isNegative ? '-' : '+';
    final absDelta = delta.abs();

    return Align(
      alignment: Alignment.center,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: $styles.colors.scrim.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$sign${_formatDuration(absDelta)}',
              style: $styles.text.bodySmallBold.copyWith(
                color: $styles.colors.onScrim,
              ),
            ),
            const Gap(4),
            Text(
              '${_formatDuration(target)} / ${_formatDuration(duration)}',
              style: $styles.text.bodySmall.copyWith(
                color: $styles.colors.onScrim,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = duration.inHours;
    if (hours > 0) {
      return '$hours:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }
}

/// 音量/亮度调节指示：中央百分比 + 图标。
class const _VerticalIndicator({required final _VerticalDrag vertical})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final percent = (vertical.value * 100).round();
    final icon = vertical.isVolume
        ? _volumeIcon(vertical.value)
        : AppIcons.brightness;

    return Align(
      alignment: Alignment.center,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          color: $styles.colors.scrim.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: $styles.colors.onScrim, size: 28),
            const Gap(6),
            SizedBox(
              width: 120,
              child: LinearProgressIndicator(
                value: vertical.value,
                color: $styles.colors.accentFill,
                backgroundColor: $styles.colors.onScrim.withValues(alpha: 0.3),
              ),
            ),
            const Gap(6),
            Text(
              '$percent%',
              style: $styles.text.bodySmall.copyWith(
                color: $styles.colors.onScrim,
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _volumeIcon(double value) {
    if (value <= 0) return AppIcons.volumeOff;
    if (value < 0.5) return AppIcons.volumeLow;
    return AppIcons.volumeHigh;
  }
}

/// 双击快进/快退浮层：显示图标与时间增量。
class const _SkipHint({required final Duration delta}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isForward = !delta.isNegative;
    final absDelta = delta.abs();
    final sign = isForward ? '+' : '-';

    return Align(
      alignment: Alignment.center,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: $styles.colors.scrim.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isForward ? AppIcons.fastForward : AppIcons.fastRewind,
              color: $styles.colors.onScrim,
              size: 28,
            ),
            const Gap(4),
            Text(
              '$sign${formatPlayerTimestamp(absDelta)}',
              style: $styles.text.bodySmallBold.copyWith(
                color: $styles.colors.onScrim,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 手势回调集合，供 widget 测试直接驱动。
class const PlayerGestureHandlers({
  required final void Function(DragStartDetails details) onHorizontalDragStart,
  required final void Function(DragUpdateDetails details)
  onHorizontalDragUpdate,
  required final void Function(DragEndDetails details) onHorizontalDragEnd,
  required final void Function(DragStartDetails details) onVerticalDragStart,
  required final void Function(DragUpdateDetails details) onVerticalDragUpdate,
  required final void Function(DragEndDetails details) onVerticalDragEnd,
  required final void Function(TapDownDetails details) onDoubleTapDown,
  final VoidCallback? onTap,
});
