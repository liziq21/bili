import 'package:material_ui/material_ui.dart';

/// Applies the user's font-size preference on top of the platform text scaler.
///
/// The platform scaler runs first so Android 14+ nonlinear scaling keeps
/// working; the in-app preference only multiplies its output. Returning the
/// platform scaler unchanged at `1.0` preserves its identity, avoiding rebuilds
/// and keeping the default path exactly as the platform rendered it.
TextScaler resolveAppTextScaler(TextScaler platformScaler, double fontScale) {
  if (fontScale == 1.0) return platformScaler;
  return _MultipliedTextScaler(platformScaler, fontScale);
}

@immutable
final class const _MultipliedTextScaler(
  final TextScaler _platformScaler,
  final double _fontScale,
) extends TextScaler {
  @override
  double scale(double fontSize) => _platformScaler.scale(fontSize) * _fontScale;

  @override
  double get textScaleFactor => scale(1.0);

  @override
  bool operator ==(Object other) =>
      other is _MultipliedTextScaler &&
      other._platformScaler == _platformScaler &&
      other._fontScale == _fontScale;

  @override
  int get hashCode => Object.hash(_platformScaler, _fontScale);

  @override
  String toString() => '$_platformScaler multiplied by ${_fontScale}x';
}

/// Applies [fontScale] to the platform text scaler for everything below it.
class const AppTextScale({
  super.key,
  required final double fontScale,
  required final Widget child,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: resolveAppTextScaler(
        MediaQuery.textScalerOf(context),
        fontScale,
      ),
    ),
    child: child,
  );
}
