import 'package:app/app.dart';
import 'package:app/utils/platfrom_info.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 窗口初始化只发生在桌面原生平台。
///
/// 这里断言的是条件本身与移动端的空操作，不去驱动真实宿主窗口：桌面分支的
/// 平台调用由 `flutter/windowsize` 通道替身记录，测试不碰真实窗口。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const windowSizeChannel = MethodChannel('flutter/windowsize');

  group('usesFixedWindowFrame', () {
    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });

    for (final platform in [
      TargetPlatform.windows,
      TargetPlatform.linux,
      TargetPlatform.macOS,
    ]) {
      test('$platform fixes the frame', () {
        debugDefaultTargetPlatformOverride = platform;

        expect(usesFixedWindowFrame, isTrue);
      });
    }

    for (final platform in [
      TargetPlatform.android,
      TargetPlatform.iOS,
      TargetPlatform.fuchsia,
    ]) {
      test('$platform leaves the frame to the system', () {
        debugDefaultTargetPlatformOverride = platform;

        expect(usesFixedWindowFrame, isFalse);
      });
    }

    test('mirrors the shared desktop classification', () {
      expect(usesFixedWindowFrame, PlatformInfo.isDesktop);
    });
  });

  group('setupWindow', () {
    late List<MethodCall> calls;

    setUp(() {
      calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(windowSizeChannel, (call) async {
            calls.add(call);
            if (call.method == 'getWindowInfo') {
              return {
                'frame': [0.0, 0.0, windowWidth, windowHeight],
                'scaleFactor': 1.0,
                'screen': {
                  'frame': [0.0, 0.0, 1920.0, 1080.0],
                  'visibleFrame': [0.0, 0.0, 1920.0, 1080.0],
                  'scaleFactor': 1.0,
                },
              };
            }
            return null;
          });
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(windowSizeChannel, null);
    });

    test('leaves the window untouched on mobile', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      setupWindow();

      expect(calls, isEmpty);
    });

    test('centers the fixed frame on desktop', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;

      setupWindow();
      // `getCurrentScreen()` 的回包经通道异步送达，`setWindowFrame` 在它之后。
      await pumpEventQueue();

      expect(
        calls.map((call) => call.method),
        containsAll([
          'setWindowTitle',
          'setWindowMinimumSize',
          'setWindowMaximumSize',
          'setWindowFrame',
        ]),
      );
      final frame =
          calls.singleWhere((call) => call.method == 'setWindowFrame').arguments
              as List<Object?>;
      expect(frame, [
        (1920 - windowWidth) / 2,
        (1080 - windowHeight) / 2,
        windowWidth,
        windowHeight,
      ]);
    });
  });
}
