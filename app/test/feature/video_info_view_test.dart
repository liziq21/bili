import 'dart:ui' show SemanticsAction;

import 'package:app/app_scaffold.dart';
import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/design/design.dart';
import 'package:app/domain/data_source_config.dart';
import 'package:app/domain/effective_source_capabilities.dart';
import 'package:app/feature/video/bloc/video_bloc.dart';
import 'package:app/feature/video/common_widgets/video_description_text.dart';
import 'package:app/feature/video/common_widgets/video_info_view.dart';
import 'package:app/feature/video/video_playlist_action.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/ui/common/rate_limit_retry.dart';
import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/media_source_fakes.dart';
import '../helpers/source_localization.dart';

class MockVideoBloc(super.initialState)
    extends Cubit<VideoState>
    implements VideoBloc {
  @override
  final Duration detailTimeout = const Duration(seconds: 30);

  /// Events the UI dispatched, so retry buttons can be asserted end to end.
  final List<VideoEvent> dispatched = [];

  @override
  void add(VideoEvent event) => dispatched.add(event);

  @override
  void on<E extends VideoEvent>(
    EventHandler<E, VideoState> handler, {
    EventTransformer<E>? transformer,
  }) {}

  @override
  void onDone(VideoEvent event, [Object? error, StackTrace? stackTrace]) {}

  @override
  void onEvent(VideoEvent event) {}

  @override
  void onTransition(Transition<VideoEvent, VideoState> transition) {}
}

class const _RateLimited() implements RateLimitedFailure;

Widget _withSource(MediaSource source, Widget child) => MultiProvider(
  providers: [
    Provider<MediaSource>.value(value: source),
    Provider<EffectiveSourceCapabilities>.value(
      value: resolveEffectiveSourceCapabilities(
        sourceId: source.id,
        capabilities: source.capabilities,
        config: DataSourceConfig(),
      ),
    ),
  ],
  child: child,
);

