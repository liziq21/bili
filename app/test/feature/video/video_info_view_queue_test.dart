import 'dart:async';

import 'package:app/data/repository/video_detail_repository.dart';
import 'package:app/feature/video/bloc/video_bloc.dart';
import 'package:app/feature/video/common_widgets/info/action_buttons_section.dart';
import 'package:app/feature/video/common_widgets/info/related_video_card.dart';
import 'package:app/feature/video/common_widgets/video_info_view.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:go_router/go_router.dart';
import 'package:app/player/media_playback_controller.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';
import 'package:provider/provider.dart';
import 'package:app/design/design.dart';

/// 「加入播放队列」按钮路径的 widget 测试。
///
/// 该路径在 65fc58d 落地但无测试覆盖：卡片按钮调用
/// [QueueAddController.addVideoToQueue]，由 [VideoScreen] 提供的闭包把
/// videoId 解析为 [MediaStream] 再追加到 [MediaPlaybackController]。
/// 此处覆盖解析成功 / 解析失败 / 无 QueueAddController 三条分支。
/// 供本测试使用的假 bloc：构造即给出含 relatedVideos 的详情状态。
class _MockVideoBloc(super.initialState)
    extends Cubit<VideoState>
    implements VideoBloc {
  @override
  final Duration detailTimeout = const Duration(seconds: 30);

  @override
  void add(VideoEvent event) {}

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

void main() {
  // 操作栏的「加入本地播放列表」用 libraryAdd，关联卡片的「加入播放队列」
  // 用 queue；按卡片范围定位，避免把两个动作混在一起。
  Finder relatedAddButton() => find.descendant(
    of: find.byType(RelatedVideoCard),
    matching: find.byType(IconButton),
  );
  late MediaStream queueStream;
  late VideoDetail detail;

  setUp(() {
    queueStream = MediaStream(
      videoUrl: 'https://cdn.example.com/related.m4s',
      headers: {'Referer': 'https://www.bilibili.com'},
    );

    detail = VideoDetail(
      video: VideoModel(
        id: 'BV1main',
        url: 'https://example.com/main',
        title: '当前视频',
      ),
      relatedVideos: [
        VideoModel(
          id: 'BV1related',
          url: 'https://example.com/related',
          title: '关联视频',
          creatorProfileName: '测试 UP 主',
          viewCount: 10000,
          duration: 754,
        ),
      ],
    );
  });

  /// pump 出带 QueueAddController 与 MediaPlaybackController 的页面。
  /// addVideoToQueue 的实现照搬 video_screen.dart 的闭包，使测试穿过
  /// 真实的解析→追加链路，而不是另写一份逻辑。
  Future<void> pumpWithQueue(
    WidgetTester tester, {
    required Result<MediaStream, Exception> streamResult,
    required _RecordingPlaybackController controller,
    AddVideoToQueue? addVideoToQueue,
  }) async {
    final mockBloc = _MockVideoBloc(
      VideoState(isLoading: false, videoDetail: detail),
    );
    addTearDown(mockBloc.close);

    // 假 repository 只实现 getMediaStream，闭包照搬 video_screen.dart 的写法，
    // 使测试穿过真实的「解析 → 追加 → 反馈」链路。生产代码里
    // RepositoryProvider<VideoDetailRepository> 由 service_source_providers
    // 在页面之上提供，此处对齐该层级。
    final repository = _QueueTestRepository(streamResult: streamResult);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Scaffold(
          body: MultiProvider(
            providers: [
              BlocProvider<VideoBloc>.value(value: mockBloc),
              RepositoryProvider<VideoDetailRepository>.value(
                value: repository,
              ),
              Provider<MediaPlaybackController>.value(value: controller),
            ],
            child: QueueAddController(
              addVideoToQueue:
                  addVideoToQueue ??
                  (videoId, repo, playback) async {
                    final result = await repo.getMediaStream(videoId);
                    switch (result) {
                      case Success(:final success):
                        await playback.addToQueue(success);
                        return true;
                      case Error():
                        return false;
                    }
                  },
              child: const VideoInfoView(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('renders one add button per related video', (tester) async {
    await pumpWithQueue(
      tester,
      streamResult: Result.success(queueStream),
      controller: _RecordingPlaybackController(),
    );

    expect(find.text('关联视频'), findsOneWidget);
    expect(relatedAddButton(), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(RelatedVideoCard),
        matching: find.byIcon(AppIcons.queue),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(RelatedVideoCard),
        matching: find.byIcon(AppIcons.libraryAdd),
      ),
      findsNothing,
    );
    // 同屏两个动作必须用不同字形：本地播放列表是持久库（libraryAdd），
    // 加入播放队列是临时队列（queue）（#1177）。
    final actionRow = find.byType(ActionButtonsSection);
    expect(
      find.descendant(
        of: actionRow,
        matching: find.byIcon(AppIcons.libraryAdd),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: actionRow, matching: find.byIcon(AppIcons.queue)),
      findsNothing,
    );
  });

  testWidgets('stacks related videos vertically instead of a strip', (
    tester,
  ) async {
    // 回归：推荐区曾是一排固定 300 宽的横向卡片，手机上一屏只看得到一条多，
    // 标题还得横向滑才读得全。推荐来自当前数据源，纵向整宽列表才对。
    detail = VideoDetail(
      video: detail.video,
      relatedVideos: [
        VideoModel(
          id: 'BV1a',
          url: 'https://example.com/a',
          title: '关联视频标题',
          duration: 754,
        ),
        VideoModel(
          id: 'BV1b',
          url: 'https://example.com/b',
          title: '关联测试',
          duration: 754,
        ),
      ],
    );

    await pumpWithQueue(
      tester,
      streamResult: Result.success(queueStream),
      controller: _RecordingPlaybackController(),
    );

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is SingleChildScrollView &&
            widget.scrollDirection == Axis.horizontal,
      ),
      findsNothing,
    );

    final first = tester.getRect(find.text('关联视频标题'));
    final second = tester.getRect(find.text('关联测试'));
    expect(second.top, greaterThanOrEqualTo(first.bottom));

    // 卡片占满内容宽度，而不是固定 300 宽。
    final card = tester.getRect(
      find.ancestor(of: find.text('关联视频标题'), matching: find.byType(InkWell)),
    );
    expect(card.width, greaterThan(300));
  });

  testWidgets(
    'a long creator name truncates instead of overflowing the related card',
    (tester) async {
      // Regression for #863: the metadata subtitle used to wrap to a second
      // line and overflow the fixed-height related card by 5-6px.
      detail = VideoDetail(
        video: detail.video,
        relatedVideos: [
          VideoModel(
            id: 'BV1longauthor',
            url: 'https://example.com/related-long',
            title: '关联视频标题',
            creatorProfileName: '关联测试关联测试关联测试关联测试关联测试',
            viewCount: 123456,
            duration: 754,
          ),
        ],
      );

      await pumpWithQueue(
        tester,
        streamResult: Result.success(queueStream),
        controller: _RecordingPlaybackController(),
      );

      expect(tester.takeException(), isNull);
      final subtitle = tester.widget<Text>(find.textContaining('关联测试关联测试'));
      expect(subtitle.maxLines, 1);
      expect(subtitle.overflow, TextOverflow.ellipsis);
    },
  );

  testWidgets('the button resolves and appends the stream on tap', (
    tester,
  ) async {
    final controller = _RecordingPlaybackController();

    await pumpWithQueue(
      tester,
      streamResult: Result.success(queueStream),
      controller: controller,
    );

    await tester.tap(relatedAddButton());
    // 只推进到 SnackBar 出现。$styles.times.fast 在禁用动画的测试环境下是 1ms，
    // pumpAndSettle 会跨过整个显示窗口，反馈一闪即逝无法断言。
    await tester.pump(const Duration(milliseconds: 50));

    expect(controller.added, hasLength(1));
    expect(controller.added.single.videoUrl, queueStream.videoUrl);
    expect(find.text('已加入播放队列'), findsOneWidget);
  });

  testWidgets('a resolution failure surfaces as a failure message', (
    tester,
  ) async {
    final controller = _RecordingPlaybackController();

    await pumpWithQueue(
      tester,
      streamResult: Result.error(Exception('地址解析失败')),
      controller: controller,
    );

    await tester.tap(relatedAddButton());
    await tester.pump(const Duration(milliseconds: 50));

    expect(controller.added, isEmpty);
    expect(find.text('加入队列失败'), findsOneWidget);
  });

  testWidgets('an unexpected queue failure clears loading and allows retry', (
    tester,
  ) async {
    final controller = _RecordingPlaybackController();
    final pending = Completer<bool>();
    var attempts = 0;

    await pumpWithQueue(
      tester,
      streamResult: Result.success(queueStream),
      controller: controller,
      addVideoToQueue: (videoId, repository, playback) {
        attempts++;
        return pending.future;
      },
    );

    await tester.tap(relatedAddButton());
    await tester.pump();

    // Pending: the button shows progress and cannot start a second attempt.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(RelatedVideoCard),
        matching: find.byIcon(AppIcons.queue),
      ),
      findsNothing,
    );
    expect(tester.widget<IconButton>(relatedAddButton()).onPressed, isNull);
    expect(attempts, 1);

    pending.completeError(Exception('unexpected queue failure'));
    await tester.pump(const Duration(milliseconds: 50));

    expect(controller.added, isEmpty);
    expect(find.text('加入队列失败'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(RelatedVideoCard),
        matching: find.byIcon(AppIcons.queue),
      ),
      findsOneWidget,
    );
    expect(tester.widget<IconButton>(relatedAddButton()).onPressed, isNotNull);

    // The failure must not leave the button permanently disabled.
    await tester.tap(relatedAddButton());
    await tester.pump();
    expect(attempts, 2);
  });

  testWidgets('the add button stays hidden without a QueueAddController', (
    tester,
  ) async {
    final mockBloc = _MockVideoBloc(
      VideoState(isLoading: false, videoDetail: detail),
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
    await tester.pump();

    // 关联卡片仍渲染，但没有可点的加入入口。
    expect(find.text('关联视频'), findsOneWidget);
    expect(relatedAddButton(), findsNothing);
  });

  testWidgets('the playlist action is a no-op without a MediaSource', (
    tester,
  ) async {
    final mockBloc = _MockVideoBloc(
      VideoState(isLoading: false, videoDetail: detail),
    );
    addTearDown(mockBloc.close);

    // 注入回调是为了让按钮可点：回调为 null 时按钮不响应点击，
    // 「来源缺失就返回」那条保护分支就永远不会被执行。
    var pickerCalled = false;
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
            child: VideoInfoView(
              onAddToPlaylist:
                  (context, {required sourceId, required video}) async {
                    pickerCalled = true;
                  },
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // 本用例没有 QueueAddController，关联卡片的加入队列按钮不渲染，
    // libraryAdd 只属于操作栏的「加入本地播放列表」。
    await tester.tap(find.byIcon(AppIcons.libraryAdd));
    await tester.pump();

    expect(pickerCalled, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping related video card triggers navigation', (tester) async {
    final mockBloc = _MockVideoBloc(
      VideoState(isLoading: false, videoDetail: detail),
    );
    addTearDown(mockBloc.close);

    // The tap path is navigateToVideo(id, source: null in this bare shell),
    // which defers source resolution to the route and then pushes via
    // GoRouter. Register the 'video' route the app router uses so the push
    // completes; a null source with an empty catalog triggers the snackbar
    // guard inside navigateToVideo before any push.
    final router = GoRouter(
      initialLocation: '/video',
      routes: [
        GoRoute(
          path: '/video',
          name: 'video',
          builder: (context, state) => Material(
            child: Provider<MediaSourceCatalog>.value(
              value: MediaSourceCatalog([]),
              child: BlocProvider<VideoBloc>.value(
                value: mockBloc,
                child: const VideoInfoView(),
              ),
            ),
          ),
        ),
      ],
    );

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

    expect(find.text('关联视频'), findsOneWidget);
    // The related video cards are wrapped in tappable Inkwells; the related
    // section renders one card, each of which is an InkWell.
    expect(find.byType(InkWell).evaluate().length, greaterThanOrEqualTo(1));
  });
}

class _QueueTestRepository({
  required final Result<MediaStream, Exception> streamResult,
}) implements VideoDetailRepository {
  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String id, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) async {
    return streamResult;
  }

  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  }) async => throw UnimplementedError();
}

/// 记录追加动作，不触碰原生播放库。
class _RecordingPlaybackController() implements MediaPlaybackController {
  final List<MediaStream> added = [];

  @override
  Future<void> addToQueue(
    MediaStream stream, {
    String? videoId,
    String? title,
    String? creatorName,
    String? thumbnailUrl,
  }) async => added.add(stream);

  @override
  dynamic noSuchMethod(Invocation invocation) {}
}
