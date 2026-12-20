import 'dart:async';
import 'dart:ui' show SemanticsAction;

import 'package:app/main.dart';
import 'package:app/feature/video/bloc/video_bloc.dart';
import 'package:app/feature/video/common_widgets/info/chapters_section.dart';
import 'package:app/feature/video/common_widgets/video_info_view.dart';
import 'package:app/player/media_playback_controller.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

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

  /// 模拟 bloc 推新状态（例如章节随后端数据到达）。
  void publish(VideoState state) => emit(state);
}

class _RecordingPlaybackController([
  final Duration duration = const Duration(seconds: 300),
]) implements MediaPlaybackController {
  this
    : _state = PlaybackState(
        isPlaying: false,
        isBuffering: false,
        position: Duration.zero,
        duration: duration,
      );

  Duration? seekedTo;

  /// `states` 被读取的次数：每次读取都会派生出一条新的时长流。
  int statesAccesses = 0;

  /// 对 `states` 的实际订阅次数：退订后重订会再计一次。
  int subscriptions = 0;

  late final StreamController<PlaybackState> _states =
      StreamController<PlaybackState>.broadcast(
        onListen: () => subscriptions++,
      );
  PlaybackState _state;

  @override
  PlaybackState get state => _state;

  @override
  Stream<PlaybackState> get states {
    statesAccesses++;
    return _states.stream;
  }

  /// 模拟播放器在打开媒体后把时长告诉 UI。
  void emitDuration(Duration value) {
    _state = PlaybackState(
      isPlaying: false,
      isBuffering: false,
      position: Duration.zero,
      duration: value,
    );
    _states.add(_state);
  }

  /// 模拟播放进度更新：duration 不变，只有 position 前进。
  void emitPosition(Duration position) {
    _state = PlaybackState(
      isPlaying: true,
      isBuffering: false,
      position: position,
      duration: _state.duration,
    );
    _states.add(_state);
  }

  @override
  Future<void> dispose() => _states.close();

  @override
  Future<void> seek(Duration position) async {
    seekedTo = position;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {}
}

void main() {
  late VideoDetail detail;

  setUp(() {
    detail = VideoDetail(
      video: VideoModel(
        id: 'BV1main',
        url: 'https://example.com/main',
        title: '测试视频',
      ),
      chapters: const [
        VideoChapter(title: '第一章', startSeconds: 0),
        VideoChapter(title: '总结', startSeconds: 83),
      ],
    );
  });

  testWidgets('renders chapters with Tooltip and Semantics', (tester) async {
    final mockBloc = _MockVideoBloc(
      VideoState(isLoading: false, videoDetail: detail),
    );
    addTearDown(mockBloc.close);
    final controller = _RecordingPlaybackController();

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
              Provider<MediaPlaybackController>.value(value: controller),
            ],
            child: const VideoInfoView(),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('章节'), findsOneWidget);
    expect(find.text('第一章'), findsOneWidget);
    expect(find.text('总结'), findsOneWidget);

    // Verify Tooltip widget exists with expected message
    final tooltipWidget = tester.widget(
      find.ancestor(of: find.text('总结'), matching: find.byType(Tooltip)),
    ) as Tooltip;
    expect(tooltipWidget.message, '1:23 总结');

    // Verify Semantics widget with button: true and label
    final semanticsWidget = tooltipWidget.child as Semantics;
    expect(semanticsWidget.properties.button, isTrue);
    expect(semanticsWidget.properties.label, '1:23 总结');
  });

  testWidgets('tapping chapter item triggers playback seek', (tester) async {
    final mockBloc = _MockVideoBloc(
      VideoState(isLoading: false, videoDetail: detail),
    );
    addTearDown(mockBloc.close);
    final controller = _RecordingPlaybackController();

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
              Provider<MediaPlaybackController>.value(value: controller),
            ],
            child: const VideoInfoView(),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('总结'));
    await tester.pump();

    expect(controller.seekedTo, const Duration(seconds: 83));
  });

  testWidgets('a chapter item seeks from a screen-reader tap action', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final mockBloc = _MockVideoBloc(
      VideoState(isLoading: false, videoDetail: detail),
    );
    addTearDown(mockBloc.close);
    final controller = _RecordingPlaybackController();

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
              Provider<MediaPlaybackController>.value(value: controller),
            ],
            child: const VideoInfoView(),
          ),
        ),
      ),
    );
    await tester.pump();

    final node = tester.getSemantics(find.bySemanticsLabel('1:23 总结'));
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);

    node.owner!.performAction(node.id, SemanticsAction.tap);
    await tester.pump();

    expect(controller.seekedTo, const Duration(seconds: 83));
    semantics.dispose();
  });

  testWidgets('chapters expose no tap action until the duration is known', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final mockBloc = _MockVideoBloc(
      VideoState(isLoading: false, videoDetail: detail),
    );
    addTearDown(mockBloc.close);
    final controller = _RecordingPlaybackController(Duration.zero);
    addTearDown(controller.dispose);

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
              Provider<MediaPlaybackController>.value(value: controller),
            ],
            child: const VideoInfoView(),
          ),
        ),
      ),
    );
    await tester.pump();

    final node = tester.getSemantics(find.bySemanticsLabel('1:23 总结'));
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);

    await tester.tap(find.text('总结'));
    await tester.pump();

    expect(controller.seekedTo, isNull);
    semantics.dispose();
  });

  testWidgets('a chapter becomes tappable once the duration arrives', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final mockBloc = _MockVideoBloc(
      VideoState(isLoading: false, videoDetail: detail),
    );
    addTearDown(mockBloc.close);
    final controller = _RecordingPlaybackController(Duration.zero);
    addTearDown(controller.dispose);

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
              Provider<MediaPlaybackController>.value(value: controller),
            ],
            child: const VideoInfoView(),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      tester
          .getSemantics(find.bySemanticsLabel('1:23 总结'))
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isFalse,
    );

    controller.emitDuration(const Duration(seconds: 300));
    // 流事件在下一帧才送达 StreamBuilder。
    await tester.pump();
    await tester.pump();

    final node = tester.getSemantics(find.bySemanticsLabel('1:23 总结'));
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);

    node.owner!.performAction(node.id, SemanticsAction.tap);
    await tester.pump();

    expect(controller.seekedTo, const Duration(seconds: 83));
    semantics.dispose();
  });

  testWidgets('position ticks do not rebuild the chapter list', (tester) async {
    // Given chapters rendered with a known duration (so they are seekable).
    final mockBloc = _MockVideoBloc(
      VideoState(isLoading: false, videoDetail: detail),
    );
    addTearDown(mockBloc.close);
    final controller = _RecordingPlaybackController();
    addTearDown(controller.dispose);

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
              Provider<MediaPlaybackController>.value(value: controller),
            ],
            child: const VideoInfoView(),
          ),
        ),
      ),
    );
    await tester.pump();

    // `distinct()` always forwards its first value, so the first position tick
    // still rebuilds once; settle that before measuring the steady state.
    controller.emitPosition(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump();
    // The chapter title Text is recreated only when the section rebuilds.
    final settledTitle = tester.widget<Text>(find.text('第一章'));

    // When further position ticks arrive, the duration it depends on is unchanged.
    controller.emitPosition(const Duration(seconds: 5));
    // 广播流事件在后续帧才送达 StreamBuilder。
    await tester.pump();
    await tester.pump();

    // Then the chapter list is not rebuilt: the Text instance is the same one.
    expect(
      identical(tester.widget<Text>(find.text('第一章')), settledTitle),
      isTrue,
    );

    // And a real duration change still rebuilds it.
    controller.emitDuration(const Duration(seconds: 999));
    await tester.pump();
    await tester.pump();
    expect(
      identical(tester.widget<Text>(find.text('第一章')), settledTitle),
      isFalse,
    );
  });

  testWidgets('renders chapters as ListTiles inside a surface-colored card', (
    tester,
  ) async {
    final mockBloc = _MockVideoBloc(
      VideoState(isLoading: false, videoDetail: detail),
    );
    addTearDown(mockBloc.close);
    final controller = _RecordingPlaybackController();
    addTearDown(controller.dispose);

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
              Provider<MediaPlaybackController>.value(value: controller),
            ],
            child: const VideoInfoView(),
          ),
        ),
      ),
    );
    await tester.pump();

    final card = tester.widget<Card>(find.byType(Card));
    // `Card.filled` 默认是 `surfaceContainerHighest`；信息块在设计中是
    // `surface`，迁移不能顺手换掉 token。
    expect(card.color, $styles.colors.surface);

    expect(find.byType(ListTile), findsNWidgets(2));
    for (final tile in find.byType(ListTile).evaluate()) {
      // ListTile 的 48dp 最小触控目标，原来的手写行只有约 28dp。
      expect(
        tester.getSize(find.byWidget(tile.widget)).height,
        greaterThanOrEqualTo(48),
      );
    }
  });

  testWidgets(
    'keeps the timestamp and title apart at 2x text on a narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      detail = VideoDetail(
        video: VideoModel(
          id: 'BV1main',
          url: 'https://example.com/main',
          title: '测试视频',
        ),
        chapters: const [VideoChapter(title: '第一章', startSeconds: 83)],
      );
      final mockBloc = _MockVideoBloc(
        VideoState(isLoading: false, videoDetail: detail),
      );
      addTearDown(mockBloc.close);
      final controller = _RecordingPlaybackController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: Scaffold(
                body: MultiProvider(
                  providers: [
                    BlocProvider<VideoBloc>.value(value: mockBloc),
                    Provider<MediaPlaybackController>.value(value: controller),
                  ],
                  child: const VideoInfoView(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      final timeRect = tester.getRect(find.text('1:23'));
      final titleRect = tester.getRect(find.text('第一章'));
      expect(timeRect.right, lessThanOrEqualTo(titleRect.left));
      expect(titleRect.right, lessThanOrEqualTo(320));
    },
  );

  testWidgets('a long chapter timestamp is not clipped to 44dp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(300, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    detail = VideoDetail(
      video: VideoModel(
        id: 'BV1main',
        url: 'https://example.com/main',
        title: '测试视频',
      ),
      chapters: const [
        VideoChapter(title: '第一章', startSeconds: 0),
        VideoChapter(title: '长章节', startSeconds: 5025),
      ],
    );
    final mockBloc = _MockVideoBloc(
      VideoState(isLoading: false, videoDetail: detail),
    );
    addTearDown(mockBloc.close);
    final controller = _RecordingPlaybackController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: Scaffold(
              body: MultiProvider(
                providers: [
                  BlocProvider<VideoBloc>.value(value: mockBloc),
                  Provider<MediaPlaybackController>.value(value: controller),
                ],
                child: const VideoInfoView(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final time = tester.getSize(find.text('1:23:45'));
    // 时间列只保证 44dp 下限，长 h:mm:ss 必须按内容变宽。
    expect(time.width, greaterThan(44));
    // 单行高度，而不是在 44dp 里折成三行。
    expect(time.height, lessThan(40));
  });

  testWidgets('renders nothing without chapters and needs no controller', (
    tester,
  ) async {
    // Given a detail without chapters and no MediaPlaybackController in scope.
    final bloc = _MockVideoBloc(
      VideoState(
        isLoading: false,
        videoDetail: VideoDetail(
          video: const VideoModel(
            id: 'BV1main',
            url: 'https://example.com/main',
            title: '测试视频',
          ),
          chapters: const [],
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
            child: const ChaptersSection(),
          ),
        ),
      ),
    );
    await tester.pump();

    // Then nothing is rendered and the missing controller is not a problem.
    expect(tester.takeException(), isNull);
    expect(find.text('章节'), findsNothing);
    expect(find.byType(StreamBuilder<Duration>), findsNothing);
  });

  group('duration stream lifetime', () {
    Widget mount({
      required _MockVideoBloc bloc,
      required MediaPlaybackController controller,
      Locale locale = const Locale('zh'),
    }) => MaterialApp(
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      home: Scaffold(
        body: MultiProvider(
          providers: [
            BlocProvider<VideoBloc>.value(value: bloc),
            Provider<MediaPlaybackController>.value(value: controller),
          ],
          child: const VideoInfoView(),
        ),
      ),
    );

    /// 章节行是否可跳转，取自带该章节语义标签的节点。
    bool canSeekChapter(WidgetTester tester) => tester
        .widgetList<Semantics>(find.byType(Semantics))
        .firstWhere((node) => node.properties.label == '1:23 总结')
        .properties
        .button!;

    Stream<Duration> durationsOf(WidgetTester tester) => tester
        .widget<StreamBuilder<Duration>>(
          find.descendant(
            of: find.byType(ChaptersSection),
            matching: find.byType(StreamBuilder<Duration>),
          ),
        )
        .stream!;

    testWidgets('a parent rebuild reuses the duration stream', (tester) async {
      // Given chapters rendered against one controller.
      final bloc = _MockVideoBloc(
        VideoState(isLoading: false, videoDetail: detail),
      );
      addTearDown(bloc.close);
      final controller = _RecordingPlaybackController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(mount(bloc: bloc, controller: controller));
      await tester.pump();

      final stream = durationsOf(tester);
      final accesses = controller.statesAccesses;
      final subscriptions = controller.subscriptions;
      expect(accesses, 1);
      expect(subscriptions, 1);

      // When the locale changes, which rebuilds the section through
      // `AppLocalizations` without touching the controller.
      await tester.pumpWidget(
        mount(bloc: bloc, controller: controller, locale: const Locale('en')),
      );
      await tester.pumpAndSettle();

      // Then the rebuild happened but the derived stream was not recreated.
      expect(find.text('Chapters'), findsOneWidget);
      expect(identical(durationsOf(tester), stream), isTrue);
      expect(controller.statesAccesses, accesses);
      expect(controller.subscriptions, subscriptions);
    });

    testWidgets('swapping the controller switches the duration stream', (
      tester,
    ) async {
      // Given chapters that cannot seek because the player has no duration.
      final bloc = _MockVideoBloc(
        VideoState(isLoading: false, videoDetail: detail),
      );
      addTearDown(bloc.close);
      final silent = _RecordingPlaybackController(Duration.zero);
      addTearDown(silent.dispose);

      await tester.pumpWidget(mount(bloc: bloc, controller: silent));
      await tester.pump();
      final stream = durationsOf(tester);

      expect(canSeekChapter(tester), isFalse);
      await tester.tap(find.text('总结'));
      await tester.pump();
      expect(silent.seekedTo, isNull);

      // When the controller instance is replaced by one that knows the duration.
      final ready = _RecordingPlaybackController(const Duration(seconds: 300));
      addTearDown(ready.dispose);
      await tester.pumpWidget(mount(bloc: bloc, controller: ready));
      await tester.pump();

      // Then the section moved to the new controller's stream, dropped the old
      // duration snapshot and can seek again.
      expect(ready.statesAccesses, 1);
      expect(identical(durationsOf(tester), stream), isFalse);
      expect(canSeekChapter(tester), isTrue);

      await tester.tap(find.text('总结'));
      await tester.pump();
      expect(ready.seekedTo, const Duration(seconds: 83));
    });
  });
}
