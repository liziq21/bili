import 'package:app/feature/notification/notification_presenter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// `AndroidNotificationPresenter` 只声明 Android 原生能力。
///
/// Web 无法在 VM 测试里构造，但 `PlatformInfo.isAndroid` 在 Web 下恒为 false，
/// 该分支由 `platform_info_test.dart` 的 `PlatformTraits` 用例覆盖。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AndroidNotificationPresenter support', () {
    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });

    test('is supported on Android', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      expect(AndroidNotificationPresenter().isSupported, isTrue);
    });

    for (final platform in [
      TargetPlatform.iOS,
      TargetPlatform.linux,
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.fuchsia,
    ]) {
      test('is not supported on $platform', () {
        debugDefaultTargetPlatformOverride = platform;

        expect(AndroidNotificationPresenter().isSupported, isFalse);
      });
    }
  });
}
