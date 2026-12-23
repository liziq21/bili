import 'dart:async';

import 'package:app/data/repository/danmaku_repository.dart';
import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/feature/live/live_danmaku_overlay.dart';
import 'package:app/player/danmaku/danmaku_painter.dart';
import 'package:app/player/danmaku/danmaku_settings.dart';
import 'package:app/player/media_playback_controller.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:clock/clock.dart';
import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart' show Result;
import 'package:provider/provider.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class _FakePlaybackController() implements MediaPlaybackController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDanmakuRepository() implements DanmakuRepository {
  final Map<int, StreamController<DanmakuComment>> _controllers = {};
  final List<int> requestedRooms = [];

  StreamController<DanmakuComment> controllerFor(int roomId) => _controllers
      .putIfAbsent(roomId, () => StreamController<DanmakuComment>.broadcast());

  @override
  Stream<DanmakuComment> liveDanmaku(int roomId) {
    requestedRooms.add(roomId);
    return controllerFor(roomId).stream;
  }

  @override
  Future<Result<List<DanmakuComment>, Exception>> getDanmaku(
    String videoId, {
    int? pageIndex,
  }) async => const Result.success(<DanmakuComment>[]);
}

DanmakuComment _comment(String content) => DanmakuComment(
  startTime: Duration.zero,
  mode: DanmakuMode.scrolling,
  fontSize: 25,
  colorArgb: 0xFFFFFF,
  content: content,
);

/// Only the painter whose delegate is [DanmakuPainter] belongs to the overlay;
/// MaterialApp and Scaffold paint through their own [CustomPaint] widgets.
final _overlayPainter = find.byWidgetPredicate(
  (widget) => widget is CustomPaint && widget.painter is DanmakuPainter,
);

DanmakuPainter _painterOf(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(_overlayPainter);
  return paint.painter! as DanmakuPainter;
}

LiveDanmakuOverlayState _overlayState(WidgetTester tester) =>
    tester.state<LiveDanmakuOverlayState>(
      find.byType(LiveDanmakuOverlay, skipOffstage: false),
    );

/// Advances the fake clock by [span] without drawing, then reports whether
/// anything scheduled a frame.
///
/// A timer that keeps calling `setState` at 20 Hz leaves a frame scheduled; a
/// stopped timer leaves none.
Future<bool> _schedulesFrameWithin(WidgetTester tester, Duration span) async {
  await tester.binding.delayed(span);
  final scheduled = tester.binding.hasScheduledFrame;
  await tester.pump();
  return scheduled;
}

/// Drives the real `flutter/lifecycle` channel so the test covers the
/// [WidgetsBindingObserver] registration, not just the handler method.
Future<void> _setAppLifecycleState(AppLifecycleState state) async {
  final message = const StringCodec().encodeMessage(state.toString());
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage('flutter/lifecycle', message, (_) {});
}

