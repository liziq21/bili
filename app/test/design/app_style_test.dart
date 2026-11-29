import 'package:app/design/design.dart';
import 'package:app/design/motion.dart';
import 'package:flutter_test/flutter_test.dart';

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
