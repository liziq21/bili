import 'dart:async';
import 'dart:ui' show SemanticsAction, Tristate;

import 'package:app/data/repository/video_detail_repository.dart';
import 'package:app/feature/video/bloc/video_bloc.dart';
import 'package:app/feature/video/common_widgets/video_player.dart';
import 'package:app/feature/video/common_widgets/player_gesture_layer.dart';
import 'package:app/player/danmaku/danmaku_settings.dart';
import 'package:app/player/danmaku/danmaku_settings_sheet.dart';
import 'package:app/player/media_playback_controller.dart';

import 'fake_platform_player.dart';

import 'package:app/feature/video/video_queue_request.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/ui/common/rate_limit_retry.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart' show VideoController;
import 'package:model/model.dart';
import 'package:app/app_scaffold.dart';
import 'package:app/design/design.dart';

void main() {
  /// 用例需要时把详情仓库塞进播放器上方；不需要就原样返回。
  Widget withRepository(VideoDetailRepository? repository, Widget player) =>
      repository == null
      ? player
      : RepositoryProvider<VideoDetailRepository>.value(
          value: repository,
          child: player,
        );

  /// 播放器用例的 App 外壳：en 文案 + 全量本地化，主题由用例决定。
  ///
  /// 主题过渡动画关掉：换色板的用例要在同一帧里就让 `$styles` 切过去。
  Widget appShell({required Widget home, ThemeData? theme}) => MaterialApp(
    theme: theme,
    themeAnimationDuration: Duration.zero,
    localizationsDelegates: const [
      ...AppLocalizations.localizationsDelegates,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: home,
  );

  Future<void> pumpPlayer(
    WidgetTester tester, {
    required VideoBloc bloc,
    MediaPlaybackController? controller,
    VideoQueueResult? queue,
    VoidCallback? onRetry,
    VideoDetailRepository? repository,
    int? pageIndex,
    String? routeVideoId,
    Size? boxSize,
  }) async {
    final player = BlocProvider<VideoBloc>.value(
      value: bloc,
      child: VideoPlayer(
        controller: controller,
        queue: queue,
        onRetry: onRetry,
        pageIndex: pageIndex,
        routeVideoId: routeVideoId,
        // 真 Video 依赖原生 Texture，widget 测试里渲染会挂住 pump。
        surfaceBuilder: (_) => const SizedBox.expand(),
      ),
    );
    await tester.pumpWidget(
      appShell(
        home: Scaffold(
          body: boxSize == null
              ? withRepository(repository, player)
              // 固定盒子的用例（内嵌布局的底带、比例）需要自己决定可用尺寸。
              : Center(
                  child: SizedBox.fromSize(
                    size: boxSize,
                    child: withRepository(repository, player),
                  ),
                ),
        ),
      ),
    );
    await tester.pump();
  }

  test('the media_kit surface keeps the app as the only control layer', () {
    // media_kit 自带控制层会并排多出一条进度条，并在手势竞技场里吃掉
    // 外层的单击 / 双击 / 滑动 / 长按；null 即 NoVideoControls。
    final surface = buildMediaKitVideoSurface(_FakeVideoController());

    expect(surface.controls, isNull);
    expect(surface.fit, BoxFit.contain);
  });

  testWidgets('shows the loading view before the stream resolves', (
    WidgetTester tester,
  ) async {
    final bloc = VideoBloc(repository: _HangingStreamRepository());

    await pumpPlayer(tester, bloc: bloc);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(AppIcons.error), findsNothing);

    addTearDown(bloc.close);
  });

  testWidgets('renders the stream error inside the player area', (
    WidgetTester tester,
  ) async {
    final bloc = VideoBloc(repository: _FailingStreamRepository());

    await pumpPlayer(tester, bloc: bloc);
    bloc.add(const LoadMediaStream('BV123'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));

    expect(
      find.textContaining('Failed to load video. Try again'),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);

    addTearDown(bloc.close);
  });

  testWidgets(
    'a rate-limited stream error replaces the unknown playback error',
    (tester) async {
      rateLimitNow = () => DateTime(2026, 1, 1);
      addTearDown(resetAllRateLimitCooldowns);

      final bloc = VideoBloc(repository: _RateLimitedStreamRepository());

      await pumpPlayer(tester, bloc: bloc);
      bloc.add(const LoadMediaStream('BV123'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      expect(
        find.text('Too many requests. Please wait a moment and try again'),
        findsOneWidget,
      );
      expect(find.textContaining('Unknown playback error'), findsNothing);
      expect(find.textContaining('Failed to load video'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      addTearDown(bloc.close);
    },
  );

  group('expired playback signature', () {
    testWidgets('automatically re-resolves the stream once', (tester) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(bloc.close);
      var retries = 0;

      await pumpPlayer(
        tester,
        bloc: bloc,
        controller: controller,
        onRetry: () => retries++,
      );
      bloc.add(const LoadMediaStream('BV123'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      fake.injectPlaybackError('HTTP 403 Forbidden');
      await tester.pump();
      await tester.pump();

      expect(retries, 1);

      // 同一条流再次被拒：不再自动解析，交给用户点 Retry。
      fake.injectPlaybackError('401 Unauthorized');
      await tester.pump();
      await tester.pump();

      expect(retries, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the retry button re-resolves instead of reopening', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(bloc.close);
      var retries = 0;

      await pumpPlayer(
        tester,
        bloc: bloc,
        controller: controller,
        onRetry: () => retries++,
      );
      bloc.add(const LoadMediaStream('BV123'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      fake.injectPlaybackError('403 Forbidden');
      await tester.pump();
      await tester.pump();
      expect(retries, 1);

      await tester.tap(find.text('Retry'));
      await tester.pump();

      expect(retries, 2);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('an appended queue re-resolves only the current item', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);
      final repository = _RecordingQueueStreamRepository();
      final bloc = VideoBloc(repository: _StaticStreamRepository());
      addTearDown(bloc.close);

      await pumpPlayer(
        tester,
        bloc: bloc,
        controller: controller,
        repository: repository,
      );
      bloc.add(const LoadMediaStream('one'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      // 相关视频卡片的「加入队列」：没有路由队列，但播放器里已有两条。
      await controller.addToQueue(
        MediaStream(videoUrl: 'https://example.com/two.m4s'),
        videoId: 'two',
      );
      controller.updateCurrentQueueItemMetadata(videoId: 'one');
      final opensBefore = fake.openCalls.whereType<Playlist>().length;

      fake.injectPlaybackError('HTTP error 403 Forbidden');
      await tester.pump();
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();

      // 追加出来的队列同样按队列恢复：只重新解析当前条目，追加的条目还在。
      expect(repository.streamIds, ['one']);
      expect(controller.queueItems, hasLength(2));
      expect(
        controller.queueItems.first.stream.videoUrl,
        contains('one-refreshed'),
      );
      expect(fake.openCalls.whereType<Playlist>().length, opensBefore + 1);
      expect(fake.openCalls.whereType<Playlist>().last.medias, hasLength(2));
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('an appended queue re-resolves the route part, not the first', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);
      final repository = _RecordingQueueStreamRepository();
      final bloc = VideoBloc(repository: _StaticStreamRepository());
      addTearDown(bloc.close);

      await pumpPlayer(
        tester,
        bloc: bloc,
        controller: controller,
        repository: repository,
        pageIndex: 3,
        routeVideoId: 'one',
      );
      bloc.add(const LoadMediaStream('one', pageIndex: 3));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      // 相关视频卡片把另一条视频追加进队列：播放改由队列驱动。
      await controller.addToQueue(
        MediaStream(videoUrl: 'https://example.com/two.m4s'),
        videoId: 'two',
      );
      controller.updateCurrentQueueItemMetadata(videoId: 'one');

      fake.injectPlaybackError('HTTP error 403 Forbidden');
      await tester.pump();
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();

      // 队列重解析当前条目时仍要取第 3 分 P：丢掉它会静默换成第一集。
      expect(repository.streamCalls, [('one', 3)]);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('an appended queue without a video id keeps the queue on 403', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);
      final bloc = VideoBloc(repository: _StaticStreamRepository());
      addTearDown(bloc.close);
      var retries = 0;

      await pumpPlayer(
        tester,
        bloc: bloc,
        controller: controller,
        onRetry: () => retries++,
      );
      bloc.add(const LoadMediaStream('one'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      await controller.addToQueue(
        MediaStream(videoUrl: 'https://example.com/two.m4s'),
        videoId: 'two',
      );

      fake.injectPlaybackError('HTTP error 403 Forbidden');
      await tester.pump();
      await tester.pump();

      // 当前条目没有 videoId 时也不能退回单条重试回调：那条路径会按单条
      // open 重开，把追加的条目一起换掉。
      expect(retries, 0);
      expect(controller.queueItems, hasLength(2));
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a decoder failure still reopens the current address', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(bloc.close);
      var retries = 0;

      await pumpPlayer(
        tester,
        bloc: bloc,
        controller: controller,
        onRetry: () => retries++,
      );
      bloc.add(const LoadMediaStream('BV123'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      fake.injectPlaybackError('decoder rejected the codec');
      await tester.pump();
      await tester.pump();
      expect(retries, 0);

      final opensBefore = fake.openCalls.length;
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      expect(retries, 0);
      expect(fake.openCalls.length, greaterThan(opensBefore));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('queue control bar', () {
    testWidgets('a single video hides the queue-only transport buttons', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _NoStreamRepository());
      await pumpPlayer(tester, bloc: bloc, controller: controller);

      // 没有队列时上一个 / 下一个 / 循环没有可作用的对象，不占控制行宽度。
      expect(find.byTooltip('Previous'), findsNothing);
      expect(find.byTooltip('Next'), findsNothing);
      expect(find.byTooltip('Loop: off'), findsNothing);
      // 播放开关与队列入口仍然可用：空队列也要能打开面板看清状态。
      expect(playPauseButton(), findsOneWidget);
      expect(find.byTooltip('Playback queue'), findsOneWidget);

      addTearDown(controller.dispose);
      addTearDown(bloc.close);
    });

    testWidgets(
      'next button drives controller.next and previous button drives controller.previous',
      (tester) async {
        final fake = FakePlatformPlayer();
        final controller = MediaPlaybackController(fake);

        final bloc = VideoBloc(repository: _NoStreamRepository());
        await pumpPlayer(tester, bloc: bloc, controller: controller);

        await controller.openQueue([
          MediaStream(videoUrl: 'https://example.com/1.m4s'),
          MediaStream(videoUrl: 'https://example.com/2.m4s'),
        ]);
        await tester.pump();

        expect(find.byTooltip('Next'), findsOneWidget);
        expect(find.byTooltip('Previous'), findsOneWidget);

        await tester.tap(find.byTooltip('Next'));
        await tester.pump();
        expect(fake.nextCalls, hasLength(1));
        expect(fake.previousCalls, isEmpty);

        await tester.tap(find.byTooltip('Previous'));
        await tester.pump();
        expect(fake.nextCalls, hasLength(1));
        expect(fake.previousCalls, hasLength(1));

        addTearDown(controller.dispose);
        addTearDown(bloc.close);
      },
    );

    testWidgets('a one-item queue still offers the queue transport buttons', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _NoStreamRepository());
      await pumpPlayer(tester, bloc: bloc, controller: controller);

      // 队列模式生效时即使只有一条也要保留：后续解析出的条目会追加进来，
      // 按钮随队列增删出现，不能在单条时先藏起来再跳出来。
      await controller.openQueue([
        MediaStream(videoUrl: 'https://example.com/1.m4s'),
      ]);
      await tester.pump();

      expect(find.byTooltip('Previous'), findsOneWidget);
      expect(find.byTooltip('Next'), findsOneWidget);
      expect(find.byTooltip('Loop: off'), findsOneWidget);

      addTearDown(controller.dispose);
      addTearDown(bloc.close);
    });

    testWidgets('adding a related video to a single video queue shows them', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _NoStreamRepository());
      await pumpPlayer(tester, bloc: bloc, controller: controller);

      await controller.open(MediaStream(videoUrl: 'https://example.com/v.m4s'));
      await tester.pump();
      expect(find.byTooltip('Next'), findsNothing);

      // 相关视频卡片的「加入队列」把播放列表变成两条，切换真的可用。
      await controller.addToQueue(
        MediaStream(videoUrl: 'https://example.com/next.m4s'),
      );
      await tester.pump();

      expect(find.byTooltip('Previous'), findsOneWidget);
      expect(find.byTooltip('Next'), findsOneWidget);
      expect(find.byTooltip('Loop: off'), findsOneWidget);

      addTearDown(controller.dispose);
      addTearDown(bloc.close);
    });

    testWidgets('emptying the queue hides the queue transport buttons', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _NoStreamRepository());
      await pumpPlayer(tester, bloc: bloc, controller: controller);

      await controller.openQueue([
        MediaStream(videoUrl: 'https://example.com/1.m4s'),
        MediaStream(videoUrl: 'https://example.com/2.m4s'),
      ]);
      await tester.pump();
      expect(find.byTooltip('Next'), findsOneWidget);

      // 用户把队列条目一条条删掉后，已经没有可切换的对象。
      await controller.removeFromQueue(0);
      await controller.removeFromQueue(0);
      await tester.pump();

      expect(controller.queueItems, isEmpty);
      expect(find.byTooltip('Previous'), findsNothing);
      expect(find.byTooltip('Next'), findsNothing);
      expect(find.byTooltip('Loop: off'), findsNothing);
      expect(find.byTooltip('Playback queue'), findsOneWidget);

      addTearDown(controller.dispose);
      addTearDown(bloc.close);
    });

    testWidgets('reopening a single video hides the queue transport buttons', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _NoStreamRepository());
      await pumpPlayer(tester, bloc: bloc, controller: controller);

      await controller.openQueue([
        MediaStream(videoUrl: 'https://example.com/1.m4s'),
        MediaStream(videoUrl: 'https://example.com/2.m4s'),
      ]);
      await tester.pump();
      expect(find.byTooltip('Next'), findsOneWidget);

      // 队列播放结束或用户切到单条视频后，按钮必须跟着队列状态消失。
      await controller.open(MediaStream(videoUrl: 'https://example.com/v.m4s'));
      await tester.pump();

      expect(find.byTooltip('Previous'), findsNothing);
      expect(find.byTooltip('Next'), findsNothing);
      expect(find.byTooltip('Loop: off'), findsNothing);
      expect(find.byTooltip('Playback queue'), findsOneWidget);

      addTearDown(controller.dispose);
      addTearDown(bloc.close);
    });

    testWidgets('cycling loop mode updates the loop mode tooltip dynamically', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);

      final bloc = VideoBloc(repository: _NoStreamRepository());
      await pumpPlayer(tester, bloc: bloc, controller: controller);

      await controller.openQueue([
        MediaStream(videoUrl: 'https://example.com/1.m4s'),
      ]);
      await tester.pump();

      expect(find.byTooltip('Loop: off'), findsOneWidget);

      await tester.tap(find.byTooltip('Loop: off'));
      await tester.pump();
      expect(find.byTooltip('Repeat one'), findsOneWidget);

      await tester.tap(find.byTooltip('Repeat one'));
      await tester.pump();
      expect(find.byTooltip('Repeat queue'), findsOneWidget);

      await tester.tap(find.byTooltip('Repeat queue'));
      await tester.pump();
      expect(find.byTooltip('Loop: off'), findsOneWidget);

      addTearDown(controller.dispose);
      addTearDown(bloc.close);
    });

    testWidgets('opens a sheet with queue metadata and edit controls', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _NoStreamRepository());
      await pumpPlayer(tester, bloc: bloc, controller: controller);

      await controller.openQueueItems([
        PlaybackQueueItem(
          stream: MediaStream(videoUrl: 'https://example.com/1.m4s'),
          videoId: 'one',
          title: 'First video',
          creatorName: 'First creator',
        ),
        PlaybackQueueItem(
          stream: MediaStream(videoUrl: 'https://example.com/2.m4s'),
          videoId: 'two',
          title: 'Second video',
        ),
      ]);
      await tester.pump();

      await tester.tap(find.byTooltip('Playback queue'));
      // The player below the sheet is still loading in this harness, so its
      // progress indicator keeps an animation scheduled indefinitely.
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('First video'), findsOneWidget);
      expect(find.text('First creator'), findsOneWidget);
      expect(find.text('Second video'), findsOneWidget);
      // The current item stays in the queue; only the following item has a
      // remove action.
      expect(find.byIcon(AppIcons.removeCircle), findsOneWidget);
      // Modal sheet keeps its dismiss control; the in-page pane hides it.
      expect(find.byIcon(AppIcons.close), findsOneWidget);

      addTearDown(controller.dispose);
      addTearDown(bloc.close);
    });

    testWidgets('opens the queue from a playlist request', (tester) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _StaticStreamRepository());
      final queue = VideoQueueResult(
        items: [
          VideoQueueItem(
            videoId: 'one',
            stream: MediaStream(videoUrl: 'https://example.com/1.m4s'),
          ),
          VideoQueueItem(
            videoId: 'two',
            stream: MediaStream(videoUrl: 'https://example.com/2.m4s'),
          ),
        ],
        requestedCount: 2,
      );

      bloc.add(const LoadMediaStream('one'));
      await tester.pump();
      await pumpPlayer(
        tester,
        bloc: bloc,
        controller: controller,
        queue: queue,
      );
      await tester.pump();

      // 队列以一次 openQueueItems 打开，而不是单条 open。
      expect(fake.openCalls, hasLength(1));
      expect(fake.openCalls.single, isA<Playlist>());
      expect(controller.queueItems, hasLength(2));
      expect(controller.queueItems.first.videoId, 'one');

      addTearDown(controller.dispose);
      addTearDown(bloc.close);
    });

    testWidgets('a failed start item does not hide a playable queue', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      // 路由 id（起播项）已删除：单条解流失败，但队列里还有可播条目。
      final bloc = VideoBloc(repository: _FailingStreamRepository());
      final queue = VideoQueueResult(
        items: [
          VideoQueueItem(
            videoId: 'two',
            stream: MediaStream(videoUrl: 'https://example.com/2.m4s'),
          ),
        ],
        requestedCount: 2,
      );

      bloc.add(const LoadMediaStream('BV123'));
      await tester.pump();
      await pumpPlayer(
        tester,
        bloc: bloc,
        controller: controller,
        queue: queue,
      );
      await tester.pump();

      // 单条流错误不该盖住仍能播的队列：画面按队列起播项构建并起播。
      expect(find.textContaining('Failed to load video'), findsNothing);
      expect(fake.openCalls, hasLength(1));
      expect(fake.openCalls.single, isA<Playlist>());
      expect(controller.queueItems, hasLength(1));

      addTearDown(controller.dispose);
      addTearDown(bloc.close);
    });

    testWidgets(
      're-resolves the current queue item when its signature expires',
      (tester) async {
        final fake = FakePlatformPlayer();
        final controller = MediaPlaybackController(fake);
        final repository = _RecordingQueueStreamRepository();
        final bloc = VideoBloc(repository: _StaticStreamRepository());
        final queue = VideoQueueResult(
          items: [
            VideoQueueItem(
              videoId: 'one',
              stream: MediaStream(videoUrl: 'https://example.com/one.m4s'),
            ),
            VideoQueueItem(
              videoId: 'two',
              stream: MediaStream(videoUrl: 'https://example.com/two.m4s'),
            ),
          ],
          requestedCount: 2,
        );

        bloc.add(const LoadMediaStream('one'));
        await tester.pump();
        await pumpPlayer(
          tester,
          bloc: bloc,
          controller: controller,
          queue: queue,
          repository: repository,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 10));
        // openQueueItems 是 unawaited 的异步链；让真实的 await 链落地，错误
        // 订阅才会挂上。
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );

        expect(controller.state.queueLength, 2);
        // 播放器切到第二条并报签名过期；队列模式必须按当前条目的 id 重新解析，
        // 而不是像单条模式那样只刷新路由起播的那条。
        fake.emitPlaylist(
          Playlist([
            Media('https://example.com/one.m4s'),
            Media('https://example.com/two.m4s'),
          ], index: 1),
        );
        await tester.pump();
        fake.injectPlaybackError('HTTP error 403 Forbidden');
        await tester.pump();
        await tester.pump();

        expect(controller.state.currentIndex, 1);
        // 自动恢复已经按新地址重开并清掉错误，留下的是替换后的条目。
        expect(repository.streamIds, ['two']);
        expect(controller.queueItems, hasLength(2));
        expect(
          controller.queueItems.last.stream.videoUrl,
          contains('two-refreshed'),
        );

        addTearDown(controller.dispose);
        addTearDown(bloc.close);
      },
    );

    testWidgets('starts the queue at the requested index', (tester) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _StaticStreamRepository());
      final queue = VideoQueueResult(
        items: [
          VideoQueueItem(
            videoId: 'one',
            stream: MediaStream(videoUrl: 'https://example.com/1.m4s'),
          ),
          VideoQueueItem(
            videoId: 'two',
            stream: MediaStream(videoUrl: 'https://example.com/2.m4s'),
          ),
        ],
        startIndex: 1,
        requestedCount: 2,
      );

      bloc.add(const LoadMediaStream('two'));
      await tester.pump();
      await pumpPlayer(
        tester,
        bloc: bloc,
        controller: controller,
        queue: queue,
      );
      await tester.pump();

      final opened = fake.openCalls.single;
      expect(opened, isA<Playlist>());
      expect((opened as Playlist).index, 1);

      addTearDown(controller.dispose);
      addTearDown(bloc.close);
    });

    testWidgets(
      'queue sheet keeps unresolvable playlist entries in the count',
      (tester) async {
        final fake = FakePlatformPlayer();
        final controller = MediaPlaybackController(fake);
        final bloc = VideoBloc(repository: _FailingStreamRepository());
        // 「播放全部」时每一条都解流失败：播放层队列为空，但请求过 2 条。
        final queue = VideoQueueResult(items: const [], requestedCount: 2);

        bloc.add(const LoadMediaStream('one'));
        await tester.pump();
        await pumpPlayer(
          tester,
          bloc: bloc,
          controller: controller,
          queue: queue,
        );
        await tester.pump();

        expect(queue.unavailableCount, 2);
        expect(controller.queueItems, isEmpty);

        await tester.tap(find.byTooltip('Playback queue'));
        await tester.pump(const Duration(milliseconds: 400));

        // 面板不能报「0 items / 队列为空」：用户请求了 2 条。
        expect(find.text('2 items'), findsOneWidget);
        expect(find.text('2 items could not be loaded'), findsOneWidget);
        expect(find.text('Your playback queue is empty'), findsNothing);

        addTearDown(controller.dispose);
        addTearDown(bloc.close);
      },
    );

    testWidgets('queue sheet explains partially unresolvable playlists', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _StaticStreamRepository());
      final queue = VideoQueueResult(
        items: [
          VideoQueueItem(
            videoId: 'one',
            stream: MediaStream(videoUrl: 'https://example.com/1.m4s'),
          ),
        ],
        requestedCount: 3,
      );

      bloc.add(const LoadMediaStream('one'));
      await tester.pump();
      await pumpPlayer(
        tester,
        bloc: bloc,
        controller: controller,
        queue: queue,
      );
      await tester.pump();

      await tester.tap(find.byTooltip('Playback queue'));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('3 items'), findsOneWidget);
      expect(find.text('2 items could not be loaded'), findsOneWidget);
      // 能播的那条照常列在队列里，只有失败条目以说明形式出现。
      expect(find.text('Video 1'), findsOneWidget);

      addTearDown(controller.dispose);
      addTearDown(bloc.close);
    });
  });

  group('retry and restore progress', () {
    test('retry reopens the stream', () async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final stream = MediaStream(videoUrl: 'https://example.com/v.m4s');

      await controller.open(stream);
      await controller.retry(stream);

      expect(fake.openCalls, hasLength(2));

      addTearDown(controller.dispose);
    });

    test('restorePositionSeconds triggers seek after open', () async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      controller.restorePositionSeconds = 30;

      await controller.open(MediaStream(videoUrl: 'https://example.com/1.m4s'));
      expect(fake.seekCalls, hasLength(1));
      expect(fake.seekCalls.first, const Duration(seconds: 30));
      expect(controller.restorePositionSeconds, 0);

      addTearDown(controller.dispose);
    });

    test('retry after restorePositionSeconds does not re-seek', () async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final stream = MediaStream(videoUrl: 'https://example.com/v.m4s');
      controller.restorePositionSeconds = 45;

      await controller.open(stream);
      expect(fake.seekCalls, hasLength(1));
      expect(fake.seekCalls.first, const Duration(seconds: 45));

      // retry 不应再次 seek（restorePositionSeconds 已清零）
      await controller.retry(stream);
      expect(fake.seekCalls, hasLength(1));
      expect(fake.openCalls, hasLength(2));

      addTearDown(controller.dispose);
    });
  });

  testWidgets(
    'opens a changed stream once and leaves reopening to the surface',
    (tester) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _NoStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await tester.pumpWidget(
        appShell(
          home: Scaffold(
            body: BlocProvider<VideoBloc>.value(
              value: bloc,
              child: VideoPlayer(
                controller: controller,
                surfaceBuilder: (_) => const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );

      final first = MediaStream(videoUrl: 'https://example.com/first.m4s');
      final second = MediaStream(videoUrl: 'https://example.com/second.m4s');
      bloc.add(MediaStreamChanged(first));
      await tester.pump();
      await tester.pump();
      expect(fake.openCalls, hasLength(1));

      bloc.add(MediaStreamChanged(second));
      await tester.pump();
      await tester.pump();
      expect(fake.openCalls, hasLength(2));
    },
  );

  group('narrow control layout (#737)', () {
    // 420x720 是窄窗口下主操作被挤到第二行的那一档：传输控制必须排在最前，
    // 与次要控制同一起排，中间不能留出「一行靠右、一行靠左」的空洞。
    Future<void> pumpNarrow(
      WidgetTester tester, {
      VideoQueueResult? queue,
    }) async {
      tester.view.physicalSize = const Size(420, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      bloc.add(const LoadMediaStream('BV123'));
      await tester.pump();
      await pumpPlayer(
        tester,
        bloc: bloc,
        controller: controller,
        queue: queue,
      );
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump();
    }

    testWidgets('transport controls lead, secondary controls follow', (
      tester,
    ) async {
      await pumpNarrow(tester);

      final progress = tester.getRect(find.byType(Slider));
      final transport = tester.getRect(playPauseButton());
      final secondary = tester.getRect(find.text('Timer'));

      expect(progress.top, lessThan(transport.top));
      expect(transport.top, lessThan(secondary.top));
      // 两行都从左侧起排，不出现「一行贴右、一行贴左」的空洞。
      expect(transport.left, lessThan(30));
      expect(secondary.left, lessThan(30));
    });

    testWidgets('the queue position is not repeated beside the transport row', (
      tester,
    ) async {
      final queue = VideoQueueResult(
        items: [
          VideoQueueItem(
            videoId: 'one',
            stream: MediaStream(videoUrl: 'https://example.com/1.m4s'),
          ),
        ],
        requestedCount: 1,
      );
      await pumpNarrow(tester, queue: queue);

      // 队列面板标题已经给出「1 项」，控制条不再重复一份「1 / 1」。
      expect(find.text('1 / 1'), findsNothing);
    });
  });

  group('medium viewport controls (#1144)', () {
    // 1080×1200 是折叠屏展开 / 平板竖屏的一档：画面按宽度铺满，控制栏若仍
    // 拆成三行就要吃掉 160dp，把画面压小。合并成两行后传输控制贴左、次要
    // 控制贴右，省下的高度还给画面。
    Future<FakePlatformPlayer> pumpViewport(
      WidgetTester tester,
      Size size, {
      Widget? overlayLeading,
      double textScale = 1,
      VideoParams videoParams = const VideoParams(dw: 1920, dh: 1080),
      VoidCallback? onToggleFullscreen,
      VideoQueueResult? queue,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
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
          locale: const Locale('en'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: BlocProvider<VideoBloc>.value(
              value: bloc,
              child: VideoPlayer(
                controller: controller,
                queue: queue,
                overlayLeading: overlayLeading,
                onToggleFullscreen: onToggleFullscreen,
                surfaceBuilder: (_) =>
                    const ColoredBox(color: Color(0xFF000000)),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      fake.emitVideoParams(videoParams);
      await tester.pump();
      await tester.pump();
      return fake;
    }

    VideoQueueResult twoItemQueue() => VideoQueueResult(
      items: [
        VideoQueueItem(
          videoId: 'one',
          stream: MediaStream(videoUrl: 'https://example.com/1.m4s'),
        ),
        VideoQueueItem(
          videoId: 'two',
          stream: MediaStream(videoUrl: 'https://example.com/2.m4s'),
        ),
      ],
      requestedCount: 2,
    );

    Rect rowRect(WidgetTester tester, String tooltip) => tester.getRect(
      find
          .ancestor(
            of: find.byTooltip(tooltip),
            matching: find.byType(Container),
          )
          .first,
    );

    Rect progressRect(WidgetTester tester) => tester.getRect(
      find
          .ancestor(of: find.byType(Slider), matching: find.byType(Container))
          .first,
    );

    testWidgets('transport and secondary controls share one row', (
      tester,
    ) async {
      await pumpViewport(tester, const Size(1080, 1200));

      final progress = progressRect(tester);
      final transport = transportRowRect(tester);
      final playPause = tester.getRect(playPauseButton());
      final fullscreen = tester.getRect(find.byTooltip('Fullscreen'));

      expect(progress.bottom, lessThanOrEqualTo(transport.top));
      // 同一行：比较两个实际控件，而不是各自的容器——合并行里两者的容器
      // 是同一个 `_ControlsSurface`，比容器等于自比较，永远成立。
      expect(fullscreen.center.dy, closeTo(playPause.center.dy, 0.5));
      expect(fullscreen.height, playPause.height);
    });

    testWidgets(
      'the merged row puts the secondary controls at the right edge',
      (tester) async {
        await pumpViewport(tester, const Size(1080, 1200));

        final row = transportRowRect(tester);
        final transport = tester.getRect(playPauseButton());
        final fullscreen = tester.getRect(find.byTooltip('Fullscreen'));

        expect(transport.left, lessThan(row.left + 40));
        expect(row.right - fullscreen.right, lessThan(20));
      },
    );

    testWidgets('two rows of controls keep the picture at full width', (
      tester,
    ) async {
      await pumpViewport(tester, const Size(1080, 1200));

      final video = tester.getRect(find.byType(AspectRatio));
      final progress = progressRect(tester);
      final merged = transportRowRect(tester);

      expect(video.width, 1080);
      // 进度行 + 合并行，两行合计不超过 120dp（三行时是 160dp）。
      expect(merged.bottom - progress.top, lessThan(120));
    });

    testWidgets('a short window uses the compact row instead of two rows', (
      tester,
    ) async {
      // 1280×420：画面被高度压窄，十项合并行放不下；但主行七项 + 溢出菜单的
      // 紧凑行更矮也更窄，放得下就不必退回两行、把画面再压小（#1216）。
      await pumpViewport(tester, const Size(1280, 420));

      final playPause = tester.getRect(playPauseButton());
      final fullscreen = tester.getRect(find.byTooltip('Fullscreen'));

      expect(find.byTooltip('More actions'), findsOneWidget);
      // 同一行：比较实际控件矩形（两处的容器是同一个 `_ControlsSurface`）。
      expect(fullscreen.center.dy, closeTo(playPause.center.dy, 0.5));
      expect(fullscreen.height, playPause.height);
      expect(tester.takeException(), isNull);
    });

    /// 中心被叠层（返回入口）压住的按钮。
    ///
    /// 叠层画在控制栏之上，压住按钮中心时点下去会退出页面而不是触发按钮
    /// （#1144）。盒子矮到放不下「叠层 + 全部控制行」时，只能让叠层与最上面
    /// 一行的边角重叠：控制行整条可见优先于边角不重叠（#1160），但任何按钮的
    /// 中心都不能被压住。
    List<String> coveredButtons(WidgetTester tester) {
      final lead = tester.getRect(find.byKey(const ValueKey('leading')));
      return [
        for (final tip
            in tester
                .widgetList<Tooltip>(find.byType(Tooltip))
                .map((tooltip) => tooltip.message)
                .whereType<String>())
          if (lead.contains(tester.getCenter(find.byTooltip(tip)))) tip,
      ];
    }

    testWidgets('the leading overlay stays inside a very short player', (
      tester,
    ) async {
      var tapped = false;
      // 800×160：画面只剩几十 dp 高，放不下 48dp 的返回按钮。按钮必须退回
      // 盒子内、画在控制栏之后，否则页面唯一的返回入口既看不见也点不到。
      await pumpViewport(
        tester,
        const Size(800, 160),
        overlayLeading: SizedBox(
          key: const ValueKey('leading'),
          width: 48,
          height: 48,
          child: GestureDetector(
            onTap: () => tapped = true,
            child: const ColoredBox(color: Color(0xFF00FF00)),
          ),
        ),
      );

      final box = tester.getRect(find.byType(VideoPlayer));
      final leading = tester.getRect(find.byKey(const ValueKey('leading')));

      expect(leading.top, greaterThanOrEqualTo(box.top));
      expect(leading.left, greaterThanOrEqualTo(box.left));
      expect(leading.bottom, lessThanOrEqualTo(box.bottom + 0.5));
      expect(leading.right, lessThanOrEqualTo(box.right + 0.5));

      await tester.tap(find.byKey(const ValueKey('leading')));
      expect(tapped, isTrue);
    });

    testWidgets('a short portrait player keeps the overlay off the controls', (
      tester,
    ) async {
      // 480×160 + 9:16：浮层控制栏顶到画面上沿。返回按钮必须让开控制行，
      // 否则它盖住的按钮点不到，点下去反而退出页面。
      await pumpViewport(
        tester,
        const Size(480, 160),
        videoParams: const VideoParams(dw: 1080, dh: 1920),
        overlayLeading: const SizedBox(
          key: ValueKey('leading'),
          width: 48,
          height: 48,
        ),
      );

      final leading = tester.getRect(find.byKey(const ValueKey('leading')));
      final secondary = rowRect(tester, 'Fullscreen');

      // 480×160 放不下「返回入口 + 两行控制」：入口可以让开最下面一行，但任何
      // 按钮的中心都不能被它压住，否则点按钮会退出页面（#1144 / #1160）。
      expect(leading.overlaps(secondary), isFalse);
      expect(coveredButtons(tester), isEmpty);
    });

    testWidgets(
      'a very short landscape player keeps every control row inside',
      (tester) async {
        var toggles = 0;
        // 800×160：画面 + 两行控制 + 48dp 返回入口，高度不够。控制行必须整条
        // 留在盒子内：下半截被裁掉既看不见也点不到（#1160）。
        await pumpViewport(
          tester,
          const Size(800, 160),
          overlayLeading: const SizedBox(
            key: ValueKey('leading'),
            width: 48,
            height: 48,
          ),
          onToggleFullscreen: () => toggles++,
        );

        final box = tester.getRect(find.byType(VideoPlayer));
        final transport = transportRowRect(tester);
        final secondary = rowRect(tester, 'Fullscreen');

        for (final row in [transport, secondary]) {
          expect(row.top, greaterThanOrEqualTo(box.top - 0.5));
          expect(row.bottom, lessThanOrEqualTo(box.bottom + 0.5));
        }
        // 保住控制行的代价是叠层可以与最上面一行重叠，但不能压住按钮。
        expect(coveredButtons(tester), isEmpty);

        await tester.tap(find.byTooltip('Fullscreen'));
        expect(toggles, 1);
      },
    );

    testWidgets('a very short portrait player keeps every control row inside', (
      tester,
    ) async {
      var toggles = 0;
      // 480×160 竖屏：浮层控制栏 + 返回入口的预留区合计超过盒子高度，旧实现
      // 把次要控制行的下半截顶到盒子外（#1160）。
      await pumpViewport(
        tester,
        const Size(480, 160),
        videoParams: const VideoParams(dw: 1080, dh: 1920),
        overlayLeading: const SizedBox(
          key: ValueKey('leading'),
          width: 48,
          height: 48,
        ),
        onToggleFullscreen: () => toggles++,
      );

      final box = tester.getRect(find.byType(VideoPlayer));
      final transport = transportRowRect(tester);
      final secondary = rowRect(tester, 'Fullscreen');
      final leading = tester.getRect(find.byKey(const ValueKey('leading')));

      for (final row in [transport, secondary]) {
        expect(row.top, greaterThanOrEqualTo(box.top - 0.5));
        expect(row.bottom, lessThanOrEqualTo(box.bottom + 0.5));
      }
      // 控制栏让出的左侧一条归返回入口：入口贴在盒子左边，不再浮在画面中部。
      expect(leading.left, closeTo(box.left + 8, 0.5));
      expect(coveredButtons(tester), isEmpty);

      await tester.tap(find.byTooltip('Fullscreen'));
      expect(toggles, 1);
    });

    testWidgets('a very short player keeps the transport row usable at 2.0x', (
      tester,
    ) async {
      // 480×160 + 2.0 字号：控制栏自身（两行合计 184dp）就超过盒子高度，物理上
      // 放不全。此时不能把高度浪费在叠层的预留区上：控制栏贴住盒子顶部，传输
      // 行（播放/暂停）完整可见可点；次要行放不下的部分仍会被裁掉，属于已知限制。
      final fake = await pumpViewport(
        tester,
        const Size(480, 160),
        videoParams: const VideoParams(dw: 1080, dh: 1920),
        textScale: 2,
        overlayLeading: const SizedBox(
          key: ValueKey('leading'),
          width: 48,
          height: 48,
        ),
      );

      final box = tester.getRect(find.byType(VideoPlayer));
      final transport = transportRowRect(tester);

      expect(transport.top, closeTo(box.top, 0.5));
      expect(transport.bottom, lessThanOrEqualTo(box.bottom + 0.5));
      expect(coveredButtons(tester), isEmpty);

      await tester.tap(playPauseButton());
      await tester.pump();
      // 点击落到播放/暂停按钮上：控制栏被裁掉时这一步点不到。
      expect(fake.playCalls.length + fake.pauseCalls.length, 1);
    });

    testWidgets(
      'a very short landscape player keeps the back button off play',
      (tester) async {
        var backTaps = 0;
        // 800×130：两行控制 + 返回入口放不下，旧实现把控制行顶出盒子；贴顶后又
        // 会让返回入口压住播放按钮中心，点播放反而退出页面（#1177）。
        final fake = await pumpViewport(
          tester,
          const Size(800, 130),
          overlayLeading: GestureDetector(
            key: const ValueKey('leading'),
            behavior: HitTestBehavior.opaque,
            onTap: () => backTaps++,
            child: const SizedBox(width: 48, height: 48),
          ),
        );

        final box = tester.getRect(find.byType(VideoPlayer));
        final transport = transportRowRect(tester);
        final secondary = rowRect(tester, 'Fullscreen');
        final picture = tester.getRect(find.byType(AspectRatio));

        for (final row in [transport, secondary]) {
          expect(row.top, greaterThanOrEqualTo(box.top - 0.5));
          expect(row.bottom, lessThanOrEqualTo(box.bottom + 0.5));
        }
        // 高度不够时先合并成一行：画面还剩 66dp，返回入口能站在画面上，不必
        // 与控制行抢位置。
        expect(picture.height, greaterThanOrEqualTo(64));
        expect(coveredButtons(tester), isEmpty);

        await tester.tap(playPauseButton());
        await tester.pump();
        expect(fake.playCalls.length + fake.pauseCalls.length, 1);
        expect(backTaps, 0);

        await tester.tap(find.byKey(const ValueKey('leading')));
        expect(backTaps, 1);
      },
    );

    testWidgets(
      'a narrow short player keeps the controls clear of the back button',
      (tester) async {
        var backTaps = 0;
        // 500×130：宽度不够合并成一行，控制行贴顶后返回入口会压住播放按钮。
        final fake = await pumpViewport(
          tester,
          const Size(500, 130),
          overlayLeading: GestureDetector(
            key: const ValueKey('leading'),
            behavior: HitTestBehavior.opaque,
            onTap: () => backTaps++,
            child: const SizedBox(width: 48, height: 48),
          ),
        );

        final box = tester.getRect(find.byType(VideoPlayer));
        final transport = transportRowRect(tester);
        final secondary = rowRect(tester, 'Fullscreen');

        // 控制行整体让到返回入口右侧：叠层最后绘制，压住按钮中心时点播放会
        // 触发返回（#1177）。
        expect(transport.left, greaterThanOrEqualTo(56));
        for (final row in [transport, secondary]) {
          expect(row.top, greaterThanOrEqualTo(box.top - 0.5));
          expect(row.bottom, lessThanOrEqualTo(box.bottom + 0.5));
        }
        expect(coveredButtons(tester), isEmpty);

        await tester.tap(playPauseButton());
        await tester.pump();
        expect(fake.playCalls.length + fake.pauseCalls.length, 1);
        expect(backTaps, 0);
      },
    );

    testWidgets(
      'a narrow short player keeps the transport row inside the box',
      (tester) async {
        var backTaps = 0;
        // 300×130 + 队列：传输行 5 个按钮约 280dp。返回入口让位时不能把控制栏
        // 压到最小固有宽度以下，否则不换行的传输行会横向溢出、最右按钮被裁掉。
        final fake = await pumpViewport(
          tester,
          const Size(300, 130),
          queue: twoItemQueue(),
          videoParams: const VideoParams(dw: 1080, dh: 1080),
          overlayLeading: GestureDetector(
            key: const ValueKey('leading'),
            behavior: HitTestBehavior.opaque,
            onTap: () => backTaps++,
            child: const SizedBox(width: 48, height: 48),
          ),
        );

        final box = tester.getRect(find.byType(VideoPlayer));
        final transport = transportRowRect(tester);
        final queueButton = tester.getRect(find.byTooltip('Playback queue'));

        expect(transport.right, lessThanOrEqualTo(box.right + 0.5));
        expect(queueButton.right, lessThanOrEqualTo(box.right + 0.5));
        expect(coveredButtons(tester), isEmpty);

        await tester.tap(playPauseButton());
        await tester.pump();
        expect(fake.playCalls.length + fake.pauseCalls.length, 1);
        expect(backTaps, 0);
      },
    );

    testWidgets(
      'a square short player keeps the back button off the transport row',
      (tester) async {
        var backTaps = 0;
        // 360×130 + 1:1 画面：画面占满高度，返回入口落在画面中部。队列激活后
        // 传输行有 5 个按钮，入口不能压住其中任何一个的中心（#1177）。
        await pumpViewport(
          tester,
          const Size(360, 130),
          queue: twoItemQueue(),
          videoParams: const VideoParams(dw: 1080, dh: 1080),
          overlayLeading: GestureDetector(
            key: const ValueKey('leading'),
            behavior: HitTestBehavior.opaque,
            onTap: () => backTaps++,
            child: const SizedBox(width: 48, height: 48),
          ),
        );

        expect(coveredButtons(tester), isEmpty);

        await tester.tap(find.byTooltip('Next'));
        await tester.pump();
        expect(backTaps, 0);

        await tester.tap(find.byKey(const ValueKey('leading')));
        expect(backTaps, 1);
      },
    );

    testWidgets('a larger text scale keeps the two control rows apart', (
      tester,
    ) async {
      // 系统字号放大后 chip 变宽，合并行放不下：阈值随文本缩放抬高，
      // 不能因为画面够宽就硬合并。
      await pumpViewport(tester, const Size(800, 700), textScale: 2);

      final transport = transportRowRect(tester);
      final secondary = rowRect(tester, 'Fullscreen');

      expect(transport.bottom, lessThanOrEqualTo(secondary.top));
    });

    testWidgets('the leading overlay sits on the picture corner', (
      tester,
    ) async {
      await pumpViewport(
        tester,
        const Size(1280, 420),
        overlayLeading: const SizedBox(
          key: ValueKey('leading'),
          width: 48,
          height: 48,
        ),
      );

      final video = tester.getRect(find.byType(AspectRatio));
      final leading = tester.getRect(find.byKey(const ValueKey('leading')));

      // 画面在方块里居中留边，叠层跟着画面走，而不是贴在方块左边。
      expect(video.left, greaterThan(0));
      expect(leading.left, closeTo(video.left + 8, 0.5));
      expect(leading.top, closeTo(video.top + 8, 0.5));
    });
  });

  group('playback controls', () {
    testWidgets('the danmaku button opens the in-player settings sheet', (
      tester,
    ) async {
      // Given a playing stream, the secondary row carries the danmaku entry.
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);
      bloc.add(const LoadMediaStream('BV123'));
      await pumpPlayer(tester, bloc: bloc, controller: controller);
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump();
      expect(find.byTooltip('Danmaku settings'), findsOneWidget);

      // When 点控制行上的弹幕设置按钮。
      await tester.tap(find.byTooltip('Danmaku settings'));
      await tester.pumpAndSettle();

      // Then 打开的是播放器内面板（同一套控件），不是独立页面。
      expect(find.byType(DanmakuSettingsSheet), findsOneWidget);
      expect(find.byType(SegmentedButton<DanmakuDensity>), findsOneWidget);
      expect(find.byTooltip('Playback queue'), findsOneWidget);
    });

    testWidgets(
      'shows Pause while playing and drives pause/play from the transport row',
      (tester) async {
        final fake = FakePlatformPlayer();
        final controller = MediaPlaybackController(fake);
        final bloc = VideoBloc(repository: _NoStreamRepository());
        addTearDown(controller.dispose);
        addTearDown(bloc.close);

        await pumpPlayer(tester, bloc: bloc, controller: controller);
        await controller.open(
          MediaStream(videoUrl: 'https://example.com/a.m4s'),
        );
        await tester.pump();

        // Given a playing stream, the main action offers pause.
        expect(find.byTooltip('Pause'), findsOneWidget);
        expect(find.byIcon(AppIcons.pause), findsOneWidget);

        // When paused, the button flips to play and calls controller.pause.
        await tester.tap(find.byTooltip('Pause'));
        await tester.pump();
        expect(fake.pauseCalls, hasLength(1));
        expect(find.byTooltip('Play'), findsOneWidget);
        expect(find.byIcon(AppIcons.play), findsOneWidget);

        // When played again, it calls controller.play.
        await tester.tap(find.byTooltip('Play'));
        await tester.pump();
        expect(fake.playCalls, hasLength(1));
        expect(find.byTooltip('Pause'), findsOneWidget);
      },
    );

    testWidgets(
      'switches to Replay when the media ends and restarts playback',
      (tester) async {
        final fake = FakePlatformPlayer();
        final controller = MediaPlaybackController(fake);
        final bloc = VideoBloc(repository: _NoStreamRepository());
        addTearDown(controller.dispose);
        addTearDown(bloc.close);

        await pumpPlayer(tester, bloc: bloc, controller: controller);
        await controller.open(
          MediaStream(videoUrl: 'https://example.com/a.m4s'),
        );
        await tester.pump();
        fake.emitCompleted(true);
        await tester.pump();

        // Given the media reached its end, the main action becomes Replay.
        expect(find.byTooltip('Replay'), findsOneWidget);
        expect(find.byIcon(AppIcons.replay), findsOneWidget);

        // When replayed, the controller is asked to play from the start.
        await tester.tap(find.byTooltip('Replay'));
        await tester.pump();
        expect(fake.playCalls, hasLength(1));
        expect(find.byTooltip('Pause'), findsOneWidget);
      },
    );

    testWidgets('tapping the embedded surface toggles playback', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpPlayer(tester, bloc: bloc, controller: controller);
      bloc.add(const LoadMediaStream('BV123'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      // 单击与双击共存时，首次单击要等双击判定窗结束才回调。
      await tester.tap(find.byType(PlayerGestureLayer));
      await tester.pump(const Duration(milliseconds: 400));

      expect(fake.playOrPauseCalls, hasLength(1));
    });
  });

  testWidgets(
    'embedded control bar shows current/total time and seeks on drag',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await tester.pumpWidget(
        appShell(
          home: Scaffold(
            body: BlocProvider<VideoBloc>.value(
              value: bloc,
              child: VideoPlayer(
                controller: controller,
                surfaceBuilder: (_) => const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      bloc.add(const LoadMediaStream('BV123'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump();

      fake.emitDuration(const Duration(minutes: 3, seconds: 20));
      fake.emitPosition(const Duration(minutes: 1, seconds: 5));
      // 控制器事件在帧内投递，setState 排到下一帧。
      await tester.pump();
      await tester.pump();

      // #665：竖屏内嵌播放器此前只有清晰度 / 倍速 / 全屏按钮，看不到播放
      // 进度，也看不到当前时间和总时长。
      expect(find.byType(Slider), findsOneWidget);
      expect(find.text('1:05'), findsOneWidget);
      expect(find.text('3:20'), findsOneWidget);

      final semantics = tester.ensureSemantics();
      await tester.pump();
      final progressSemantics = tester.getSemantics(find.byType(Slider));
      expect(progressSemantics.label, 'Progress');
      expect(
        progressSemantics.getSemanticsData().hasAction(
          SemanticsAction.increase,
        ),
        isTrue,
      );
      expect(
        progressSemantics.getSemanticsData().hasAction(
          SemanticsAction.decrease,
        ),
        isTrue,
      );

      await tester.drag(find.byType(Slider), const Offset(60, 0));
      await tester.pump();

      // 断言 seek 到的是拖到的位置，而不是随便一个位置（比如 0）。
      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(
        slider.value,
        greaterThan(const Duration(minutes: 1, seconds: 5).inMilliseconds),
      );
      expect(fake.seekCalls, hasLength(1));
      expect(
        fake.seekCalls.single,
        Duration(milliseconds: slider.value.round()),
      );
      semantics.dispose();
    },
  );

  testWidgets('the thumb holds the seek target until the player reports it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final fake = FakePlatformPlayer();
    final controller = MediaPlaybackController(fake);
    final bloc = VideoBloc(repository: _ReadyStreamRepository());
    addTearDown(controller.dispose);
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: BlocProvider<VideoBloc>.value(
            value: bloc,
            child: VideoPlayer(
              controller: controller,
              surfaceBuilder: (_) => const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
    bloc.add(const LoadMediaStream('BV123'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump();

    fake.emitDuration(const Duration(minutes: 3, seconds: 20));
    fake.emitPosition(const Duration(minutes: 1, seconds: 5));
    await tester.pump();

    await tester.drag(find.byType(Slider), const Offset(60, 0));
    await tester.pump();
    final target = tester.widget<Slider>(find.byType(Slider)).value;

    // seek 是异步的：播放器还没回报新位置时，滑块必须停在拖到的位置，
    // 否则松手瞬间会跳回旧位置再跳回来。
    fake.emitPosition(const Duration(minutes: 1, seconds: 5));
    await tester.pump();
    expect(tester.widget<Slider>(find.byType(Slider)).value, target);

    // 位置追上目标后交还给播放器状态。
    fake.emitPosition(Duration(milliseconds: target.round()));
    await tester.pump();
    expect(
      tester.widget<Slider>(find.byType(Slider)).value,
      closeTo(target, 1),
    );
  });

  testWidgets('a drag that started before the media changed is not seeked', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final fake = FakePlatformPlayer();
    final controller = MediaPlaybackController(fake);
    final bloc = VideoBloc(repository: _ReadyStreamRepository());
    addTearDown(controller.dispose);
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: BlocProvider<VideoBloc>.value(
            value: bloc,
            child: VideoPlayer(
              controller: controller,
              surfaceBuilder: (_) => const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
    bloc.add(const LoadMediaStream('BV123'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump();

    fake.emitDuration(const Duration(minutes: 3, seconds: 20));
    fake.emitPosition(const Duration(minutes: 1, seconds: 5));
    await tester.pump();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(Slider)),
    );
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump();

    // 拖动途中换了媒体：旧目标对新媒体没有意义，松手不能 seek。
    fake.emitDuration(const Duration(minutes: 5));
    await tester.pump();
    await gesture.up();
    await tester.pump();

    expect(fake.seekCalls, isEmpty);
  });

  testWidgets(
    'short embedded player keeps the picture and drops the progress row',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Future<void> pumpInHeight(double height) async {
        final fake = FakePlatformPlayer();
        final controller = MediaPlaybackController(fake);
        final bloc = VideoBloc(repository: _ReadyStreamRepository());
        addTearDown(controller.dispose);
        addTearDown(bloc.close);

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: Scaffold(
              body: SizedBox(
                height: height,
                child: BlocProvider<VideoBloc>.value(
                  value: bloc,
                  child: VideoPlayer(
                    controller: controller,
                    surfaceBuilder: (_) =>
                        const SizedBox.expand(key: ValueKey('surface')),
                  ),
                ),
              ),
            ),
          ),
        );
        bloc.add(const LoadMediaStream('BV123'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 10));
        await tester.pump();
        fake.emitDuration(const Duration(minutes: 3, seconds: 20));
        fake.emitPosition(const Duration(minutes: 1, seconds: 5));
        await tester.pump();
      }

      // 矮窗口：控制栏放不下两行，进度行让位给画面，画面不能被压成 0 高。
      await pumpInHeight(180);
      expect(find.byType(Slider), findsNothing);
      expect(
        tester.getSize(find.byKey(const ValueKey('surface'))).height,
        greaterThan(0),
      );

      // 高度够时进度条回来。
      await pumpInHeight(600);
      expect(find.byType(Slider), findsOneWidget);
    },
  );

  group('video aspect ratio', () {
    /// 把播放器放进固定尺寸的盒子并让流就绪，用于断言画面比例。
    Future<void> pumpSized(
      WidgetTester tester, {
      required VideoBloc bloc,
      required MediaPlaybackController controller,
      required Size size,
      bool boundedHeight = true,
    }) async {
      if (!boundedHeight) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
      }
      final player = VideoPlayer(
        controller: controller,
        surfaceBuilder: (_) => const ColoredBox(color: Color(0xFF000000)),
      );
      await tester.pumpWidget(
        appShell(
          home: Scaffold(
            body: BlocProvider<VideoBloc>.value(
              value: bloc,
              // 无高度上限时放进滚动容器：页面就是这种「高度不设限」的上下文。
              child: boundedHeight
                  ? SizedBox(
                      width: size.width,
                      height: size.height,
                      child: player,
                    )
                  : SingleChildScrollView(
                      child: SizedBox(width: size.width, child: player),
                    ),
            ),
          ),
        ),
      );
      bloc.add(const LoadMediaStream('BV123'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump();
    }

    /// 画面本体（AspectRatio 包裹的那块）的宽高比。
    double surfaceAspectRatio(WidgetTester tester) {
      final rect = tester.getRect(find.byType(AspectRatio));
      return rect.width / rect.height;
    }

    testWidgets('falls back to 16:9 until the video size is known', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSized(
        tester,
        bloc: bloc,
        controller: controller,
        size: const Size(980, 390),
      );

      expect(surfaceAspectRatio(tester), closeTo(16 / 9, 0.01));
    });

    testWidgets('portrait video becomes a full-height narrow column', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSized(
        tester,
        bloc: bloc,
        controller: controller,
        size: const Size(980, 390),
      );

      fake.emitVideoParams(const VideoParams(dw: 1080, dh: 1920));
      await tester.pump();
      await tester.pump();

      expect(surfaceAspectRatio(tester), closeTo(1080 / 1920, 0.01));
      final rect = tester.getRect(find.byType(AspectRatio));
      expect(rect.height, greaterThan(rect.width));
      // 竖条撑满播放器给画面的高度，而不是被控制栏再挤矮一截（#932）。
      expect(rect.width, closeTo(390 * 9 / 16, 1));
      expect(rect.height, closeTo(390, 1));

      // 控制栏浮在画面底部，不再占据画面下方的高度预算。
      final secondaryRect = tester.getRect(
        find
            .ancestor(
              of: find.byTooltip('Fullscreen'),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(secondaryRect.bottom, closeTo(rect.bottom, 1));
      expect(secondaryRect.top, lessThan(rect.bottom));
    });

    testWidgets('portrait overlay controls auto-hide and return on tap', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSized(
        tester,
        bloc: bloc,
        controller: controller,
        size: const Size(390, 720),
      );

      fake.emitVideoParams(const VideoParams(dw: 1080, dh: 1920));
      await tester.pump();
      await tester.pump();

      AnimatedOpacity overlay() => tester.widget<AnimatedOpacity>(
        find
            .ancestor(
              of: find.byTooltip('Fullscreen'),
              matching: find.byType(AnimatedOpacity),
            )
            .first,
      );
      expect(overlay().opacity, 1);

      // 3 秒后浮层淡出，画面底部（含字幕）不再被遮住。
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 200));
      expect(overlay().opacity, 0);

      // 第一次点击只唤出控制栏，不应顺手切换播放暂停。
      await tester.tap(find.byType(VideoPlayer));
      await tester.pump(const Duration(milliseconds: 300));
      expect(overlay().opacity, 1);
      expect(fake.playOrPauseCalls, isEmpty);

      // 控制栏已展开时，再点画面才切换播放暂停。
      await tester.tap(find.byType(VideoPlayer));
      await tester.pump(const Duration(milliseconds: 300));
      expect(fake.playOrPauseCalls, hasLength(1));
    });

    testWidgets(
      'dragging the portrait progress bar keeps the overlay visible',
      (tester) async {
        final fake = FakePlatformPlayer();
        final controller = MediaPlaybackController(fake);
        final bloc = VideoBloc(repository: _ReadyStreamRepository());
        addTearDown(controller.dispose);
        addTearDown(bloc.close);

        await pumpSized(
          tester,
          bloc: bloc,
          controller: controller,
          size: const Size(390, 720),
        );

        fake.emitVideoParams(const VideoParams(dw: 1080, dh: 1920));
        await tester.pump();
        await tester.pump();

        AnimatedOpacity overlay() => tester.widget<AnimatedOpacity>(
          find
              .ancestor(
                of: find.byTooltip('Fullscreen'),
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        );

        final gesture = await tester.startGesture(
          tester.getCenter(find.byType(Slider)),
        );
        await tester.pump();
        // 拖动超过自动收起时长，控制栏仍然可见。
        await tester.pump(const Duration(seconds: 3));
        expect(overlay().opacity, 1);

        await gesture.up();
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(milliseconds: 200));
        expect(overlay().opacity, 0);
      },
    );

    testWidgets('a square player grows the box when the controls are taller', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      // 高度无界、视口很矮：画面按 0.6 视口高度封顶后比控制栏还矮。
      await pumpSized(
        tester,
        bloc: bloc,
        controller: controller,
        size: const Size(400, 200),
        boundedHeight: false,
      );

      fake.emitVideoParams(const VideoParams(dw: 1080, dh: 1080));
      await tester.pump();
      await tester.pump();

      final videoRect = tester.getRect(find.byType(AspectRatio));
      final playerRect = tester.getRect(find.byType(VideoPlayer));
      final secondaryRect = tester.getRect(
        find
            .ancestor(
              of: find.byTooltip('Fullscreen'),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(videoRect.height, closeTo(200 * 0.6, 1));
      // 盒子随控制栏长高，控制栏完整落在播放器内，不被 ClipRect 裁掉。
      expect(playerRect.height, greaterThan(videoRect.height));
      expect(secondaryRect.bottom, closeTo(playerRect.bottom, 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('rotation metadata turns a landscape-encoded portrait clip', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSized(
        tester,
        bloc: bloc,
        controller: controller,
        size: const Size(980, 390),
      );

      // 竖拍视频常以横向尺寸编码 + rotate 元数据到达。
      fake.emitVideoParams(const VideoParams(dw: 1920, dh: 1080, rotate: 90));
      await tester.pump();
      await tester.pump();

      expect(surfaceAspectRatio(tester), closeTo(1080 / 1920, 0.01));
    });

    testWidgets('landscape video keeps the wide shape', (tester) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSized(
        tester,
        bloc: bloc,
        controller: controller,
        size: const Size(980, 390),
      );

      fake.emitVideoParams(const VideoParams(dw: 1920, dh: 1080));
      await tester.pump();

      expect(surfaceAspectRatio(tester), closeTo(1920 / 1080, 0.01));
      final rect = tester.getRect(find.byType(AspectRatio));
      expect(rect.width, greaterThan(rect.height));
    });

    testWidgets('controls share the picture width when height caps the video', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      // 宽而矮的播放器：16:9 画面按高度收缩，左右留出空白。
      await pumpSized(
        tester,
        bloc: bloc,
        controller: controller,
        size: const Size(1280, 420),
      );
      fake.emitVideoParams(const VideoParams(dw: 1920, dh: 1080));
      await tester.pump();

      final videoRect = tester.getRect(find.byType(AspectRatio));
      // 控制栏外层容器（进度条 Row 的最近 Container 祖先）与画面同宽同起点，
      // 这样进度条与时间码不会铺到画面外的留边上。
      final controlsRect = tester.getRect(
        find
            .ancestor(of: find.byType(Slider), matching: find.byType(Container))
            .first,
      );
      expect(videoRect.width, lessThan(1280));
      expect(videoRect.left, greaterThan(0));
      expect(controlsRect.width, closeTo(videoRect.width, 0.5));
      expect(controlsRect.left, closeTo(videoRect.left, 0.5));
    });

    testWidgets('transport and secondary rows share the picture width', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      // 队列侧栏展开时页面只给播放器约 960 宽：16:9 画面按高度收缩并居中，
      // 两行按钮必须跟着画面走，而不是左对齐到页面（#893）。
      await pumpSized(
        tester,
        bloc: bloc,
        controller: controller,
        size: const Size(1280, 420),
      );
      fake.emitVideoParams(const VideoParams(dw: 1920, dh: 1080));
      await tester.pump();
      await tester.pump();

      final videoRect = tester.getRect(find.byType(AspectRatio));
      Rect rowRect(String tooltip) => tester.getRect(
        find
            .ancestor(
              of: find.byTooltip(tooltip),
              matching: find.byType(Container),
            )
            .first,
      );

      final transportRect = transportRowRect(tester);
      final secondaryRect = rowRect('Fullscreen');
      for (final row in [transportRect, secondaryRect]) {
        expect(row.width, closeTo(videoRect.width, 0.5));
        expect(row.left, closeTo(videoRect.left, 0.5));
      }
    });

    testWidgets('a square video is capped by the viewport height too', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      // 高度无界的页面里，正方形视频按宽度撑出的高度同样会顶掉下方内容。
      await pumpSized(
        tester,
        bloc: bloc,
        controller: controller,
        size: const Size(980, 720),
        boundedHeight: false,
      );

      fake.emitVideoParams(const VideoParams(dw: 1080, dh: 1080));
      await tester.pump();
      await tester.pump();

      final rect = tester.getRect(find.byType(AspectRatio));
      expect(rect.width / rect.height, closeTo(1, 0.01));
      expect(rect.height, lessThanOrEqualTo(720 * 0.6 + 0.5));
    });

    testWidgets('the surface is not rebuilt when the shape arrives', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSized(
        tester,
        bloc: bloc,
        controller: controller,
        size: const Size(980, 720),
        boundedHeight: false,
      );
      final before = tester.element(find.byType(AspectRatio));

      // 用仍是横屏的比例：竖屏会切到浮层控制栏布局，那是另一条结构分支。
      fake.emitVideoParams(const VideoParams(dw: 1440, dh: 1080));
      // 尺寸经异步流送到布局，第一帧只投递事件，第二帧才排版。
      await tester.pump();
      await tester.pump();

      // 尺寸到达时只改尺寸，不换布局结构：换结构会重建画面并重新打开媒体。
      expect(surfaceAspectRatio(tester), closeTo(1440 / 1080, 0.01));
      expect(tester.element(find.byType(AspectRatio)), same(before));
    });

    testWidgets('entering the portrait layout keeps the playback session', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSized(
        tester,
        bloc: bloc,
        controller: controller,
        size: const Size(980, 720),
        boundedHeight: false,
      );
      final opensBefore = fake.openCalls.length;

      // 竖屏会切到浮层控制栏布局，外层结构可以换；播放会话不能因此重开。
      fake.emitVideoParams(const VideoParams(dw: 1080, dh: 1920));
      // 尺寸经异步流送到布局，第一帧只投递事件，第二帧才排版。
      await tester.pump();
      await tester.pump();

      expect(surfaceAspectRatio(tester), closeTo(1080 / 1920, 0.01));
      expect(fake.openCalls, hasLength(opensBefore));
    });

    testWidgets('explicit aspectRatio wins over the video size', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: BlocProvider<VideoBloc>.value(
              value: bloc,
              child: SizedBox(
                width: 400,
                height: 400,
                child: VideoPlayer(
                  controller: controller,
                  aspectRatio: 1,
                  surfaceBuilder: (_) =>
                      const ColoredBox(color: Color(0xFF000000)),
                ),
              ),
            ),
          ),
        ),
      );
      bloc.add(const LoadMediaStream('BV123'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump();

      fake.emitVideoParams(const VideoParams(dw: 1080, dh: 1920));
      await tester.pump();

      expect(surfaceAspectRatio(tester), closeTo(1, 0.01));
    });
  });

  group('fullscreen layout', () {
    /// 把播放器放进固定尺寸的盒子，便于断言铺满与 16:9 内嵌的差别。
    Future<void> pumpSurface(
      WidgetTester tester, {
      required VideoBloc bloc,
      required MediaPlaybackController controller,
      required bool fullscreen,
      Size size = const Size(400, 400),
      VoidCallback? onToggleFullscreen,
      VoidCallback? onMinimize,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: BlocProvider<VideoBloc>.value(
              value: bloc,
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: VideoPlayer(
                  controller: controller,
                  fullscreen: fullscreen,
                  onToggleFullscreen: onToggleFullscreen,
                  onMinimize: onMinimize,
                  // 原生 Video 会让 widget 测试挂住，换成纯 Flutter 画面。
                  surfaceBuilder: (_) =>
                      const ColoredBox(color: Color(0xFF000000)),
                ),
              ),
            ),
          ),
        ),
      );
      // bloc 构造不自动加载，与既有用例一致地显式派发解析事件。
      bloc.add(const LoadMediaStream('BV123'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump();
    }

    testWidgets('fills the whole box instead of a 16:9 area', (tester) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSurface(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: true,
      );

      // 全屏铺满：400x400 全给画面，不再是 400x225 的 16:9 内嵌。
      expect(tester.getSize(find.byType(VideoPlayer)), const Size(400, 400));
      expect(find.byType(AspectRatio), findsNothing);
    });

    testWidgets('the fullscreen bar opens the danmaku settings sheet', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);
      await pumpSurface(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: true,
        // 全屏是横屏场景：沿用这个用例原本的 800×450 视口，不要为了别的
        // 断言顺手换成竖屏尺寸。
        size: const Size(800, 450),
      );

      // 全屏控制条要能露出弹幕设置，且点开后画面仍是全屏（模态面板不换路由）。
      expect(
        find.byKey(const ValueKey('fullscreenControlBar')),
        findsOneWidget,
      );
      await tester.tap(find.byType(PlayerGestureLayer));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byTooltip('Danmaku settings'));
      await tester.pumpAndSettle();

      expect(find.byType(DanmakuSettingsSheet), findsOneWidget);
      expect(
        find.byKey(const ValueKey('fullscreenControlBar')),
        findsOneWidget,
      );

      // 关闭面板后回到全屏播放，播放状态不丢。
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(DanmakuSettingsSheet), findsNothing);
      expect(
        find.byKey(const ValueKey('fullscreenControlBar')),
        findsOneWidget,
      );
      expect(fake.pauseCalls, isEmpty);
    });

    testWidgets('embedded mode keeps the 16:9 area', (tester) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSurface(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: false,
      );

      // 画面本体受 AspectRatio 约束：宽 400 -> 16:9 高 225，盒内上下留白。
      expect(tester.getSize(find.byType(AspectRatio)), const Size(400, 225));
    });

    testWidgets('embedded controls stay below the video area', (tester) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSurface(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: false,
      );

      final videoRect = tester.getRect(find.byType(AspectRatio));
      final controlsRect = tester.getRect(find.byTooltip('Fullscreen'));
      expect(controlsRect.top, greaterThanOrEqualTo(videoRect.bottom));
    });

    testWidgets('fullscreen shows the progress bar and time codes', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSurface(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: true,
      );

      // 控制层默认收起：仍在树中保留语义，但视觉透明（#1173）。
      // 单击画面唤出后应看到进度条与两端时间码（#890）。
      expect(
        tester
            .widget<Opacity>(
              find
                  .ancestor(
                    of: find.byType(Slider),
                    matching: find.byType(Opacity),
                  )
                  .first,
            )
            .opacity,
        0,
      );
      await tester.tap(find.byType(PlayerGestureLayer));
      // onTap 与 onDoubleTap 共存时，首次单击要等双击判定窗结束才回调。
      await tester.pump(const Duration(milliseconds: 400));

      expect(
        tester
            .widget<Opacity>(
              find
                  .ancestor(
                    of: find.byType(Slider),
                    matching: find.byType(Opacity),
                  )
                  .first,
            )
            .opacity,
        1,
      );
      expect(find.text('0:00'), findsNWidgets(2));
    });

    testWidgets('shows the categorized error with retry action', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSurface(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: false,
      );

      fake.injectPlaybackError('decoder rejected codec');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      expect(find.textContaining('Decoder error'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Skip'), findsNothing);

      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('Decoder error'), findsNothing);
    });

    testWidgets('shows the automatic retry attempt count while retrying', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSurface(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: false,
      );

      fake.injectPlaybackError('network timeout');
      await tester.pump();
      await tester.pump();

      expect(controller.state.isRetrying, isTrue);
      expect(find.textContaining('Retrying... (1/3)'), findsOneWidget);

      // 推进到自动重试触发：重开会投喂 playing，状态清空并取消计时器，
      // 测试结束时不会残留待触发的 Timer。
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 10));
    });

    testWidgets('shows actionable guidance instead of a bare retry', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSurface(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: false,
      );

      fake.injectPlaybackError('decoder rejected codec');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      // 解码失败重开同一地址不会成功，提示换一个视频而不是「再试一次」。
      expect(find.textContaining('Decoder error'), findsOneWidget);
      expect(
        find.text("This video can't be played here. Try another one."),
        findsOneWidget,
      );
      expect(find.textContaining('Failed to load video'), findsNothing);
      // 手动重试仍然可用。
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('offers skip when a later queue item is available', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSurface(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: false,
      );
      await controller.openQueue([
        MediaStream(videoUrl: 'https://example.com/1.m4s'),
        MediaStream(videoUrl: 'https://example.com/2.m4s'),
      ]);
      await tester.pump();

      fake.injectPlaybackError('decoder rejected codec');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      expect(find.text('Skip'), findsOneWidget);

      await tester.tap(find.text('Skip'));
      await tester.pump();
      expect(fake.nextCalls, hasLength(1));
    });

    testWidgets('hides the overlay controls until the surface is tapped', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSurface(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: true,
      );

      expect(find.byTooltip('Fullscreen'), findsNothing);

      // 单击画面唤出控制层（含退出全屏按钮）。
      await tester.tap(find.byType(PlayerGestureLayer));
      // onTap 与 onDoubleTap 共存时，首次单击要等双击判定窗结束才回调。
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byTooltip('Exit fullscreen'), findsOneWidget);
    });

    testWidgets('toggling fullscreen keeps the open media and its state', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      final fullscreen = ValueNotifier(false);
      addTearDown(controller.dispose);
      addTearDown(bloc.close);
      addTearDown(fullscreen.dispose);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: BlocProvider<VideoBloc>.value(
              value: bloc,
              child: ValueListenableBuilder<bool>(
                valueListenable: fullscreen,
                builder: (context, isFullscreen, _) => SizedBox(
                  width: 400,
                  height: 400,
                  child: VideoPlayer(
                    controller: controller,
                    fullscreen: isFullscreen,
                    surfaceBuilder: (_) =>
                        const ColoredBox(color: Color(0xFF000000)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      bloc.add(const LoadMediaStream('BV123'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump();

      final opensBefore = fake.openCalls.length;
      expect(opensBefore, 1);

      fullscreen.value = true;
      await tester.pump();
      expect(fake.openCalls, hasLength(opensBefore));

      fullscreen.value = false;
      await tester.pump();
      expect(fake.openCalls, hasLength(opensBefore));
    });

    testWidgets('restores the controls when leaving fullscreen', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSurface(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: false,
      );
      expect(find.byTooltip('Fullscreen'), findsOneWidget);

      // 同一位置重建为全屏：控制层收起；再重建回内嵌：控制层常显。
      await pumpSurface(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: true,
      );
      expect(find.byTooltip('Exit fullscreen'), findsOneWidget);
      expect(
        tester
            .widget<Opacity>(
              find
                  .ancestor(
                    of: find.byTooltip('Exit fullscreen'),
                    matching: find.byType(Opacity),
                  )
                  .first,
            )
            .opacity,
        0,
      );

      await pumpSurface(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: false,
      );
      expect(find.byTooltip('Fullscreen'), findsOneWidget);
    });

    testWidgets('the minimize button only exists in fullscreen', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);
      var minimized = false;

      await pumpSurface(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: false,
        onMinimize: () => minimized = true,
      );
      expect(find.byIcon(AppIcons.pictureInPicture), findsNothing);

      await pumpSurface(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: true,
        onMinimize: () => minimized = true,
      );
      await tester.tap(find.byType(PlayerGestureLayer));
      // onTap 与 onDoubleTap 共存时，首次单击要等双击判定窗结束才回调。
      await tester.pump(const Duration(milliseconds: 400));

      await tester.tap(find.byIcon(AppIcons.pictureInPicture));
      await tester.pump(const Duration(milliseconds: 50));

      expect(minimized, isTrue);
    });

    testWidgets('overlay buttons expose button semantics and a 44dp target', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);
      var fullscreenTaps = 0;
      var minimizeTaps = 0;

      await pumpSurface(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: true,
        onToggleFullscreen: () => fullscreenTaps++,
        onMinimize: () => minimizeTaps++,
      );
      await tester.tap(find.byType(PlayerGestureLayer));
      await tester.pump(const Duration(milliseconds: 400));

      for (final tooltip in ['Exit fullscreen', 'Minimize']) {
        // Tooltip 只写 tooltip 属性，button 角色与 tap 动作必须来自
        // Semantics 节点本身；按语义标签定位，才能拿到那个节点。
        final node = tester.getSemantics(find.bySemanticsLabel(tooltip));
        final data = node.getSemanticsData();
        final flags = data.flagsCollection;
        expect(flags.isButton, isTrue, reason: tooltip);
        expect(flags.isEnabled, isNot(Tristate.none), reason: tooltip);
        expect(flags.isEnabled, Tristate.isTrue, reason: tooltip);
        expect(data.hasAction(SemanticsAction.tap), isTrue, reason: tooltip);

        // 视觉 30x30，命中区不小于 44x44（WCAG 2.5.5）。
        final size = tester.getSize(find.byTooltip(tooltip));
        expect(size.width, greaterThanOrEqualTo(44), reason: tooltip);
        expect(size.height, greaterThanOrEqualTo(44), reason: tooltip);
      }

      // 读屏激活走的是语义节点的 tap action，必须真的落到按钮回调上。
      final back = tester.getSemantics(
        find.bySemanticsLabel('Exit fullscreen'),
      );
      back.owner!.performAction(back.id, SemanticsAction.tap);
      await tester.pump();
      expect(fullscreenTaps, 1);
      expect(minimizeTaps, 0);

      final pip = tester.getSemantics(find.bySemanticsLabel('Minimize'));
      pip.owner!.performAction(pip.id, SemanticsAction.tap);
      await tester.pump();
      expect(fullscreenTaps, 1);
      expect(minimizeTaps, 1);
      semantics.dispose();
    });

    testWidgets('a disabled overlay button reports enabled=false', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      // onToggleFullscreen 为 null 时退出全屏按钮不可用。
      await pumpSurface(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: true,
      );
      await tester.tap(find.byType(PlayerGestureLayer));
      await tester.pump(const Duration(milliseconds: 400));

      final data = tester
          .getSemantics(find.bySemanticsLabel('Exit fullscreen'))
          .getSemanticsData();
      final flags = data.flagsCollection;
      expect(flags.isEnabled, isNot(Tristate.none));
      expect(flags.isEnabled, Tristate.isFalse);
      expect(data.hasAction(SemanticsAction.tap), isFalse);
      semantics.dispose();
    });
  });

  group('position ticks', () {
    testWidgets('do not rebuild the video surface or the transport bar', (
      tester,
    ) async {
      // Given a player whose surface counts how often it is built.
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      var surfaceBuilds = 0;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: BlocProvider<VideoBloc>.value(
              value: bloc,
              child: VideoPlayer(
                controller: controller,
                surfaceBuilder: (_) {
                  surfaceBuilds++;
                  return const ColoredBox(color: Color(0xFF000000));
                },
              ),
            ),
          ),
        ),
      );
      bloc.add(const LoadMediaStream('BV123'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump();

      final surfaceBuildsBefore = surfaceBuilds;
      final playPauseIcon = tester.widget<Icon>(
        find.descendant(of: playPauseButton(), matching: find.byType(Icon)),
      );

      // When only the playback position moves.
      fake.emitPosition(const Duration(seconds: 5));
      await tester.pump();

      // Then neither the surface nor the transport bar was rebuilt: the
      // position is not part of what either of them renders.
      expect(surfaceBuilds, surfaceBuildsBefore);
      expect(
        identical(
          tester.widget<Icon>(
            find.descendant(of: playPauseButton(), matching: find.byType(Icon)),
          ),
          playPauseIcon,
        ),
        isTrue,
      );

      // And a field the surface does render still rebuilds it.
      fake.injectPlaybackError('decoder rejected codec');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      expect(surfaceBuilds, greaterThan(surfaceBuildsBefore));
    });
  });

  group('surface accessibility (#1173)', () {
    Future<void> pumpSurfaceWithAccessibility(
      WidgetTester tester, {
      required VideoBloc bloc,
      required MediaPlaybackController controller,
      required bool fullscreen,
      Size size = const Size(1280, 720),
      bool accessibleNavigation = false,
      VoidCallback? onToggleFullscreen,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(accessibleNavigation: accessibleNavigation),
              child: Scaffold(
                body: BlocProvider<VideoBloc>.value(
                  value: bloc,
                  child: SizedBox(
                    width: size.width,
                    height: size.height,
                    child: VideoPlayer(
                      controller: controller,
                      fullscreen: fullscreen,
                      onToggleFullscreen: onToggleFullscreen,
                      // 原生 Video 会让 widget 测试挂住，换成纯 Flutter 画面。
                      surfaceBuilder: (_) =>
                          const ColoredBox(color: Color(0xFF000000)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      bloc.add(const LoadMediaStream('BV123'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump();
    }

    double fullscreenControlsOpacity(WidgetTester tester) => tester
        .widget<Opacity>(
          find
              .ancestor(
                of: find.byTooltip('Exit fullscreen'),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;

    double portraitControlsOpacity(WidgetTester tester) => tester
        .widget<AnimatedOpacity>(
          find
              .ancestor(
                of: find.byTooltip('Fullscreen'),
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        )
        .opacity;

    /// 隐藏的控制栏不能留在 Tab 序列里：透明不等于可以用键盘聚焦。
    bool controlsExcludedFromFocus(WidgetTester tester, Finder control) =>
        tester
            .widget<ExcludeFocus>(
              find
                  .ancestor(of: control, matching: find.byType(ExcludeFocus))
                  .first,
            )
            .excluding;

    testWidgets(
      'the fullscreen surface is a named button that toggles the controls',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final fake = FakePlatformPlayer();
        final controller = MediaPlaybackController(fake);
        final bloc = VideoBloc(repository: _ReadyStreamRepository());
        addTearDown(controller.dispose);
        addTearDown(bloc.close);

        await pumpSurfaceWithAccessibility(
          tester,
          bloc: bloc,
          controller: controller,
          fullscreen: true,
        );

        final surface = find.bySemanticsLabel('Show or hide player controls');
        expect(surface, findsOneWidget);
        final data = tester.getSemantics(surface).getSemanticsData();
        expect(data.flagsCollection.isButton, isTrue);
        expect(data.hasAction(SemanticsAction.tap), isTrue);

        // 收起状态下语义入口仍可唤出控制栏，而不只是节点存在。
        expect(fullscreenControlsOpacity(tester), 0);
        tester.semantics.tap(
          find.semantics.byLabel('Show or hide player controls'),
        );
        await tester.pump(const Duration(milliseconds: 400));
        expect(fullscreenControlsOpacity(tester), 1);

        semantics.dispose();
      },
    );

    testWidgets(
      'activating the fullscreen surface keeps controls visible under accessible navigation',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final fake = FakePlatformPlayer();
        final controller = MediaPlaybackController(fake);
        final bloc = VideoBloc(repository: _ReadyStreamRepository());
        var fullscreenToggles = 0;
        addTearDown(controller.dispose);
        addTearDown(bloc.close);

        await pumpSurfaceWithAccessibility(
          tester,
          bloc: bloc,
          controller: controller,
          fullscreen: true,
          accessibleNavigation: true,
          onToggleFullscreen: () => fullscreenToggles++,
        );
        expect(fullscreenControlsOpacity(tester), 1);

        // 自动收起已停用，画面入口不能把控制栏藏掉。
        tester.semantics.tap(
          find.semantics.byLabel('Show or hide player controls'),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(fullscreenControlsOpacity(tester), 1);

        // 控制栏仍可操作。
        tester.semantics.tap(find.semantics.byLabel('Exit fullscreen'));
        await tester.pump();
        expect(fullscreenToggles, 1);

        semantics.dispose();
      },
    );

    testWidgets(
      'hidden fullscreen controls are transparent and do not take taps',
      (tester) async {
        final fake = FakePlatformPlayer();
        final controller = MediaPlaybackController(fake);
        final bloc = VideoBloc(repository: _ReadyStreamRepository());
        var fullscreenToggles = 0;
        addTearDown(controller.dispose);
        addTearDown(bloc.close);

        await pumpSurfaceWithAccessibility(
          tester,
          bloc: bloc,
          controller: controller,
          fullscreen: true,
          onToggleFullscreen: () => fullscreenToggles++,
        );

        // 控制栏仍在树中，但视觉透明、命中测试被忽略。
        final exit = find.byTooltip('Exit fullscreen');
        expect(exit, findsOneWidget);
        expect(fullscreenControlsOpacity(tester), 0);
        expect(controlsExcludedFromFocus(tester, exit), isTrue);

        // 点在隐藏的退出全屏按钮上：穿透到画面，只唤出控制栏。
        await tester.tap(exit, warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 400));
        expect(fullscreenToggles, 0);
        expect(fullscreenControlsOpacity(tester), 1);
        expect(controlsExcludedFromFocus(tester, exit), isFalse);

        // 4 秒后再次透明，单击画面可以恢复。
        await tester.pump(const Duration(seconds: 4));
        await tester.pump(const Duration(milliseconds: 400));
        expect(fullscreenControlsOpacity(tester), 0);
        expect(controlsExcludedFromFocus(tester, exit), isTrue);
        await tester.tap(find.byType(PlayerGestureLayer));
        await tester.pump(const Duration(milliseconds: 400));
        expect(fullscreenControlsOpacity(tester), 1);
      },
    );

    testWidgets(
      'accessible navigation keeps fullscreen controls visible and operable',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final fake = FakePlatformPlayer();
        final controller = MediaPlaybackController(fake);
        final bloc = VideoBloc(repository: _ReadyStreamRepository());
        var fullscreenToggles = 0;
        addTearDown(controller.dispose);
        addTearDown(bloc.close);

        await pumpSurfaceWithAccessibility(
          tester,
          bloc: bloc,
          controller: controller,
          fullscreen: true,
          accessibleNavigation: true,
          onToggleFullscreen: () => fullscreenToggles++,
        );
        fake.emitDuration(const Duration(minutes: 2));
        await tester.pump();

        // 自动收起的延时过去后，控制栏仍然可见。
        await tester.pump(const Duration(seconds: 4));
        await tester.pump(const Duration(milliseconds: 400));
        expect(fullscreenControlsOpacity(tester), 1);

        // 浮层按钮的语义 tap 真的触发了回调。
        expect(find.bySemanticsLabel('Exit fullscreen'), findsOneWidget);
        tester.semantics.tap(find.semantics.byLabel('Exit fullscreen'));
        await tester.pump();
        expect(fullscreenToggles, 1);

        // 进度条可用的语义 adjust 同样驱动 seek。
        tester.semantics.increase(find.semantics.byLabel('Progress'));
        await tester.pump();
        expect(fake.seekCalls, isNotEmpty);

        semantics.dispose();
      },
    );

    testWidgets(
      'hidden portrait controls pass taps through without a misleading surface name',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final fake = FakePlatformPlayer();
        final controller = MediaPlaybackController(fake);
        final bloc = VideoBloc(repository: _ReadyStreamRepository());
        addTearDown(controller.dispose);
        addTearDown(bloc.close);

        await pumpSurfaceWithAccessibility(
          tester,
          bloc: bloc,
          controller: controller,
          fullscreen: false,
          size: const Size(360, 800),
        );
        fake.emitVideoParams(const VideoParams(dw: 1080, dh: 1920));
        await tester.pump();
        await tester.pump();

        // 内嵌单击是播放暂停，不能播报成「显示 / 隐藏控制栏」（WCAG 2.5.3）。
        expect(
          find.bySemanticsLabel('Show or hide player controls'),
          findsNothing,
        );
        // 控制栏自己带名称，读屏仍能操作播放 / 暂停。
        expect(
          find.semantics.byPredicate(
            (node) => node.getSemanticsData().tooltip == 'Pause',
          ),
          findsOneWidget,
        );

        // 3 秒后浮层透明，隐藏的播放按钮不接收点击。
        await tester.pump(const Duration(seconds: 4));
        await tester.pump(const Duration(milliseconds: 400));
        expect(portraitControlsOpacity(tester), 0);
        expect(
          controlsExcludedFromFocus(tester, find.byTooltip('Pause')),
          isTrue,
        );
        // 命中警告是预期结果：点击必须穿透隐藏的控制栏。
        await tester.tap(find.byTooltip('Pause'), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 400));
        expect(fake.pauseCalls, isEmpty);
        expect(portraitControlsOpacity(tester), 1);

        semantics.dispose();
      },
    );

    testWidgets('portrait controls stay visible under accessible navigation', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSurfaceWithAccessibility(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: false,
        size: const Size(360, 800),
        accessibleNavigation: true,
      );
      fake.emitVideoParams(const VideoParams(dw: 1080, dh: 1920));
      await tester.pump();
      await tester.pump();

      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 400));
      expect(portraitControlsOpacity(tester), 1);

      expect(find.byTooltip('Pause'), findsOneWidget);
      tester.semantics.tap(
        find.semantics.byPredicate(
          (node) => node.getSemanticsData().tooltip == 'Pause',
        ),
      );
      await tester.pump();
      expect(fake.pauseCalls, hasLength(1));

      semantics.dispose();
    });

    testWidgets(
      'turning accessible navigation on reveals hidden fullscreen controls',
      (tester) async {
        final fake = FakePlatformPlayer();
        final controller = MediaPlaybackController(fake);
        final bloc = VideoBloc(repository: _ReadyStreamRepository());
        addTearDown(controller.dispose);
        addTearDown(bloc.close);

        await pumpSurfaceWithAccessibility(
          tester,
          bloc: bloc,
          controller: controller,
          fullscreen: true,
        );
        await tester.tap(find.byType(PlayerGestureLayer));
        await tester.pump(const Duration(milliseconds: 400));
        expect(fullscreenControlsOpacity(tester), 1);

        await tester.pump(const Duration(seconds: 4));
        await tester.pump(const Duration(milliseconds: 400));
        expect(fullscreenControlsOpacity(tester), 0);

        // 动态开启无障碍导航：控制栏重新出现且不再自动收起。
        await pumpSurfaceWithAccessibility(
          tester,
          bloc: bloc,
          controller: controller,
          fullscreen: true,
          accessibleNavigation: true,
        );
        expect(fullscreenControlsOpacity(tester), 1);
        await tester.pump(const Duration(seconds: 4));
        await tester.pump(const Duration(milliseconds: 400));
        expect(fullscreenControlsOpacity(tester), 1);

        // 组件销毁时不应留下仍在计时的自动收起定时器。
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets('turning accessible navigation off resumes auto hide', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: _ReadyStreamRepository());
      addTearDown(controller.dispose);
      addTearDown(bloc.close);

      await pumpSurfaceWithAccessibility(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: true,
        accessibleNavigation: true,
      );
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 400));
      expect(fullscreenControlsOpacity(tester), 1);

      await pumpSurfaceWithAccessibility(
        tester,
        bloc: bloc,
        controller: controller,
        fullscreen: true,
      );
      expect(fullscreenControlsOpacity(tester), 1);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 400));
      expect(fullscreenControlsOpacity(tester), 0);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
      'entering fullscreen keeps controls visible under accessible navigation',
      (tester) async {
        final fake = FakePlatformPlayer();
        final controller = MediaPlaybackController(fake);
        final bloc = VideoBloc(repository: _ReadyStreamRepository());
        addTearDown(controller.dispose);
        addTearDown(bloc.close);

        await pumpSurfaceWithAccessibility(
          tester,
          bloc: bloc,
          controller: controller,
          fullscreen: false,
          accessibleNavigation: true,
        );

        await pumpSurfaceWithAccessibility(
          tester,
          bloc: bloc,
          controller: controller,
          fullscreen: true,
          accessibleNavigation: true,
        );
        // 进全屏会先收起控制层；读屏开启时不能停在收起状态。
        expect(fullscreenControlsOpacity(tester), 1);
        await tester.pump(const Duration(seconds: 4));
        await tester.pump(const Duration(milliseconds: 400));
        expect(fullscreenControlsOpacity(tester), 1);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });

  group('embedded player visual state (#1318)', () {
    /// 起一个控制器 + bloc 的组合，并把两者的释放登记到测试结束。
    ({
      FakePlatformPlayer fake,
      MediaPlaybackController controller,
      VideoBloc bloc,
    })
    newHarness(VideoDetailRepository repository) {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      final bloc = VideoBloc(repository: repository);
      addTearDown(controller.dispose);
      addTearDown(bloc.close);
      return (fake: fake, controller: controller, bloc: bloc);
    }

    /// 起播一条失败路径要用的流，并打开页面的重试入口。
    Future<void> pumpRetryPlayer(
      WidgetTester tester,
      ({
        FakePlatformPlayer fake,
        MediaPlaybackController controller,
        VideoBloc bloc,
      })
      harness,
    ) async {
      await pumpPlayer(
        tester,
        bloc: harness.bloc,
        controller: harness.controller,
        onRetry: () {},
      );
      harness.bloc.add(const LoadMediaStream('BV123'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
    }

    /// 在固定尺寸的盒子里起播一条 16:9 流，返回画面对应的 finder。
    Future<Finder> pumpBoxedPlayer(WidgetTester tester, Size size) async {
      final harness = newHarness(_ReadyStreamRepository());
      final bloc = harness.bloc;
      final controller = harness.controller;

      await pumpPlayer(
        tester,
        bloc: bloc,
        controller: controller,
        boxSize: size,
      );
      bloc.add(const LoadMediaStream('BV123'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      return find.byType(VideoPlayer);
    }

    testWidgets('the bands beside a height-capped picture use the scrim', (
      tester,
    ) async {
      // 800×200 的盒子里放 16:9 画面：画面按高度收缩后左右留边。两侧底带必须
      // 与画面同色（scrim），否则浅色主题下会在深色画面旁露出两条亮边
      // （#1318 目标五）。
      final player = await pumpBoxedPlayer(tester, const Size(800, 200));
      final video = tester.getRect(
        find.descendant(of: player, matching: find.byType(AspectRatio)).first,
      );
      expect(video.width, lessThan(800));
      expect(video.left, greaterThan(0));
      expect(video.right, lessThan(800));

      // 左右两条底带先于画面本体绘制。比对**精确矩形**：只数「有两条 scrim
      // 实心矩形」抓不到漏画一侧——画面自带的黑边也能凑出两条。底带按画面
      // 矩形算，只铺在画面之外的区域，因此不会和画面黑边叠成第二层边框。
      final playerRect = tester.getRect(player);
      final picture = Rect.fromLTRB(
        video.left - playerRect.left,
        0,
        video.right - playerRect.left,
        video.height,
      );
      // 收集所有 scrim 实心矩形（画面本体也是 scrim），再要求左右两段
      // 各自存在、且都停在画面矩形之外。
      final painted = _collectScrimRects(tester, player);

      bool covers(Rect expected) => painted.any(
        (rect) =>
            (rect.left - expected.left).abs() < 0.5 &&
            (rect.right - expected.right).abs() < 0.5 &&
            (rect.top - expected.top).abs() < 0.5 &&
            (rect.bottom - expected.bottom).abs() < 0.5,
      );
      expect(
        covers(Rect.fromLTRB(0, 0, picture.left, picture.height)),
        isTrue,
        reason: 'left band missing, painted $painted',
      );
      expect(
        covers(
          Rect.fromLTRB(picture.right, 0, playerRect.width, picture.height),
        ),
        isTrue,
        reason: 'right band missing, painted $painted',
      );

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a picture that fills the box paints no side bands', (
      tester,
    ) async {
      // 竖屏盒子里 16:9 画面铺满宽度（控制栏叠在画面上），不留边也就不该画
      // 底带。检查没有任何窄于播放器的贴边 scrim 矩形：即使只多画一条底带
      // 也会被捕获。
      final player = await pumpBoxedPlayer(tester, const Size(390, 844));
      final playerRect = tester.getRect(player);
      final video = tester.getRect(
        find.descendant(of: player, matching: find.byType(AspectRatio)).first,
      );
      expect(video.width, closeTo(390, 0.5));

      final painted = _collectScrimRects(tester, player);
      final sideBands = painted.where(
        (rect) =>
            rect.width > 0.5 &&
            rect.width < playerRect.width - 0.5 &&
            (rect.left.abs() < 0.5 ||
                (rect.right - playerRect.width).abs() < 0.5),
      );
      expect(
        sideBands,
        isEmpty,
        reason: 'unexpected side band(s) painted: $sideBands',
      );

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a theme change repaints the side bands in the new scrim', (
      tester,
    ) async {
      // 底带颜色只参与绘制：换主题后同一个渲染对象必须按新 token 重绘，
      // 不能停在上一套色板。
      final harness = newHarness(_ReadyStreamRepository());
      final controller = harness.controller;
      final bloc = harness.bloc;

      Future<void> pumpThemedBox(Brightness brightness) async {
        await tester.pumpWidget(
          appShell(
            theme: appThemeData(AppColors(BrandPalette.of(brightness))),
            // 真实页面在 AppScaffold 下取 `$styles`，底座色板才会跟着主题走。
            home: AppScaffold(
              child: Scaffold(
                body: Center(
                  child: SizedBox.fromSize(
                    size: const Size(800, 200),
                    child: BlocProvider<VideoBloc>.value(
                      value: bloc,
                      child: VideoPlayer(
                        controller: controller,
                        surfaceBuilder: (_) => const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 10));
      }

      await pumpThemedBox(Brightness.light);
      bloc.add(const LoadMediaStream('BV123'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      final light = BrandPalette.of(Brightness.light).scrim;
      final dark = BrandPalette.of(Brightness.dark).scrim;
      expect(light, isNot(dark));
      expect(
        tester.renderObject(find.byType(VideoPlayer)),
        paints
          ..rect(color: light)
          ..rect(color: light),
      );

      final before = tester.renderObject(find.byType(VideoPlayer));

      await pumpThemedBox(Brightness.dark);
      final after = tester.renderObject(find.byType(VideoPlayer));
      // 同一棵子树只换了颜色，走的必须是 updateRenderObject 的纯绘制更新路径。
      expect(identical(before, after), isTrue);
      expect(
        after,
        paints
          ..rect(color: dark)
          ..rect(color: dark),
      );

      // 复原全局 `$styles`，别把深色色板留给后续用例。
      await pumpThemedBox(Brightness.light);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the cooldown disables the retry label by alpha, not by hue', (
      tester,
    ) async {
      // 限流冷却期间按钮不可点：文字仍是 onScrim 前景，只降透明度，既能看出
      // 禁用态，又不把强调色压在深色面板上（#1318 目标四）。
      rateLimitNow = () => DateTime(2026, 1, 1);
      addTearDown(resetAllRateLimitCooldowns);
      final harness = newHarness(_RateLimitedStreamRepository());
      await pumpRetryPlayer(tester, harness);

      // 限流失败的重试按钮带倒计时文案，按按钮本身定位。
      final retry = find.byType(TextButton);
      expect(retry, findsOneWidget);
      Text labelOf() => tester.widget<Text>(
        find.descendant(of: retry, matching: find.byType(Text)),
      );

      // 冷却从这次拒绝开始：按钮一出现就是禁用态。
      expect(tester.widget<TextButton>(retry).onPressed, isNull);
      final disabled = labelOf().style!.color!;
      expect(disabled.a, lessThan(1.0));
      expect(disabled.r, $styles.colors.onScrim.r);
      expect(disabled.g, $styles.colors.onScrim.g);
      expect(disabled.b, $styles.colors.onScrim.b);
      // 半透明前景压 scrim：合成后的颜色仍需可辨（非文本门槛 3:1）。
      final composited = Color.alphaBlend(disabled, $styles.colors.scrim);
      expect(
        Contrast.ratio(composited, $styles.colors.scrim),
        greaterThanOrEqualTo(Contrast.aaNonText),
      );

      // 冷却走完即可点，文字恢复不透明——禁用只影响可点状态，不改冷却语义。
      await tester.pump(const Duration(seconds: 61));
      expect(tester.widget<TextButton>(retry).onPressed, isNotNull);
      expect(labelOf().style!.color, $styles.colors.onScrim);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the failure panel retry label reads on the scrim', (
      tester,
    ) async {
      // 错误面板的背景恒为 scrim；重试按钮的文字必须用 onScrim 前景，达到
      // WCAG AA 的文字对比度，而不是压在深色面板上的强调色（#1318 目标四）。
      final harness = newHarness(_ReadyStreamRepository());
      final fake = harness.fake;
      await pumpRetryPlayer(tester, harness);
      // 一次自动重解析之后再失败，页面才把 Retry 交给用户。
      fake.injectPlaybackError('HTTP 403 Forbidden');
      await tester.pump();
      await tester.pump();
      fake.injectPlaybackError('401 Unauthorized');
      await tester.pump();
      await tester.pump();

      final retry = find.text('Retry');
      expect(retry, findsOneWidget);
      final label = tester.widget<Text>(retry).style!;
      expect(label.color, $styles.colors.onScrim);
      final ratio = Contrast.ratio(
        $styles.colors.onScrim,
        $styles.colors.scrim,
      );
      expect(
        ratio,
        greaterThanOrEqualTo(Contrast.aaText),
        reason: 'error panel contrast ${ratio.toStringAsFixed(2)}:1',
      );

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}

/// 收集指定组件绘制的所有 scrim 实心矩形（按颜色分量比较，容忍绘制层浮点末位误差）。
List<Rect> _collectScrimRects(WidgetTester tester, Finder target) {
  final scrim = $styles.colors.scrim;
  final painted = <Rect>[];
  expect(
    tester.renderObject(target),
    paints..everything((method, arguments) {
      if (method == #drawRect) {
        final paint = arguments[1] as Paint;
        final color = paint.color;
        if ((color.a - scrim.a).abs() < 0.001 &&
            (color.r - scrim.r).abs() < 0.001 &&
            (color.g - scrim.g).abs() < 0.001 &&
            (color.b - scrim.b).abs() < 0.001) {
          painted.add(arguments[0] as Rect);
        }
      }
      return true;
    }),
  );
  return painted;
}

/// 返回固定可播地址的仓库：让 bloc 在首次 pump 后就有 stream，便于断言
/// 播放器按队列还是按单条打开。
class _StaticStreamRepository() extends _NoStreamRepository {
  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String id, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) async =>
      Result.success(MediaStream(videoUrl: 'https://example.com/$id.m4s'));
}

/// 记录解流请求的 id，并为每条返回带 `-refreshed` 的新地址。
class _RecordingQueueStreamRepository() implements VideoDetailRepository {
  final streamIds = <String>[];
  final streamCalls = <(String, int?)>[];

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
  }) async {
    streamIds.add(id);
    streamCalls.add((id, pageIndex));
    return Result.success(
      MediaStream(videoUrl: 'https://example.com/$id-refreshed.m4s'),
    );
  }
}

class _NoStreamRepository() implements VideoDetailRepository {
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
  }) async {
    return Completer<Result<MediaStream, Exception>>().future;
  }
}

class _HangingStreamRepository() implements VideoDetailRepository {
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
  }) async {
    return Completer<Result<MediaStream, Exception>>().future;
  }
}

/// 风控/限流的测试替身。
class const _RateLimited() implements RateLimitedFailure;

class _FailingStreamRepository() implements VideoDetailRepository {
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
  }) async => Result.error(Exception('签名过期'));
}

/// 传输控制行的播放开关按钮：单视频没有队列时这一簇只剩它与队列入口，
/// 布局测试用它定位整行（#1219）。
Finder playPauseButton() => find.byWidgetPredicate(
  (widget) =>
      widget is IconButton &&
      const {'Play', 'Pause', 'Replay'}.contains(widget.tooltip),
  description: 'play/pause button',
);

/// 传输行（含底色）的矩形。
Rect transportRowRect(WidgetTester tester) => tester.getRect(
  find.ancestor(of: playPauseButton(), matching: find.byType(Container)).first,
);

/// 地址解析被风控拒绝：播放器应显示限流文案，而不是把它当成 mpv 报文
/// 分类成「未知播放错误」。
class _RateLimitedStreamRepository() extends _NoStreamRepository {
  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String id, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) async => Result.error(const _RateLimited());
}

/// 立即返回可播流：让画面本体（含浮层控制）渲染出来。
class _ReadyStreamRepository() implements VideoDetailRepository {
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
    ),
  );
}

class _FakeVideoController() extends Fake implements VideoController;
