import 'dart:async';

import 'package:app/feature/video/common_widgets/playback_speed_chip.dart';
import 'package:app/feature/video/common_widgets/player_gesture_layer.dart';
import 'package:app/feature/video/player/brightness_service.dart';
import 'package:app/player/media_playback_controller.dart';
import 'package:data/data.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

/// 假播放器：只实现手势层路径需要的方法。
class _FakePlatformPlayer() extends Fake implements PlatformPlayer {
  final _playlist = StreamController<Playlist>.broadcast();
  final _position = StreamController<Duration>.broadcast();
  final _duration = StreamController<Duration>.broadcast();
  final _volume = StreamController<double>.broadcast();
  final List<double> volumeCalls = [];
  final List<Duration> seekCalls = [];

  @override
  bool isVideoControllerAttached = false;

  @override
  PlayerStream get stream => PlayerStream(
    _playlist.stream, // playlist
    const Stream<bool>.empty(), // playing
    const Stream<bool>.empty(), // completed
    _position.stream, // position
    _duration.stream, // duration
    _volume.stream, // volume
    const Stream<double>.empty(), // rate
    const Stream<double>.empty(), // pitch
    const Stream<bool>.empty(), // buffering
    const Stream<double>.empty(), // bufferingPercentage
    const Stream<Duration>.empty(), // buffer
    const Stream<PlaylistMode>.empty(), // playlistMode
    const Stream<bool>.empty(), // shuffle
    const Stream<AudioParams>.empty(), // audioParams
    const Stream<VideoParams>.empty(), // videoParams
    const Stream<double?>.empty(), // audioBitrate
    const Stream<AudioDevice>.empty(), // audioDevice
    const Stream<List<AudioDevice>>.empty(), // audioDevices
    const Stream<Track>.empty(), // track
    const Stream<Tracks>.empty(), // tracks
    const Stream<int?>.empty(), // width
    const Stream<int?>.empty(), // height
    const Stream<List<String>>.empty(), // subtitle
    const Stream<PlayerLog>.empty(), // log
    const Stream<String>.empty(), // error
  );

  @override
  Future<void> open(
    Playable playable, {
    bool play = true,
    bool synchronized = true,
  }) async {
    if (playable is Playlist) _playlist.add(playable);
  }

  @override
  Future<void> seek(Duration position) async {
    seekCalls.add(position);
  }

  @override
  Future<void> setVolume(double volume) async {
    volumeCalls.add(volume);
    // 回发让 PlaybackState.volume 更新，下一次拖动的起点随之刷新。
    _volume.add(volume * 100);
  }

  @override
  Future<void> setRate(double rate) async {}

  @override
  Future<void> dispose() async {}

  /// 测试发射位置/时长事件（私有流不跨库可见）。
  void emitPosition(Duration position) => _position.add(position);
  void emitDuration(Duration duration) => _duration.add(duration);

  void disposeStreams() {
    _playlist.close();
    _position.close();
    _duration.close();
    _volume.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('PiliPlus');
  late _FakePlatformPlayer fake;
  late MediaPlaybackController controller;
  late BoostRateController boost;
  final brightnessCalls = <MethodCall>[];
  final hapticCalls = <String>[];

  setUp(() {
    fake = _FakePlatformPlayer();
    controller = MediaPlaybackController(fake);
    boost = BoostRateController(controller);
    brightnessCalls.clear();
    hapticCalls.clear();
  });

  tearDown(() {
    controller.dispose();
    fake.disposeStreams();
    boost.dispose();
  });

  test('vertical gesture zones map to brightness and volume', () {
    expect(
      playerVerticalControlFor(localX: 49, width: 100),
      PlayerVerticalControl.brightness,
    );
    expect(
      playerVerticalControlFor(localX: 50, width: 100),
      PlayerVerticalControl.volume,
    );
  });

  test('seek preview clamps and formats its target timestamp', () {
    final target = calculatePlayerSeekTarget(
      base: const Duration(seconds: 30),
      deltaX: 50,
      durationPerPixel: 1.2,
      duration: const Duration(minutes: 2),
    );

    expect(target, const Duration(seconds: 90));
    expect(formatPlayerTimestamp(target), '01:30');
    expect(
      formatPlayerTimestamp(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '1:02:03',
    );
    expect(
      calculatePlayerSeekTarget(
        base: const Duration(seconds: 115),
        deltaX: 50,
        durationPerPixel: 1.2,
        duration: const Duration(minutes: 2),
      ),
      const Duration(minutes: 2),
    );
  });

  /// 直接 pump 手势层，不经过原生 `Video`：真 `VideoController` 在有
  /// libmpv 的环境会走原生 ffi，widget 测试里渲染它会段错误。
  Future<void> pumpLayer(
    WidgetTester tester, {
    VoidCallback? onDoubleTapScreen,
    double width = 200,
    Duration duration = const Duration(minutes: 2),
  }) async {
    // [_subscribe] 由 openQueue 触发：不打开队列，位置/时长流无人监听。
    await controller.openQueue([MediaStream(videoUrl: 'https://e.com/v.m4s')]);
    fake.emitPosition(const Duration(seconds: 30));
    fake.emitDuration(duration);
    await tester.pump();

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'setBrightness' || call.method == 'getBrightness') {
        brightnessCalls.add(call);
      }
      // 起点亮度 0.8，给左半侧亮度拖动一个已知的初值。
      if (call.method == 'getBrightness') return 0.8;
      return true;
    });

