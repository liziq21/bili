import 'dart:async';
import 'dart:ui' show SemanticsAction;

import 'package:app/data/repository/app_live_room_repository.dart';
import 'package:app/design/design.dart';
import 'package:app/domain/effective_source_capabilities.dart';
import 'package:app/domain/product_feature.dart';
import 'package:app/feature/live/live_screen.dart';
import 'package:app/feature/live/live_danmaku_overlay.dart';
import 'package:app/player/media_playback_controller.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/player/danmaku/danmaku_settings.dart';
import 'package:app/player/danmaku/danmaku_settings_sheet.dart';
import 'package:app/main.dart' show $styles;
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:model/model.dart';
import 'package:provider/provider.dart';

import '../video/fake_platform_player.dart';

class _FakeLiveDataSource()
    implements LiveRoomDetailRemoteDataSource, LiveRoomStreamRemoteDataSource {
  @override
  String get sourceId => 'fake';

  /// 置为 true 时详情接口失败，页面进入整页错误态。
  bool failDetail = false;

  /// 详情接口返回的在线人数。
  int online = 100;

  /// 详情接口返回的主播名。
  String anchorName = 'Streamer';

  /// 非 null 时详情接口挂起，用来稳定观察加载态。
  Completer<void>? detailGate;

  /// 非 null 时流地址接口挂起，避免加载态被流错误替换。
  Completer<void>? streamGate;

  /// 置为 true 时返回可播放地址，用来渲染播放器与控制条。
  bool streamSucceeds = false;

  /// 直播流返回的画质标签；null 时页面显示 Auto。
  String? qualityLabel;

  /// getLiveRoomDetail 被调用的次数，用于验证后台轮询的启停。
  int detailCalls = 0;

  /// getLiveRoomStream 被调用的次数，用于验证能力缺失时不发请求。
  int streamCalls = 0;

  @override
  Future<Result<LiveRoomDetail, Exception>> getLiveRoomDetail(
    int roomId,
  ) async {
    detailCalls++;
    final gate = detailGate;
    if (gate != null) await gate.future;
    if (failDetail) {
      return Result.error(Exception('room detail offline'));
    }
    return Result.success(
      LiveRoomDetail(
        roomId: 12345,
        title: 'Test Live Room',
        anchorName: anchorName,
        online: online,
        isLive: true,
      ),
    );
  }

  @override
  Future<Result<MediaStream, Exception>> getLiveRoomStream(
    int roomId, {
    int? preferQn,
  }) async {
    streamCalls++;
    final gate = streamGate;
    if (gate != null) await gate.future;
    if (!streamSucceeds) return Result.error(Exception('Stream unavailable'));
    return Result.success(
      MediaStream(
        videoUrl: 'https://example.com/live.m3u8',
        qualityLabel: qualityLabel,
      ),
    );
  }
}

Widget _buildScreen(
  _FakeLiveDataSource source, {
  Locale? locale,
  MediaPlaybackController? playbackController,
  Widget Function(BuildContext context, MediaPlaybackController controller)?
  surfaceBuilder,
  VoidCallback? onBackClick,
  EffectiveSourceCapabilities? effective,
}) {
  return MultiProvider(
    providers: [
      Provider<AppLiveRoomRepository>.value(
        value: AppLiveRoomRepository(source, source),
      ),
      if (effective != null)
        Provider<EffectiveSourceCapabilities>.value(value: effective),
    ],
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: LiveScreen(
        roomId: '12345',
        playbackController: playbackController,
        surfaceBuilder: surfaceBuilder,
        onBackClick: onBackClick,
      ),
    ),
  );
}

class _FakeVideoController() extends Fake implements VideoController;

