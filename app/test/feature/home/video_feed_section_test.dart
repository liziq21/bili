import 'package:app/design/design.dart';
import 'package:app/feature/home/bloc/home_bloc.dart';
import 'package:app/feature/home/home_config.dart';
import 'package:app/feature/home/widgets/video_feed_section.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/l10n/localization_file/app_localizations_zh.dart';
import 'package:app/ui/common/rate_limit_retry.dart';
import 'package:app/ui/video_card.dart';
import 'package:data/data.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// #662：网格的 `mainAxisExtent` 必须容得下卡片真实的文字块。
///
/// 旧公式用 `fontSize * height * 行数` 估算，既漏掉行高向上取整，也漏掉 CJK
/// 回退字体比 `fontSize * height` 更高的自然行距，于是卡片底部的 Column 在
/// 360 宽两列（以及放大字号）时会溢出零点几到几像素。
class const _RateLimited() implements RateLimitedFailure;

void main() {
  VideoModel video() => VideoModel(
    id: 'BV1xx411c7mD',
    title: '测试用的视频标题测试用的视频标题测试用的视频标题',
    url: 'https://example.com/video/1',
    thumbnailUrl: '',
    viewCount: 100000,
    uploadDate: DateTime(2026, 9, 17),
  );

  Future<void> pump(
    WidgetTester tester, {
    required Size size,
    required double textScale,
    required Widget child,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Scaffold(body: child),
      ),
    );
    await tester.pump();
  }

  Widget feed({bool withMore = false}) => CustomScrollView(
    slivers: [
      VideoFeedSection(
        section: FeedSectionState<VideoModel>(
          id: 'video_section',
          title: '热门视频',
          status: FeedStatus.success,
          items: [video(), video()],
        ),
        homeConfig: HomeConfig({}),
        onVideoTap: (_) {},
        onMorePressed: withMore ? (_) {} : null,
        onRetry: () {},
        onLoadMore: () {},
      ),
    ],
  );

  Widget defaultGrid(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const columns = 2;
      const spacing = 8.0;
      final cardWidth = (constraints.maxWidth - spacing) / columns;
      return GridView.builder(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: spacing,
          crossAxisSpacing: spacing,
          mainAxisExtent: videoCardExtent(context, cardWidth),
        ),
        itemCount: 2,
        itemBuilder: (context, index) => VideoCard(videoInfoBase: video()),
      );
    },
  );

  /// 标题的每一行都必须落在段落自己的高度内。
  ///
  /// `Flexible` 把标题压到不足两行时不会抛异常，`takeException()` 看不见这种
  /// 裁切，所以直接检查排版出来的行盒（#678 review）。
  void expectTitleLinesFit(WidgetTester tester) {
    final title = video().title;
    final elements = find.text(title).evaluate();
    expect(elements, isNotEmpty);
    for (final element in elements) {
      final paragraph = element.renderObject! as RenderParagraph;
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: title.length),
      );
      expect(boxes, isNotEmpty);
      for (final box in boxes) {
        expect(
          box.bottom,
          lessThanOrEqualTo(paragraph.size.height + 0.5),
          reason: 'a title line is clipped by the cell height',
        );
      }
    }
  }

  group('load more footer', () {
    Future<void> pumpFooter(
      WidgetTester tester, {
      required Object? error,
      required VoidCallback onLoadMore,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                VideoFeedSection(
                  section: FeedSectionState<VideoModel>(
                    id: 'video_section',
                    title: '热门视频',
                    status: error == null
                        ? FeedStatus.success
                        : FeedStatus.failure,
                    items: [video(), video()],
                    hasMore: true,
                    error: error,
                  ),
                  homeConfig: HomeConfig({}),
                  onVideoTap: (_) {},
                  onRetry: () {},
                  onLoadMore: onLoadMore,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('loads the next page on tap', (tester) async {
      var loaded = 0;
      await pumpFooter(tester, error: null, onLoadMore: () => loaded++);

      await tester.tap(find.text(AppLocalizationsZh().continueLoading));
      await tester.pump();

      expect(loaded, 1);
    });

    testWidgets('holds the retry behind the cooldown after a rate limit', (
      tester,
    ) async {
      var loaded = 0;
      await pumpFooter(
        tester,
        error: const _RateLimited(),
        onLoadMore: () => loaded++,
      );

      final l10n = AppLocalizationsZh();
      final countdown = find.text(
        l10n.retryInSeconds(rateLimitRetryBaseCooldown.inSeconds),
      );
      expect(countdown, findsOneWidget);

      await tester.tap(countdown);
      await tester.pump();

      expect(loaded, 0);
    });
  });

  testWidgets('feed cards expose the more-actions button for each video', (
    tester,
  ) async {
    final tapped = <String>[];
    await pump(
      tester,
      size: const Size(400, 900),
      textScale: 1,
      child: CustomScrollView(
        slivers: [
          VideoFeedSection(
            section: FeedSectionState<VideoModel>(
              id: 'video_section',
              title: '热门视频',
              status: FeedStatus.success,
              items: [video()],
            ),
            homeConfig: HomeConfig({}),
            onVideoTap: (_) {},
            onMorePressed: (video) => tapped.add(video.id),
            onRetry: () {},
            onLoadMore: () {},
          ),
        ],
      ),
    );

    await tester.tap(find.byTooltip(AppLocalizationsZh().moreOptions));
    await tester.pump();

    expect(tapped, ['BV1xx411c7mD']);
  });

  testWidgets('feed cards stay button-free without a more handler', (
    tester,
  ) async {
    await pump(tester, size: const Size(400, 900), textScale: 1, child: feed());

    expect(find.byTooltip(AppLocalizationsZh().moreOptions), findsNothing);
  });

  testWidgets('a ranked section numbers its cards from one', (tester) async {
    await pump(
      tester,
      size: const Size(400, 900),
      textScale: 1,
      child: CustomScrollView(
        slivers: [
          VideoFeedSection(
            section: FeedSectionState<VideoModel>(
              id: 'ranking',
              title: '排行榜',
              status: FeedStatus.success,
              items: [video(), video()],
              ranked: true,
            ),
            homeConfig: HomeConfig({}),
            onVideoTap: (_) {},
            onRetry: () {},
            onLoadMore: () {},
          ),
        ],
      ),
    );

    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    // 名次替代了占位头像。
    expect(find.byIcon(AppIcons.avatarFallback), findsNothing);
  });

  // 手机两列约 168 宽，标题行扣掉 32px 按钮后每行只剩两三个字；宽屏两列
  // 约 440 宽放得下，两档都要验证网格真的把 compact 传给了卡片。
  for (final (width, onCover) in <(double, bool)>[(360, true), (900, false)]) {
    testWidgets(
      'feed grid puts the more button ${onCover ? 'on the cover' : 'in the title row'} at $width',
      (tester) async {
        await pump(
          tester,
          size: Size(width, 900),
          textScale: 1,
          child: feed(withMore: true),
        );

        final cover = tester.getRect(find.byType(AspectRatio).first);
        final more = tester.getRect(
          find.byTooltip(AppLocalizationsZh().moreOptions).first,
        );
        expect(cover.contains(more.center), onCover);
      },
    );
  }

  // 400 与 432 是 #678 实测报告里溢出的两个宽度，必须进矩阵。
  for (final width in <double>[320, 360, 390, 400, 411, 432, 480]) {
    for (final scale in <double>[1, 1.3, 1.5, 2]) {
      testWidgets(
        'feed cards do not overflow at ${width.toInt()} wide, text scale $scale',
        (tester) async {
          await pump(
            tester,
            size: Size(width, 900),
            textScale: scale,
            child: feed(withMore: true),
          );

          expect(tester.takeException(), isNull);
          expectTitleLinesFit(tester);
        },
      );

      testWidgets(
        'default cards do not overflow at ${width.toInt()} wide, text scale $scale',
        (tester) async {
          await pump(
            tester,
            size: Size(width, 900),
            textScale: scale,
            child: Builder(builder: defaultGrid),
          );

          expect(tester.takeException(), isNull);
          expectTitleLinesFit(tester);
        },
      );
    }
  }
}