    // HapticFeedback 走 SystemChannels.platform；记录振动类型以验证触发刻度。
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          hapticCalls.add(call.arguments as String);
        }
        return null;
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: width,
            height: 100,
            child: PlayerGestureLayer(
              controller: controller,
              brightnessService: BrightnessService(),
              boost: boost,
              onDoubleTapScreen: onDoubleTapScreen,
              child: const ColoredBox(
                color: Color(0xFF000000),
                child: SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
    // 等 getBrightness 的异步回填落地。
    await tester.pump();
  }

  group('PlayerGestureLayer', () {
    testWidgets('horizontal drag seeks to the target on release', (
      tester,
    ) async {
      await pumpLayer(tester);

      // 拖动手势要先越过触控阈值才被识别，识别点之后的位移才计入快进，
      // 故先小幅移动触发识别，再拖要计入的距离。
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PlayerGestureLayer)),
      );
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();
      // 整屏 200px 扫过两倍时长（120s），即 1.2s/px；拖 50px = +60s。
      await gesture.moveBy(const Offset(50, 0));
      await tester.pump();

      expect(find.text('01:30 / 02:00'), findsOneWidget);
      await gesture.up();
      await tester.pump();

      // 起点位置 30s，落点 = 30s + 60s。
      expect(fake.seekCalls, contains(const Duration(seconds: 90)));
      // 双击识别器留有 countdown timer，收尾前推进过去
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('horizontal drag is clamped to the duration', (tester) async {
      await pumpLayer(tester);

      // 150px = +180s，超出 120s 时长，应落在末尾。
      await tester.drag(find.byType(PlayerGestureLayer), const Offset(150, 0));
      await tester.pump();

      expect(fake.seekCalls, contains(const Duration(minutes: 2)));
      // 双击识别器留有 countdown timer，收尾前推进过去
      await tester.pump(const Duration(milliseconds: 50));
    });

    test('seek haptic step scales with the media duration', () {
      // 刻度 = 时长 / kSeekHapticTicksPerSwipe：一次全屏拖动最多这么多次反馈。
      expect(
        seekHapticStep(const Duration(minutes: 10)),
        const Duration(seconds: 60),
      );
      expect(
        seekHapticStep(const Duration(minutes: 2)),
        const Duration(seconds: 12),
      );
      // 时长未知或极短时至少 1ms，避免 0 刻度导致除零。
      expect(seekHapticStep(Duration.zero), const Duration(milliseconds: 1));

      const step = Duration(seconds: 12);
      expect(seekHapticTick(Duration.zero, step), 0);
      expect(seekHapticTick(const Duration(milliseconds: 11999), step), 0);
      expect(seekHapticTick(const Duration(seconds: 12), step), 1);
      expect(seekHapticTick(const Duration(minutes: 2), step), 10);
    });

    testWidgets('haptic feedback follows duration-relative seek ticks', (
      tester,
    ) async {
      // 2 分钟、200px：1.2s/px，刻度 12s 即 10px。
      await pumpLayer(tester);
      expect(hapticCalls, isEmpty);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PlayerGestureLayer)),
      );
      // 越过触控阈值进入水平拖动；起点 30s 落在 24–36s 这一格，起拖不反馈。
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();
      expect(hapticCalls, isEmpty);

      // +4.8s 到 34.8s，仍在同一格内，不重复振动。
      await gesture.moveBy(const Offset(4, 0));
      await tester.pump();
      expect(hapticCalls, isEmpty);

      // +1.2s 到 36s，跨到下一格，触发一次轻反馈。
      await gesture.moveBy(const Offset(1, 0));
      await tester.pump();
      expect(hapticCalls, ['HapticFeedbackType.selectionClick']);

      // 同一格内继续微调不再触发。
      await gesture.moveBy(const Offset(9, 0));
      await tester.pump();
      expect(hapticCalls, hasLength(1));

      // 再 +1.2s 到 48s，跨一格。
      await gesture.moveBy(const Offset(1, 0));
      await tester.pump();
      expect(hapticCalls, hasLength(2));

      // 单次跨越多个刻度仍只反馈一次。
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();
      expect(hapticCalls, hasLength(3));

      await gesture.up();
      await tester.pump();
      // 松手不再补 impact，避免与最后一次刻度反馈重复。
      expect(hapticCalls, hasLength(3));
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('duration arriving mid-drag keeps the seek tick calibration', (
      tester,
    ) async {
      await pumpLayer(tester, duration: Duration.zero);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PlayerGestureLayer)),
      );
      // 越过触控阈值触发识别，此时还没有任何目标。
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();

      // 起拖后才拿到时长：速率与刻度都按当前时长刷新（200px 画面、
      // 2 分钟 → 1.2s/px、12s 刻度）。
      fake.emitDuration(const Duration(minutes: 2));
      await tester.pump();

      // 5px = 6s，从 30s 到 36s 之前，仍在同一个 12s 刻度内，不应逐帧振动。
      for (var i = 0; i < 5; i++) {
        await gesture.moveBy(const Offset(1, 0));
        await tester.pump();
      }
      expect(hapticCalls, isEmpty);

      // 再 1px 到 36.4s，跨过 36s 刻度，只给一次反馈。
      await gesture.moveBy(const Offset(1, 0));
      await tester.pump();
      expect(hapticCalls, hasLength(1));

      await gesture.up();
      await tester.pump();
      expect(fake.seekCalls, contains(const Duration(milliseconds: 36400)));
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets(
      'a tick crossed by the first update after the duration arrives',
      (tester) async {
        await pumpLayer(tester, duration: Duration.zero);

        final gesture = await tester.startGesture(
          tester.getCenter(find.byType(PlayerGestureLayer)),
        );
        // 识别后还没有任何目标，时长先到达。
        await gesture.moveBy(const Offset(20, 0));
        await tester.pump();
        fake.emitDuration(const Duration(minutes: 2));
        await tester.pump();
        hapticCalls.clear();

        // 首个有效更新：20px = 8s，从起拖位置 30s 到 38s，跨过 36s 刻度。
        await gesture.moveBy(const Offset(20, 0));
        await tester.pump();
        expect(hapticCalls, hasLength(1));

        await gesture.up();
        await tester.pump();
        expect(fake.seekCalls, contains(const Duration(seconds: 38)));
        await tester.pump(const Duration(milliseconds: 50));
      },
    );

    testWidgets('a tick crossed by the duration-change update still vibrates', (
      tester,
    ) async {
      await pumpLayer(tester, duration: Duration.zero);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PlayerGestureLayer)),
      );
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();
      // 时长为 0 时先建立一个目标（钳制在 0），再让时长到达。
      await gesture.moveBy(const Offset(1, 0));
      await tester.pump();
      hapticCalls.clear();

      fake.emitDuration(const Duration(minutes: 2));
      await tester.pump();

      // 该次更新把目标从 0 拉到 32.4s，跨过 12s 刻度：刻度刷新不能吞掉反馈。
      await gesture.moveBy(const Offset(5, 0));
      await tester.pump();
      expect(hapticCalls, hasLength(1));

      await gesture.up();
      await tester.pump();
      expect(fake.seekCalls, contains(const Duration(milliseconds: 32400)));
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('haptic feedback stops at the duration boundary', (
      tester,
    ) async {
      await pumpLayer(tester);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PlayerGestureLayer)),
      );
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();

      // 一次拖到末尾之外：跨越多个刻度只反馈一次，目标钳制在 120s。
      await gesture.moveBy(const Offset(200, 0));
      await tester.pump();
      expect(hapticCalls, hasLength(1));

      // 继续向边界外拖动没有新刻度，不应持续振动。
      await gesture.moveBy(const Offset(50, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(50, 0));
      await tester.pump();
      expect(hapticCalls, hasLength(1));

      await gesture.up();
      await tester.pump();
      expect(fake.seekCalls, contains(const Duration(minutes: 2)));
      await tester.pump(const Duration(milliseconds: 50));
    });

    for (final duration in const [
      Duration(minutes: 10),
      Duration(minutes: 2),
    ]) {
      testWidgets(
        'a full-width drag keeps haptics under the tick budget ($duration)',
        (tester) async {
          // 400dp 宽画面，60Hz 拖动，每帧 2px（约 200 帧扫过整屏）。
          await pumpLayer(tester, width: 400, duration: duration);
          final origin =
              tester.getTopLeft(find.byType(PlayerGestureLayer)) +
              const Offset(0, 50);

          var gesture = await tester.startGesture(origin);
          // 触控阈值不产生位移。
          await gesture.moveBy(const Offset(20, 0));
          await tester.pump();
          for (var i = 0; i < 190; i++) {
            await gesture.moveBy(const Offset(2, 0));
            await tester.pump();
          }
          await gesture.up();
          await tester.pump();

          expect(hapticCalls, isNotEmpty);
          expect(
            hapticCalls.length,
            lessThanOrEqualTo(kSeekHapticTicksPerSwipe),
          );
          // 拖到画面边缘即钳制在时长末尾，实际 seek 仍是完整时长。
          expect(fake.seekCalls.last, duration);
          hapticCalls.clear();

          // 每帧 6px：更快扫过整屏，次数仍受同一预算约束。
          gesture = await tester.startGesture(origin);
          await gesture.moveBy(const Offset(20, 0));
          await tester.pump();
          for (var i = 0; i < 63; i++) {
            await gesture.moveBy(const Offset(6, 0));
            await tester.pump();
          }
          await gesture.up();
          await tester.pump();

          expect(hapticCalls, isNotEmpty);
          expect(
            hapticCalls.length,
            lessThanOrEqualTo(kSeekHapticTicksPerSwipe),
          );
          await tester.pump(const Duration(milliseconds: 50));
        },
      );
    }

    testWidgets('reverse drag re-triggers feedback when crossing back', (
      tester,
    ) async {
      await pumpLayer(tester);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PlayerGestureLayer)),
      );
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();

      // +12s 到 42s，跨到下一格。
      await gesture.moveBy(const Offset(10, 0));
      await tester.pump();
      expect(hapticCalls, hasLength(1));

      // 反向拖回 30s 那一格同样触发一次。
      await gesture.moveBy(const Offset(-10, 0));
      await tester.pump();
      expect(hapticCalls, hasLength(2));

      // 继续反向跨越多个刻度仍只反馈一次。
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump();
      expect(hapticCalls, hasLength(3));

      await gesture.up();
      await tester.pump();
      expect(hapticCalls, hasLength(3));
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets(
      'seek keeps millisecond precision without a duplicate release impact',
      (tester) async {
        await pumpLayer(tester);

        final gesture = await tester.startGesture(
          tester.getCenter(find.byType(PlayerGestureLayer)),
        );
        await gesture.moveBy(const Offset(20, 0));
        await tester.pump();
        // 0.25px = +0.3s，仍在 30s 刻度内，不触发触觉。
        await gesture.moveBy(const Offset(0.25, 0));
        await tester.pump();
        expect(hapticCalls, isEmpty);

        await gesture.up();
        await tester.pump();

        // 实际 seek 目标保留毫秒精度（30s + 0.3s），不是整秒。
        expect(fake.seekCalls, contains(const Duration(milliseconds: 30300)));
        // 松手不补 impact。
        expect(hapticCalls, isEmpty);
        await tester.pump(const Duration(milliseconds: 50));
      },
    );

    testWidgets('vertical drag on the right half lowers the volume', (
      tester,
    ) async {
      await pumpLayer(tester);

      // 起点 (100, 50) 恰在中线，判为右半侧（音量）。
      final gesture = await tester.startGesture(const Offset(100, 50));
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump();
      await gesture.moveBy(const Offset(0, 50));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      // 初值 1.0，下拉 50px（半屏高）= -0.5；平台层量程 0..100，
      // 控制器把 0..1 换算后下发。
      expect(fake.volumeCalls, contains(50.0));
      // 双击识别器留有 countdown timer，收尾前推进过去
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('vertical drag on the left half lowers the brightness', (
      tester,
    ) async {
      await pumpLayer(tester);

      final gesture = await tester.startGesture(const Offset(50, 50));
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump();
      await gesture.moveBy(const Offset(0, 50));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      final setBrightness = brightnessCalls
          .where((call) => call.method == 'setBrightness')
          .toList();
      expect(setBrightness, isNotEmpty);
      // 初值 0.8，下拉半屏 = -0.5；浮点留容差。
      expect(
        setBrightness.last.arguments['brightness'] as double,
        closeTo(0.3, 1e-9),
      );
      // 双击识别器留有 countdown timer，收尾前推进过去
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('dragging the left side to the bottom restores system', (
      tester,
    ) async {
      await pumpLayer(tester);

      final gesture = await tester.startGesture(const Offset(50, 50));
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump();
      // 80px 把 0.8 拉到 0.0，松手应恢复跟随系统而非锁死最暗。
      await gesture.moveBy(const Offset(0, 80));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      final setBrightness = brightnessCalls
          .where((call) => call.method == 'setBrightness')
          .toList();
      expect(setBrightness, isNotEmpty);
      expect(setBrightness.last.arguments['brightness'], isNull);
      // 双击识别器留有 countdown timer，收尾前推进过去
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('touch double tap right half seeks forward', (tester) async {
      await pumpLayer(tester, onDoubleTapScreen: () => {});

      // 右半屏 x=150（中线 x=100），触摸双击应快进 10s。
      await tester.tapAt(const Offset(150, 50));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(const Offset(150, 50));
      await tester.pump(const Duration(milliseconds: 100));

      // 起点 30s + 10s = 40s
      expect(fake.seekCalls, contains(const Duration(seconds: 40)));
      // 浮层显示 +10s
      expect(find.text('+00:10'), findsOneWidget);
    });

    testWidgets('touch double tap left half seeks backward', (tester) async {
      await pumpLayer(tester, onDoubleTapScreen: () => {});

      // 左半屏 x=50（中线 x=100），触摸双击应快退 10s。
      await tester.tapAt(const Offset(50, 50));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(const Offset(50, 50));
      await tester.pump(const Duration(milliseconds: 100));

      // 起点 30s - 10s = 20s
      expect(fake.seekCalls, contains(const Duration(seconds: 20)));
      // 浮层显示 -10s
      expect(find.text('-00:10'), findsOneWidget);
    });

    testWidgets('touch double tap on the midline goes to right half', (
      tester,
    ) async {
      await pumpLayer(tester, onDoubleTapScreen: () => {});

      // 中线 x=100 归属右半屏（>= width/2），应快进 10s。
      await tester.tapAt(const Offset(100, 50));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(const Offset(100, 50));
      await tester.pump(const Duration(milliseconds: 100));

      expect(fake.seekCalls, contains(const Duration(seconds: 40)));
      expect(find.text('+00:10'), findsOneWidget);
    });

    testWidgets(
      'mouse double tap goes to the screen callback instead of seeking',
      (tester) async {
        var screenTaps = 0;
        await pumpLayer(tester, onDoubleTapScreen: () => screenTaps++);

        final pointer = TestPointer(7, PointerDeviceKind.mouse);
        tester.binding.handlePointerEvent(pointer.down(const Offset(150, 50)));
        tester.binding.handlePointerEvent(pointer.up());
        await tester.pump(const Duration(milliseconds: 50));
        tester.binding.handlePointerEvent(pointer.down(const Offset(150, 50)));
        tester.binding.handlePointerEvent(pointer.up());
        await tester.pump(const Duration(milliseconds: 100));

        expect(screenTaps, 1);
        expect(fake.seekCalls, isEmpty);
      },
    );

    testWidgets('two-finger tap toggles fullscreen', (tester) async {
      var fullscreenToggles = 0;
      await pumpLayer(tester, onDoubleTapScreen: () => fullscreenToggles++);

      final first = TestPointer(1, PointerDeviceKind.touch);
      final second = TestPointer(2, PointerDeviceKind.touch);
      tester.binding.handlePointerEvent(first.down(const Offset(60, 50)));
      tester.binding.handlePointerEvent(second.down(const Offset(140, 50)));
      tester.binding.handlePointerEvent(first.up());
      tester.binding.handlePointerEvent(second.up());
      await tester.pump();
      // 双击识别器留有 50ms countdown timer，需推进过去避免 pending timer 泄漏。
      await tester.pump(const Duration(milliseconds: 50));

      expect(fullscreenToggles, 1);
      expect(fake.seekCalls, isEmpty);
    });
    testWidgets('long press boosts the rate and releasing restores', (
      tester,
    ) async {
      await pumpLayer(tester);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PlayerGestureLayer)),
      );
      // 越过长按阈值（500ms）触发 boost，期间不移动以免被拖动手势抢占。
      await tester.pump(const Duration(milliseconds: 600));
      expect(boost.boosted, isTrue);

      await gesture.up();
      await tester.pump();
      expect(boost.boosted, isFalse);
    });
  });
}
