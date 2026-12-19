import 'dart:async';
import 'dart:ui' as ui;

import 'package:app/app_scaffold.dart';
import 'package:app/design/design.dart';
import 'package:app/feature/video/common_widgets/avatar_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 永不完成的解码，用来停在「加载中」。
final class _PendingImageProvider()
    extends ImageProvider<_PendingImageProvider> {
  @override
  Future<_PendingImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _PendingImageProvider key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(Completer<ImageInfo>().future);
}

/// 解码失败，模拟 404 / 损坏图片。
final class _FailingImageProvider()
    extends ImageProvider<_FailingImageProvider> {
  @override
  Future<_FailingImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _FailingImageProvider key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(
    Future<ImageInfo>.error(StateError('decode failed')),
  );
}

final class _StaticImageProvider(final ui.Image image)
    extends ImageProvider<_StaticImageProvider> {
  @override
  Future<_StaticImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _StaticImageProvider key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(
    // ImageInfo 拥有并负责 dispose 传入的图像，所以交出一个克隆。
    SynchronousFuture(ImageInfo(image: image.clone())),
  );
}

/// 延迟完成解码，模拟 `CachedNetworkImageProvider` 的异步加载路径。
final class _AsyncImageProvider(final ui.Image image)
    extends ImageProvider<_AsyncImageProvider> {
  @override
  Future<_AsyncImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _AsyncImageProvider key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(
    Future<ImageInfo>.delayed(
      const Duration(milliseconds: 10),
      () => ImageInfo(image: image.clone()),
    ),
  );
}

/// #1146：头像地址缺失、加载中或加载失败时必须显示占位图标，不能只剩一个
/// 与背景同色的空圆。
void main() {
  Widget mount({
    required String? imageUrl,
    ThemeMode mode = ThemeMode.dark,
    ImageProvider Function(String url)? imageProvider,
  }) => MaterialApp(
    themeMode: mode,
    theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
    darkTheme: appThemeData(AppColors(BrandPalette.of(Brightness.dark))),
    home: AppScaffold(
      child: Center(
        child: AvatarImage(
          imageUrl: imageUrl,
          radius: 20,
          iconSize: 24,
          imageProvider: imageProvider,
        ),
      ),
    ),
  );

  Finder fallbackFinder() => find.descendant(
    of: find.byType(AvatarImage),
    matching: find.byIcon(AppIcons.avatarFallback),
  );

  testWidgets('draws the fallback icon when the url is null', (tester) async {
    await tester.pumpWidget(mount(imageUrl: null));

    expect(fallbackFinder(), findsOneWidget);
  });

  testWidgets('draws the fallback icon when the url is empty', (tester) async {
    await tester.pumpWidget(mount(imageUrl: ''));

    expect(fallbackFinder(), findsOneWidget);
  });

  testWidgets('keeps the fallback icon while the image is loading', (
    tester,
  ) async {
    await tester.pumpWidget(
      mount(
        imageUrl: 'https://example.com/a.png',
        imageProvider: (_) => _PendingImageProvider(),
      ),
    );
    await tester.pump();

    expect(fallbackFinder(), findsOneWidget);
  });

  testWidgets('draws the fallback icon when the image fails to load', (
    tester,
  ) async {
    await tester.pumpWidget(
      mount(
        imageUrl: 'https://example.com/missing.png',
        imageProvider: (_) => _FailingImageProvider(),
      ),
    );
    await tester.pump();

    expect(fallbackFinder(), findsOneWidget);
  });

  testWidgets('replaces the fallback icon once the image resolves', (
    tester,
  ) async {
    final image = (await tester.runAsync(
      () => createTestImage(width: 1, height: 1),
    ))!;
    addTearDown(image.dispose);

    await tester.pumpWidget(
      mount(
        imageUrl: 'https://example.com/a.png',
        imageProvider: (_) => _StaticImageProvider(image),
      ),
    );
    await tester.pump();

    expect(fallbackFinder(), findsNothing);
    expect(find.byType(RawImage), findsOneWidget);
  });

  testWidgets('shows the image, not the fallback, after an async load', (
    tester,
  ) async {
    // 生产环境走 `CachedNetworkImageProvider` 的异步路径：解码完成后
    // `frameBuilder` 收到 `frame = 0` 且 `wasSynchronouslyLoaded = false`，
    // 因此占位图标必须消失、真实图像必须出现。
    final image = (await tester.runAsync(
      () => createTestImage(width: 1, height: 1),
    ))!;
    addTearDown(image.dispose);

    await tester.pumpWidget(
      mount(
        imageUrl: 'https://example.com/a.png',
        imageProvider: (_) => _AsyncImageProvider(image),
      ),
    );

    expect(fallbackFinder(), findsOneWidget);
    expect(find.byType(RawImage), findsNothing);

    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();

    expect(fallbackFinder(), findsNothing);
    expect(find.byType(RawImage), findsOneWidget);
  });

  testWidgets('fallback icon uses onPrimaryContainer, not onScrim', (
    tester,
  ) async {
    // R2.2：onScrim 只能压在恒深 scrim 上。断言前景是配对角色而非裸色值。
    await tester.pumpWidget(mount(imageUrl: null));

    final icon = tester.widget<Icon>(fallbackFinder());
    expect(icon.color, $styles.colors.scheme.onPrimaryContainer);
    expect(icon.color, isNot($styles.colors.onScrim));
  });

  testWidgets('fallback icon clears the AA non-text threshold in both themes', (
    tester,
  ) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      await tester.pumpWidget(mount(imageUrl: null, mode: mode));

      final ratio = Contrast.ratio(
        $styles.colors.scheme.onPrimaryContainer,
        $styles.colors.scheme.primaryContainer,
      );
      expect(
        ratio,
        greaterThanOrEqualTo(Contrast.aaNonText),
        reason:
            '$mode fallback icon contrast ${ratio.toStringAsFixed(2)}:1 '
            'on primaryContainer',
      );
    }
  });
}
