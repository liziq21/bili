import 'package:app/feature/video/common_widgets/info/video_info_formatters.dart';
import 'package:app/l10n/localization_file/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final l10n = AppLocalizationsEn();

  group('formatVideoInfoCount', () {
    test('returns an empty string when the source omits the count', () {
      expect(formatVideoInfoCount(null, l10n), '');
    });

    test('formats counts with the locale compact unit', () {
      expect(formatVideoInfoCount(999, l10n), '999');
      expect(formatVideoInfoCount(1000, l10n), '1.0K');
      expect(formatVideoInfoCount(15500, l10n), '15.5K');
    });
  });

  group('formatVideoInfoDuration', () {
    test('returns an empty string for missing or non-positive durations', () {
      expect(formatVideoInfoDuration(null), '');
      expect(formatVideoInfoDuration(0), '');
      expect(formatVideoInfoDuration(-1), '');
    });

    test('formats durations under an hour as mm:ss', () {
      expect(formatVideoInfoDuration(5), '0:05');
      expect(formatVideoInfoDuration(65), '1:05');
      expect(formatVideoInfoDuration(3599), '59:59');
    });

    test('formats durations of an hour or more as h:mm:ss', () {
      expect(formatVideoInfoDuration(3600), '1:00:00');
      expect(formatVideoInfoDuration(3665), '1:01:05');
    });
  });
}
