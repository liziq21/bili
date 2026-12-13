import '../../../../l10n/compact_count.dart';
import '../../../../l10n/localization_file/app_localizations.dart';

/// `null` 表示来源没有提供该计数（未知），渲染为空串，不伪造 0。
String formatVideoInfoCount(int? count, AppLocalizations l10n) =>
    count == null ? '' : formatCompactCount(count, l10n);

/// 把秒数格式化为 `mm:ss` 或 `h:mm:ss`。
String formatVideoInfoDuration(int? seconds) {
  if (seconds == null || seconds <= 0) return '';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  final mm = m.toString().padLeft(2, '0');
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$m:$ss';
}
