import 'dart:async';

import 'package:app/data/repository/media_history_repository.dart';
import 'package:app/data/repository/video_detail_repository.dart';
import 'package:app/database/app_database.dart';
import 'package:app/database/table/media.dart';
import 'package:app/datastore/media_history_settings.dart';
import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/feature/video/common_widgets/info/action_buttons_section.dart';
import 'package:app/feature/video/common_widgets/info/creator_profile_section.dart';
import 'package:app/feature/video/common_widgets/info/video_header_section.dart';
import 'package:app/feature/video/common_widgets/playback_queue_sheet.dart';
import 'package:app/feature/video/common_widgets/player_gesture_layer.dart';
import 'package:app/feature/video/common_widgets/video_comments_view.dart';
import 'package:app/feature/video/common_widgets/video_info_view.dart';
import 'package:app/feature/video/common_widgets/video_player.dart';
import 'package:app/player/media_playback_controller.dart';
import 'package:app/feature/video/video_queue_request.dart';
import 'package:app/feature/video/video_screen.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/l10n/localization_file/app_localizations_zh.dart';
import 'package:data/data.dart';
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart' as media_kit;
import 'package:model/model.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:app/design/design.dart';

import '../../helpers/localized_app.dart';
import 'fake_platform_player.dart';

/// 设定逻辑视口，并在测试结束时复原。
void setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
}

