import 'package:app/utils/platfrom_info.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests for the platform classification.
///
/// [PlatformTraits] takes both inputs explicitly, so the Web branch is covered
/// here: `kIsWeb` is a compile-time constant that is always `false` in the VM,
/// and a test that only drives the [PlatformInfo] getters could never reach it.
///
/// The getter group drives `debugDefaultTargetPlatformOverride` instead of
/// asserting against the host, because the runner reports Linux for every test.
void main() {
  group('PlatformTraits web classification', () {
    for (final platform in TargetPlatform.values) {
      test('web never reports the host system as a native OS ($platform)', () {
        final traits = PlatformTraits(isWeb: true, targetPlatform: platform);

        expect(traits.isWeb, isTrue);
        expect(traits.isWindows, isFalse);
        expect(traits.isLinux, isFalse);
        expect(traits.isMacOS, isFalse);
        expect(traits.isAndroid, isFalse);
        expect(traits.isIOS, isFalse);
        expect(traits.isDesktop, isFalse);
        expect(traits.isMobile, isFalse);
        expect(traits.isDesktopOrWeb, isTrue);
      });
    }
  });

  group('PlatformTraits native classification', () {
    const cases = [
      (
        TargetPlatform.windows,
        (
          windows: true,
          linux: false,
          macOS: false,
          android: false,
          iOS: false,
          desktop: true,
          mobile: false,
        ),
      ),
      (
        TargetPlatform.linux,
        (
          windows: false,
          linux: true,
          macOS: false,
          android: false,
          iOS: false,
          desktop: true,
          mobile: false,
        ),
      ),
      (
        TargetPlatform.macOS,
        (
          windows: false,
          linux: false,
          macOS: true,
          android: false,
          iOS: false,
          desktop: true,
          mobile: false,
        ),
      ),
      (
        TargetPlatform.android,
        (
          windows: false,
          linux: false,
          macOS: false,
          android: true,
          iOS: false,
          desktop: false,
          mobile: true,
        ),
      ),
      (
        TargetPlatform.iOS,
        (
          windows: false,
          linux: false,
          macOS: false,
          android: false,
          iOS: true,
          desktop: false,
          mobile: true,
        ),
      ),
    ];

    for (final (platform, expected) in cases) {
      test('$platform', () {
        final traits = PlatformTraits(isWeb: false, targetPlatform: platform);

        expect(traits.isWeb, isFalse);
        expect(traits.isWindows, expected.windows);
        expect(traits.isLinux, expected.linux);
        expect(traits.isMacOS, expected.macOS);
        expect(traits.isAndroid, expected.android);
        expect(traits.isIOS, expected.iOS);
        expect(traits.isDesktop, expected.desktop);
        expect(traits.isMobile, expected.mobile);
        expect(traits.isDesktopOrWeb, expected.desktop);
      });
    }
  });

  group('PlatformTraits unclassified platforms', () {
    test('Fuchsia belongs to neither desktop nor mobile', () {
      final traits = PlatformTraits(
        isWeb: false,
        targetPlatform: TargetPlatform.fuchsia,
      );

      expect(traits.isDesktop, isFalse);
      expect(traits.isMobile, isFalse);
      expect(traits.isDesktopOrWeb, isFalse);
      expect(traits.isWindows, isFalse);
      expect(traits.isLinux, isFalse);
      expect(traits.isMacOS, isFalse);
      expect(traits.isAndroid, isFalse);
      expect(traits.isIOS, isFalse);
    });

    test('at most one OS predicate holds for any environment and platform', () {
      for (final isWeb in [true, false]) {
        for (final platform in TargetPlatform.values) {
          final traits = PlatformTraits(isWeb: isWeb, targetPlatform: platform);
          final matched = [
            traits.isWindows,
            traits.isLinux,
            traits.isMacOS,
            traits.isAndroid,
            traits.isIOS,
          ].where((flag) => flag).length;

          expect(
            matched,
            lessThanOrEqualTo(1),
            reason:
                'isWeb=$isWeb platform=$platform matched $matched OS '
                'predicates',
          );
        }
      }
    });

    test('exactly one of desktop and mobile holds per classified platform', () {
      const classified = [
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.android,
        TargetPlatform.iOS,
      ];

      for (final platform in classified) {
        final traits = PlatformTraits(isWeb: false, targetPlatform: platform);
        expect(
          traits.isDesktop ^ traits.isMobile,
          isTrue,
          reason: 'platform $platform matched neither or both categories',
        );
      }
    });
  });

  group('PlatformInfo getters', () {
    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });

    test('traits mirror the live runtime environment', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      expect(PlatformInfo.isWeb, kIsWeb);
      expect(PlatformInfo.traits.isWeb, kIsWeb);
      expect(PlatformInfo.traits.targetPlatform, TargetPlatform.android);
    });

    final osGetters = <(TargetPlatform, bool Function())>[
      (TargetPlatform.windows, () => PlatformInfo.isWindows),
      (TargetPlatform.linux, () => PlatformInfo.isLinux),
      (TargetPlatform.macOS, () => PlatformInfo.isMacOS),
      (TargetPlatform.android, () => PlatformInfo.isAndroid),
      (TargetPlatform.iOS, () => PlatformInfo.isIOS),
    ];

    for (final (platform, isOwnOs) in osGetters) {
      test('$platform matches only its own OS getter', () {
        debugDefaultTargetPlatformOverride = platform;

        final matched = [
          PlatformInfo.isWindows,
          PlatformInfo.isLinux,
          PlatformInfo.isMacOS,
          PlatformInfo.isAndroid,
          PlatformInfo.isIOS,
        ].where((flag) => flag).length;

        expect(isOwnOs(), isTrue);
        expect(matched, 1);
      });
    }

    for (final platform in [
      TargetPlatform.windows,
      TargetPlatform.linux,
      TargetPlatform.macOS,
    ]) {
      test('$platform reports desktop, not mobile, not web', () {
        debugDefaultTargetPlatformOverride = platform;

        expect(PlatformInfo.isDesktop, isTrue);
        expect(PlatformInfo.isMobile, isFalse);
        expect(PlatformInfo.isDesktopOrWeb, isTrue);
        expect(PlatformInfo.isWeb, isFalse);
        expect(PlatformInfo.isAndroid, isFalse);
        expect(PlatformInfo.isIOS, isFalse);
      });
    }

    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      test('$platform reports mobile, not desktop, not web', () {
        debugDefaultTargetPlatformOverride = platform;

        expect(PlatformInfo.isMobile, isTrue);
        expect(PlatformInfo.isDesktop, isFalse);
        expect(PlatformInfo.isDesktopOrWeb, isFalse);
        expect(PlatformInfo.isWeb, isFalse);
        expect(PlatformInfo.isWindows, isFalse);
        expect(PlatformInfo.isLinux, isFalse);
        expect(PlatformInfo.isMacOS, isFalse);
      });
    }

    test('Fuchsia is neither desktop nor mobile nor desktop-or-web', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.fuchsia;

      expect(PlatformInfo.isDesktop, isFalse);
      expect(PlatformInfo.isMobile, isFalse);
      expect(PlatformInfo.isDesktopOrWeb, isFalse);
    });
  });
}
