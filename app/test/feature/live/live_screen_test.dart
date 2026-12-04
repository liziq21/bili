import 'dart:ui' show SemanticsAction;

import 'package:app/data/repository/app_live_room_repository.dart';
import 'package:app/design/design.dart';
import 'package:app/feature/live/live_screen.dart';
import 'package:app/feature/video/player/media_playback_controller.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:model/model.dart';
import 'package:provider/provider.dart';

import '../video/fake_platform_player.dart';

class _FakeLiveDataSource() extends LiveRoomDetailRemoteDataSource {
  @override
  String get sourceId => 'fake';

  /// 置为 true 时详情接口失败，页面进入整页错误态。
  bool failDetail = false;

  /// 详情接口返回的在线人数。
  int online = 100;

  /// 置为 true 时返回可播放地址，用来渲染播放器与控制条。
  bool streamSucceeds = false;

  /// getLiveRoomDetail 被调用的次数，用于验证后台轮询的启停。
  int detailCalls = 0;

  @override
  Future<Result<LiveRoomDetail, Exception>> getLiveRoomDetail(
    int roomId,
  ) async {
    detailCalls++;
    if (failDetail) {
      return Result.error(Exception('room detail offline'));
    }
    return Result.success(
      LiveRoomDetail(
        roomId: 12345,
        title: 'Test Live Room',
        anchorName: 'Streamer',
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
    if (!streamSucceeds) return Result.error(Exception('Stream unavailable'));
    return Result.success(
      MediaStream(videoUrl: 'https://example.com/live.m3u8'),
    );
  }
}

Widget _buildScreen(
  _FakeLiveDataSource source, {
  Locale? locale,
  MediaPlaybackController? playbackController,
  Widget Function(BuildContext context, MediaPlaybackController controller)?
  surfaceBuilder,
}) {
  return Provider<AppLiveRoomRepository>.value(
    value: AppLiveRoomRepository(source),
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
      addTearDown(semantics.dispose);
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