void main() {
  testWidgets('video detail page exposes a page back button', (tester) async {
    var backPressed = false;

    // 设置测试视口大小，避免内容区在极小约束下溢出。
    // 必须在 pumpWidget 之前设置 tester.view.physicalSize，
    // 否则 MaterialApp 会捕获默认的 320x30 视口尺寸。
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      Provider<MediaSource>.value(
        value: const _TestMediaSource(),
        child: RepositoryProvider<VideoDetailRepository>.value(
          value: const _FailingVideoDetailRepository(),
          child: MaterialApp(
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: VideoScreen(onBackClick: () => backPressed = true),
          ),
        ),
      ),
    );
    await tester.pump();

    // 返回按钮叠在播放器上，不再占一整条 AppBar 的高度。
    expect(find.byType(AppBar), findsNothing);
    expect(find.byIcon(AppIcons.back), findsOneWidget);
    final playerRect = tester.getRect(find.byType(VideoPlayer));
    final backRect = tester.getRect(find.byIcon(AppIcons.back));
    expect(playerRect.contains(backRect.center), isTrue);

    await tester.tap(find.byIcon(AppIcons.back));
    expect(backPressed, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('toggling fullscreen does not reopen the media', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final fake = FakePlatformPlayer();
    final controller = MediaPlaybackController(fake);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      Provider<MediaSource>.value(
        value: const _TestMediaSource(),
        child: RepositoryProvider<VideoDetailRepository>.value(
          value: const _ReadyStreamRepository(),
          child: MaterialApp(
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: VideoScreen(
              playbackController: controller,
              surfaceBuilder: (_) => const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump();

    final opensBefore = fake.openCalls.length;
    expect(opensBefore, 1);
    expect(find.byTooltip('Fullscreen'), findsOneWidget);

    // 全屏把播放器移到另一个父节点：没有 GlobalKey 会被卸载重建并重新 open。
    await tester.tap(find.byTooltip('Fullscreen'));
    await tester.pump();
    expect(fake.openCalls, hasLength(opensBefore));

    // 全屏左上角返回箭头只退出全屏，Tooltip 必须如实说明（#894）。
    // 播放器自己的退出按钮也在树中（收起时透明、不接收点击），
    // 这里只断言可点击的那个返回箭头。
    expect(find.byTooltip('Exit fullscreen').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Back'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  group('fullscreen safe area', () {
    const safePadding = EdgeInsets.only(
      top: 24,
      bottom: 34,
      left: 12,
      right: 12,
    );

    Future<void> pumpFullscreen(
      WidgetTester tester, {
      required Size size,
      double textScale = 1,
    }) async {
      setViewport(tester, size);

      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        Provider<MediaSource>.value(
          value: const _TestMediaSource(),
          child: RepositoryProvider<VideoDetailRepository>.value(
            value: const _ReadyStreamRepository(),
            child: MaterialApp(
              localizationsDelegates: const [
                ...AppLocalizations.localizationsDelegates,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('en'),
              home: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    padding: safePadding,
                    textScaler: TextScaler.linear(textScale),
                  ),
                  child: VideoScreen(
                    playbackController: controller,
                    surfaceBuilder: (_) => const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump();

      await tester.tap(find.byTooltip('Fullscreen'));
      await tester.pump();
      // 进全屏时控制层会先收起；收起状态下点一下画面把它唤回来。
      if (find
          .byKey(const ValueKey('fullscreenControlBar'))
          .evaluate()
          .isEmpty) {
        await tester.tap(find.byType(PlayerGestureLayer));
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    testWidgets('controls stay inside the system safe area', (tester) async {
      await pumpFullscreen(tester, size: const Size(800, 400));

      // 取 48dp 按钮本体而不是图标：图标居中在按钮里，与画面左缘差 12dp。
      final back = tester.getRect(
        find
            .ancestor(
              of: find.byIcon(AppIcons.back),
              matching: find.byType(IconButton),
            )
            .first,
      );
      expect(back.left, greaterThanOrEqualTo(safePadding.left));
      expect(back.top, greaterThanOrEqualTo(safePadding.top));

      final bar = tester.getRect(
        find.byKey(const ValueKey('fullscreenControlBar')),
      );
      expect(bar.top, greaterThanOrEqualTo(safePadding.top));
      expect(bar.right, lessThanOrEqualTo(800 - safePadding.right));
      // 返回按钮在左、控制栏在右，两者不能互相覆盖。
      expect(bar.overlaps(back), isFalse);

      final slider = tester.getRect(find.byType(Slider));
      expect(slider.left, greaterThanOrEqualTo(safePadding.left));
      expect(slider.right, lessThanOrEqualTo(800 - safePadding.right));
      expect(slider.bottom, lessThanOrEqualTo(400 - safePadding.bottom));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets(
      'narrow fullscreen control bar wraps clear of the back button',
      (tester) async {
        await pumpFullscreen(
          tester,
          size: const Size(360, 640),
          textScale: 1.3,
        );

        expect(tester.takeException(), isNull);

        // 取 48dp 按钮本体而不是图标：图标居中在按钮里，与画面左缘差 12dp。
        final back = tester.getRect(
          find
              .ancestor(
                of: find.byIcon(AppIcons.back),
                matching: find.byType(IconButton),
              )
              .first,
        );
        final bar = tester.getRect(
          find.byKey(const ValueKey('fullscreenControlBar')),
        );
        expect(bar.left, greaterThanOrEqualTo(back.right));
        expect(bar.overlaps(back), isFalse);
        expect(bar.right, lessThanOrEqualTo(360 - safePadding.right));
        // 单行放不下时折行，而不是横向溢出到返回按钮上。
        expect(bar.height, greaterThan(60));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });

  group('responsive layout', () {
    /// 按指定视口尺寸 pump 整个页面，并保证测试结束时卸载页面释放播放器。
    Future<void> pumpAt(
      WidgetTester tester,
      Size size, {
      VoidCallback? onBack,
      VideoDetailRepository detailRepository =
          const _FailingVideoDetailRepository(),
      MediaPlaybackController? playbackController,
      Widget Function(MediaPlaybackController controller)? surfaceBuilder,
      double textScale = 1,
      Locale locale = const Locale('zh'),
      String videoId = 'demo_video',
      VideoQueueRequest? queue,
      bool settleQueue = true,
    }) async {
      setViewport(tester, size);

      await tester.pumpWidget(
        Provider<MediaSource>.value(
          value: const _TestMediaSource(),
          child: RepositoryProvider<VideoDetailRepository>.value(
            value: detailRepository,
            child: localizedTestApp(
              locale: locale,
              textScale: textScale,
              home: VideoScreen(
                videoId: videoId,
                queue: queue,
                onBackClick: onBack ?? () {},
                playbackController: playbackController,
                surfaceBuilder: surfaceBuilder,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      if (queue != null && settleQueue) {
        // 队列解析是异步的：让页面把起播条目解析完、预取启动再断言。
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      }
    }

    /// 在指定视口起播一条真实流：折叠 / 换宽时用来数 open 次数。
    Future<void> pumpPlayingAt(
      WidgetTester tester,
      Size size,
      MediaPlaybackController controller,
    ) => pumpAt(
      tester,
      size,
      playbackController: controller,
      detailRepository: const _ReadyStreamRepository(),
      surfaceBuilder: (_) => const SizedBox.expand(),
    );

    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }

    testWidgets('compact width keeps the tabbed layout', (tester) async {
      await pumpAt(tester, const Size(400, 900));

      expect(find.byType(TabBar), findsOneWidget);
      expect(find.byType(PlaybackQueueSheet), findsNothing);
      // 窄屏由 TabBar 标签承担区块标题，不再重复画评论区头部。
      expect(find.byKey(const Key('commentsSectionHeader')), findsNothing);
      expect(find.byIcon(AppIcons.back), findsOneWidget);

      await unmount(tester);
    });

    testWidgets('comments tab label carries no hardcoded sample count', (
      tester,
    ) async {
      await pumpAt(tester, const Size(360, 640));

      // #663：评论区 Tab 曾是写死的「评论区 (1,429)」，与真实评论数无关，
      // 且在 360 宽被截成「评论区 (1,42」。标签不应带任何数字。
      final tabLabels = tester
          .widgetList<Tab>(find.byType(Tab))
          .map((tab) => tab.text)
          .toList();
      expect(tabLabels, contains('评论区'));
      expect(
        tabLabels.every((label) => !(label ?? '').contains(RegExp(r'\d'))),
        isTrue,
        reason: 'tab labels must not embed a sample count: $tabLabels',
      );
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('foldable landscape shows info and comments side by side', (
      tester,
    ) async {
      // 折叠屏展开态横屏：宽度足以双栏，但塞不下 320dp 的队列侧栏。
      await pumpAt(tester, const Size(841, 673));

      expect(find.byType(TabBar), findsNothing);
      expect(find.byType(VideoInfoView), findsOneWidget);
      expect(find.byType(VideoCommentsView), findsOneWidget);
      expect(find.byType(PlaybackQueueSheet), findsNothing);
      // 双栏没有 TabBar，右栏必须有区块头说明这是评论区。
      expect(find.byKey(const Key('commentsSectionHeader')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('foldable portrait puts the player across the top', (
      tester,
    ) async {
      // 折叠屏展开态竖屏 760×800：宽度已够两栏，但高度更大——画面通宽在上，
      // 详情与评论双栏在下（#1318）。改造前画面被挤在 470dp 的左半栏里。
      await pumpAt(tester, const Size(760, 800));

      expect(find.byType(TabBar), findsNothing);
      final player = tester.getRect(find.byType(VideoPlayer));
      final picture = tester.getRect(
        find.descendant(
          of: find.byType(VideoPlayer),
          matching: find.byType(AspectRatio),
        ),
      );
      final info = tester.getRect(find.byType(VideoInfoView));
      final comments = tester.getRect(find.byType(VideoCommentsView));

      // 画面用满内容宽度，16:9 铺开且两侧不留边。
      expect(player.width, closeTo(760, 1));
      expect(player.top, closeTo(0, 1));
      expect(picture.width, closeTo(760, 1));
      // 下方双栏：详情在左、评论在右，两栏都从画面下缘开始。
      expect(info.top, closeTo(player.bottom, 1));
      expect(comments.top, closeTo(player.bottom, 1));
      expect(info.right, closeTo(comments.left, 2));
      expect(comments.bottom, closeTo(800, 1));
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('the master-detail breakpoint needs room for both panes', (
      tester,
    ) async {
      // 左栏最小 380dp + 右栏最小 280dp + 1dp 分隔线 = 661dp。少 1dp 就放不下
      // 两栏的最小宽度，退回标签页；宽度按扣除队列侧栏后的内容宽度计算。
      // 高度取小于宽度，才落在主从双栏而不是竖屏通宽播放器上（#1318）。
      await pumpAt(tester, const Size(660, 600));
      expect(find.byType(TabBar), findsOneWidget);
      await unmount(tester);

      await pumpAt(tester, const Size(661, 600));
      expect(find.byType(TabBar), findsNothing);
      final player = tester.getRect(find.byType(VideoPlayer));
      expect(player.width, closeTo(380, 1));
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('the same width turns into the top-player layout when taller', (
      tester,
    ) async {
      // 宽度不变、高度超过宽度：同一套断点下换成通宽播放器（#1318），
      // 画面从 380dp 的左栏铺满 661dp。
      await pumpAt(tester, const Size(661, 800));

      expect(find.byType(TabBar), findsNothing);
      final player = tester.getRect(find.byType(VideoPlayer));
      final comments = tester.getRect(find.byType(VideoCommentsView));
      expect(player.width, closeTo(661, 1));
      expect(comments.top, closeTo(player.bottom, 1));
      expect(comments.right, closeTo(661, 1));
      expect(comments.height, lessThanOrEqualTo(800 - player.height));
      expect(comments.height, greaterThan(0));
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('the wide side pane never shrinks below 340dp', (tester) async {
      // 839dp 走 38% 分支（约 318.8dp），840dp 起走 36% 分支但下限是 340dp：
      // 跨过断点时右栏只能变宽，不能因为换公式反而缩窄（heydeer review）。
      await pumpAt(tester, const Size(839, 800));
      final narrowSide = tester.getRect(find.byType(VideoCommentsView)).width;
      await unmount(tester);

      await pumpAt(tester, const Size(840, 800));
      final wideSide = tester.getRect(find.byType(VideoCommentsView)).width;
      expect(wideSide, greaterThanOrEqualTo(340));
      expect(wideSide, greaterThanOrEqualTo(narrowSide));
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('folding across the breakpoint keeps the player alive', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);

      await pumpPlayingAt(tester, const Size(660, 800), controller);
      expect(fake.openCalls, hasLength(1));

      // 同一棵树换到双栏宽度：GlobalKey 让播放器被搬移而不是重建，媒体不会
      // 重新 open，播放进度与弹幕开关因此不丢（#1216）。
      tester.view.physicalSize = const Size(760, 800);
      await tester.pump();
      await tester.pump();

      expect(fake.openCalls, hasLength(1));
      expect(find.byType(TabBar), findsNothing);
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('folding into the top-player layout keeps the session', (
      tester,
    ) async {
      // 1024×768 是横屏主从双栏，673×841 是折叠屏竖屏的顶部通宽播放器：布局
      // 分支不同，但播放器由同一个 `_playerKey` 搬移，媒体不能重新 open
      // （#1318 目标二）。
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);

      await pumpPlayingAt(tester, const Size(1024, 768), controller);
      expect(fake.openCalls, hasLength(1));
      expect(find.byType(TabBar), findsNothing);

      for (final size in const [Size(673, 841), Size(1024, 768)]) {
        tester.view.physicalSize = size;
        await tester.pump();
        await tester.pump();

        expect(fake.openCalls, hasLength(1), reason: 'reopened at $size');
        expect(find.byType(TabBar), findsNothing, reason: 'tabbed at $size');
        expect(find.byType(VideoPlayer), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'overflow at $size');
      }

      await unmount(tester);
    });

    testWidgets('master-detail tolerates a doubled text scale', (tester) async {
      await pumpAt(tester, const Size(760, 800), textScale: 2);

      expect(tester.takeException(), isNull);
      expect(find.byType(TabBar), findsNothing);

      await unmount(tester);
    });

    testWidgets('single-column fallback tolerates a doubled text scale', (
      tester,
    ) async {
      // 600–660dp 是主从双栏的左侧退档：三标签仍在，2 倍字号不能把它撑破
      // （#1216 PR 2）。
      await pumpAt(tester, const Size(620, 900), textScale: 2);

      expect(find.byType(TabBar), findsOneWidget);
      // 三标签（详情 / 评论 / 队列）仍在，只是当前只构建选中的那一页。
      expect(tester.widget<TabBar>(find.byType(TabBar)).tabs, hasLength(3));
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('three-pane width tolerates a doubled text scale', (
      tester,
    ) async {
      // ≥1280dp 且确有队列时侧栏常驻：主从双栏 + 侧栏三栏在 2 倍字号下仍不
      // 溢出（#1318 之前只按宽度挂侧栏，与队列无关）。
      final controller = MediaPlaybackController(FakePlatformPlayer());
      addTearDown(controller.dispose);
      await pumpAt(
        tester,
        const Size(1280, 900),
        textScale: 2,
        playbackController: controller,
        detailRepository: const _ReadyQueueRepository(),
        videoId: 'one',
        queue: VideoQueueRequest(videoIds: const ['one', 'two']),
        surfaceBuilder: (_) => const SizedBox.expand(),
      );

      expect(find.byType(TabBar), findsNothing);
      expect(find.byType(PlaybackQueueSheet), findsOneWidget);
      expect(find.byType(VideoCommentsView), findsOneWidget);
      final player = tester.getRect(find.byType(VideoPlayer));
      final queue = tester.getRect(find.byType(PlaybackQueueSheet));
      expect(player.right, lessThanOrEqualTo(queue.left));
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('the creator card stays on one line in the foldable column', (
      tester,
    ) async {
      // 折叠屏展开态左栏约 470dp（≥380dp 下限），创建者卡片的头像 / 昵称与
      // 操作按钮必须同行：换行会把卡片撑到 ~110dp 并顶掉下方内容（#1216
      // PR 2、#1145 的 340dp 阈值）。
      await pumpAt(
        tester,
        const Size(760, 800),
        detailRepository: const _DetailWithCreatorRepository(),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final card = tester.getRect(find.byType(CreatorProfileSection));
      final name = tester.getRect(find.text('Creator'));
      final open = tester.getRect(
        find.byTooltip(
          AppLocalizations.of(
            tester.element(find.byType(CreatorProfileSection)),
          )!.openCreatorProfile,
        ),
      );

      expect(card.height, lessThan(70), reason: 'height=${card.height}');
      expect(open.top, lessThan(name.bottom));
      expect(open.top, closeTo(name.top, 12));

      await unmount(tester);
    });

    testWidgets('the back button keeps a 48dp target with a 36dp disc', (
      tester,
    ) async {
      // 48dp 的实心圆会盖住折叠屏左栏画面左上角一大块；视觉圆底收到 36dp
      // 并对齐触控盒左上角，圆底仍在 insets.xs 处，触控范围按 WCAG 2.5.5
      // 保持 48dp（#1216 PR 2）。
      var backPressed = 0;
      await pumpAt(tester, const Size(760, 800), onBack: () => backPressed++);

      final backButton = find
          .ancestor(
            of: find.byIcon(AppIcons.back),
            matching: find.byType(IconButton),
          )
          .first;
      final button = tester.getRect(backButton);
      final disc = tester.getRect(
        find.descendant(of: backButton, matching: find.byType(Container)).first,
      );
      final video = tester.getRect(
        find.descendant(
          of: find.byType(VideoPlayer),
          matching: find.byType(AspectRatio),
        ),
      );

      expect(button.size, const Size(48, 48));
      expect(disc.size, const Size(36, 36));
      // 圆底贴画面左上角（insets.xs = 8dp），不是居中后内缩 6dp。
      expect(disc.left - video.left, closeTo(8, 0.5));
      expect(disc.top - video.top, closeTo(8, 0.5));
      expect(button.contains(disc.topLeft), isTrue);

      // 触控区覆盖整个 48dp 盒：点在圆底右下角之外（仍在盒内）也要触发返回。
      await tester.tapAt(button.bottomRight - const Offset(4, 4));
      await tester.pump();
      expect(backPressed, 1);

      await unmount(tester);
    });

    testWidgets(
      'dual-pane landscape keeps the action bar and comment header on screen',
      (tester) async {
        await pumpAt(
          tester,
          const Size(841, 673),
          detailRepository: const _DetailWithCreatorRepository(),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        final viewport = tester.getRect(
          find.descendant(
            of: find.byType(VideoInfoView),
            matching: find.byType(ListView),
          ),
        );
        final actions = tester.getRect(find.byType(ActionButtonsSection));
        // #1145：操作栏连同下方文字标签必须在首屏内，不能贴底被裁掉。
        expect(actions.bottom, lessThanOrEqualTo(viewport.bottom));
        expect(find.byKey(const Key('commentsSectionHeader')), findsOneWidget);
        expect(find.text('评论区 128'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await unmount(tester);
      },
    );

    /// 在 1440dp 上带一条真实队列进页面：常驻侧栏与三栏布局都由它驱动。
    Future<MediaPlaybackController> pumpQueuePage(
      WidgetTester tester, {
      VideoDetailRepository detailRepository = const _ReadyQueueRepository(),
      bool withSurface = true,
    }) async {
      final controller = MediaPlaybackController(FakePlatformPlayer());
      addTearDown(controller.dispose);
      await pumpAt(
        tester,
        const Size(1440, 900),
        playbackController: controller,
        detailRepository: detailRepository,
        videoId: 'one',
        queue: VideoQueueRequest(videoIds: const ['one', 'two']),
        surfaceBuilder: withSurface ? (_) => const SizedBox.expand() : null,
      );
      return controller;
    }

    testWidgets('expanded width shows the persistent queue pane with a queue', (
      tester,
    ) async {
      await pumpQueuePage(tester);

      expect(find.byType(TabBar), findsNothing);
      expect(find.byType(VideoInfoView), findsOneWidget);
      expect(find.byType(VideoCommentsView), findsOneWidget);
      expect(find.byType(PlaybackQueueSheet), findsOneWidget);
      // 内嵌侧栏不是模态弹层，不应出现会 pop 掉视频路由的关闭按钮。
      expect(find.byIcon(AppIcons.close), findsNothing);

      await unmount(tester);
    });

    testWidgets('expanded width without a queue leaves no empty pane', (
      tester,
    ) async {
      // 从首页进单条视频：没有播放队列，宽窗口不该白挂一块空侧栏（#1318）。
      // 1280 是侧栏断点本身，1440 是更宽的桌面：两档都要让出宽度。
      for (final size in const [Size(1280, 720), Size(1440, 900)]) {
        await pumpAt(tester, size);

        expect(
          find.byType(PlaybackQueueSheet),
          findsNothing,
          reason: 'empty pane at $size',
        );
        expect(find.byType(VideoCommentsView), findsOneWidget);
        // 侧栏让出的宽度回到内容区：画面与右栏一起铺满整窗。
        final comments = tester.getRect(find.byType(VideoCommentsView));
        expect(
          comments.right,
          closeTo(size.width, 1),
          reason: 'width at $size',
        );
        expect(tester.takeException(), isNull, reason: 'overflow at $size');

        await unmount(tester);
      }
    });

    testWidgets('a queue opened by the playback layer brings the pane back', (
      tester,
    ) async {
      // 空 → 有内容的跃迁：从首页进单条视频时没有队列，侧栏让出宽度；随后
      // 用户把关联视频加进队列，播放层因此接管队列（页面的队列快照没变），
      // 320dp 侧栏必须回来（#1318）。
      final controller = MediaPlaybackController(FakePlatformPlayer());
      addTearDown(controller.dispose);

      await pumpAt(
        tester,
        const Size(1440, 900),
        playbackController: controller,
      );
      expect(find.byType(PlaybackQueueSheet), findsNothing);

      // 追加第 1 条只是单条播放的延伸，播放层还没把队列当作活动队列。
      await controller.addToQueue(
        MediaStream(videoUrl: 'https://example.com/two.m4s', height: 1080),
        videoId: 'two',
      );
      await tester.pump();
      expect(controller.isQueueActive, isFalse);
      expect(find.byType(PlaybackQueueSheet), findsNothing);

      // 第 2 条让队列成为活动队列：`_playbackQueueActive` 由假翻真。
      await controller.addToQueue(
        MediaStream(videoUrl: 'https://example.com/three.m4s', height: 1080),
        videoId: 'three',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(controller.isQueueActive, isTrue);
      expect(find.byType(PlaybackQueueSheet), findsOneWidget);
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('expanded width puts the queue pane beside the player', (
      tester,
    ) async {
      await pumpQueuePage(tester);

      // 队列侧栏与播放器并列，播放器与详情/评论同处左侧内容区：视频不再按
      // 整窗宽度居中后被侧栏盖住。
      final playerRect = tester.getRect(find.byType(VideoPlayer));
      final queueRect = tester.getRect(find.byType(PlaybackQueueSheet));
      expect(playerRect.right, lessThanOrEqualTo(queueRect.left));
      expect(queueRect.width, closeTo(320, 1));
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets(
      'a queue that is still resolving keeps the pane from flashing',
      (tester) async {
        // 队列请求已发出、起播条目还没解析完：侧栏必须留在原位，不能先挂上再
        // 撤下（#1318）。这里用永不返回的 repository 把页面卡在解析中。
        await pumpQueuePage(
          tester,
          detailRepository: _NeverResolvingQueueRepository(),
          withSurface: false,
        );

        expect(find.byType(PlaybackQueueSheet), findsOneWidget);

        await unmount(tester);
      },
    );

    testWidgets('a queue whose entries all failed keeps the pane', (
      tester,
    ) async {
      // 全部条目都解不出可播地址：播放层没有队列，但用户请求过，侧栏要保留
      // 并展示「N 项不可用」，而不是静默收起（#1318）。
      final controller = await pumpQueuePage(
        tester,
        // 默认仓库就是所有条目都解不出可播地址的那个。
        detailRepository: const _FailingVideoDetailRepository(),
        withSurface: false,
      );

      expect(find.byType(PlaybackQueueSheet), findsOneWidget);
      expect(controller.isQueueActive, isFalse);

      await unmount(tester);
    });

    testWidgets('the back button follows the shrunk picture', (tester) async {
      // 800×360：横屏矮视口，播放器被高度上限压住，画面在方块里居中留边。
      // 返回按钮必须贴着自己的画面，而不是飘在远端黑边里（#1144）。
      await pumpAt(tester, const Size(800, 360));

      final player = tester.getRect(find.byType(VideoPlayer));
      final video = tester.getRect(
        find.descendant(
          of: find.byType(VideoPlayer),
          matching: find.byType(AspectRatio),
        ),
      );
      // 取 48dp 按钮本体而不是图标：图标居中在按钮里，与画面左缘差 12dp。
      final back = tester.getRect(
        find
            .ancestor(
              of: find.byIcon(AppIcons.back),
              matching: find.byType(IconButton),
            )
            .first,
      );

      expect(video.width, lessThan(player.width));
      expect(video.left, greaterThan(player.left));
      expect(video.contains(back.center), isTrue);
      expect(back.left - video.left, closeTo(8, 0.5));

      await unmount(tester);
    });

    // #1318 验收视口：手机竖屏 / 手机横屏 / 折叠屏竖屏 / 折叠屏横屏 / 平板两态 /
    // 桌面两档。每种视口在 1x / 1.3x / 2x 字号与中英两套文案下都要不溢出、
    // 返回入口可见可点。
    const viewports = <Size>[
      Size(390, 844),
      Size(844, 390),
      Size(673, 841),
      Size(768, 1024),
      Size(1024, 768),
      Size(1280, 720),
      Size(1440, 900),
    ];

    for (final size in viewports) {
      testWidgets(
        '${size.width.toInt()}x${size.height.toInt()} keeps the player and the '
        'back entry usable at every text scale',
        (tester) async {
          for (final locale in const [Locale('zh'), Locale('en')]) {
            for (final scale in const [1.0, 1.3, 2.0]) {
              final name = '$size x$scale ${locale.languageCode}';
              var backPressed = 0;
              await pumpAt(
                tester,
                size,
                textScale: scale,
                locale: locale,
                detailRepository: const _DetailWithCreatorRepository(),
                onBack: () => backPressed++,
              );
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 50));

              expect(
                tester.takeException(),
                isNull,
                reason: 'overflow at $name',
              );
              final player = tester.getRect(find.byType(VideoPlayer));
              expect(player.height, greaterThan(0), reason: 'player at $name');
              expect(
                player.bottom,
                lessThanOrEqualTo(size.height + 0.5),
                reason: 'player overflows the viewport at $name',
              );

              // 标题与元数据是「横屏矮视口」也要求保住的优先级内容。
              final infoViewport = tester.getRect(
                find.descendant(
                  of: find.byType(VideoInfoView),
                  matching: find.byType(ListView),
                ),
              );
              expect(
                infoViewport.height,
                greaterThan(0),
                reason: 'info at $name',
              );
              final header = tester.getRect(find.byType(VideoHeaderSection));
              expect(
                header.bottom,
                lessThanOrEqualTo(infoViewport.bottom + 0.5),
                reason: 'title pushed out of the info viewport at $name',
              );

              final back = find
                  .ancestor(
                    of: find.byIcon(AppIcons.back),
                    matching: find.byType(IconButton),
                  )
                  .first
                  .hitTestable();
              expect(back, findsOneWidget, reason: 'back entry at $name');
              await tester.tap(back);
              await tester.pump();
              expect(backPressed, 1, reason: 'back tap at $name');

              await unmount(tester);
            }
          }
        },
      );
    }

    testWidgets('a short landscape keeps the title and metadata readable', (
      tester,
    ) async {
      // 800×360：整条详情（标题 + UP 主 + 操作栏）会吃掉一半以上高度，此时按
      // 优先级只保住标题与元数据，画面拿到余下高度（#1318）。改造前的 0.58
      // 比例把信息区压到 151dp，标题以下的作者卡片都被推出首屏。
      await pumpAt(
        tester,
        const Size(800, 360),
        detailRepository: const _DetailWithCreatorRepository(),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final player = tester.getRect(find.byType(VideoPlayer));
      final viewport = tester.getRect(
        find.descendant(
          of: find.byType(VideoInfoView),
          matching: find.byType(ListView),
        ),
      );
      final header = tester.getRect(find.byType(VideoHeaderSection));

      // 标题与元数据必须在首屏内；作者卡片以下由内容区滚动接管。
      expect(header.bottom, lessThanOrEqualTo(viewport.bottom + 0.5));
      expect(find.byType(CreatorProfileSection), findsOneWidget);
      // 画面仍占大头，不会为了塞下整条详情被压成一条。
      expect(player.height, greaterThan(360 * 0.5));
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('an extremely short landscape still shows the picture', (
      tester,
    ) async {
      // 480×220 + 真起播：两行控制栏本身就比 96dp 的「画面下限」高，若把播放器
      // 盒子切到 96dp，画面高度会算出 0，视频直接从屏幕上消失（#1318）。
      final controller = MediaPlaybackController(FakePlatformPlayer());
      addTearDown(controller.dispose);
      await pumpAt(
        tester,
        const Size(480, 220),
        playbackController: controller,
        detailRepository: const _ReadyStreamRepository(),
        surfaceBuilder: (_) => const SizedBox.expand(),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final video = tester.getRect(
        find.descendant(
          of: find.byType(VideoPlayer),
          matching: find.byType(AspectRatio),
        ),
      );
      expect(video.height, greaterThan(0), reason: 'picture collapsed');
      expect(video.width, greaterThan(0), reason: 'picture collapsed');
      // 播放器盒子不能超出视口，标签栏与返回入口仍在屏内。
      expect(
        tester.getRect(find.byType(VideoPlayer)).bottom,
        lessThanOrEqualTo(220 + 0.5),
      );
      expect(tester.getRect(find.byType(TabBar)).bottom, closeTo(220, 0.5));
      expect(tester.takeException(), isNull);

      // 有意的退化：这个高度装不下「看得见的画面 + 一行内容」，画面优先
      // （见 `_maxPlayerHeight`）。下方详情因此退到 0 高、标题不可达；整页
      // 可滚动是另一个工作项（不在 #1318），这里把取舍钉住，避免以后被当成
      // bug 反复改。
      expect(tester.getSize(find.byType(VideoInfoView)).height, 0);

      await unmount(tester);
    });

    testWidgets('an extremely short viewport keeps the tab bar visible', (
      tester,
    ) async {
      // 320×200：预算装不下画面下限，画面退到余下高度，标签栏不能被挤掉，
      // 内容区自己滚动，返回入口仍在屏内（#1318）。
      await pumpAt(
        tester,
        const Size(320, 200),
        detailRepository: const _DetailWithCreatorRepository(),
      );

      expect(tester.takeException(), isNull);
      final tabBar = tester.getRect(find.byType(TabBar));
      expect(tabBar.top, greaterThanOrEqualTo(0));
      expect(tabBar.bottom, lessThanOrEqualTo(200 + 0.5));
      final back = find
          .ancestor(
            of: find.byIcon(AppIcons.back),
            matching: find.byType(IconButton),
          )
          .first;
      final backRect = tester.getRect(back);
      expect(backRect.top, greaterThanOrEqualTo(0));
      expect(backRect.left, greaterThanOrEqualTo(0));

      await unmount(tester);
    });

    testWidgets(
      'a viewport shorter than the tab bar degrades without overflowing',
      (tester) async {
        // 320×32：可用高度连标签栏都装不下，退化为可滚动区域而不触发
        // RenderFlex 溢出（#1318）。
        await pumpAt(
          tester,
          const Size(320, 32),
          detailRepository: const _DetailWithCreatorRepository(),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(SingleChildScrollView), findsWidgets);
        expect(find.byType(TabBar), findsOneWidget);

        await unmount(tester);
      },
    );

    testWidgets('landscape and desktop stay master-detail', (tester) async {
      // 横屏 / 桌面宽屏不因为高度判断改成上下分区：画面仍在左、评论通高在右。
      await pumpAt(tester, const Size(1024, 768));

      final player = tester.getRect(find.byType(VideoPlayer));
      final comments = tester.getRect(find.byType(VideoCommentsView));
      expect(comments.top, closeTo(0, 1));
      expect(comments.bottom, closeTo(768, 1));
      expect(player.right, lessThanOrEqualTo(comments.left));
      expect(find.byType(TabBar), findsNothing);
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('short landscape caps the player instead of overflowing', (
      tester,
    ) async {
      await pumpAt(tester, const Size(800, 360));

      expect(find.byType(VideoInfoView), findsOneWidget);
      expect(tester.getSize(find.byType(VideoInfoView)).height, greaterThan(0));
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });
  });

  group('resume from watch history', () {
    late AppDatabase db;
    late PreferencesDataSource preferences;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      preferences = PreferencesDataSource(
        sharedPreferences: SharedPreferencesAsync(),
      );
    });

    tearDown(() async {
      preferences.dispose();
      await db.close();
    });

    /// 记录一条历史进度，模拟用户上次看到 [seconds] 秒。
    Future<void> saveHistoryProgress(
      String videoId,
      int seconds, {
      String sourceId = 'test',
    }) async {
      final mediaId = await db.mediaHistoryDao.getOrCreateMediaId(
        sourceId,
        videoId,
        Media.typeVideo,
      );
      await db.mediaHistoryDao.saveProgress(mediaId, seconds);
    }

    /// pump 页面：注入假播放器，画面用空盒子，只关心起播后的 seek。
    Future<void> pumpPage(
      WidgetTester tester, {
      required MediaPlaybackController controller,
      String videoId = 'BV1resume',
      int? pageIndex,
      int? startAtSeconds,
      VideoDetailRepository repository = const _ReadyStreamRepository(),
    }) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        Provider<MediaSource>.value(
          value: const _TestMediaSource(),
          child: RepositoryProvider<VideoDetailRepository>.value(
            value: repository,
            child: RepositoryProvider<AppDatabase>.value(
              value: db,
              child: RepositoryProvider<MediaHistoryRepository>.value(
                value: LocalMediaHistoryRepository(dao: db.mediaHistoryDao),
                child: RepositoryProvider<PreferencesDataSource>.value(
                  value: preferences,
                  child: localizedTestApp(
                    home: VideoScreen(
                      videoId: videoId,
                      pageIndex: pageIndex,
                      startAtSeconds: startAtSeconds,
                      playbackController: controller,
                      surfaceBuilder: (_) => const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      // 进度读取是异步的：先让 FutureBuilder 落地，再让画面起播。
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('seeks to the saved second instead of starting over', (
      tester,
    ) async {
      await saveHistoryProgress('BV1resume', 42);
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);

      await pumpPage(tester, controller: controller);

      expect(fake.openCalls, hasLength(1));
      expect(fake.seekCalls, hasLength(1));
      expect(fake.seekCalls.single, const Duration(seconds: 42));
      // seek 只该发生一次：续播位置用完即清零，重建不该再跳。
      expect(controller.restorePositionSeconds, 0);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      addTearDown(controller.dispose);
    });

    testWidgets(
      'starts at the second the link asked for, not the resume spot',
      (tester) async {
        await saveHistoryProgress('BV1resume', 42);
        final fake = FakePlatformPlayer();
        final controller = MediaPlaybackController(fake);

        await pumpPage(tester, controller: controller, startAtSeconds: 90);

        expect(fake.seekCalls.single, const Duration(seconds: 90));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        addTearDown(controller.dispose);
      },
    );

    testWidgets('a part link starts at its beginning instead of resuming', (
      tester,
    ) async {
      // 本地进度可能属于别的分 P，从那里续播会跳过本集开头。
      await saveHistoryProgress('BV1resume', 42);
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);

      await pumpPage(tester, controller: controller, pageIndex: 2);

      expect(fake.seekCalls, isEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      addTearDown(controller.dispose);
    });

    testWidgets('a part link resolves the stream for that part', (
      tester,
    ) async {
      final repository = _PageRecordingRepository();
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);

      await pumpPage(
        tester,
        controller: controller,
        pageIndex: 3,
        repository: repository,
      );

      expect(repository.streamCalls, [('BV1resume', 3)]);
      // 章节同样属于这一集：详情请求必须带同一个分 P。
      expect(repository.detailCalls, [('BV1resume', 3)]);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      addTearDown(controller.dispose);
    });

    testWidgets('an unavailable part fails instead of playing another part', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);

      await pumpPage(
        tester,
        controller: controller,
        pageIndex: 9,
        repository: const _MissingPartRepository(),
      );
      await tester.pump(const Duration(milliseconds: 10));

      expect(fake.openCalls, isEmpty, reason: '不得静默播放第一分 P');
      expect(find.text(AppLocalizationsZh().videoLoadFailed), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      addTearDown(controller.dispose);
    });

    testWidgets('a negative start position falls back to the beginning', (
      tester,
    ) async {
      await saveHistoryProgress('BV1resume', 42);
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);

      await pumpPage(tester, controller: controller, startAtSeconds: -10);

      expect(fake.seekCalls, isEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      addTearDown(controller.dispose);
    });

    testWidgets('records title and cover once the detail arrives', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);

      await pumpPage(
        tester,
        controller: controller,
        repository: const _TitledVideoRepository(),
      );
      // 详情到达后写库是异步的：让真实 I/O 落地，再断言。
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();

      final rows = await tester.runAsync(
        () => db.mediaHistoryDao.getHistoryWithMedia(),
      );
      expect(rows, hasLength(1));
      expect(rows!.single.media.title, 'A real title');
      expect(rows.single.media.thumbnailUrl, 'https://example.com/cover.jpg');
      expect(rows.single.media.creatorProfileName, 'UP');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      addTearDown(controller.dispose);
    });

    testWidgets('a new video id loads that video, not the previous one', (
      tester,
    ) async {
      final repository = _RecordingDetailRepository();
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);

      await pumpPage(
        tester,
        controller: controller,
        videoId: 'BV1first',
        repository: repository,
      );
      // 同一个 bloc provider 仍在树上时换 id。
      await pumpPage(
        tester,
        controller: controller,
        videoId: 'BV1second',
        repository: repository,
      );
      await tester.pump();

      expect(repository.detailIds, contains('BV1second'));
      expect(repository.streamIds, contains('BV1second'));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      addTearDown(controller.dispose);
    });

    testWidgets('starts from the beginning when nothing was saved', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);

      await pumpPage(tester, controller: controller);

      expect(fake.openCalls, hasLength(1));
      expect(fake.seekCalls, isEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      addTearDown(controller.dispose);
    });

    testWidgets('ignores the saved second when resuming is switched off', (
      tester,
    ) async {
      await saveHistoryProgress('BV1resume', 42);
      await const MediaHistorySettings(resumePlayback: false).save(preferences);
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);

      await pumpPage(tester, controller: controller);

      expect(fake.openCalls, hasLength(1));
      expect(fake.seekCalls, isEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      addTearDown(controller.dispose);
    });

    testWidgets('only reads the progress of the video being opened', (
      tester,
    ) async {
      await saveHistoryProgress('BV1other', 99);
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);

      await pumpPage(tester, controller: controller);

      expect(fake.seekCalls, isEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      addTearDown(controller.dispose);
    });
  });

  group('progress persistence goes through the repository', () {
    late PreferencesDataSource preferences;

    setUp(() {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      preferences = PreferencesDataSource(
        sharedPreferences: SharedPreferencesAsync(),
      );
    });

    tearDown(() => preferences.dispose());

    /// 只注入 repository，不提供 [AppDatabase]/[MediaHistoryDao]：页面若仍直连
    /// DAO，这条路径就读不到进度、也存不进去。
    Future<void> pumpPage(
      WidgetTester tester, {
      required MediaHistoryRepository repository,
      required MediaPlaybackController controller,
      VideoQueueRequest? queue,
      int? pageIndex,
      VideoDetailRepository detailRepository = const _ReadyStreamRepository(),
    }) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        Provider<MediaSource>.value(
          value: const _TestMediaSource(),
          child: RepositoryProvider<VideoDetailRepository>.value(
            value: detailRepository,
            child: RepositoryProvider<MediaHistoryRepository>.value(
              value: repository,
              child: RepositoryProvider<PreferencesDataSource>.value(
                value: preferences,
                child: MaterialApp(
                  localizationsDelegates: const [
                    ...AppLocalizations.localizationsDelegates,
                    ...GlobalMaterialLocalizations.delegates,
                  ],
                  supportedLocales: AppLocalizations.supportedLocales,
                  locale: const Locale('zh'),
                  home: VideoScreen(
                    videoId: 'BV1repo',
                    pageIndex: pageIndex,
                    queue: queue,
                    playbackController: controller,
                    surfaceBuilder: (_) => const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('reads the resume position through the repository', (
      tester,
    ) async {
      final repository = _FakeMediaHistoryRepository(savedProgress: 42);
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);

      await pumpPage(tester, repository: repository, controller: controller);

      expect(repository.findProgressCalls, [
        (sourceId: 'test', videoId: 'BV1repo'),
      ]);
      expect(fake.seekCalls, [const Duration(seconds: 42)]);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('saves the position through the repository on dispose', (
      tester,
    ) async {
      final repository = _FakeMediaHistoryRepository();
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);

      await pumpPage(tester, repository: repository, controller: controller);
      fake.emitPosition(const Duration(seconds: 42));
      await tester.pump();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      // dispose 里的保存是 unawaited：让异步链落地再断言。
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );

      expect(repository.saveProgressCalls, [
        (
          sourceId: 'test',
          videoId: 'BV1repo',
          progressSeconds: 42,
          title: null,
        ),
      ]);
      // 详情没到达时不该额外写一条只有 id 的历史行。
      expect(repository.upsertCalls, isEmpty);
    });

    testWidgets('does not advance to another item when the start item fails', (
      tester,
    ) async {
      final repository = _FakeMediaHistoryRepository(savedProgress: 42);
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);

      await pumpPage(
        tester,
        repository: repository,
        controller: controller,
        queue: VideoQueueRequest(videoIds: const ['BV1repo', 'BV1next']),
        detailRepository: const _PartiallyReadyQueueRepository('BV1repo'),
      );

      expect(repository.findProgressCalls, [
        (sourceId: 'test', videoId: 'BV1repo'),
      ]);
      // 起播项 BV1repo 不可播时停在错误态，不顺延到 BV1next：画面、详情、
      // 评论与弹幕因此始终属于同一条，42 秒也不会套到别的视频上（#1096）。
      expect(fake.openCalls, isEmpty);
      expect(fake.seekCalls, isEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('retry re-resolves the queue start and restores playback', (
      tester,
    ) async {
      final repository = _ToggleQueueRepository();
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);

      await pumpPage(
        tester,
        repository: _FakeMediaHistoryRepository(),
        controller: controller,
        queue: VideoQueueRequest(videoIds: const ['BV1repo', 'BV1next']),
        detailRepository: repository,
      );

      // 起播项失败：队列未打开，画面给出错误与重试。
      expect(fake.openCalls, isEmpty);
      final playerRetry = find.descendant(
        of: find.byType(VideoPlayer),
        matching: find.text('重试'),
      );
      expect(playerRetry, findsOneWidget);

      // 源恢复后点 Retry：重新解析起播项并打开整条队列，而不是只剩单条流。
      repository.failing = false;
      await tester.tap(playerRetry);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(fake.openCalls.whereType<media_kit.Playlist>(), hasLength(1));
      expect(
        controller.queueItems.map((item) => item.videoId).toList(),
        containsAll(<String>['BV1repo', 'BV1next']),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('does not save the previous position under the next item', (
      tester,
    ) async {
      final repository = _FakeMediaHistoryRepository();
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);

      await pumpPage(
        tester,
        repository: repository,
        controller: controller,
        queue: VideoQueueRequest(videoIds: const ['BV1repo', 'BV1next']),
        detailRepository: const _ReadyQueueRepository(),
      );

      fake.emitPosition(const Duration(seconds: 42));
      await tester.pump();
      // 播放器上报切歌，但新条目还没上报过自己的位置。
      fake.emitPlaylist(
        media_kit.Playlist([
          media_kit.Media('https://cdn.example.com/BV1repo.m4s'),
          media_kit.Media('https://cdn.example.com/BV1next.m4s'),
        ], index: 1),
      );
      await tester.pump();
      // 时长事件同样带着上一条残留的 42 秒：不能据此认定新条目已上报位置。
      fake.emitDuration(const Duration(minutes: 5));
      await tester.pump();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );

      // 上一条按 42 秒结算；新条目位置未知，不能把 42 秒记到它名下。
      expect(repository.saveProgressCalls, [
        (
          sourceId: 'test',
          videoId: 'BV1repo',
          progressSeconds: 42,
          title: null,
        ),
      ]);
    });

    testWidgets('a part link never writes its position as the video resume', (
      tester,
    ) async {
      final repository = _FakeMediaHistoryRepository();
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);

      await pumpPage(
        tester,
        repository: repository,
        controller: controller,
        pageIndex: 3,
      );

      fake.emitPosition(const Duration(seconds: 120));
      await tester.pump();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );

      // 历史行没有分 P 维度：把第 3 P 的 120 秒写进去，下次不带 p 打开会从
      // 那里续播第 1 P。只要刷新历史行（最近观看），不写进度。
      expect(repository.saveProgressCalls, isEmpty);
      expect(repository.touchCalls.map((call) => call.videoId), ['BV1repo']);
    });

    testWidgets('saves queue playback under the item that is playing', (
      tester,
    ) async {
      final repository = _FakeMediaHistoryRepository();
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);

      await pumpPage(
        tester,
        repository: repository,
        controller: controller,
        queue: VideoQueueRequest(videoIds: const ['BV1repo', 'BV1next']),
        detailRepository: const _ReadyQueueRepository(),
      );

      // 播放器把指针挪到第二条，位置只在第一条上出现过。
      fake.emitPosition(const Duration(seconds: 12));
      await tester.pump();
      fake.emitPlaylist(
        media_kit.Playlist([
          media_kit.Media('https://cdn.example.com/BV1repo.m4s'),
          media_kit.Media('https://cdn.example.com/BV1next.m4s'),
        ], index: 1),
      );
      await tester.pump();
      fake.emitPosition(const Duration(seconds: 42));
      await tester.pump();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );

      // 每条进度各记各的：切换时用切换前的位置保存第一条，退出时保存第二条，
      // 起播条目的历史行不会被后一条的进度覆盖。
      expect(repository.saveProgressCalls, [
        (
          sourceId: 'test',
          videoId: 'BV1repo',
          progressSeconds: 12,
          title: null,
        ),
        (
          sourceId: 'test',
          videoId: 'BV1next',
          progressSeconds: 42,
          title: null,
        ),
      ]);
    });
  });

  group('playlist queue request', () {
    late AppDatabase db;
    late PreferencesDataSource preferences;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      preferences = PreferencesDataSource(
        sharedPreferences: SharedPreferencesAsync(),
      );
    });

    tearDown(() async {
      preferences.dispose();
      await db.close();
    });

    Future<void> pumpPage(
      WidgetTester tester, {
      required MediaPlaybackController controller,
      required VideoQueueRequest queue,
      VideoDetailRepository repository = const _FailingVideoDetailRepository(),
      Size size = const Size(1440, 900),
      double textScale = 1,
      int? pageIndex,
    }) async {
      setViewport(tester, size);

      await tester.pumpWidget(
        Provider<MediaSource>.value(
          value: const _TestMediaSource(),
          child: RepositoryProvider<VideoDetailRepository>.value(
            value: repository,
            child: RepositoryProvider<AppDatabase>.value(
              value: db,
              child: RepositoryProvider<MediaHistoryRepository>.value(
                value: LocalMediaHistoryRepository(dao: db.mediaHistoryDao),
                child: RepositoryProvider<PreferencesDataSource>.value(
                  value: preferences,
                  child: localizedTestApp(
                    textScale: textScale,
                    home: VideoScreen(
                      videoId: 'one',
                      pageIndex: pageIndex,
                      queue: queue,
                      playbackController: controller,
                      surfaceBuilder: (_) => const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      // 队列解析是异步的：让页面把每条 id 都解析完再断言。
      await tester.pump();
      await tester.pump();
      // 渐进式预取、记住的画质都在队列打开后才发起，串行队列需要多几帧。
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    testWidgets('master-detail width tabs the queue beside the comments', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);

      // 900dp：够双栏，但不够 320dp 的独立队列侧栏（>=1280 才放得下）。
      await pumpPage(
        tester,
        controller: controller,
        queue: VideoQueueRequest(videoIds: const ['one', 'two']),
        repository: const _ReadyQueueRepository(),
        size: const Size(900, 800),
      );

      // 右栏通高、不占宽度：评论区与播放队列用两个标签切换（#1216）。
      final player = tester.getRect(find.byType(VideoPlayer));
      final tabBar = tester.getRect(find.byType(TabBar));
      final comments = tester.getRect(find.byType(VideoCommentsView));
      expect(tabBar.top, closeTo(player.top, 1));
      expect(comments.bottom, closeTo(800, 1));
      expect(find.byType(PlaybackQueueSheet), findsNothing);
      final tabs = tester
          .widgetList<Tab>(find.byType(Tab))
          .map((tab) => tab.text)
          .toList();
      expect(tabs, ['评论区', '播放队列']);

      await tester.tap(find.text('播放队列'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(PlaybackQueueSheet), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('scaled labels stay inside the narrow side pane', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);

      // 661dp 时右栏只有 280dp：两个中文标签在 2.0x 字号下不能互相挤压或
      // 溢出（codacy review 提出的 MEDIUM 风险）。
      await pumpPage(
        tester,
        controller: controller,
        queue: VideoQueueRequest(videoIds: const ['one', 'two']),
        repository: const _ReadyQueueRepository(),
        size: const Size(661, 800),
        textScale: 2,
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(TabBar), findsOneWidget);
      expect(find.text('评论区'), findsOneWidget);
      expect(find.text('播放队列'), findsOneWidget);
      // 等分宽度会静默裁掉字形：标签实际排版宽度不能小于它自己的固有宽度。
      final label = tester.renderObject<RenderParagraph>(find.text('播放队列'));
      expect(
        label.size.width,
        greaterThanOrEqualTo(label.getMaxIntrinsicWidth(double.infinity) - 0.5),
        reason: 'a squeezed tab label silently clips glyphs at large scales',
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('a queue whose entries all failed keeps the queue tab', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);
      addTearDown(controller.dispose);

      // 起播项解流失败：items 为空，但用户确实请求过队列，右栏仍要能打开队列
      // 面板看到「1 项不可用」，不能静默换成纯评论区（baz review）。
      await pumpPage(
        tester,
        controller: controller,
        queue: VideoQueueRequest(videoIds: const ['one']),
        size: const Size(900, 800),
      );

      final l10n = AppLocalizations.of(tester.element(find.byType(TabBar)))!;
      await tester.tap(find.text(l10n.playbackQueue));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(PlaybackQueueSheet), findsOneWidget);
      expect(find.text(l10n.playbackQueueCount(1)), findsOneWidget);
      expect(find.text(l10n.queueUnavailableItems(1)), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('the queue starts the part the link asked for', (tester) async {
      final controller = MediaPlaybackController(FakePlatformPlayer());
      addTearDown(controller.dispose);
      final repository = _PageRecordingRepository();

      await pumpPage(
        tester,
        controller: controller,
        queue: VideoQueueRequest(videoIds: const ['one', 'two']),
        repository: repository,
        pageIndex: 2,
      );

      // 起播项就是路由视频：画面必须与弹幕、章节同一个分 P。队列里其余条目
      // 没有分 P 维度，仍取各自的默认分 P。
      expect(repository.streamCalls, contains(('one', 2)));
      expect(repository.streamCalls, contains(('two', null)));
      // 起播项若退回默认分 P，这里会多出 ('one', null)：画面与弹幕就会错配。
      expect(repository.streamCalls, isNot(contains(('one', null))));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('queue pane keeps entries whose stream could not be resolved', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);

      // 起播项解流失败：队列不会打开，只尝试了起播这一条。
      await pumpPage(
        tester,
        controller: controller,
        queue: VideoQueueRequest(videoIds: const ['one', 'two']),
      );

      expect(controller.queueItems, isEmpty);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(PlaybackQueueSheet)),
      )!;
      expect(find.text(l10n.playbackQueueCount(1)), findsOneWidget);
      expect(find.text(l10n.queueUnavailableItems(1)), findsOneWidget);
      expect(find.text(l10n.queueEmpty), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      addTearDown(controller.dispose);
    });

    testWidgets('opens the queue without waiting for the remaining items', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);

      // 第二条永远不返回：首帧只该等起播条目。
      await pumpPage(
        tester,
        controller: controller,
        queue: VideoQueueRequest(videoIds: const ['one', 'two']),
        repository: _StartOnlyQueueRepository(),
      );

      expect(fake.openCalls, hasLength(1));
      expect(fake.openCalls.single, isA<media_kit.Playlist>());
      expect(controller.queueItems.map((item) => item.videoId).toList(), [
        'one',
      ]);
      expect(controller.state.currentIndex, 0);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      addTearDown(controller.dispose);
    });

    testWidgets('prefetches the remaining items after the queue opens', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);

      await pumpPage(
        tester,
        controller: controller,
        queue: VideoQueueRequest(videoIds: const ['one', 'two', 'three']),
        repository: _ReadyQueueRepository(),
      );

      // 起播条目先打开，其余条目在打开后按顺序补入。
      expect(controller.queueItems.map((item) => item.videoId).toList(), [
        'one',
        'two',
        'three',
      ]);
      expect(fake.openCalls.whereType<media_kit.Playlist>(), hasLength(1));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      addTearDown(controller.dispose);
    });

    testWidgets('starting in the middle keeps tail-then-head order', (
      tester,
    ) async {
      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);

      await pumpPage(
        tester,
        controller: controller,
        queue: VideoQueueRequest(
          videoIds: const ['one', 'two', 'three'],
          startIndex: 1,
        ),
        repository: _ReadyQueueRepository(),
      );

      // 播放层与展示层用同一套下标：起播条目在前，先队尾、再回头补前面的
      // 条目；否则面板第 N 行和播放器第 N 条会指向不同的视频。
      expect(controller.queueItems.map((item) => item.videoId).toList(), [
        'two',
        'three',
        'one',
      ]);
      expect(controller.state.currentIndex, 0);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      addTearDown(controller.dispose);
    });

    testWidgets('emptying the playback queue releases the pane', (
      tester,
    ) async {
      // 播放层确实拿到过队列：常驻侧栏在场（页面快照可能还没同步）。用户把
      // 条目全删掉后队列不再存在，320dp 的侧栏必须让出来，不能永久留一块
      // 空面板（#1318）。
      final controller = MediaPlaybackController(FakePlatformPlayer());
      addTearDown(controller.dispose);

      await pumpPage(
        tester,
        controller: controller,
        queue: VideoQueueRequest(videoIds: const ['one', 'two']),
        repository: const _ReadyQueueRepository(),
      );

      expect(controller.isQueueActive, isTrue);
      expect(find.byType(PlaybackQueueSheet), findsOneWidget);

      await controller.removeFromQueue(1);
      await controller.removeFromQueue(0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(controller.isQueueActive, isFalse);
      expect(find.byType(PlaybackQueueSheet), findsNothing);
      // 右栏不能因为「请求过队列」的快照继续挂着空的播放队列标签。
      expect(find.text('播放队列'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('a new queue request after emptying shows the pane again', (
      tester,
    ) async {
      // 同一 VideoScreen（videoId 未变）上的队列被清空后，再收到新的队列请求：
      // 旧的 `_playbackQueueOwned` 归属标记不能继续隐藏新队列，didUpdateWidget
      // 也要启动新队列解析（#1318）。
      final controller = MediaPlaybackController(FakePlatformPlayer());
      addTearDown(controller.dispose);

      await pumpPage(
        tester,
        controller: controller,
        queue: VideoQueueRequest(videoIds: const ['one', 'two']),
        repository: const _ReadyQueueRepository(),
      );
      expect(controller.isQueueActive, isTrue);
      expect(find.byType(PlaybackQueueSheet), findsOneWidget);

      await controller.removeFromQueue(1);
      await controller.removeFromQueue(0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(controller.isQueueActive, isFalse);
      expect(find.byType(PlaybackQueueSheet), findsNothing);

      await pumpPage(
        tester,
        controller: controller,
        queue: VideoQueueRequest(videoIds: const ['three', 'four']),
        repository: const _ReadyQueueRepository(),
      );
      expect(find.byType(PlaybackQueueSheet), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('remembered quality replaces the current queue item in place', (
      tester,
    ) async {
      await preferences.set(PreferencesKey.preferredQualityHeight, 480);
      await preferences.set(PreferencesKey.preferredQualityStreamId, 480);

      final fake = FakePlatformPlayer();
      final controller = MediaPlaybackController(fake);

      await pumpPage(
        tester,
        controller: controller,
        queue: VideoQueueRequest(videoIds: const ['one', 'two']),
        repository: const _QualityQueueRepository(),
      );

      // 记住的画质只替换当前条目的地址，队列没有被单条 open 重置成一条。
      expect(controller.queueItems.map((item) => item.videoId).toList(), [
        'one',
        'two',
      ]);
      expect(controller.queueItems.first.stream.height, 480);
      expect(controller.state.currentIndex, 0);
      expect(controller.state.queueLength, 2);
      // 全程都以播放列表打开，从未退化成单条 open。
      expect(fake.openCalls.whereType<media_kit.Playlist>(), hasLength(2));
      expect(fake.openCalls.whereType<media_kit.Media>(), isEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      addTearDown(controller.dispose);
    });
  });
}

/// 立即返回可播流的仓库：让画面本体渲染出来，播放器才有东西可 seek。
class const _ReadyStreamRepository() implements VideoDetailRepository {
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
    MediaStream(videoUrl: 'https://example.com/$id.m4s', height: 1080),
  );
}

class const _TitledVideoRepository() implements VideoDetailRepository {
  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  }) async => Result.success(
    VideoDetail(
      video: VideoModel(
        id: id,
        title: 'A real title',
        url: 'https://www.bilibili.com/video/$id',
        thumbnailUrl: 'https://example.com/cover.jpg',
        creatorProfileName: 'UP',
        creatorProfileId: '42',
      ),
    ),
  );

  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String id, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) async => Result.success(
    MediaStream(videoUrl: 'https://example.com/$id.m4s', height: 1080),
  );
}

/// 记录详情与播放地址请求的 id，用于断言换视频后重新派发。
class _RecordingDetailRepository() implements VideoDetailRepository {
  final detailIds = <String>[];
  final streamIds = <String>[];

  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  }) async {
    detailIds.add(id);
    return Result.success(
      VideoDetail(
        video: VideoModel(
          id: id,
          title: 'Title $id',
          url: 'https://example.com/$id',
        ),
      ),
    );
  }

  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String id, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) async {
    streamIds.add(id);
    return Result.success(MediaStream(videoUrl: 'https://example.com/$id.m4s'));
  }
}

/// 记录取流请求的分 P 序号，用于断言链接的定位意图到达了仓库层。
class _PageRecordingRepository() implements VideoDetailRepository {
  final streamCalls = <(String, int?)>[];
  final detailCalls = <(String, int?)>[];

  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  }) async {
    detailCalls.add((id, pageIndex));
    return Result.success(
      VideoDetail(
        video: VideoModel(id: id, title: 'Title $id', url: id),
      ),
    );
  }

  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String id, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) async {
    streamCalls.add((id, pageIndex));
    return Result.success(MediaStream(videoUrl: 'https://example.com/$id.m4s'));
  }
}

/// 只认第一分 P：请求其他分 P 时报错，用于验证越界不静默回落。
class const _MissingPartRepository() implements VideoDetailRepository {
  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  }) async => Result.success(
    VideoDetail(
      video: VideoModel(id: id, title: 'Title', url: id),
    ),
  );

  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String id, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) async {
    if (pageIndex != null && pageIndex != 1) {
      return Result.error(Exception('no such part'));
    }
    return Result.success(
      MediaStream(videoUrl: 'https://example.com/$id.m4s', height: 1080),
    );
  }
}

/// 详情已加载、但流不可用：用于验证信息区布局，不触发播放。
class const _DetailWithCreatorRepository() implements VideoDetailRepository {
  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  }) async => Result.success(
    VideoDetail(
      video: VideoModel(
        id: id,
        title: 'A video',
        url: 'https://example.com/$id',
      ),
      creator: const CreatorProfile(
        id: '42',
        name: 'Creator',
        profileUrl: 'https://space.example.com/42',
      ),
      likeCount: 100,
      favoriteCount: 20,
      shareCount: 5,
      commentCount: 128,
    ),
  );

  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String id, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) async => Result.error(Exception('unused'));
}

class const _TestMediaSource() extends MediaSource {
  @override
  String get id => 'test';

  @override
  SourceCapabilities get capabilities => const SourceCapabilities();
}

class const _FailingVideoDetailRepository() implements VideoDetailRepository {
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
  }) async => Result.error(Exception('unused'));
}

/// 队列里每条都能解出可播地址：用于验证队列播放时的进度归属。
class const _ReadyQueueRepository() implements VideoDetailRepository {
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
  }) async =>
      Result.success(MediaStream(videoUrl: 'https://cdn.example.com/$id.m4s'));
}

/// 队列请求已发出、起播条目永不返回：把页面卡在「解析中」的状态。
class _NeverResolvingQueueRepository() implements VideoDetailRepository {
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
  }) => Completer<Result<MediaStream, Exception>>().future;
}

/// 起播条目立即可播，其余条目永不返回：验证首帧只等起播条目。
class _StartOnlyQueueRepository() implements VideoDetailRepository {
  final _hang = Completer<Result<MediaStream, Exception>>();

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
  }) {
    if (id == 'one') {
      return Future.value(
        Result.success(
          MediaStream(videoUrl: 'https://cdn.example.com/$id.m4s'),
        ),
      );
    }
    return _hang.future;
  }
}

/// 解流时按请求的清晰度返回不同地址：用于验证记住的画质会原地替换队列条目。
class const _QualityQueueRepository() implements VideoDetailRepository {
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
    final height = preferHeight ?? 1080;
    return Result.success(
      MediaStream(
        videoUrl: 'https://cdn.example.com/$id-$height.m4s',
        height: height,
        streamId: preferStreamId ?? height,
      ),
    );
  }
}

/// 指定条目取流失败，其余可播：用于验证起播项失败时不会顺延到别的条目。
class const _PartiallyReadyQueueRepository(final String failingId)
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
  }) async => id == failingId
      ? Result.error(Exception('unavailable'))
      : Result.success(
          MediaStream(videoUrl: 'https://cdn.example.com/$id.m4s'),
        );
}

/// 取流失败可开关：验证起播项失败后 Retry 会重新解析队列并恢复播放。
final class _ToggleQueueRepository() implements VideoDetailRepository {
  bool failing = true;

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
  }) async => failing
      ? Result.error(Exception('unavailable'))
      : Result.success(
          MediaStream(videoUrl: 'https://cdn.example.com/$id.m4s'),
        );
}

/// 记录页面读写历史进度的调用；不触碰任何真实数据库。
final class _FakeMediaHistoryRepository({final int? savedProgress})
    implements MediaHistoryRepository {
  final findProgressCalls = <({String sourceId, String videoId})>[];
  final saveProgressCalls =
      <
        ({String sourceId, String videoId, int progressSeconds, String? title})
      >[];
  final upsertCalls = <({String sourceId, String videoId, String? title})>[];
  final touchCalls = <({String sourceId, String videoId, String? title})>[];

  @override
  Future<int?> findProgress({
    required String sourceId,
    required String videoId,
    String type = Media.typeVideo,
  }) async {
    findProgressCalls.add((sourceId: sourceId, videoId: videoId));
    return savedProgress;
  }

  @override
  Future<void> upsertHistory({
    required String sourceId,
    required String videoId,
    String type = Media.typeVideo,
    String? title,
    String? url,
    String? thumbnailUrl,
    String? creatorProfileName,
    String? creatorProfileId,
    DateTime? uploadDate,
  }) async {
    upsertCalls.add((sourceId: sourceId, videoId: videoId, title: title));
  }

  @override
  Future<void> touchHistory({
    required String sourceId,
    required String videoId,
    String type = Media.typeVideo,
    String? title,
    String? url,
    String? thumbnailUrl,
    String? creatorProfileName,
    String? creatorProfileId,
    DateTime? uploadDate,
  }) async {
    touchCalls.add((sourceId: sourceId, videoId: videoId, title: title));
  }

  @override
  Future<void> saveProgress({
    required String sourceId,
    required String videoId,
    required int progressSeconds,
    String type = Media.typeVideo,
    String? title,
    String? url,
    String? thumbnailUrl,
    String? creatorProfileName,
    String? creatorProfileId,
    DateTime? uploadDate,
  }) async {
    saveProgressCalls.add((
      sourceId: sourceId,
      videoId: videoId,
      progressSeconds: progressSeconds,
      title: title,
    ));
  }
}
