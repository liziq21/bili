import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Android 12+ 的启动画面由系统绘制，图标取自
/// `windowSplashScreenAnimatedIcon`；不声明时系统回退到启动器图标，
/// 它的整块背景层会被裁成启动器形状，在标志后面露出一块底板
/// （就是「启动画面里应用图标带一个矩形轮廓」）。
///
/// 这里守住三件事：两种主题模式都声明了图标、图标指向只含标志的
/// foreground 矢量、那个矢量本身没有整块背景路径。
const _res = 'android/app/src/main/res';

const _iconItem =
    'android:windowSplashScreenAnimatedIcon">@drawable/ic_launcher_foreground<';

/// LaunchTheme 里某个 item 的取值，找不到时返回 null。
String? _launchThemeItem(String xml, String name) {
  final style = RegExp(
    r'<style\s+name="LaunchTheme"[^>]*>(.*?)</style>',
    dotAll: true,
  ).firstMatch(xml);
  if (style == null) return null;
  final item = RegExp(
    '<item\\s+name="$name">(.*?)</item>',
    dotAll: true,
  ).firstMatch(style.group(1)!);
  return item?.group(1)?.trim();
}

void main() {
  group('Android 12 splash contract', () {
    for (final dir in ['values-v31', 'values-night-v31']) {
      test('$dir LaunchTheme draws the mark without the launcher plate', () {
        final file = File('$_res/$dir/styles.xml');
        expect(file.existsSync(), isTrue, reason: '${file.path} is missing');
        final xml = file.readAsStringSync();

        expect(
          _launchThemeItem(xml, 'android:windowSplashScreenAnimatedIcon'),
          '@drawable/ic_launcher_foreground',
          reason:
              'The system falls back to the launcher icon (background layer '
              'included) when the animated icon is not declared.',
        );
        expect(
          _launchThemeItem(xml, 'android:windowSplashScreenBackground'),
          isNotNull,
          reason: 'The splash background must be pinned to the app surface',
        );
      });
    }

    test('the splash icon has no full-bleed background path', () {
      final vector = File('$_res/drawable/ic_launcher_foreground.xml');
      expect(vector.existsSync(), isTrue);
      final xml = vector.readAsStringSync();

      expect(
        xml,
        isNot(contains('M0,0h108v108h-108z')),
        reason:
            'A full-bleed path is the launcher background layer; the splash '
            'icon must contain the mark only.',
      );
      expect(xml, contains('android:strokeColor'));
    });

    test('the pre-12 launch drawable shows the transparent mark', () {
      for (final dir in ['drawable', 'drawable-night']) {
        final xml = File('$_res/$dir/launch_background.xml').readAsStringSync();
        expect(xml, contains('@drawable/splash'));
      }
    });
  });

  test('values-v31 declares the animated icon item exactly once per file', () {
    for (final dir in ['values-v31', 'values-night-v31']) {
      final xml = File('$_res/$dir/styles.xml').readAsStringSync();
      expect(
        _iconItem.allMatches(xml).length,
        1,
        reason: '$dir/styles.xml must declare the icon once',
      );
    }
  });
}
