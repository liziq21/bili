import 'dart:async';
import 'dart:ui' show SemanticsAction, Tristate;

import 'package:app/data/repository/video_detail_repository.dart';
import 'package:app/feature/video/bloc/video_bloc.dart';
import 'package:app/feature/video/common_widgets/quality_picker_chip.dart';
import 'package:app/player/media_playback_controller.dart';
import 'package:app/ui/common/quality_chip.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';
import 'package:app/design/design.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';

Future<void> _pumpQualityPicker(WidgetTester tester, MediaStream stream) async {
  final repository = _RecordingVideoDetailRepository();
  final bloc = VideoBloc(repository: repository);
  final controller = _RecordingPlaybackController();
  addTearDown(bloc.close);
  addTearDown(controller.dispose);

  bloc.add(const LoadVideoDetail('video'));
  await tester.pump();
  await tester.pump();

  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: BlocProvider.value(
          value: bloc,
          child: RepositoryProvider<VideoDetailRepository>.value(
            value: repository,
            child: QualityPickerChip(controller: controller, stream: stream),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'lists same-height bitrate variants and selects the exact stream',
    (tester) async {
      final repository = _RecordingVideoDetailRepository();
      final bloc = VideoBloc(repository: repository);
      final controller = _RecordingPlaybackController();
      addTearDown(bloc.close);
      addTearDown(controller.dispose);

      bloc.add(const LoadVideoDetail('video'));
      await tester.pump();
      await tester.pump();

      final stream = MediaStream(
        videoUrl: 'https://cdn.example/high.m4s',
        height: 1080,
        bitrate: 4_000_000,
        streamId: 80,
        qualityLabel: '1080P high',
        alternatives: [
          MediaQualityOption(
            height: 1080,
            label: '1080P low',
            streamId: 81,
            bitrate: 1_000_000,
          ),
          MediaQualityOption(
            height: 720,
            label: '720P',
            streamId: 32,
            bitrate: 2_000_000,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: BlocProvider.value(
              value: bloc,
              child: RepositoryProvider<VideoDetailRepository>.value(
                value: repository,
                child: QualityPickerChip(
                  controller: controller,
                  stream: stream,
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('1080P high'));
      await tester.pumpAndSettle();

      // The chip remains behind the modal, so the current label is rendered
      // once in each layer.
      expect(find.text('1080P high'), findsNWidgets(2));
      expect(find.text('1080P low'), findsOneWidget);
      expect(find.text('1.0 Mbps'), findsOneWidget);
      expect(find.text('720P'), findsOneWidget);
      expect(find.byIcon(AppIcons.check), findsOneWidget);

      await tester.tap(find.text('1080P low'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      expect(repository.lastRequest, ('video', 1080, 81, null));
      expect(bloc.state.mediaStream?.streamId, 81);
      expect(controller.openedStreams, isEmpty);
    },
  );

  testWidgets('keeps the part number when re-resolving the address', (
    tester,
  ) async {
    final repository = _RecordingVideoDetailRepository();
    final bloc = VideoBloc(repository: repository);
    final controller = _RecordingPlaybackController();
    addTearDown(bloc.close);
    addTearDown(controller.dispose);

    bloc.add(const LoadVideoDetail('video'));
    await tester.pump();
    await tester.pump();

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: BlocProvider.value(
            value: bloc,
            child: RepositoryProvider<VideoDetailRepository>.value(
              value: repository,
              child: QualityPickerChip(
                controller: controller,
                pageIndex: 2,
                stream: MediaStream(
                  videoUrl: 'https://cdn.example/high.m4s',
                  height: 1080,
                  qualityLabel: '1080P high',
                  alternatives: [
                    MediaQualityOption(height: 720, label: '720P'),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('1080P high'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('720P'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));

    expect(repository.lastRequest, (
      'video',
      720,
      null,
      2,
    ), reason: 'dropping the part index would restart at the first part');
  });

  testWidgets('drops rows whose rendered label and bitrate are identical', (
    tester,
  ) async {
    await _pumpQualityPicker(
      tester,
      MediaStream(
        videoUrl: 'https://cdn.example/high.m4s',
        height: 1080,
        bitrate: 3_000_000,
        streamId: 80,
        qualityLabel: '1080P',
        alternatives: [
          // 两个码率经一位小数格式化后都是 0.1 Mbps。
          MediaQualityOption(
            height: 360,
            label: '360P',
            streamId: 16,
            bitrate: 119_861,
          ),
          MediaQualityOption(
            height: 360,
            label: '360P',
            streamId: 17,
            bitrate: 105_025,
          ),
          MediaQualityOption(
            height: 360,
            label: '360P',
            streamId: 18,
            bitrate: 400_000,
          ),
        ],
      ),
    );

    await tester.tap(find.text('1080P'));
    await tester.pumpAndSettle();

    // 渲染结果相同的两行 360P 只保留一行；不同码率的两档都保留。
    expect(find.text('360P'), findsNWidgets(2));
    expect(find.text('0.1 Mbps'), findsOneWidget);
    expect(find.text('0.4 Mbps'), findsOneWidget);
    expect(find.byType(ListTile), findsNWidgets(3));
  });

  testWidgets('keeps streams that differ only by codec', (tester) async {
    await _pumpQualityPicker(
      tester,
      MediaStream(
        videoUrl: 'https://cdn.example/high.m4s',
        height: 1080,
        bitrate: 3_000_000,
        streamId: 80,
        qualityLabel: '1080P',
        alternatives: [
          MediaQualityOption(
            height: 720,
            label: '720P',
            streamId: 64,
            bitrate: 1_000_000,
            codecs: 'avc1.640028',
            frameRate: '30',
          ),
          MediaQualityOption(
            height: 720,
            label: '720P',
            streamId: 65,
            bitrate: 1_000_000,
            codecs: 'hev1.1.6.L120.90',
            frameRate: '30',
          ),
        ],
      ),
    );

    await tester.tap(find.text('1080P'));
    await tester.pumpAndSettle();

    expect(find.text('720P'), findsNWidgets(2));
    expect(find.text('1.0 Mbps | AVC | 30 fps'), findsOneWidget);
    expect(find.text('1.0 Mbps | HEVC | 30 fps'), findsOneWidget);
  });

  testWidgets('keeps height order after the current row replaces a duplicate', (
    tester,
  ) async {
    await _pumpQualityPicker(
      tester,
      MediaStream(
        videoUrl: 'https://cdn.example/high.m4s',
        height: 360,
        bitrate: 200_000,
        streamId: 16,
        qualityLabel: 'HD',
        alternatives: [
          MediaQualityOption(
            height: 720,
            label: 'HD',
            streamId: 64,
            bitrate: 200_000,
          ),
          MediaQualityOption(
            height: 480,
            label: 'HD',
            streamId: 32,
            bitrate: 500_000,
          ),
        ],
      ),
    );

    await tester.tap(find.text('HD'));
    await tester.pumpAndSettle();

    expect(find.text('HD'), findsNWidgets(3));
    final higherY = tester.getTopLeft(find.text('0.5 Mbps')).dy;
    final currentY = tester.getTopLeft(find.text('0.2 Mbps')).dy;
    expect(higherY, lessThan(currentY));
  });

  testWidgets('the sheet title aligns with the option text', (tester) async {
    await _pumpQualityPicker(
      tester,
      MediaStream(
        videoUrl: 'https://cdn.example/high.m4s',
        height: 1080,
        bitrate: 4_000_000,
        streamId: 80,
        qualityLabel: '1080P',
        alternatives: [
          MediaQualityOption(
            height: 720,
            label: '720P',
            streamId: 64,
            bitrate: 2_000_000,
          ),
        ],
      ),
    );

    await tester.tap(find.text('1080P'));
    await tester.pumpAndSettle();

    final titleX = tester.getTopLeft(find.text('Select quality')).dx;
    final optionX = tester.getTopLeft(find.text('720P')).dx;
    expect((titleX - optionX).abs(), lessThan(0.5));
  });

  testWidgets('the current quality row is announced as selected', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pumpQualityPicker(
      tester,
      MediaStream(
        videoUrl: 'https://cdn.example/high.m4s',
        height: 1080,
        bitrate: 4_000_000,
        streamId: 80,
        qualityLabel: '1080P',
        alternatives: [
          MediaQualityOption(
            height: 720,
            label: '720P',
            streamId: 64,
            bitrate: 2_000_000,
          ),
        ],
      ),
    );

    await tester.tap(find.text('1080P'));
    await tester.pumpAndSettle();

    // 对勾图标对读屏不可见，选中状态必须写进语义树。
    expect(
      tester
          .getSemantics(find.text('1080P').last)
          .getSemanticsData()
          .flagsCollection
          .isSelected,
      Tristate.isTrue,
    );
    expect(
      tester
          .getSemantics(find.text('720P').last)
          .getSemanticsData()
          .flagsCollection
          .isSelected,
      Tristate.isFalse,
    );
    semantics.dispose();
  });

  testWidgets('the chip opens the picker from a screen-reader tap action', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final repository = _RecordingVideoDetailRepository();
    final bloc = VideoBloc(repository: repository);
    final controller = _RecordingPlaybackController();
    addTearDown(bloc.close);
    addTearDown(controller.dispose);

    bloc.add(const LoadVideoDetail('video'));
    await tester.pump();
    await tester.pump();

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: BlocProvider.value(
            value: bloc,
            child: RepositoryProvider<VideoDetailRepository>.value(
              value: repository,
              child: QualityPickerChip(
                controller: controller,
                stream: MediaStream(
                  videoUrl: 'https://cdn.example/high.m4s',
                  height: 1080,
                  qualityLabel: '1080P high',
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final node = tester.getSemantics(
      find.bySemanticsLabel('Select quality 1080P high'),
    );
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);

    node.owner!.performAction(node.id, SemanticsAction.tap);
    await tester.pumpAndSettle();

    expect(find.text('1080P high'), findsNWidgets(2));
    semantics.dispose();
  });

  testWidgets(
    'switching quality replaces the playing queue item, not the route video',
    (tester) async {
      final repository = _RecordingVideoDetailRepository();
      final bloc = VideoBloc(repository: repository);
      final routeStream = MediaStream(
        videoUrl: 'https://cdn.example/route.m4s',
        height: 1080,
        streamId: 80,
        qualityLabel: '1080P',
        alternatives: [
          MediaQualityOption(height: 720, label: '720P', streamId: 64),
        ],
      );
      final secondStream = MediaStream(
        videoUrl: 'https://cdn.example/second.m4s',
        height: 360,
        streamId: 16,
        qualityLabel: '360P',
        alternatives: [
          MediaQualityOption(height: 720, label: '720P', streamId: 64),
        ],
      );
      final controller = _QueueRecordingPlaybackController([
        PlaybackQueueItem(id: 'item-1', videoId: 'video', stream: routeStream),
        PlaybackQueueItem(
          id: 'item-2',
          videoId: 'other-video',
          stream: secondStream,
        ),
      ], 1);
      addTearDown(bloc.close);
      addTearDown(controller.dispose);

      bloc.add(const LoadVideoDetail('video'));
      await tester.pump();
      await tester.pump();

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: BlocProvider.value(
              value: bloc,
              child: RepositoryProvider<VideoDetailRepository>.value(
                value: repository,
                child: QualityPickerChip(
                  controller: controller,
                  stream: routeStream,
                  pageIndex: 2,
                  routeVideoId: 'video',
                ),
              ),
            ),
          ),
        ),
      );

      // 队列已切到第二条，画质按钮应显示当前条目而不是起播条目。
      expect(find.text('360P'), findsOneWidget);

      await tester.tap(find.byType(QualityChip));
      await tester.pumpAndSettle();
      await tester.tap(find.text('720P').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      expect(
        repository.lastRequest,
        ('other-video', 720, 64, null),
        reason: 'the playing item id must be used, and a non-route item has no part index',
      );
      expect(controller.replacements, hasLength(1));
      expect(controller.replacements.single.index, 1);
      expect(controller.replacements.single.stream.height, 720);
      expect(controller.replacements.single.itemId, 'item-2');
      expect(
        controller.replacements.single.expectedStreamUrl,
        secondStream.videoUrl,
      );
      expect(controller.queueItems, hasLength(2));
      expect(controller.queueItems.first.stream.videoUrl, routeStream.videoUrl);
      expect(
        controller.openedStreams,
        isEmpty,
        reason: 'single-item open would drop the appended queue',
      );
    },
  );

  testWidgets(
    'keeps the route part index when the route video plays in a queue',
    (tester) async {
      final repository = _RecordingVideoDetailRepository();
      final bloc = VideoBloc(repository: repository);
      final routeStream = MediaStream(
        videoUrl: 'https://cdn.example/route.m4s',
        height: 1080,
        streamId: 80,
        qualityLabel: '1080P',
        alternatives: [
          MediaQualityOption(height: 720, label: '720P', streamId: 64),
        ],
      );
      final controller = _QueueRecordingPlaybackController([
        PlaybackQueueItem(id: 'item-1', videoId: 'video', stream: routeStream),
        PlaybackQueueItem(
          id: 'item-2',
          videoId: 'other-video',
          stream: MediaStream(
            videoUrl: 'https://cdn.example/second.m4s',
            height: 360,
          ),
        ),
      ], 0);
      addTearDown(bloc.close);
      addTearDown(controller.dispose);

      bloc.add(const LoadVideoDetail('video'));
      await tester.pump();
      await tester.pump();

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: BlocProvider.value(
              value: bloc,
              child: RepositoryProvider<VideoDetailRepository>.value(
                value: repository,
                child: QualityPickerChip(
                  controller: controller,
                  stream: routeStream,
                  pageIndex: 2,
                  routeVideoId: 'video',
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byType(QualityChip));
      await tester.pumpAndSettle();
      await tester.tap(find.text('720P').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      expect(repository.lastRequest, ('video', 720, 64, 2));
      expect(controller.replacements, hasLength(1));
      expect(controller.replacements.single.index, 0);
      expect(controller.replacements.single.itemId, 'item-1');
      expect(
        controller.replacements.single.expectedStreamUrl,
        routeStream.videoUrl,
      );
      expect(controller.queueItems, hasLength(2));
      expect(controller.openedStreams, isEmpty);
    },
  );

  testWidgets('the quality button follows the item the queue switched to', (
    tester,
  ) async {
    final repository = _RecordingVideoDetailRepository();
    final bloc = VideoBloc(repository: repository);
    final routeStream = MediaStream(
      videoUrl: 'https://cdn.example/route.m4s',
      height: 1080,
      streamId: 80,
      qualityLabel: '1080P',
      alternatives: [
        MediaQualityOption(height: 720, label: '720P', streamId: 64),
      ],
    );
    final controller = _QueueRecordingPlaybackController([
      PlaybackQueueItem(id: 'item-1', videoId: 'video', stream: routeStream),
      PlaybackQueueItem(
        id: 'item-2',
        videoId: 'other-video',
        stream: MediaStream(
          videoUrl: 'https://cdn.example/second.m4s',
          height: 360,
          streamId: 16,
          qualityLabel: '360P',
        ),
      ),
    ], 0);
    addTearDown(bloc.close);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: BlocProvider.value(
            value: bloc,
            child: RepositoryProvider<VideoDetailRepository>.value(
              value: repository,
              child: QualityPickerChip(
                controller: controller,
                stream: routeStream,
                routeVideoId: 'video',
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('1080P'), findsOneWidget);

    controller.switchTo(1);
    await tester.pump();

    expect(find.text('360P'), findsOneWidget);
    expect(find.text('1080P'), findsNothing);
  });

  testWidgets('drops a quality chosen for an item the queue already left', (
    tester,
  ) async {
    final repository = _RecordingVideoDetailRepository();
    final bloc = VideoBloc(repository: repository);
    final routeStream = MediaStream(
      videoUrl: 'https://cdn.example/route.m4s',
      height: 1080,
      streamId: 80,
      qualityLabel: '1080P',
      alternatives: [
        MediaQualityOption(height: 720, label: '720P', streamId: 64),
      ],
    );
    final controller = _QueueRecordingPlaybackController([
      PlaybackQueueItem(id: 'item-1', videoId: 'video', stream: routeStream),
      PlaybackQueueItem(
        id: 'item-2',
        videoId: 'other-video',
        stream: MediaStream(
          videoUrl: 'https://cdn.example/second.m4s',
          height: 360,
          streamId: 16,
          qualityLabel: '360P',
          alternatives: [
            MediaQualityOption(height: 720, label: '720P', streamId: 64),
          ],
        ),
      ),
    ], 0);
    addTearDown(bloc.close);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: BlocProvider.value(
            value: bloc,
            child: RepositoryProvider<VideoDetailRepository>.value(
              value: repository,
              child: QualityPickerChip(
                controller: controller,
                stream: routeStream,
                routeVideoId: 'video',
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(QualityChip));
    await tester.pumpAndSettle();

    // 菜单还停在第一条的选项上时，播放器自动播到了下一条。
    controller.switchTo(1);
    await tester.pump();

    await tester.tap(find.text('720P').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));

    expect(repository.lastRequest, isNull);
    expect(controller.replacements, isEmpty);
  });

  testWidgets('keeps a queue appended while a single-item quality resolves', (
    tester,
  ) async {
    final repository = _RecordingVideoDetailRepository()
      ..gate = Completer<void>();
    final bloc = VideoBloc(repository: repository);
    final routeStream = MediaStream(
      videoUrl: 'https://cdn.example/route.m4s',
      height: 1080,
      streamId: 80,
      qualityLabel: '1080P',
      alternatives: [
        MediaQualityOption(height: 720, label: '720P', streamId: 64),
      ],
    );
    final controller = _QueueRecordingPlaybackController([
      PlaybackQueueItem(id: 'item-1', videoId: 'video', stream: routeStream),
    ], 0)..active = false;
    addTearDown(bloc.close);
    addTearDown(controller.dispose);

    bloc.add(const LoadVideoDetail('video'));
    await tester.pump();
    await tester.pump();

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: BlocProvider.value(
            value: bloc,
            child: RepositoryProvider<VideoDetailRepository>.value(
              value: repository,
              child: QualityPickerChip(
                controller: controller,
                stream: routeStream,
                routeVideoId: 'video',
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(QualityChip));
    await tester.pumpAndSettle();
    await tester.tap(find.text('720P').last);
    await tester.pump();

    expect(repository.lastRequest, ('video', 720, 64, null));

    // 解析在途时用户又追加了视频，控制器把队列激活。
    controller.active = true;
    repository.gate!.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));

    expect(controller.replacements, hasLength(1));
    expect(controller.replacements.single.index, 0);
    expect(controller.replacements.single.itemId, 'item-1');
    expect(
      controller.replacements.single.expectedStreamUrl,
      routeStream.videoUrl,
    );
    expect(
      controller.openedStreams,
      isEmpty,
      reason: 'a single-item state change would clear the appended queue',
    );
  });
}

class _QueueRecordingPlaybackController(
  final List<PlaybackQueueItem> items,
  final int initialIndex,
) extends MediaPlaybackController {
  late final List<PlaybackQueueItem> _items = [...items];
  late PlaybackState _queueState = _stateFor(initialIndex);

  PlaybackState _stateFor(int index) => PlaybackState(
    isPlaying: true,
    isBuffering: false,
    position: const Duration(seconds: 30),
    duration: const Duration(minutes: 2),
    queueLength: _items.length,
    currentIndex: index,
    currentItemId: _items[index].id ?? '',
  );
  final StreamController<PlaybackState> _statesController =
      StreamController.broadcast();
  final List<
    ({int index, MediaStream stream, String? itemId, String? expectedStreamUrl})
  >
  replacements = [];
  final List<MediaStream> openedStreams = [];

  /// 模拟单条播放（[false]）与队列播放（[true]）。
  bool active = true;

  @override
  PlaybackState get state => _queueState;

  @override
  Stream<PlaybackState> get states => _statesController.stream;

  @override
  List<PlaybackQueueItem> get queueItems => List.unmodifiable(_items);

  @override
  bool get isQueueActive => active;

  @override
  MediaStream? get currentStream => _items[_queueState.currentIndex].stream;

  /// 模拟播放器切到下一条。
  void switchTo(int index) {
    _queueState = _stateFor(index);
    _statesController.add(_queueState);
  }

  @override
  Future<void> replaceQueueItemStream(
    int index,
    MediaStream stream, {
    String? itemId,
    String? expectedStreamUrl,
  }) async {
    replacements.add((
      index: index,
      stream: stream,
      itemId: itemId,
      expectedStreamUrl: expectedStreamUrl,
    ));
    _items[index] = _items[index].copyWith(stream: stream);
    _statesController.add(_queueState);
  }

  @override
  Future<void> dispose() async {
    await _statesController.close();
    await super.dispose();
  }

  @override
  Future<void> open(
    MediaStream stream, {
    String? videoId,
    String? title,
    String? creatorName,
    String? thumbnailUrl,
  }) async {
    openedStreams.add(stream);
  }
}

class _RecordingPlaybackController() extends MediaPlaybackController {
  final List<MediaStream> openedStreams = [];

  @override
  Future<void> open(
    MediaStream stream, {
    String? videoId,
    String? title,
    String? creatorName,
    String? thumbnailUrl,
  }) async {
    openedStreams.add(stream);
  }
}

class _RecordingVideoDetailRepository() implements VideoDetailRepository {
  (String, int?, int?, int?)? lastRequest;

  /// 非空时解析会等它完成，用来模拟请求在途时发生的状态变化。
  Completer<void>? gate;

  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(String id) async =>
      Result.success(
        VideoDetail(
          video: VideoModel(
            id: id,
            title: 'Video',
            url: 'https://example.com/$id',
          ),
        ),
      );

  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String id, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) async {
    lastRequest = (id, preferHeight, preferStreamId, pageIndex);
    if (gate != null) await gate!.future;
    return Result.success(
      MediaStream(
        videoUrl: 'https://cdn.example/low.m4s',
        height: preferHeight,
        streamId: preferStreamId,
      ),
    );
  }
}