void main() {
  late _FakeDanmakuRepository repository;
  late PreferencesDataSource preferences;
  late MediaPlaybackController controller;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    repository = _FakeDanmakuRepository();
    preferences = PreferencesDataSource();
    controller = _FakePlaybackController();
  });

  tearDown(() {
    preferences.dispose();
    for (final room in repository.requestedRooms.toSet()) {
      repository.controllerFor(room).close();
    }
  });

  Widget appFor(int roomId, {double? aspectRatio}) => MaterialApp(
    localizationsDelegates: const [
      ...AppLocalizations.localizationsDelegates,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Provider<PreferencesDataSource>.value(
      value: preferences,
      child: Provider<DanmakuRepository>.value(
        value: repository,
        child: Scaffold(
          body: Stack(
            children: [
              LiveDanmakuOverlay(
                controller: controller,
                roomId: roomId,
                aspectRatio: aspectRatio,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  testWidgets('renders an incoming live danmaku comment', (tester) async {
    await tester.pumpWidget(appFor(7));
    await tester.pumpAndSettle();

    repository.controllerFor(7).add(_comment('hello live'));
    await tester.pump();
    await tester.pump();

    expect(
      _painterOf(tester).comments.map((c) => c.content),
      contains('hello live'),
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('clips the layer to the centered video rect', (tester) async {
    await tester.pumpWidget(appFor(7, aspectRatio: 16 / 9));
    await tester.pumpAndSettle();

    repository.controllerFor(7).add(_comment('clipped'));
    await tester.pump();
    await tester.pump();

    final aspect = find.ancestor(
      of: _overlayPainter,
      matching: find.byType(AspectRatio),
    );
    expect(aspect, findsOneWidget);
    final aspectRect = tester.getRect(aspect);
    expect(aspectRect.width / aspectRect.height, closeTo(16 / 9, 0.01));
    expect(aspectRect.center.dx, closeTo(400, 0.5));

    final clip = find.ancestor(
      of: _overlayPainter,
      matching: find.byType(ClipRect),
    );
    expect(clip, findsOneWidget);
    final clipRect = tester.getRect(clip);
    expect(clipRect.left, greaterThanOrEqualTo(aspectRect.left));
    expect(clipRect.right, lessThanOrEqualTo(aspectRect.right));
    expect(clipRect.top, greaterThanOrEqualTo(aspectRect.top));
    expect(clipRect.bottom, lessThanOrEqualTo(aspectRect.bottom));

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('cancels the repository subscription when disposed', (
    tester,
  ) async {
    await tester.pumpWidget(appFor(7));
    await tester.pumpAndSettle();

    expect(repository.controllerFor(7).hasListener, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());

    expect(repository.controllerFor(7).hasListener, isFalse);
  });

  testWidgets('resubscribes and clears comments when the room changes', (
    tester,
  ) async {
    await tester.pumpWidget(appFor(7));
    await tester.pumpAndSettle();

    repository.controllerFor(7).add(_comment('room seven'));
    await tester.pump();
    await tester.pump();
    expect(
      _painterOf(tester).comments.map((c) => c.content),
      contains('room seven'),
    );

    await tester.pumpWidget(appFor(8));
    await tester.pump();

    expect(repository.controllerFor(7).hasListener, isFalse);
    expect(repository.controllerFor(8).hasListener, isTrue);
    // Comments from the previous room must not leak into the new room.
    expect(
      find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is DanmakuPainter,
      ),
      findsNothing,
    );

    repository.controllerFor(8).add(_comment('room eight'));
    await tester.pump();
    await tester.pump();

    final contents = _painterOf(tester).comments.map((c) => c.content);
    expect(contents, contains('room eight'));
    expect(contents, isNot(contains('room seven')));

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('stops repainting once the last comment scrolls out', (
    tester,
  ) async {
    await withClock(tester.binding.clock, () async {
      await tester.pumpWidget(appFor(7));
      await tester.pumpAndSettle();

      repository.controllerFor(7).add(_comment('short lived'));
      await tester.pump();
      await tester.pump();
      expect(_overlayPainter, findsOneWidget);

      // The default scroll duration is 8s: the comment is still on screen well
      // before that, and gone shortly after it.
      await tester.pump(const Duration(seconds: 5));
      expect(_overlayPainter, findsOneWidget);
      expect(_overlayState(tester).isTickerRunning, isTrue);

      await tester.pump(const Duration(seconds: 4));
      expect(_overlayPainter, findsNothing);
      expect(_overlayState(tester).isTickerRunning, isFalse);
      expect(
        await _schedulesFrameWithin(tester, const Duration(milliseconds: 200)),
        isFalse,
      );

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('keeps the lane history while a comment is still scrolling', (
    tester,
  ) async {
    await withClock(tester.binding.clock, () async {
      await tester.pumpWidget(appFor(7));
      await tester.pumpAndSettle();

      repository.controllerFor(7).add(_comment('first'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      repository.controllerFor(7).add(_comment('second'));
      await tester.pump();
      await tester.pump();
      final comments = _painterOf(tester).comments;

      // At 10.5s the first comment has left the screen but the second one is
      // still scrolling until 11s. Rebuilding the timeline from a pruned list
      // here would hand the second comment a different lane mid-scroll, so the
      // overlay must keep passing the same list instance to the painter.
      await tester.pump(const Duration(milliseconds: 7500));

      expect(_painterOf(tester).comments, same(comments));

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('stops repainting when danmaku is switched off', (tester) async {
    await withClock(tester.binding.clock, () async {
      await tester.pumpWidget(appFor(7));
      await tester.pumpAndSettle();

      repository.controllerFor(7).add(_comment('still on screen'));
      await tester.pump();
      await tester.pump();
      expect(_overlayPainter, findsOneWidget);

      await preferences.set(PreferencesKey.danmakuEnabled, false);
      await tester.pump();
      await tester.pump();

      expect(_overlayPainter, findsNothing);
      expect(_overlayState(tester).isTickerRunning, isFalse);
      expect(
        await _schedulesFrameWithin(tester, const Duration(milliseconds: 200)),
        isFalse,
      );

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('applies a density change to the live overlay', (tester) async {
    await withClock(tester.binding.clock, () async {
      await tester.pumpWidget(appFor(7));
      await tester.pumpAndSettle();
      repository.controllerFor(7).add(_comment('density'));
      await tester.pump();
      await tester.pump();
      expect(_painterOf(tester).settings.density, DanmakuDensity.standard);

      // 面板里选密集档后，正在播放的直播浮层立即按新密度重排。
      await preferences.set(PreferencesKey.danmakuDensity, 'dense');
      await tester.pump();
      await tester.pump();

      expect(_painterOf(tester).settings.density, DanmakuDensity.dense);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('stops repainting while another route covers the live page', (
    tester,
  ) async {
    await withClock(tester.binding.clock, () async {
      await tester.pumpWidget(appFor(7));
      await tester.pumpAndSettle();

      repository.controllerFor(7).add(_comment('behind a dialog'));
      await tester.pump();
      await tester.pump();
      expect(_overlayState(tester).isTickerRunning, isTrue);

      // The route's Overlay turns TickerMode off for the entry underneath an
      // opaque route, so the ticker must stop even though comments remain.
      // Push a real route so the test exercises that signal end to end.
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push(
          PageRouteBuilder<void>(
            opaque: true,
            transitionDuration: Duration.zero,
            pageBuilder: (_, _, _) => const Scaffold(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(_overlayState(tester).isTickerRunning, isFalse);
      expect(
        await _schedulesFrameWithin(tester, const Duration(milliseconds: 200)),
        isFalse,
      );

      // A comment arriving while covered must accumulate without scheduling a
      // frame; it shows up on the next visible build.
      repository.controllerFor(7).add(_comment('arrives while covered'));
      await tester.pump();
      expect(
        await _schedulesFrameWithin(tester, const Duration(milliseconds: 200)),
        isFalse,
      );

      // Popping the covering route resumes the 20 Hz ticker while the comments
      // still scroll.
      navigator.pop();
      await tester.pump();
      await tester.pump();
      expect(_overlayState(tester).isTickerRunning, isTrue);
      expect(
        _painterOf(tester).comments.map((c) => c.content),
        contains('arrives while covered'),
      );

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('stops repainting while the app is in the background', (
    tester,
  ) async {
    await withClock(tester.binding.clock, () async {
      await tester.pumpWidget(appFor(7));
      await tester.pumpAndSettle();

      repository.controllerFor(7).add(_comment('in the background'));
      await tester.pump();
      await tester.pump();
      expect(_overlayState(tester).isTickerRunning, isTrue);

      // Desktop window focus loss reports `inactive` while the window is still
      // visible; the ticker must keep running.
      await _setAppLifecycleState(AppLifecycleState.inactive);
      await tester.pump();
      expect(_overlayState(tester).isTickerRunning, isTrue);

      await _setAppLifecycleState(AppLifecycleState.paused);
      await tester.pump();
      expect(_overlayState(tester).isTickerRunning, isFalse);
      expect(
        await _schedulesFrameWithin(tester, const Duration(milliseconds: 200)),
        isFalse,
      );

      await _setAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump();
      expect(_overlayState(tester).isTickerRunning, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('drops expired comments when the app returns to the foreground', (
    tester,
  ) async {
    await withClock(tester.binding.clock, () async {
      await tester.pumpWidget(appFor(7));
      await tester.pumpAndSettle();

      repository.controllerFor(7).add(_comment('gone after background'));
      await tester.pump();
      await tester.pump();
      expect(_overlayPainter, findsOneWidget);

      await _setAppLifecycleState(AppLifecycleState.paused);
      await tester.pump();

      // Time passes while backgrounded past the 8s scroll duration. Nothing
      // rebuilds on resume, so the overlay must clear the stale painter itself.
      await tester.binding.delayed(const Duration(seconds: 12));

      await _setAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump();

      expect(_overlayPainter, findsNothing);
      expect(_overlayState(tester).isTickerRunning, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('appends live danmaku incrementally instead of rebuilding', (
    tester,
  ) async {
    await withClock(tester.binding.clock, () async {
      await tester.pumpWidget(appFor(7));
      await tester.pumpAndSettle();

      const arrivals = 100;
      for (var i = 0; i < arrivals; i++) {
        repository.controllerFor(7).add(_comment('live $i'));
        await tester.pump(const Duration(milliseconds: 20));
      }
      final painter = _painterOf(tester);
      final layout = painter.cache!.layout;
      // Before the fix every arrival replaced the list instance and forced a
      // full timeline rebuild (buildCount grew with arrivals). The incremental
      // path rebuilds once for the first frame, then appends.
      expect(layout.buildCount, lessThanOrEqualTo(2));
      expect(layout.buildCount, lessThan(arrivals));
      // More than the first rebuild's entry proves incremental appends kept
      // happening, and the latest arrival reaching the painter proves later
      // comments are not dropped.
      expect(layout.liveAppendCount, greaterThan(1));
      expect(painter.comments.last.content, 'live 99');

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