void main() {
  test('the live surface keeps the app as the only control layer', () {
    // media_kit 内置控制层会画一条全窗口宽的进度条与时间文本，直播没有
    // 时间轴；null 即 NoVideoControls。
    final surface = buildLiveVideoSurface(_FakeVideoController());

    expect(surface.controls, isNull);
    expect(surface.fit, BoxFit.contain);
  });

  testWidgets('LiveScreen displays stream error and retry button', (
    tester,
  ) async {
    await tester.pumpWidget(_buildScreen(_FakeLiveDataSource()));
    await tester.pumpAndSettle();

    expect(find.text('Failed to load live stream'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
  });

  testWidgets(
    'a source without live stream shows unsupported state without retry',
    (tester) async {
      final source = _FakeLiveDataSource();
      await tester.pumpWidget(
        _buildScreen(
          source,
          effective: EffectiveSourceCapabilities(
            sourceId: 'fake',
            sourceEnabled: true,
            features: const {ProductFeature.liveView},
            videoFeeds: const [],
            liveFeeds: const [],
            videoStreamAvailable: false,
            liveStreamAvailable: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text("This source doesn't support live playback"),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsNothing);
      expect(find.text('Test Live Room'), findsOneWidget);
      expect(source.streamCalls, 0);
    },
  );

  testWidgets('embedded controls expose play/pause and a fullscreen entry', (
    tester,
  ) async {
    final source = _FakeLiveDataSource()..streamSucceeds = true;
    final fake = FakePlatformPlayer();
    final controller = MediaPlaybackController(fake);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _buildScreen(
        source,
        locale: const Locale('en'),
        playbackController: controller,
        surfaceBuilder: (_, _) =>
            const SizedBox.expand(child: ColoredBox(color: Color(0xFF000000))),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump();

    // 内嵌布局不再把控制条藏到全屏后面：播放/暂停与全屏入口都可达（#889）。
    expect(find.byTooltip('Pause'), findsOneWidget);
    expect(find.byTooltip('Toggle fullscreen'), findsOneWidget);
  });

  testWidgets('live danmaku overlay is hidden when the feature is disabled', (
    tester,
  ) async {
    final source = _FakeLiveDataSource()..streamSucceeds = true;
    final controller = MediaPlaybackController(FakePlatformPlayer());
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _buildScreen(
        source,
        playbackController: controller,
        surfaceBuilder: (_, _) =>
            const SizedBox.expand(child: ColoredBox(color: Color(0xFF000000))),
        effective: EffectiveSourceCapabilities(
          sourceId: 'fake',
          sourceEnabled: true,
          features: const {ProductFeature.liveView},
          videoFeeds: const [],
          liveFeeds: const [],
          videoStreamAvailable: false,
          liveStreamAvailable: true,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump();

    expect(find.byType(LiveDanmakuOverlay), findsNothing);
  });

  testWidgets(
    'the fullscreen entry hides the app bar and shows exit controls',
    (tester) async {
      final source = _FakeLiveDataSource()..streamSucceeds = true;
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _buildScreen(
          source,
          locale: const Locale('en'),
          playbackController: controller,
          surfaceBuilder: (_, _) => const SizedBox.expand(
            child: ColoredBox(color: Color(0xFF000000)),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump();

      await tester.tap(find.byTooltip('Toggle fullscreen'));
      await tester.pump();

      expect(find.byType(AppBar), findsNothing);
      // 进入全屏先显示控制条，图标改为退出全屏。
      expect(find.byIcon(AppIcons.fullscreenExit), findsOneWidget);

      final semantics = tester.ensureSemantics();
      await tester.pump();
      final surfaceSemantics = tester.getSemantics(
        find.bySemanticsLabel('Show or hide player controls'),
      );
      expect(
        surfaceSemantics.getSemanticsData().flagsCollection.isButton,
        isTrue,
      );
      expect(
        surfaceSemantics.getSemanticsData().hasAction(SemanticsAction.tap),
        isTrue,
      );

      // 3 秒后自动收起；单击画面可重新唤出，语义入口始终存在。
      await tester.pump(const Duration(seconds: 4));
      expect(find.byIcon(AppIcons.fullscreenExit), findsNothing);
      expect(
        find.bySemanticsLabel('Show or hide player controls'),
        findsOneWidget,
      );
      await tester.tapAt(tester.getCenter(find.byType(Scaffold)));
      await tester.pump();
      expect(find.byIcon(AppIcons.fullscreenExit), findsOneWidget);
      semantics.dispose();
    },
  );

  testWidgets('the embedded player is capped so room info stays on screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _buildScreen(_FakeLiveDataSource(), locale: const Locale('en')),
    );
    await tester.pumpAndSettle();

    // 16:9 铺满 1280 宽会占 720 高，把房间标题推到折叠线以下（#891）。
    expect(find.text('Test Live Room'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Test Live Room')).dy, lessThan(720));
  });

  group('live player layout', () {
    Future<MediaPlaybackController> pumpWithStream(
      WidgetTester tester,
      _FakeLiveDataSource source, {
      Size size = const Size(800, 600),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _buildScreen(
          source,
          locale: const Locale('en'),
          playbackController: controller,
          surfaceBuilder: (_, _) => const SizedBox.expand(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump();
      return controller;
    }

    testWidgets('the height-capped player keeps 16:9 and stays centered', (
      tester,
    ) async {
      await pumpWithStream(
        tester,
        _FakeLiveDataSource()..streamSucceeds = true,
        size: const Size(1280, 720),
      );

      final player = tester.getRect(find.byKey(const ValueKey('livePlayer')));
      expect(player.width / player.height, closeTo(16 / 9, 0.01));
      expect(player.center.dx, closeTo(640, 0.5));
      expect(player.height, lessThanOrEqualTo(720));

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the danmaku button opens the in-player settings sheet', (
      tester,
    ) async {
      // Given 一个正在播放的直播画面。
      await pumpWithStream(
        tester,
        _FakeLiveDataSource()..streamSucceeds = true,
      );

      // When 点控制栏上的弹幕设置按钮。
      await tester.tap(find.byTooltip('Danmaku settings'));
      await tester.pumpAndSettle();

      // Then 打开的是播放器内面板，与视频播放器共用同一套控件。
      expect(find.byType(DanmakuSettingsSheet), findsOneWidget);
      expect(find.byType(SegmentedButton<DanmakuDensity>), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('control icons use the onScrim foreground role', (
      tester,
    ) async {
      await pumpWithStream(
        tester,
        _FakeLiveDataSource()..streamSucceeds = true,
      );

      final bar = find.byKey(const ValueKey('liveControlBar'));
      final icons = tester.widgetList<Icon>(
        find.descendant(of: bar, matching: find.byType(Icon)),
      );
      expect(icons, isNotEmpty);
      for (final icon in icons) {
        expect(icon.color, $styles.colors.onScrim);
      }

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a long anchor name and 1.3x text do not overflow at 320dp', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final source = _FakeLiveDataSource()
        ..streamSucceeds = true
        ..qualityLabel = '1080P60 HDR'
        ..anchorName = 'A very long streamer name that must be ellipsized';
      await pumpWithStream(tester, source, size: const Size(320, 568));

      expect(tester.takeException(), isNull);

      final name = tester.widget<Text>(find.text(source.anchorName));
      expect(name.maxLines, 1);
      expect(name.overflow, TextOverflow.ellipsis);

      // 长画质标签 + 1.3x 下控制栏折行，而不是把图标挤出画面。
      final bar = find.byKey(const ValueKey('liveControlBar'));
      expect(bar, findsOneWidget);
      expect(tester.getSize(bar).height, greaterThan(60));

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('hides the back button when no back callback is provided', (
      tester,
    ) async {
      await tester.pumpWidget(_buildScreen(_FakeLiveDataSource()));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Back'), findsNothing);
      expect(find.byIcon(AppIcons.back), findsNothing);
    });

    testWidgets('the back button invokes the provided callback', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _buildScreen(_FakeLiveDataSource(), onBackClick: () => taps++),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Back'));
      expect(taps, 1);
    });

    testWidgets('the loading state stays scrollable in a short viewport', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final source = _FakeLiveDataSource()
        ..detailGate = Completer<void>()
        ..streamGate = Completer<void>();
      await tester.pumpWidget(_buildScreen(source));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(
        find.ancestor(
          of: find.byType(CircularProgressIndicator),
          matching: find.byType(SingleChildScrollView),
        ),
        findsOneWidget,
      );

      source.detailGate!.complete();
      source.streamGate!.complete();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the error state stays scrollable in a short viewport', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final source = _FakeLiveDataSource()..failDetail = true;
      await tester.pumpWidget(_buildScreen(source));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.ancestor(
          of: find.text('Failed to load live room'),
          matching: find.byType(SingleChildScrollView),
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('the app bar title follows the active locale', (tester) async {
    await tester.pumpWidget(
      _buildScreen(_FakeLiveDataSource(), locale: const Locale('zh')),
    );
    await tester.pumpAndSettle();

    expect(find.text('直播间'), findsOneWidget);
    expect(find.text('Live'), findsNothing);
  });

  testWidgets('the app bar title is English under the English locale', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildScreen(_FakeLiveDataSource(), locale: const Locale('en')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Live'), findsOneWidget);
    expect(find.text('直播间'), findsNothing);
  });

  testWidgets('the viewer count uses the same compact format as cards', (
    tester,
  ) async {
    final source = _FakeLiveDataSource()..online = 155266;

    await tester.pumpWidget(_buildScreen(source, locale: const Locale('zh')));
    await tester.pumpAndSettle();

    expect(find.text('15.5万 观看'), findsOneWidget);
    expect(find.textContaining('155266'), findsNothing);
  });

  testWidgets('the viewer count uses K units under the English locale', (
    tester,
  ) async {
    final source = _FakeLiveDataSource()..online = 155266;

    await tester.pumpWidget(_buildScreen(source, locale: const Locale('en')));
    await tester.pumpAndSettle();

    expect(find.text('155.3K watching'), findsOneWidget);
    expect(find.textContaining('万'), findsNothing);
  });

  testWidgets('a detail failure shows the category copy, never the exception', (
    tester,
  ) async {
    final source = _FakeLiveDataSource()..failDetail = true;

    await tester.pumpWidget(_buildScreen(source));
    await tester.pumpAndSettle();

    expect(find.text('Failed to load live room'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.textContaining('room detail offline'), findsNothing);
    expect(find.textContaining('Exception'), findsNothing);
  });

  testWidgets('an opaque route over the live page stops the detail polling', (
    tester,
  ) async {
    final source = _FakeLiveDataSource();

    await tester.pumpWidget(_buildScreen(source));
    await tester.pumpAndSettle();
    expect(source.detailCalls, 1);

    // 默认 30 秒轮询一次。
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(source.detailCalls, 2);

    // 推入一个不透明路由盖住直播页：State 仍挂载，但轮询必须停下。
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator
        .push<void>(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('cover')),
          ),
        )
        .ignore();
    await tester.pumpAndSettle();

    await tester.pump(const Duration(minutes: 2));
    await tester.pump();
    expect(
      source.detailCalls,
      2,
      reason: 'a covered live page must not poll the room detail',
    );

    // 返回直播页：轮询按原间隔恢复。
    navigator.pop();
    await tester.pumpAndSettle();

    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(
      source.detailCalls,
      3,
      reason: 'the visible live page must resume polling',
    );
  });
}