void main() {
  group('VideoInfoView Synopsis Micro-UX Tests', () {
    testWidgets(
      'toggling synopsis expansion updates semantics and text label',
      (tester) async {
        final mockDetail = VideoDetail(
          video: const VideoModel(
            id: 'BV1test',
            url: 'https://example.com/video',
            title: '测试视频标题',
            desc: '这是一个用于测试的视频摘要说明文本，用于验证展开与收起交互',
            viewCount: 10000,
          ),
          creator: const CreatorProfile(id: 'test_creator', name: '测试UP主'),
        );

        final mockBloc = MockVideoBloc(
          VideoState(isLoading: false, videoDetail: mockDetail),
        );

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: Scaffold(
              body: BlocProvider<VideoBloc>.value(
                value: mockBloc,
                child: const VideoInfoView(),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Initial state: toggle shows "展开完整大纲"
        final expandFinder = find.text('展开完整大纲');
        expect(expandFinder, findsOneWidget);
        expect(
          find.ancestor(
            of: expandFinder,
            matching: find.byType(ExcludeSemantics),
          ),
          findsOneWidget,
        );

        // Tap toggle to expand
        await tester.tap(expandFinder);
        await tester.pumpAndSettle();

        // Expanded state: toggle shows "收起"
        expect(find.text('收起'), findsOneWidget);

        // Tap toggle to collapse again
        await tester.tap(find.text('收起'));
        await tester.pumpAndSettle();

        expect(find.text('展开完整大纲'), findsOneWidget);

        await mockBloc.close();
      },
    );

    testWidgets(
      'synopsis toggle hit area is at least 44x44 and edge taps toggle it',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        final mockDetail = VideoDetail(
          video: const VideoModel(
            id: 'BV1test',
            url: 'https://example.com/video',
            title: '测试视频标题',
            desc: '这是一个用于测试的视频摘要说明文本，用于验证展开与收起交互',
            viewCount: 10000,
          ),
          creator: const CreatorProfile(id: 'test_creator', name: '测试UP主'),
        );

        final mockBloc = MockVideoBloc(
          VideoState(isLoading: false, videoDetail: mockDetail),
        );

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: Scaffold(
              body: BlocProvider<VideoBloc>.value(
                value: mockBloc,
                child: const VideoInfoView(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final toggle = find.ancestor(
          of: find.text('展开完整大纲'),
          matching: find.byType(InkWell),
        );
        expect(toggle, findsOneWidget);

        // 命中区必须达到 44×44；低于仓库既有 44×44 先例即为回归。
        final size = tester.getSize(toggle);
        expect(size.width, greaterThanOrEqualTo(44));
        expect(size.height, greaterThanOrEqualTo(44));

        // 在命中区上边缘（文字上方 2px）点击也要生效：只点文字中心
        // 证明不了命中区已经扩大。
        final rect = tester.getRect(toggle);
        await tester.tapAt(Offset(rect.center.dx, rect.top + 2));
        await tester.pumpAndSettle();
        expect(find.text('收起'), findsOneWidget);

        // 语义 expanded 标志跟随状态翻转为 true。
        final expandedSemantics = tester.widget<Semantics>(
          find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && widget.properties.label == '收起摘要',
          ),
        );
        expect(expandedSemantics.properties.expanded, isTrue);

        // 收起态同样从边缘点回去。
        final collapsedToggle = find.ancestor(
          of: find.text('收起'),
          matching: find.byType(InkWell),
        );
        final collapsedRect = tester.getRect(collapsedToggle);
        await tester.tapAt(
          Offset(collapsedRect.center.dx, collapsedRect.top + 2),
        );
        await tester.pumpAndSettle();
        expect(find.text('展开完整大纲'), findsOneWidget);

        await mockBloc.close();
        semanticsHandle.dispose();
      },
    );

    for (final (label, desc) in <(String, String?)>[
      ('empty', ''),
      ('null', null),
      ('whitespace-only', '   '),
    ]) {
      testWidgets('$label description hides the synopsis section', (
        tester,
      ) async {
        final mockDetail = VideoDetail(
          video: VideoModel(
            id: 'BV1empty',
            url: 'https://example.com/video',
            title: '测试视频标题',
            desc: desc,
            viewCount: 10000,
          ),
          creator: const CreatorProfile(id: 'test_creator', name: '测试UP主'),
        );

        final mockBloc = MockVideoBloc(
          VideoState(isLoading: false, videoDetail: mockDetail),
        );

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: Scaffold(
              body: BlocProvider<VideoBloc>.value(
                value: mockBloc,
                child: const VideoInfoView(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('本期摘要 & 核心技术点'), findsNothing);
        expect(find.text('展开完整大纲'), findsNothing);
        expect(find.byType(VideoDescriptionText), findsNothing);

        await mockBloc.close();
      });
    }

    testWidgets('non-empty description renders the source text', (
      tester,
    ) async {
      const desc = '这是一个用于测试的视频摘要说明文本，用于验证展开与收起交互';
      final mockDetail = VideoDetail(
        video: const VideoModel(
          id: 'BV1desc',
          url: 'https://example.com/video',
          title: '测试视频标题',
          desc: desc,
          viewCount: 10000,
        ),
        creator: const CreatorProfile(id: 'test_creator', name: '测试UP主'),
      );

      final mockBloc = MockVideoBloc(
        VideoState(isLoading: false, videoDetail: mockDetail),
      );

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: Scaffold(
            body: BlocProvider<VideoBloc>.value(
              value: mockBloc,
              child: const VideoInfoView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('本期摘要 & 核心技术点'), findsOneWidget);
      expect(find.text(desc, findRichText: true), findsOneWidget);

      await mockBloc.close();
    });

    testWidgets('action buttons expose semantic action names and tooltips', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      final mockDetail = VideoDetail(
        video: const VideoModel(
          id: 'BV1action',
          url: 'https://example.com/video',
          title: '测试动作条视频',
          viewCount: 10000,
        ),
        likeCount: 38000,
        favoriteCount: 12000,
        shareCount: 520,
        isLiked: false,
        isFavorited: true,
        creator: const CreatorProfile(id: 'test_creator', name: '测试UP主'),
      );

      final mockBloc = MockVideoBloc(
        VideoState(isLoading: false, videoDetail: mockDetail),
      );

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: Scaffold(
            body: BlocProvider<VideoBloc>.value(
              value: mockBloc,
              child: const VideoInfoView(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Check Like metric semantics & tooltip: label '点赞 3.8万', tooltip
      // '只读模式不支持点赞'. It is a read-only metric: not a button, not
      // selected, not enabled.
      final likeSemanticsFinder = find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == '点赞 3.8万',
      );
      final likeSemantics = tester.widget<Semantics>(likeSemanticsFinder);
      expect(likeSemantics.properties.label, '点赞 3.8万');
      expect(likeSemantics.properties.tooltip, '只读模式不支持点赞');
      expect(likeSemantics.properties.button, isFalse);
      expect(likeSemantics.properties.enabled, isFalse);
      expect(likeSemantics.properties.selected, isNull);
      expect(
        find.ancestor(
          of: likeSemanticsFinder,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Tooltip &&
                widget.message == '只读模式不支持点赞' &&
                widget.excludeFromSemantics == true,
          ),
        ),
        findsOneWidget,
      );

      // Check Favorite button semantics & tooltip: label '收藏 1.2万', tooltip '取消收藏', selected true
      final favoriteSemanticsFinder = find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == '收藏 1.2万',
      );
      final favoriteSemantics = tester.widget<Semantics>(
        favoriteSemanticsFinder,
      );
      expect(favoriteSemantics.properties.label, '收藏 1.2万');
      expect(favoriteSemantics.properties.tooltip, '取消收藏');
      expect(favoriteSemantics.properties.selected, true);
      expect(
        find.ancestor(
          of: favoriteSemanticsFinder,
          matching: find.byWidgetPredicate(
            (widget) => widget is Tooltip && widget.message == '取消收藏',
          ),
        ),
        findsOneWidget,
      );

      // Check Creator Subscribe button semantics: label '关注创作者 测试UP主',
      // no duplicate tooltip, selected false
      final subscribeSemantics = find.byWidgetPredicate(
        (widget) =>
            widget is Semantics && widget.properties.label == '关注创作者 测试UP主',
      );
      final subSemantics = tester.widget<Semantics>(subscribeSemantics);
      expect(subSemantics.properties.label, '关注创作者 测试UP主');
      expect(subSemantics.properties.tooltip, isNull);
      expect(subSemantics.properties.selected, false);
      // excludeSemantics: true 会吞掉子节点语义动作，必须显式验证
      // 外层节点自身携带 tap 动作（CodeRabbit Major：屏读用户须能触发订阅）
      expect(subSemantics.properties.onTap, isNotNull);
      // 语义树层面：label 只播一次，tooltip 不再重复出现在该节点上。
      final subscribeData = tester
          .getSemantics(subscribeSemantics)
          .getSemanticsData();
      expect(subscribeData.label, '关注创作者 测试UP主');
      expect(subscribeData.tooltip, isEmpty);
      expect(subscribeData.hasAction(SemanticsAction.tap), isTrue);
      // 视觉 Tooltip 不参与语义，外层不得再插一份 tooltip。
      expect(
        find.ancestor(
          of: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && widget.properties.label == '关注创作者 测试UP主',
          ),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Tooltip && widget.excludeFromSemantics == true,
          ),
        ),
        findsOneWidget,
      );
      // excludeSemantics: true 同样吞掉动作条按钮的 tap，语义节点必须自带回调。
      // 点赞是只读指标（不向平台写入），刻意没有 tap 动作。
      expect(likeSemantics.properties.onTap, isNull);
      expect(favoriteSemantics.properties.onTap, isNotNull);

      semanticsHandle.dispose();
      await mockBloc.close();
    });

    testWidgets(
      'tapping the share action copies the video link to the clipboard',
      (tester) async {
        // given: a fake clipboard channel records Clipboard.setData calls
        final clipboardCalls = <MethodCall>[];
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') clipboardCalls.add(call);
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );

        final mockDetail = VideoDetail(
          video: const VideoModel(
            id: 'BV1share',
            url: 'https://www.bilibili.com/video/BV1share',
            title: '分享测试视频',
            viewCount: 10000,
          ),
          shareCount: 42,
          creator: const CreatorProfile(id: 'creator-1', name: '测试UP主'),
        );
        final mockBloc = MockVideoBloc(
          VideoState(isLoading: false, videoDetail: mockDetail),
        );
        addTearDown(mockBloc.close);

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: Scaffold(
              body: BlocProvider<VideoBloc>.value(
                value: mockBloc,
                child: const VideoInfoView(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // when: the share action is tapped
        await tester.tap(find.byIcon(AppIcons.share));
        await tester.pump();

        // then: the current video link is written to the clipboard and the copy
        // prompt is shown instead of a no-op snackbar
        expect(clipboardCalls, hasLength(1));
        expect(
          (clipboardCalls.single.arguments as Map<Object?, Object?>)['text'],
          'https://www.bilibili.com/video/BV1share',
        );
        expect(find.text('已复制到剪贴板'), findsOneWidget);
      },
    );

    testWidgets('the like count is read-only instead of a dead button', (
      tester,
    ) async {
      // 只读客户端不向平台写点赞（docs/product-boundary.md），也没有本地记账。
      // 渲染成可点按钮只会「乐观置位→立刻回滚」，所以这里只展示计数：
      // 读屏不能念出一个点了必然失败的按钮。
      final semantics = tester.ensureSemantics();
      final mockDetail = VideoDetail(
        video: const VideoModel(
          id: 'BV1action',
          url: 'https://example.com/video',
          title: '测试动作条视频',
          viewCount: 10000,
        ),
        likeCount: 38000,
        creator: const CreatorProfile(id: 'test_creator', name: '测试UP主'),
      );
      final mockBloc = MockVideoBloc(
        VideoState(isLoading: false, videoDetail: mockDetail),
      );

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: Scaffold(
            body: BlocProvider<VideoBloc>.value(
              value: mockBloc,
              child: const VideoInfoView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final node = tester.getSemantics(find.bySemanticsLabel('点赞 3.8万'));
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
      expect(node.getSemanticsData().tooltip, '只读模式不支持点赞');

      await tester.tap(find.bySemanticsLabel('点赞 3.8万'));
      await tester.pump();
      // 只读按钮不派发任何事件：连收藏事件都不该由点赞触发。
      expect(mockBloc.dispatched, isEmpty);

      semantics.dispose();
      await mockBloc.close();
    });

    testWidgets('unknown interaction counts render no number instead of 0', (
      tester,
    ) async {
      // 来源不提供互动计数时（like/favorite/share 均为 null），操作栏不能把
      // 「未知」渲染成 0：否则本地已收藏 + 远端计数 0 会显示成「选中却 0」。
      final mockDetail = VideoDetail(
        video: const VideoModel(
          id: 'BV1unknown',
          url: 'https://example.com/video',
          title: '未知计数的视频',
          viewCount: 10000,
        ),
        isLiked: false,
        isFavorited: true,
      );
      final mockBloc = MockVideoBloc(
        VideoState(isLoading: false, videoDetail: mockDetail),
      );

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: Scaffold(
            body: BlocProvider<VideoBloc>.value(
              value: mockBloc,
              child: const VideoInfoView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('0'), findsNothing);
      final favoriteSemantics = tester.widget<Semantics>(
        find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.label == '收藏',
        ),
      );
      // 星标仍是选中（本地状态），但计数未知，标签里没有数字。
      expect(favoriteSemantics.properties.selected, true);
      expect(favoriteSemantics.properties.label, '收藏');

      await mockBloc.close();
    });

    testWidgets(
      'subscribed creator profile exposes updated semantics without a '
      'duplicate tooltip',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        final mockDetail = VideoDetail(
          video: const VideoModel(
            id: 'BV1sub',
            url: 'https://example.com/video',
            title: '已关注创作者视频',
            viewCount: 10000,
          ),
          isSubscribed: true,
          creator: const CreatorProfile(id: 'test_creator', name: '测试UP主'),
        );

        final mockBloc = MockVideoBloc(
          VideoState(isLoading: false, videoDetail: mockDetail),
        );

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: Scaffold(
              body: BlocProvider<VideoBloc>.value(
                value: mockBloc,
                child: const VideoInfoView(),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        final subscribedSemantics = find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.label == '已关注创作者 测试UP主',
        );
        final subSemantics = tester.widget<Semantics>(subscribedSemantics);
        expect(subSemantics.properties.label, '已关注创作者 测试UP主');
        expect(subSemantics.properties.tooltip, isNull);
        expect(subSemantics.properties.selected, true);

        final data = tester
            .getSemantics(subscribedSemantics)
            .getSemanticsData();
        expect(data.label, '已关注创作者 测试UP主');
        expect(data.tooltip, isEmpty);
        expect(data.hasAction(SemanticsAction.tap), isTrue);

        semanticsHandle.dispose();
        await mockBloc.close();
      },
    );
  });

  group('VideoInfoView list recycling', () {
    testWidgets(
      'the danmaku toggle and the synopsis survive scrolling out of the '
      'cache extent and back',
      (tester) async {
        // A 100px-tall viewport is what makes the test meaningful: the
        // recommendations list then extends far enough that scrolling to the
        // bottom pushes both sections past the ListView's default 250px cache
        // extent. At the default 600px test viewport maxScrollExtent is 226,
        // so the sections are never disposed and the test cannot fail.
        tester.view.physicalSize = const Size(360, 100);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final mockDetail = VideoDetail(
          video: const VideoModel(
            id: 'BV1recycle',
            url: 'https://example.com/video',
            title: '测试视频标题',
            desc: '这是一个用于测试的视频摘要说明文本，用于验证展开与收起交互',
            viewCount: 10000,
          ),
          creator: const CreatorProfile(id: 'test_creator', name: '测试UP主'),
        );

        final mockBloc = MockVideoBloc(
          VideoState(isLoading: false, videoDetail: mockDetail),
        );

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: Scaffold(
              body: BlocProvider<VideoBloc>.value(
                value: mockBloc,
                // 弹幕开关只在来源声明了弹幕能力时渲染。
                child: _withSource(
                  const _DanmakuMediaSource(),
                  const VideoInfoView(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Put both sections into their non-default state.
        await tester.ensureVisible(find.text('弹幕开', skipOffstage: false));
        await tester.pumpAndSettle();
        await tester.tap(find.text('弹幕开', skipOffstage: false));
        await tester.pumpAndSettle();
        expect(find.text('弹幕关'), findsOneWidget);

        await tester.ensureVisible(find.text('展开完整大纲', skipOffstage: false));
        await tester.pumpAndSettle();
        await tester.tap(find.text('展开完整大纲', skipOffstage: false));
        await tester.pumpAndSettle();
        expect(find.text('收起'), findsOneWidget);

        // Scroll to the bottom. Two drags, because a single one does not
        // always reach maxScrollExtent from wherever the taps left the list.
        await tester.drag(find.byType(ListView), const Offset(0, 5000));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(ListView), const Offset(0, -5000));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(ListView), const Offset(0, -5000));
        await tester.pumpAndSettle();

        // Scroll back. Both sections are rebuilt here; their State must still
        // hold the toggles.
        await tester.drag(find.byType(ListView), const Offset(0, 5000));
        await tester.pumpAndSettle();

        expect(find.text('弹幕关', skipOffstage: false), findsOneWidget);
        expect(find.text('收起', skipOffstage: false), findsOneWidget);

        await mockBloc.close();
      },
    );
  });

  group('VideoInfoView action failure surface', () {
    // A failed like used to be reported through `error`, which drives the
    // full-page "视频加载失败" replacement. The page was already showing the
    // video, so that message was both wrong and destructive. These cases pin
    // the split: `actionFailure` prompts, it does not replace the page.
    Widget mountWith(
      VideoBloc bloc, {
      Locale locale = const Locale('zh'),
      int? pageIndex,
    }) {
      return MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: Scaffold(
          body: BlocProvider<VideoBloc>.value(
            value: bloc,
            child: VideoInfoView(pageIndex: pageIndex),
          ),
        ),
      );
    }

    // The like metric's visible text is the formatted count, so locate it by
    // its label prefix instead of by exact label text.
    Finder likeButton() => find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          (widget.properties.label?.startsWith('点赞') ?? false),
    );
    VideoDetail sampleDetail() => VideoDetail(
      video: const VideoModel(
        id: 'BV1test',
        url: 'https://example.com/video',
        title: '测试视频标题',
      ),
      creator: const CreatorProfile(id: 'c1', name: '测试UP主'),
      likeCount: 10,
    );

    testWidgets('a failed write shows a prompt without replacing the page', (
      tester,
    ) async {
      final bloc = MockVideoBloc(VideoState(videoDetail: sampleDetail()));
      addTearDown(bloc.close);

      await tester.pumpWidget(mountWith(bloc));
      await tester.pumpAndSettle();

      // A bloc only notifies listeners on a state *transition*: mounting with
      // actionFailure already set produces no prompt, which is correct (nothing
      // failed during this mount). Drive the failure the way the bloc does.
      bloc.emit(
        bloc.state.copyWith(actionFailure: VideoActionFailure.favorite),
      );
      await tester.pumpAndSettle();

      expect(find.text('收藏失败'), findsOneWidget);
      // The detail is still on screen: the action buttons are still there and
      // the load-failure copy is absent.
      expect(likeButton(), findsOneWidget);
      expect(find.text('视频加载失败，请重试'), findsNothing);
    });

    testWidgets('a repeated identical message still prompts', (tester) async {
      // Two consecutive failures carry the same text. If actionFailure were not
      // in props, Equatable would collapse the second state into the first and
      // the user would only ever see one prompt.
      final bloc = MockVideoBloc(VideoState(videoDetail: sampleDetail()));
      addTearDown(bloc.close);

      await tester.pumpWidget(mountWith(bloc));
      await tester.pumpAndSettle();

      bloc.emit(
        bloc.state.copyWith(actionFailure: VideoActionFailure.favorite),
      );
      await tester.pumpAndSettle();
      expect(find.text('收藏失败'), findsOneWidget);

      // Clear it, and let the first SnackBar's auto-dismiss timer run out so
      // the second prompt is distinguishable from the first.
      bloc.emit(bloc.state.copyWith(actionFailure: null));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('收藏失败'), findsNothing);

      bloc.emit(
        bloc.state.copyWith(actionFailure: VideoActionFailure.favorite),
      );
      await tester.pumpAndSettle();
      expect(find.text('收藏失败'), findsOneWidget);
    });

    testWidgets('each write failure maps to its own localized prompt', (
      tester,
    ) async {
      final bloc = MockVideoBloc(VideoState(videoDetail: sampleDetail()));
      addTearDown(bloc.close);

      await tester.pumpWidget(mountWith(bloc));
      await tester.pumpAndSettle();

      for (final (failure, copy) in [
        (VideoActionFailure.favorite, '收藏失败'),
        (VideoActionFailure.follow, '关注失败'),
        (VideoActionFailure.localLibraryUnavailable, '本地数据不可用，操作未保存'),
      ]) {
        bloc.emit(bloc.state.copyWith(actionFailure: failure));
        await tester.pumpAndSettle();
        expect(find.text(copy), findsOneWidget, reason: '$failure');
        // Clear and let the prompt time out so the next one is distinguishable.
        bloc.emit(bloc.state.copyWith(actionFailure: null));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
        expect(find.text(copy), findsNothing, reason: '$failure');
      }
    });

    testWidgets('the prompt follows the active locale', (tester) async {
      // 文案来自 ARB：同一个失败在英文界面必须渲染英文，而不是硬编码的
      // 任何一种语言。
      final bloc = MockVideoBloc(VideoState(videoDetail: sampleDetail()));
      addTearDown(bloc.close);

      await tester.pumpWidget(mountWith(bloc, locale: const Locale('en')));
      await tester.pumpAndSettle();

      bloc.emit(
        bloc.state.copyWith(actionFailure: VideoActionFailure.favorite),
      );
      await tester.pumpAndSettle();

      expect(find.text('Favorite failed'), findsOneWidget);
      expect(find.text('收藏失败'), findsNothing);
    });

    testWidgets('a null actionFailure shows no prompt', (tester) async {
      final bloc = MockVideoBloc(VideoState(videoDetail: sampleDetail()));
      addTearDown(bloc.close);

      await tester.pumpWidget(mountWith(bloc));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsNothing);
      expect(likeButton(), findsOneWidget);
    });

    testWidgets('a load error still replaces the page', (tester) async {
      // The load-failure channel keeps its original behaviour; only the write
      // channel was split out.
      final bloc = MockVideoBloc(const VideoState(error: 'boom'));
      addTearDown(bloc.close);

      await tester.pumpWidget(mountWith(bloc));
      await tester.pumpAndSettle();

      expect(find.text('视频加载失败，请重试'), findsOneWidget);
      expect(likeButton(), findsNothing);
      // Without a video id there is nothing to retry, so no dead button.
      expect(find.byType(OutlinedButton), findsNothing);
    });

    testWidgets(
      'a rate-limited load error shows the rate-limit copy and a cooling-down retry',
      (tester) async {
        rateLimitNow = () => DateTime(2026, 1, 1);
        addTearDown(resetAllRateLimitCooldowns);

        final bloc = MockVideoBloc(
          VideoState(
            error: 'too many requests',
            videoId: 'BV1limited',
            detailFailure: const _RateLimited(),
          ),
        );
        addTearDown(bloc.close);

        await tester.pumpWidget(mountWith(bloc));
        await tester.pump();

        // 断言取 l10n 的值而不是中文字面量：golden 字体子集只保证已被使用的
        // 字符有字形，新增字面量会要求同步重切字体。
        final l10n = AppLocalizations.of(
          tester.element(find.byType(VideoInfoView)),
        )!;
        expect(find.text(l10n.rateLimitedRetryLater), findsOneWidget);
        expect(find.text(l10n.videoLoadFailed), findsNothing);
        // 冷静期内按钮不可点，否则重试只是立刻再撞一次同一堵墙。
        final retry = tester.widget<OutlinedButton>(
          find.byType(OutlinedButton),
        );
        expect(retry.onPressed, isNull);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets('load error retry reloads the same video and part', (
      tester,
    ) async {
      final bloc = MockVideoBloc(
        const VideoState(error: 'boom', videoId: 'BV1retry'),
      );
      addTearDown(bloc.close);

      await tester.pumpWidget(mountWith(bloc, pageIndex: 3));
      await tester.pumpAndSettle();

      // The copy says "try again", so a retry control must exist.
      final retry = find.widgetWithText(OutlinedButton, '重试');
      expect(retry, findsOneWidget);

      await tester.tap(retry);
      await tester.pump();

      expect(bloc.dispatched, [
        const LoadVideoDetail('BV1retry', pageIndex: 3),
      ]);
    });
  });

  group('VideoInfoView creator navigation', () {
    testWidgets('tapping the creator block navigates to the space route', (
      tester,
    ) async {
      final detail = VideoDetail(
        video: const VideoModel(
          id: 'BV1nav',
          url: 'https://example.com/nav',
          title: 'UP 主跳转测试',
          viewCount: 100,
        ),
        creator: const CreatorProfile(id: 'test_creator', name: '测试UP主'),
      );
      final bloc = MockVideoBloc(
        VideoState(isLoading: false, videoDetail: detail),
      );
      addTearDown(bloc.close);

      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              body: BlocProvider<VideoBloc>.value(
                value: bloc,
                child: const VideoInfoView(),
              ),
            ),
          ),
          GoRoute(
            path: '/space/:mid',
            builder: (context, state) =>
                Scaffold(body: Text('space:${state.pathParameters['mid']}')),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('测试UP主'));
      await tester.pumpAndSettle();

      expect(find.text('space:test_creator'), findsOneWidget);
    });

    testWidgets(
      'renders the collection entry with its title and count when the video has a playlist',
      (tester) async {
        final detail = VideoDetail(
          video: const VideoModel(
            id: 'BV1playlist',
            url: 'https://example.com/video',
            title: '带列表的视频',
          ),
          creator: const CreatorProfile(id: 'test_creator', name: '测试UP主'),
          playlist: const VideoPlaylistRef(
            id: '42:777',
            title: 'Flutter 播放列表',
            totalCount: 12,
          ),
        );
        final bloc = MockVideoBloc(
          VideoState(isLoading: false, videoDetail: detail),
        );
        addTearDown(bloc.close);

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: Scaffold(
              body: BlocProvider<VideoBloc>.value(
                value: bloc,
                child: const VideoInfoView(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Flutter 播放列表'), findsOneWidget);
        expect(find.text('12 个视频'), findsOneWidget);
      },
    );

    testWidgets('hides the collection entry when the video has no playlist', (
      tester,
    ) async {
      final detail = VideoDetail(
        video: const VideoModel(
          id: 'BV1noplaylist',
          url: 'https://example.com/video',
          title: '无列表视频',
        ),
        creator: const CreatorProfile(id: 'test_creator', name: '测试UP主'),
      );
      final bloc = MockVideoBloc(
        VideoState(isLoading: false, videoDetail: detail),
      );
      addTearDown(bloc.close);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: Scaffold(
            body: BlocProvider<VideoBloc>.value(
              value: bloc,
              child: const VideoInfoView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(AppIcons.playlistPlay), findsNothing);
    });

    testWidgets(
      'tapping the collection entry navigates to the playlist route',
      (tester) async {
        final detail = VideoDetail(
          video: const VideoModel(
            id: 'BV1playlist',
            url: 'https://example.com/video',
            title: '带列表的视频',
          ),
          creator: const CreatorProfile(id: 'test_creator', name: '测试UP主'),
          playlist: const VideoPlaylistRef(
            id: '42:777',
            title: 'Flutter 播放列表',
            totalCount: 3,
          ),
        );
        final bloc = MockVideoBloc(
          VideoState(isLoading: false, videoDetail: detail),
        );
        addTearDown(bloc.close);

        final router = GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => Scaffold(
                body: BlocProvider<VideoBloc>.value(
                  value: bloc,
                  child: const VideoInfoView(),
                ),
              ),
            ),
            GoRoute(
              path: '/playlist/:playlistId',
              builder: (context, state) => Scaffold(
                body: Text('playlist:${state.pathParameters['playlistId']}'),
              ),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
          ),
        );
        await tester.pumpAndSettle();

        final entry = find.text('Flutter 播放列表');
        await tester.ensureVisible(entry);
        await tester.tap(entry);
        await tester.pumpAndSettle();

        expect(find.text('playlist:42:777'), findsOneWidget);
      },
    );

    testWidgets(
      'collection entry exposes a screen-reader tap action that navigates',
      (tester) async {
        final semantics = tester.ensureSemantics();

        final detail = VideoDetail(
          video: const VideoModel(
            id: 'BV1playlist',
            url: 'https://example.com/video',
            title: '带列表的视频',
          ),
          creator: const CreatorProfile(id: 'test_creator', name: '测试UP主'),
          playlist: const VideoPlaylistRef(
            id: '42:777',
            title: 'Flutter 播放列表',
            totalCount: 3,
          ),
        );
        final bloc = MockVideoBloc(
          VideoState(isLoading: false, videoDetail: detail),
        );
        addTearDown(bloc.close);

        final router = GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => Scaffold(
                body: BlocProvider<VideoBloc>.value(
                  value: bloc,
                  child: const VideoInfoView(),
                ),
              ),
            ),
            GoRoute(
              path: '/playlist/:playlistId',
              builder: (context, state) => Scaffold(
                body: Text('playlist:${state.pathParameters['playlistId']}'),
              ),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
          ),
        );
        await tester.pumpAndSettle();

        final node = tester.getSemantics(
          find.bySemanticsLabel('播放列表: Flutter 播放列表'),
        );
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);

        node.owner!.performAction(node.id, SemanticsAction.tap);
        await tester.pumpAndSettle();

        expect(find.text('playlist:42:777'), findsOneWidget);
        semantics.dispose();
      },
    );
  });

  group('VideoInfoView header stats', () {
    Future<void> pumpHeader(WidgetTester tester, VideoDetail detail) async {
      final bloc = MockVideoBloc(
        VideoState(isLoading: false, videoDetail: detail),
      );
      addTearDown(bloc.close);
      await tester.pumpWidget(
        withSourceLocalizationResolvers(
          Provider<MediaSource>.value(
            value: const TestMediaSource(),
            child: MaterialApp(
              localizationsDelegates: const [
                ...AppLocalizations.localizationsDelegates,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('zh'),
              home: Scaffold(
                body: BlocProvider<VideoBloc>.value(
                  value: bloc,
                  child: const VideoInfoView(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('renders the counts, date and copyright the API returned', (
      tester,
    ) async {
      // given: a detail carrying every header field
      await pumpHeader(
        tester,
        VideoDetail(
          video: VideoModel(
            id: 'BV1realStats',
            url: 'https://example.com/video',
            title: '统计行绑定真实数据',
            viewCount: 123456,
            danmakuCount: 24000,
            uploadDate: DateTime.now().subtract(const Duration(days: 3)),
          ),
          creator: const CreatorProfile(
            id: 'creator_real',
            name: '真实UP主',
            subscribers: 4940,
          ),
          copyright: VideoCopyright.original,
        ),
      );

      // then: every segment shows the API value, not sample copy
      expect(find.text('12.3万 播放'), findsOneWidget);
      expect(find.text('2.4万 弹幕'), findsOneWidget);
      expect(find.text('3天前'), findsOneWidget);
      expect(find.text('原创'), findsOneWidget);
      expect(find.text('4940 粉丝'), findsOneWidget);
    });

    testWidgets('hides header segments the API did not provide', (
      tester,
    ) async {
      // given: a detail with only a title, id and view count
      await pumpHeader(
        tester,
        VideoDetail(
          video: const VideoModel(
            id: 'BV1sparse001',
            url: 'https://example.com/video',
            title: '缺失字段的视频',
            viewCount: 100,
          ),
          creator: const CreatorProfile(id: 'creator_sparse', name: '无关注数UP主'),
        ),
      );

      // then: nothing is invented for the missing fields
      expect(find.text('100 播放'), findsOneWidget);
      expect(find.text('原创'), findsNothing);
      expect(find.text('转载'), findsNothing);
      expect(find.text('2.4万 弹幕'), findsNothing);
      expect(find.text('1天前'), findsNothing);
      expect(find.text('4940 粉丝'), findsNothing);
      // the id chip still renders; fields are grouped by spacing only, so a
      // wrapped line can never start with an orphaned separator glyph.
      expect(find.text('BV1sparse001'), findsOneWidget);
      expect(find.text('·'), findsNothing);
      final viewLabel = tester.getRect(find.text('100 播放'));
      final idChip = tester.getRect(find.text('BV1sparse001'));
      expect(idChip.left, greaterThan(viewLabel.right));
    });

    testWidgets('does not print a source-internal id as a BV chip', (
      tester,
    ) async {
      // given: a YouTube video whose id is the 11-character internal videoId
      await pumpHeader(
        tester,
        VideoDetail(
          video: const VideoModel(
            id: 'dQw4w9WgXcQ',
            url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
            title: 'YouTube 视频',
            viewCount: 100,
          ),
          creator: const CreatorProfile(id: 'channel-1', name: 'NASA'),
        ),
      );

      // then: the chip labelled as a Bilibili BV number is gone, the rest stays
      expect(find.text('100 播放'), findsOneWidget);
      expect(find.text('dQw4w9WgXcQ'), findsNothing);
    });
  });

  group('playlist action injection', () {
    Future<void> pumpInfoView(
      WidgetTester tester, {
      required AddVideoToPlaylistCallback? onAddToPlaylist,
    }) async {
      final mockBloc = MockVideoBloc(
        VideoState(
          isLoading: false,
          videoDetail: VideoDetail(
            video: const VideoModel(
              id: 'BV1playlist',
              url: 'https://example.com/video',
              title: '播放列表动作测试',
              viewCount: 100,
            ),
            creator: const CreatorProfile(id: 'creator-1', name: 'UP 主'),
          ),
        ),
      );
      addTearDown(mockBloc.close);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: Scaffold(
            body: BlocProvider<VideoBloc>.value(
              value: mockBloc,
              child: _withSource(
                const _DanmakuMediaSource(),
                VideoInfoView(onAddToPlaylist: onAddToPlaylist),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'forwards the current source and video to the injected picker',
      (tester) async {
        // given: 路由层组装的选择器入口
        final semantics = tester.ensureSemantics();
        String? pickedSourceId;
        VideoModel? pickedVideo;
        await pumpInfoView(
          tester,
          onAddToPlaylist:
              (context, {required sourceId, required video}) async {
                pickedSourceId = sourceId;
                pickedVideo = video;
              },
        );

        // when: 点击操作栏的「加入播放列表」
        await tester.tap(find.bySemanticsLabel('加入播放列表 列表'));
        await tester.pumpAndSettle();

        // then: 选择器拿到当前来源与正在播放的视频
        expect(pickedSourceId, 'bilibili');
        expect(pickedVideo?.id, 'BV1playlist');

        semantics.dispose();
      },
    );

    testWidgets('stays inert when no picker is injected', (tester) async {
      // given: 未组装选择器（隔离 widget 测试、预览）
      final semantics = tester.ensureSemantics();
      await pumpInfoView(tester, onAddToPlaylist: null);

      // then: 按钮仍在操作栏里，但不响应点击
      final node = tester.widget<Semantics>(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.label == '加入播放列表 列表',
        ),
      );
      expect(node.properties.enabled, isFalse);
      expect(node.properties.onTap, isNull);

      semantics.dispose();
    });
  });

  group('danmaku capability gating', () {
    Future<void> pumpActions(WidgetTester tester, {MediaSource? source}) async {
      final mockBloc = MockVideoBloc(
        VideoState(
          isLoading: false,
          videoDetail: VideoDetail(
            video: const VideoModel(
              id: 'BV1danmaku',
              url: 'https://example.com/video',
              title: '弹幕开关测试',
              viewCount: 100,
              danmakuCount: 12,
            ),
            creator: const CreatorProfile(id: 'creator-1', name: 'UP 主'),
          ),
        ),
      );
      addTearDown(mockBloc.close);

      final view = const VideoInfoView();
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: Scaffold(
            body: BlocProvider<VideoBloc>.value(
              value: mockBloc,
              child: source == null ? view : _withSource(source, view),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('hides the toggle when the source has no danmaku', (
      tester,
    ) async {
      // given: 来源没有声明弹幕能力（YouTube 就是这样）
      await pumpActions(tester, source: const _NoDanmakuMediaSource());

      // then: 操作栏不提供只会翻转本地状态的弹幕开关
      expect(find.text('弹幕开'), findsNothing);
      expect(find.text('弹幕关'), findsNothing);
      // 其余动作照常渲染
      expect(find.byIcon(AppIcons.share), findsOneWidget);
    });

    testWidgets('keeps the toggle when the source declares danmaku', (
      tester,
    ) async {
      // given: 来源声明了弹幕能力
      await pumpActions(tester, source: const _DanmakuMediaSource());

      // then: 开关保留
      expect(find.text('弹幕开'), findsOneWidget);
    });

    testWidgets('hides the toggle when no source is provided at all', (
      tester,
    ) async {
      // given: 树里没有 MediaSource（测试或预览场景）
      await pumpActions(tester);

      // then: 能力未知时按不支持处理，不渲染开关
      expect(find.text('弹幕开'), findsNothing);
    });
  });

  group('danmaku toggle source of truth', () {
    late PreferencesDataSource preferences;

    setUp(() {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      preferences = PreferencesDataSource(
        sharedPreferences: SharedPreferencesAsync(),
      );
    });

    tearDown(() => preferences.dispose());

    Future<void> pumpActions(WidgetTester tester) async {
      final mockBloc = MockVideoBloc(
        VideoState(
          videoDetail: VideoDetail(
            video: const VideoModel(
              id: 'BV1danmakuToggle',
              url: 'https://example.com/video',
              title: '弹幕开关同步测试',
              viewCount: 100,
              danmakuCount: 12,
            ),
            creator: const CreatorProfile(id: 'creator-1', name: 'UP 主'),
          ),
        ),
      );
      addTearDown(mockBloc.close);

      await tester.pumpWidget(
        Provider<PreferencesDataSource>.value(
          value: preferences,
          child: MaterialApp(
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: Scaffold(
              body: BlocProvider<VideoBloc>.value(
                value: mockBloc,
                child: _withSource(
                  const _DanmakuMediaSource(),
                  const VideoInfoView(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the toggle persists the key the overlay reads', (
      tester,
    ) async {
      // 操作栏的开关和播放器浮层必须共用 PreferencesKey.danmakuEnabled：
      // 只翻转本地布尔量的话，浮层照画，按钮却显示「弹幕关」。
      await pumpActions(tester);
      expect(find.text('弹幕开'), findsOneWidget);

      await tester.tap(find.text('弹幕开'));
      await tester.pumpAndSettle();

      expect(find.text('弹幕关'), findsOneWidget);
      final stored = await preferences.get(PreferencesKey.danmakuEnabled);
      expect((stored as Success<bool, Exception>).success, isFalse);
    });

    testWidgets('a settings-page change updates the toggle', (tester) async {
      await pumpActions(tester);
      expect(find.text('弹幕开'), findsOneWidget);

      // 设置页写的是同一个 key；操作栏跟着变，而不是各存一份。
      await preferences.set(PreferencesKey.danmakuEnabled, false);
      await tester.pumpAndSettle();

      expect(find.text('弹幕关'), findsOneWidget);
    });
  });

  group('VideoInfoView reduced-motion durations', () {
    testWidgets(
      'collapses Motion-driven animations when animations are disabled',
      (tester) async {
        final mockDetail = VideoDetail(
          video: const VideoModel(
            id: 'BV1motion',
            url: 'https://example.com/video',
            title: '测试视频标题',
            desc: '这是一个用于测试的视频摘要说明文本，用于验证展开与收起交互',
            viewCount: 10000,
          ),
          creator: const CreatorProfile(id: 'test_creator', name: '测试UP主'),
        );
        final mockBloc = MockVideoBloc(
          VideoState(isLoading: false, videoDetail: mockDetail),
        );

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 800),
              disableAnimations: true,
            ),
            child: MaterialApp(
              localizationsDelegates: const [
                ...AppLocalizations.localizationsDelegates,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('zh'),
              // AppScaffold 读取 MediaQuery.disableAnimationsOf 刷新 $styles。
              home: AppScaffold(
                child: Scaffold(
                  body: BlocProvider<VideoBloc>.value(
                    value: mockBloc,
                    child: const VideoInfoView(),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        const reduced = Duration(milliseconds: 1);

        // 关注按钮：外层 AnimatedContainer 与图标 AnimatedSwitcher。
        final followButton = find.byWidgetPredicate((w) => w is ElevatedButton);
        expect(followButton, findsOneWidget);
        final followContainer = tester.widget<AnimatedContainer>(
          find
              .ancestor(
                of: followButton,
                matching: find.byType(AnimatedContainer),
              )
              .first,
        );
        expect(followContainer.duration, reduced);
        final followSwitcher = tester.widget<AnimatedSwitcher>(
          find.descendant(
            of: followButton,
            matching: find.byType(AnimatedSwitcher),
          ),
        );
        expect(followSwitcher.duration, reduced);

        // 简介 AnimatedSize（对齐方式固定 topCenter）。
        final synopsisSizes = tester
            .widgetList<AnimatedSize>(find.byType(AnimatedSize))
            .where((w) => w.alignment == Alignment.topCenter)
            .toList();
        expect(synopsisSizes, isNotEmpty);
        expect(
          synopsisSizes.every((w) => w.duration == reduced),
          isTrue,
          reason:
              'synopsis expand animation must collapse under reduced motion',
        );

        await mockBloc.close();

        // $styles 是全局静态量：恢复默认，避免污染同文件后续测试。
        await tester.pumpWidget(
          const MediaQuery(
            data: MediaQueryData(),
            child: MaterialApp(home: AppScaffold(child: SizedBox())),
          ),
        );
      },
    );
  });

  group('VideoInfoView creator subscription affordance', () {
    VideoDetail creatorDetail({
      required bool isSubscribed,
      String name = '测试UP主',
    }) => VideoDetail(
      video: const VideoModel(
        id: 'BV1creator',
        url: 'https://example.com/creator',
        title: '创作者订阅测试',
      ),
      creator: CreatorProfile(id: 'test_creator', name: name),
      isSubscribed: isSubscribed,
    );

    Future<MockVideoBloc> pumpCreatorRow(
      WidgetTester tester, {
      required bool isSubscribed,
      ThemeMode mode = ThemeMode.light,
      Size? viewSize,
      double textScale = 1,
      String creatorName = '测试UP主',
    }) async {
      if (viewSize != null) {
        tester.view.physicalSize = viewSize;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
      }
      final bloc = MockVideoBloc(
        VideoState(
          isLoading: false,
          videoDetail: creatorDetail(
            isSubscribed: isSubscribed,
            name: creatorName,
          ),
        ),
      );
      addTearDown(bloc.close);

      await tester.pumpWidget(
        MaterialApp(
          theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
          darkTheme: appThemeData(AppColors(BrandPalette.of(Brightness.dark))),
          themeMode: mode,
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: AppScaffold(
                child: Scaffold(
                  body: BlocProvider<VideoBloc>.value(
                    value: bloc,
                    child: const VideoInfoView(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return bloc;
    }

    testWidgets('hides the subscription badge when not subscribed', (
      tester,
    ) async {
      // 未关注也画「✓」会和右侧「+ 关注」按钮自相矛盾。
      await pumpCreatorRow(tester, isSubscribed: false);

      expect(find.byKey(const Key('creatorSubscriptionBadge')), findsNothing);
    });

    testWidgets('shows the subscription badge when subscribed', (tester) async {
      await pumpCreatorRow(tester, isSubscribed: true);

      expect(find.byKey(const Key('creatorSubscriptionBadge')), findsOneWidget);
    });

    testWidgets('dark-theme follow button uses onAccentFill and clears AA', (
      tester,
    ) async {
      // 回归守卫：此处曾误用恒白的 onScrim，深色主题下 accentFill 是浅色
      // primary，白字压浅蓝约 1.6:1。断言前景是配对角色而非裸色值。
      await pumpCreatorRow(tester, isSubscribed: false, mode: ThemeMode.dark);

      final button = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, '关注'),
      );
      final style = button.style!;
      final foreground = style.foregroundColor!.resolve(const <WidgetState>{})!;
      final background = style.backgroundColor!.resolve(const <WidgetState>{})!;

      expect(foreground, $styles.colors.onAccentFill);
      expect(foreground, isNot($styles.colors.onScrim));
      expect(
        Contrast.ratio(foreground, background),
        greaterThanOrEqualTo(Contrast.aaText),
        reason:
            'dark follow button contrast '
            '${Contrast.ratio(foreground, background).toStringAsFixed(2)}:1',
      );

      // $styles 是全局静态量：恢复默认，避免污染同文件后续测试。
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(),
          child: MaterialApp(home: AppScaffold(child: SizedBox())),
        ),
      );
    });

    testWidgets('a narrow column stacks the actions under the name', (
      tester,
    ) async {
      const longName = 'A very long creator name that must ellipsize';
      for (final isSubscribed in [false, true]) {
        await pumpCreatorRow(
          tester,
          isSubscribed: isSubscribed,
          viewSize: const Size(300, 600),
          textScale: 1.3,
          creatorName: longName,
        );

        expect(tester.takeException(), isNull);
        final name = tester.widget<Text>(find.text(longName));
        expect(name.maxLines, 1);
        expect(name.overflow, TextOverflow.ellipsis);
        // 操作区折到身份行下方，而不是和名称抢同一行宽度。
        final follow = find.widgetWithText(
          ElevatedButton,
          isSubscribed ? '已关注' : '关注',
        );
        expect(
          tester.getTopLeft(follow).dy,
          greaterThan(tester.getBottomLeft(find.text(longName)).dy),
        );
      }

      // $styles 是全局静态量：恢复默认，避免污染同文件后续测试。
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(),
          child: MaterialApp(home: AppScaffold(child: SizedBox())),
        ),
      );
    });
  });

  group('VideoInfoView creator link copy', () {
    Future<void> pumpCreator(
      WidgetTester tester, {
      required CreatorProfile creator,
    }) async {
      final bloc = MockVideoBloc(
        VideoState(
          isLoading: false,
          videoDetail: VideoDetail(
            video: const VideoModel(
              id: 'BV1link',
              url: 'https://example.com/link',
              title: '创作者链接测试',
            ),
            creator: creator,
          ),
        ),
      );
      addTearDown(bloc.close);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: Scaffold(
            body: BlocProvider<VideoBloc>.value(
              value: bloc,
              child: const VideoInfoView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    List<MethodCall> captureClipboard() {
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') calls.add(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      return calls;
    }

    testWidgets('copies the space URL the Bilibili source supplied', (
      tester,
    ) async {
      final clipboard = captureClipboard();
      await pumpCreator(
        tester,
        creator: const CreatorProfile(
          id: '123456',
          name: '测试UP主',
          profileUrl: 'https://space.bilibili.com/123456',
        ),
      );

      await tester.tap(find.byIcon(AppIcons.copy));
      await tester.pump();

      expect(clipboard, hasLength(1));
      expect(
        (clipboard.single.arguments as Map<Object?, Object?>)['text'],
        'https://space.bilibili.com/123456',
      );
    });

    testWidgets('copies a non-Bilibili profile URL verbatim', (tester) async {
      // 回归守卫：这里曾把 B 站空间页域名写死，YouTube 频道复制出
      // `space.bilibili.com/UC...` 这样的无效链接。
      final clipboard = captureClipboard();
      await pumpCreator(
        tester,
        creator: const CreatorProfile(
          id: 'UCuAXFkgsw1L7xaCfnd5JJOw',
          name: 'Rick Astley',
          profileUrl:
              'https://www.youtube.com/channel/UCuAXFkgsw1L7xaCfnd5JJOw',
        ),
      );

      await tester.tap(find.byIcon(AppIcons.copy));
      await tester.pump();

      expect(clipboard, hasLength(1));
      expect(
        (clipboard.single.arguments as Map<Object?, Object?>)['text'],
        'https://www.youtube.com/channel/UCuAXFkgsw1L7xaCfnd5JJOw',
      );
    });

    testWidgets('hides the copy action when the source has no profile URL', (
      tester,
    ) async {
      await pumpCreator(
        tester,
        creator: const CreatorProfile(id: 'test_creator', name: '测试UP主'),
      );

      // 没有主页链接时不能按平台名拼一个地址：入口整个不渲染。
      expect(find.byIcon(AppIcons.copy), findsNothing);
    });
  });
}

class const _NoDanmakuMediaSource() extends MediaSource {
  @override
  String get id => 'youtube';

  @override
  SourceCapabilities get capabilities => const SourceCapabilities();
}

class const _DanmakuMediaSource() extends MediaSource {
  @override
  String get id => 'bilibili';

  @override
  SourceCapabilities get capabilities => const SourceCapabilities(
    video: VideoCapabilities(danmaku: _DanmakuSource()),
  );
}

class const _DanmakuSource() extends DanmakuRemoteDataSource {
  @override
  String get sourceId => 'bilibili';

  @override
  Future<Result<List<DanmakuComment>, Exception>> getDanmaku(
    String videoId, {
    int? pageIndex,
  }) async => const Result.success(<DanmakuComment>[]);
}
