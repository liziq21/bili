import 'package:app/data/repository/video_detail_repository.dart';
import 'package:app/design/design.dart';
import 'package:app/feature/video/bloc/video_bloc.dart';
import 'package:app/feature/video/common_widgets/playback_speed_chip.dart';
import 'package:app/feature/video/common_widgets/sleep_timer_picker.dart';
import 'package:app/feature/video/common_widgets/video_player.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/player/danmaku/danmaku_settings_sheet.dart';
import 'package:app/player/media_playback_controller.dart';
import 'package:app/ui/common/quality_chip.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart' show VideoParams;
import 'package:model/model.dart';

import 'fake_platform_player.dart';

void main() {
  /// 折叠屏展开态左栏的实际宽度：760dp 视口减去右栏与分隔线。
  const foldablePaneWidth = 454.0;

  /// 递增的播放器 key 序号，让同一个测试里的多次 pump 拿到独立状态。
  var pumpCount = 0;

  Future<({MediaPlaybackController controller, FakePlatformPlayer fake})>
  pumpControls(
    WidgetTester tester, {
    double paneWidth = foldablePaneWidth,
    double paneHeight = 600,
    double viewportWidth = 760,
    double viewportHeight = 900,
    double textScale = 1,
    Locale locale = const Locale('en'),
    bool queue = true,
    VoidCallback? onToggleFullscreen,
    String? qualityLabel,
  }) async {
    tester.view.physicalSize = Size(viewportWidth, viewportHeight);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final fake = FakePlatformPlayer();
    final controller = MediaPlaybackController(fake);
    final bloc = VideoBloc(
      repository: _ReadyStreamRepository(qualityLabel: qualityLabel),
    );
    addTearDown(controller.dispose);
    addTearDown(bloc.close);

    bloc.add(const LoadMediaStream('BV123'));
    await tester.pump();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: paneWidth,
              height: paneHeight,
              child: BlocProvider<VideoBloc>.value(
                value: bloc,
                child: VideoPlayer(
                  // 每次调用都换 key：同一测试里连续 pumpControls 时，
                  // 无 key 的 `VideoPlayer` 会复用上一个 element，其
                  // `_playback` 仍绑在旧 controller 上（heydeer finding）。
                  key: ValueKey(pumpCount++),
                  controller: controller,
                  onToggleFullscreen: onToggleFullscreen,
                  surfaceBuilder: (_) =>
                      const ColoredBox(color: Color(0xFF000000)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    fake.emitVideoParams(const VideoParams(dw: 1920, dh: 1080));
    await tester.pump();
    if (queue) {
      // 队列成为在播项后，控制栏显示的是队列条目的流；档位名要写在它上面，
      // 否则画质 chip 会退回加载态的 `Auto`。
      await controller.openQueueItems([
        PlaybackQueueItem(
          stream: MediaStream(
            videoUrl: 'https://example.com/1.m4s',
            height: 1080,
            bitrate: 3000000,
            qualityLabel: qualityLabel,
          ),
          videoId: 'one',
          title: 'First video',
        ),
        PlaybackQueueItem(
          stream: MediaStream(
            videoUrl: 'https://example.com/2.m4s',
            height: 1080,
            bitrate: 3000000,
            qualityLabel: qualityLabel,
          ),
          videoId: 'two',
          title: 'Second video',
        ),
      ]);
      await tester.pump();
    }
    return (controller: controller, fake: fake);
  }

  Finder menuButton() => find.byIcon(AppIcons.moreVert);

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(menuButton());
    // 菜单入场动画结束后菜单项才可点。
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// 点选一个循环档位。菜单保持展开，状态流回推后需要一帧重建菜单项与
  /// 语义树，再一帧让语义树刷新。
  Future<void> selectMode(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pump();
    await tester.pump();
  }

  String modeLabel(PlaybackQueueMode mode) => switch (mode) {
    PlaybackQueueMode.none => 'Loop: off',
    PlaybackQueueMode.single => 'Repeat one',
    PlaybackQueueMode.loop => 'Repeat queue',
  };

  /// 断言三档里只有 [expected] 带 checked 语义。
  void expectCheckedMode(WidgetTester tester, PlaybackQueueMode expected) {
    for (final mode in PlaybackQueueMode.values) {
      expect(
        tester.getSemantics(find.text(modeLabel(mode))),
        isSemantics(hasCheckedState: true, isChecked: mode == expected),
        reason: '${modeLabel(mode)} checked should be ${mode == expected}',
      );
    }
  }

  group('compact control row (#1216)', () {
    testWidgets('keeps every primary control on a single row', (tester) async {
      await pumpControls(tester);

      final primary = ['Previous', 'Pause', 'Next', 'Playback queue'];
      for (final tooltip in primary) {
        expect(find.byTooltip(tooltip), findsOneWidget, reason: tooltip);
      }
      expect(find.byType(QualityChip), findsOneWidget);
      expect(find.byType(PlaybackSpeedChip), findsOneWidget);
      expect(find.byTooltip('Fullscreen'), findsOneWidget);
      expect(menuButton(), findsOneWidget);

      // 同一行：所有控件落在同一个水平带里，高度不超过一个 48dp 触控目标
      // 加行内边距。
      final rects = <Rect>[
        for (final tooltip in primary) tester.getRect(find.byTooltip(tooltip)),
        tester.getRect(find.byType(QualityChip)),
        tester.getRect(find.byType(PlaybackSpeedChip)),
        tester.getRect(find.byTooltip('Fullscreen')),
        tester.getRect(menuButton()),
      ];
      final top = rects.map((rect) => rect.top).reduce((a, b) => a < b ? a : b);
      final bottom = rects
          .map((rect) => rect.bottom)
          .reduce((a, b) => a > b ? a : b);
      expect(bottom - top, lessThanOrEqualTo(56));
      // 没有横向溢出。
      expect(tester.takeException(), isNull);
    });

    testWidgets('the primary controls keep a 48dp touch target', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpControls(tester);

      // 传输按钮：IconButton 的命中盒。
      for (final tooltip in ['Previous', 'Pause', 'Next', 'Playback queue']) {
        final box = find.ancestor(
          of: find.byTooltip(tooltip),
          matching: find.byType(IconButton),
        );
        final size = tester.getSize(box.first);
        expect(size.width, greaterThanOrEqualTo(48), reason: tooltip);
        expect(size.height, greaterThanOrEqualTo(48), reason: tooltip);
      }
      // 两个 chip 在紧凑行里同样撑到 48×48dp 命中盒（`1x` 这类短标签
      // 的文字宽度不足 28dp，只限高会让触控区域横向缩水）。
      for (final finder in [
        find.byType(QualityChip),
        find.byType(PlaybackSpeedChip),
      ]) {
        final size = tester.getSize(finder);
        expect(size.width, greaterThanOrEqualTo(48), reason: '$finder');
        expect(size.height, greaterThanOrEqualTo(48), reason: '$finder');
      }
      // 浮层按钮的命中盒是它的语义节点（视觉 30×30、命中 48×48）。
      for (final tooltip in ['Fullscreen', 'More actions']) {
        final size = tester.getSize(find.bySemanticsLabel(tooltip));
        expect(size.width, greaterThanOrEqualTo(48), reason: tooltip);
        expect(size.height, greaterThanOrEqualTo(48), reason: tooltip);
      }
      semantics.dispose();
    });

    testWidgets(
      'a production-length quality label does not overflow the compact row',
      (tester) async {
        // 源侧 accept_description 的真实取值比 fixture 的 '1080P' 长得多
        // （bili_media_stream_test.dart 实测 '高清 1080P' / '1080P 高码率'，
        // 直播侧 '1080P60 HDR'）。紧凑行必须容得下它们，否则右端的全屏与
        // 「更多操作」——紧凑模式下循环/定时/弹幕的唯一入口——会被裁掉。
        //
        // 预热一次：本文件里第一次 pumpWidget 时 bloc 的首次加载还没落地，
        // chip 显示加载态的 `Auto`（宽度与真实档位标签不同），跳过这一帧。
        await pumpControls(tester);
        // 只用 golden 字体子集里已有的字（`超` 等新字会触发字体契约门禁）。
        const labels = [
          '1080P 高码率',
          '高清 1080P',
          '1080P60 HDR',
          '1080P 高码率 HDR',
        ];
        const widths = [452.0, 454.0, 480.0, 540.0, 620.0];
        for (final label in labels) {
          for (final width in widths) {
            for (final scale in [1.0, 2.0]) {
              final reason = '$label @ ${width}dp x$scale';
              await pumpControls(
                tester,
                paneWidth: width,
                textScale: scale,
                qualityLabel: label,
              );

              // 断言的是 chip 自己渲染的档位名，而不是页面上任意一处同名文本
              // （队列里的 fixture 用的是没有 qualityLabel 的 stream）。
              expect(
                tester
                    .widget<Text>(
                      find.descendant(
                        of: find.byType(QualityChip),
                        matching: find.byType(Text),
                      ),
                    )
                    .data,
                label,
                reason: reason,
              );
              // 完整队列控制组（上一集/下一集）与长档位名同时在场：
              // 这才是源侧真实组合。
              expect(
                find.byTooltip('Previous'),
                findsOneWidget,
                reason: reason,
              );
              expect(find.byTooltip('Next'), findsOneWidget, reason: reason);
              expect(tester.takeException(), isNull, reason: reason);

              // 紧凑行的右端必须留在画面内：全屏与「更多操作」可以看不到，
              // 但不能画到画面外面去。
              final pane = tester.getRect(find.byType(VideoPlayer));
              for (final tooltip in ['Fullscreen', 'More actions']) {
                final finder = find.byTooltip(tooltip);
                if (finder.evaluate().isEmpty) continue;
                final rect = tester.getRect(finder);
                expect(
                  rect.right,
                  lessThanOrEqualTo(pane.right - 8 + 0.5),
                  reason: '$reason $tooltip',
                );
              }
            }
          }
        }
      },
    );

    testWidgets('the quality pill hugs the rest of the right group', (
      tester,
    ) async {
      // `Flexible` 让画质 chip 拿到剩余宽度；chip 内的 `Align` 若不给
      // `widthFactor`，药丸会在整段剩余宽度里居中，和倍速之间留出一条空洞。
      await pumpControls(tester, paneWidth: 540, qualityLabel: '1080P');

      final chipPill = tester.getRect(
        find.descendant(
          of: find.byType(QualityChip),
          matching: find.byType(Ink),
        ),
      );
      final speed = tester.getRect(find.byType(PlaybackSpeedChip));
      expect(speed.left - chipPill.right, lessThan(24));
    });

    testWidgets('the overflow menu holds loop mode, sleep timer and danmaku', (
      tester,
    ) async {
      await pumpControls(tester);

      // 低频操作不在主行上。
      expect(find.byTooltip('Loop: off'), findsNothing);
      expect(find.text('Timer'), findsNothing);

      await openMenu(tester);

      expect(find.text('Loop: off'), findsOneWidget);
      expect(find.text('Sleep timer · Timer'), findsOneWidget);
      expect(find.text('Danmaku settings'), findsOneWidget);
    });

    testWidgets('the overflow menu offers all loop modes and marks the active '
        'one', (tester) async {
      final semantics = tester.ensureSemantics();
      final (:controller, fake: _) = await pumpControls(tester);

      await openMenu(tester);

      // 三档都直接列出来，且任一时刻只有当前档位带 checked 语义。
      for (final mode in PlaybackQueueMode.values) {
        expect(find.text(modeLabel(mode)), findsOneWidget);
      }
      expectCheckedMode(tester, PlaybackQueueMode.none);

      // 点选「队列循环」直接跳过单曲循环。旧实现会从关闭轮转到单曲循环，
      // 所以这一步单独就能区分「选中目标档位」与「轮转到下一档」。
      await selectMode(tester, modeLabel(PlaybackQueueMode.loop));
      expect(controller.state.queueMode, PlaybackQueueMode.loop);
      // 菜单保持展开，checked 语义随之更新，读屏可播报。
      expectCheckedMode(tester, PlaybackQueueMode.loop);

      // 反向选择同样只在点击目标档位时成立。
      await selectMode(tester, modeLabel(PlaybackQueueMode.single));
      expect(controller.state.queueMode, PlaybackQueueMode.single);
      expectCheckedMode(tester, PlaybackQueueMode.single);

      await selectMode(tester, modeLabel(PlaybackQueueMode.none));
      expect(controller.state.queueMode, PlaybackQueueMode.none);
      expectCheckedMode(tester, PlaybackQueueMode.none);

      semantics.dispose();
    });

    // 验收前提：紧凑行生效时，en / zh 在 1x 与 2x 下菜单都不溢出。紧凑阈值
    // 随字号放大，2x 需要更大的画面才能在紧凑行里打开菜单；每个场景单独
    // 注册，避免复用上一个测试残留的菜单与语义状态。
    void loopMenuLaysOut(
      String description, {
      required Locale locale,
      required double textScale,
      required Size viewport,
      required Size pane,
    }) {
      testWidgets(description, (tester) async {
        await pumpControls(
          tester,
          paneWidth: pane.width,
          paneHeight: pane.height,
          viewportWidth: viewport.width,
          viewportHeight: viewport.height,
          textScale: textScale,
          locale: locale,
        );
        await openMenu(tester);

        // 三档都在菜单里；标签随 locale 变化，用控件类型断言。
        expect(
          find.byType(RadioMenuButton<PlaybackQueueMode>),
          findsNWidgets(3),
        );
        expect(tester.takeException(), isNull);
      });
    }

    loopMenuLaysOut(
      'the loop menu lays out in English at 1x',
      locale: const Locale('en'),
      textScale: 1,
      viewport: const Size(760, 900),
      pane: const Size(foldablePaneWidth, 600),
    );
    loopMenuLaysOut(
      'the loop menu lays out in Chinese at 1x',
      locale: const Locale('zh', 'CN'),
      textScale: 1,
      viewport: const Size(760, 900),
      pane: const Size(foldablePaneWidth, 600),
    );
    loopMenuLaysOut(
      'the loop menu lays out in English at 2x',
      locale: const Locale('en'),
      textScale: 2,
      viewport: const Size(1200, 1200),
      pane: const Size(1100, 900),
    );
    loopMenuLaysOut(
      'the loop menu lays out in Chinese at 2x',
      locale: const Locale('zh', 'CN'),
      textScale: 2,
      viewport: const Size(1200, 1200),
      pane: const Size(1100, 900),
    );

    testWidgets('the overflow sleep timer opens the existing picker', (
      tester,
    ) async {
      await pumpControls(tester);

      await openMenu(tester);
      await tester.tap(find.text('Sleep timer · Timer'));
      // 菜单退场 + 底部弹层入场都在同一个动画帧序列里，等它们走完。
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(SleepTimerPicker), findsOneWidget);
    });

    testWidgets('the overflow danmaku item opens the player settings sheet', (
      tester,
    ) async {
      await pumpControls(tester);

      await openMenu(tester);
      await tester.tap(find.text('Danmaku settings'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(DanmakuSettingsSheet), findsOneWidget);
    });

    testWidgets('without a queue the menu has no loop item', (tester) async {
      await pumpControls(tester, queue: false);

      expect(find.byTooltip('Previous'), findsNothing);
      expect(menuButton(), findsOneWidget);

      await openMenu(tester);

      expect(find.text('Sleep timer · Timer'), findsOneWidget);
      expect(find.text('Danmaku settings'), findsOneWidget);
      expect(find.textContaining('Loop'), findsNothing);
      expect(find.byType(RadioMenuButton<PlaybackQueueMode>), findsNothing);
    });

    testWidgets('the primary controls still act on the player', (tester) async {
      final semantics = tester.ensureSemantics();
      var fullscreenTaps = 0;
      final (:controller, :fake) = await pumpControls(
        tester,
        onToggleFullscreen: () => fullscreenTaps++,
      );
      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      expect(fake.pauseCalls, hasLength(1), reason: 'pause');

      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      expect(fake.playCalls, isNotEmpty, reason: 'resume');

      await tester.tap(find.byTooltip('Next'));
      await tester.pump();
      expect(fake.nextCalls, hasLength(1), reason: 'next');

      await tester.tap(find.byTooltip('Previous'));
      await tester.pump();
      expect(fake.previousCalls, hasLength(1), reason: 'previous');

      await tester.tap(find.byTooltip('Fullscreen'));
      await tester.pump();
      expect(fullscreenTaps, 1, reason: 'fullscreen');

      // 队列面板最后开：弹层会盖住控制行，之前的点击必须先在主行完成。
      await tester.tap(find.byTooltip('Playback queue'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Second video'), findsOneWidget, reason: 'queue');

      semantics.dispose();
    });

    testWidgets('no width in 380-620dp overflows at 1x, 1.3x or 2x', (
      tester,
    ) async {
      // 维护者验收：覆盖 380/406/440/454/480/540/585dp 附近的实际布局，
      // 至少覆盖 1x / 1.3x / 2x 字号与中英文，断言没有横向溢出。
      for (final width in [
        380.0,
        406.0,
        440.0,
        452.0,
        454.0,
        480.0,
        540.0,
        585.0,
        620.0,
      ]) {
        for (final scale in [1.0, 1.3, 2.0]) {
          for (final locale in [const Locale('en'), const Locale('zh', 'CN')]) {
            await pumpControls(
              tester,
              paneWidth: width,
              textScale: scale,
              locale: locale,
            );
            expect(
              tester.takeException(),
              isNull,
              reason: 'w=$width scale=$scale ${locale.languageCode}',
            );
          }
        }
      }
    });

    testWidgets('fits its measured threshold in both locales', (tester) async {
      // 452dp 是实测阈值（en 1x 需要约 450dp）。两种语言都必须在这个宽度
      // 下不溢出；放大字号走两行回退，由后面的用例覆盖。
      for (final locale in [const Locale('en'), const Locale('zh', 'CN')]) {
        await pumpControls(tester, paneWidth: 452, locale: locale);

        expect(find.byType(QualityChip), findsOneWidget, reason: '$locale');
        expect(tester.takeException(), isNull, reason: '$locale');
      }
    });
  });

  group('control row fallback (#1216)', () {
    testWidgets('below the compact threshold the controls use two rows', (
      tester,
    ) async {
      // 440dp 差 4dp 到阈值：退回传输 / 次要控制两行，定时按钮重新出现。
      await pumpControls(tester, paneWidth: 440);

      expect(menuButton(), findsNothing);
      expect(find.text('Timer'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone viewport keeps the stacked rows', (tester) async {
      // 视口 380dp 的手机竖屏保留 #737 的三行布局：紧凑行只在宽屏 / 折叠屏
      // 启用，不在本工单范围内改变手机布局。
      await pumpControls(tester, paneWidth: 380, viewportWidth: 380);

      expect(menuButton(), findsNothing);
      expect(find.text('Timer'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a doubled text scale still lays out without overflow', (
      tester,
    ) async {
      // 2x 字号下紧凑行按比例走高，落到两行回退，但不得溢出。
      await pumpControls(tester, textScale: 2);

      expect(tester.takeException(), isNull);
    });
  });
}

class _ReadyStreamRepository({final String? qualityLabel})
    implements VideoDetailRepository {
  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  }) async => Result.error(Exception('unused'));

  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String id, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) async => Result.success(
    MediaStream(
      videoUrl: 'https://example.com/v.m4s',
      height: 1080,
      bitrate: 3000000,
      qualityLabel: qualityLabel,
      alternatives: [
        MediaQualityOption(height: 1080, label: '1080P', bitrate: 3000000),
        MediaQualityOption(height: 720, label: '720P', bitrate: 1500000),
      ],
    ),
  );
}
