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

const _textKey = ValueKey('scaled-text');

/// Pumps a fixed-size [Text] under [AppTextScale] and returns its rendered
/// width, so assertions measure layout rather than only the scaler object.
Future<double> _renderTextWidth(
  WidgetTester tester, {
  required double fontScale,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [...GlobalMaterialLocalizations.delegates],
      builder: (context, child) => AppTextScale(
        fontScale: fontScale,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const Center(
        child: Text('MMMM', key: _textKey, style: TextStyle(fontSize: 10)),
      ),
    ),
  );
  return tester.getSize(find.byKey(_textKey)).width;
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
    testWidgets('renders text at the platform scale times the app preference', (
      tester,
    ) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      tester.platformDispatcher.textScaleFactorTestValue = 1.0;
      final base = await _renderTextWidth(tester, fontScale: 1.0);

      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      final platformScaled = await _renderTextWidth(tester, fontScale: 1.0);
      expect(platformScaled, closeTo(base * 1.5, 0.5));

      final appScaled = await _renderTextWidth(tester, fontScale: 1.3);
      expect(appScaled, closeTo(platformScaled * 1.3, 0.5));
    });
  });
}
