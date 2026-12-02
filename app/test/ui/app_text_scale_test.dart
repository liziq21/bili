import 'package:app/ui/app_text_scale.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Scales small text linearly and doubles anything above 14px, standing in for
/// the nonlinear curve Android 14+ reports.
final class const _StepTextScaler() extends TextScaler {
  @override
  double scale(double fontSize) => fontSize <= 14 ? fontSize : fontSize * 2;

  @override
  double get textScaleFactor => 1;
}

void main() {
  group('resolveAppTextScaler', () {
    test('returns the platform scaler unchanged at 1.0', () {
      const platform = TextScaler.linear(1.5);

      expect(resolveAppTextScaler(platform, 1.0), same(platform));
    });

    test('multiplies a linear platform scaler', () {
      final scaler = resolveAppTextScaler(const TextScaler.linear(1.5), 1.3);

      expect(scaler.scale(10), closeTo(19.5, 1e-9));
      expect(scaler.scale(16), closeTo(31.2, 1e-9));
    });

    test('preserves nonlinear platform scaling', () {
      final scaler = resolveAppTextScaler(const _StepTextScaler(), 1.2);

      expect(scaler.scale(10), closeTo(12, 1e-9));
      expect(scaler.scale(20), closeTo(48, 1e-9));
    });

    test('compares by platform scaler and factor', () {
      const platform = TextScaler.linear(1.5);

      expect(
        resolveAppTextScaler(platform, 1.2),
        resolveAppTextScaler(platform, 1.2),
      );
      expect(
        resolveAppTextScaler(platform, 1.2),
        isNot(resolveAppTextScaler(platform, 1.3)),
      );
    });
  });

  group('AppTextScale', () {
    testWidgets('combines the platform scale with the app preference', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      late TextScaler scaler;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => AppTextScale(
            fontScale: 1.3,
            child: child ?? const SizedBox.shrink(),
          ),
          home: Builder(
            builder: (context) {
              scaler = MediaQuery.textScalerOf(context);
              return const Text('x');
            },
          ),
        ),
      );

      expect(scaler.scale(10), closeTo(19.5, 1e-9));
    });

    testWidgets('keeps the platform scale when the preference is 1.0', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      late TextScaler scaler;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => AppTextScale(
            fontScale: 1.0,
            child: child ?? const SizedBox.shrink(),
          ),
          home: Builder(
            builder: (context) {
              scaler = MediaQuery.textScalerOf(context);
              return const Text('x');
            },
          ),
        ),
      );

      expect(scaler.scale(10), closeTo(15, 1e-9));
    });
  });
}
