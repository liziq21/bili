import 'package:app/design/design.dart';
import 'package:app/design/motion.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('uses standard animation durations by default', () {
    final times = AppStyle().times;

    expect(times.fast, const Duration(milliseconds: 300));
    expect(times.med, const Duration(milliseconds: 600));
    expect(times.slow, const Duration(milliseconds: 900));
    expect(times.extraSlow, const Duration(milliseconds: 1300));
    expect(times.pageTransition, const Duration(milliseconds: 200));
  });

  test('uses minimal animation durations when animations are disabled', () {
    final times = AppStyle(disableAnimations: true).times;

    expect(times.fast, const Duration(milliseconds: 1));
    expect(times.med, const Duration(milliseconds: 1));
    expect(times.slow, const Duration(milliseconds: 1));
    expect(times.extraSlow, const Duration(milliseconds: 1));
    expect(times.pageTransition, const Duration(milliseconds: 1));
  });

  test('keeps the SnackBar prompt readable when animations are disabled', () {
    // 动画令牌在「移除动画」下压到 1ms，拿它当停留时长会让提示一闪而过
    // 提示是给人读的，不随动效偏好缩放。
    expect(
      AppStyle().snackBarDuration,
      greaterThanOrEqualTo(const Duration(seconds: 2)),
    );
    expect(
      AppStyle(disableAnimations: true).snackBarDuration,
      greaterThanOrEqualTo(const Duration(seconds: 2)),
    );
  });

  test('scales the dense tier with the layout scale', () {
    // 手机（shortestSide <= 800）：scale = 1，密集层级与既有字面量一致。
    final phone = AppStyle(screenSize: const Size(360, 800)).text;
    expect(phone.labelDense.fontSize, 13);
    expect(phone.labelDenseSmall.fontSize, 12);
    expect(phone.bodyDense.fontSize, 13);
    expect(phone.metaDense.fontSize, 12);
    expect(phone.badgeDense.fontSize, 10);
    expect(phone.buttonDense.fontSize, 12);
    expect(phone.buttonDenseSmall.fontSize, 10);

    // 平板（shortestSide > 800）：scale = 1.1，密集行必须跟着放大。
    // 改回 copyWith(fontSize: N) 时 N 不乘 scale，同一屏会出现
    // 「标题放大、标签没放大」（#973）。
    final tablet = AppStyle(screenSize: const Size(1200, 900)).text;
    expect(tablet.labelDense.fontSize, closeTo(13 * 1.1, 1e-9));
    expect(tablet.labelDenseSmall.fontSize, closeTo(12 * 1.1, 1e-9));
    expect(tablet.bodyDense.fontSize, closeTo(13 * 1.1, 1e-9));
    expect(tablet.metaDense.fontSize, closeTo(12 * 1.1, 1e-9));
    expect(tablet.badgeDense.fontSize, closeTo(10 * 1.1, 1e-9));
    expect(tablet.buttonDense.fontSize, closeTo(12 * 1.1, 1e-9));
    expect(tablet.buttonDenseSmall.fontSize, closeTo(10 * 1.1, 1e-9));
  });

  test('keeps the dense line-height ratio of bodySmall', () {
    final text = AppStyle().text;

    for (final style in [text.labelDense, text.bodyDense, text.metaDense]) {
      expect(
        style.height! * style.fontSize!,
        closeTo(style.fontSize! * 23 / 14, 1e-9),
      );
    }
    expect(
      text.buttonDense.height! * text.buttonDense.fontSize!,
      closeTo(12, 1e-9),
    );
  });

  test('exposes Motion durations by default', () {
    final motion = AppStyle().motion;

    expect(motion.quick, Motion.quick);
    expect(motion.standard, Motion.standard);
    expect(motion.slow, Motion.slow);
    expect(motion.extraSlow, Motion.extraSlow);
  });

  test('collapses Motion durations when animations are disabled', () {
    final motion = AppStyle(disableAnimations: true).motion;

    expect(motion.quick, const Duration(milliseconds: 1));
    expect(motion.standard, const Duration(milliseconds: 1));
    expect(motion.slow, const Duration(milliseconds: 1));
    expect(motion.extraSlow, const Duration(milliseconds: 1));
  });
}
