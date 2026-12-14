import 'package:app/feature/video/player/video_aspect_ratio.dart';
import 'package:media_kit/media_kit.dart';
import 'package:test/test.dart';

/// [VideoAspectRatioTracker] 的旋转与去重规则。
///
/// 竖拍视频以横尺寸编码、靠 `rotate` 元数据表达朝向，这段换算原先只能在
/// 真实播放器解出画面后间接观察。
void main() {
  late VideoAspectRatioTracker tracker;

  setUp(() => tracker = VideoAspectRatioTracker());

  tearDown(() => tracker.dispose());

  group('VideoAspectRatioTracker size', () {
    test('uses the display size when the player reports one', () {
      tracker.update(
        const VideoParams(dw: 1920, dh: 1080, w: 640, h: 360, aspect: 1.0),
      );

      expect(tracker.ratio, closeTo(16 / 9, 0.001));
    });

    test('falls back to the coded size without a display size', () {
      tracker.update(const VideoParams(w: 1280, h: 720));

      expect(tracker.ratio, closeTo(16 / 9, 0.001));
    });

    test('flips the ratio for a quarter-turn rotation', () {
      tracker.update(const VideoParams(w: 1920, h: 1080, rotate: 90));

      expect(tracker.ratio, closeTo(9 / 16, 0.001));
    });

    test('treats a negative quarter turn the same way', () {
      tracker.update(const VideoParams(w: 1920, h: 1080, rotate: -90));

      expect(tracker.ratio, closeTo(9 / 16, 0.001));
    });

    test('ignores a half turn', () {
      tracker.update(const VideoParams(w: 1920, h: 1080, rotate: 180));

      expect(tracker.ratio, closeTo(16 / 9, 0.001));
    });

    test('rejects a zero or negative size', () {
      tracker.update(const VideoParams(w: 0, h: 1080, aspect: 1.5));

      expect(tracker.ratio, closeTo(1.5, 0.001));
    });
  });

  group('VideoAspectRatioTracker declared aspect', () {
    test('uses the declared aspect when no size is known', () {
      tracker.update(const VideoParams(aspect: 2.0));

      expect(tracker.ratio, closeTo(2.0, 0.001));
    });

    test('flips the declared aspect for a quarter turn', () {
      tracker.update(const VideoParams(aspect: 16 / 9, rotate: 90));

      expect(tracker.ratio, closeTo(9 / 16, 0.001));
    });

    test('reports nothing when the declared aspect is not positive', () {
      tracker.update(const VideoParams(aspect: 0));

      expect(tracker.ratio, isNull);
    });
  });

  group('VideoAspectRatioTracker gating', () {
    test('drops updates while ignored', () {
      tracker.ignore();

      tracker.update(const VideoParams(w: 1920, h: 1080));

      expect(tracker.ratio, isNull);
      expect(tracker.isAccepting, isFalse);
    });

    test('accepts updates again after accept', () {
      tracker.ignore();
      tracker.accept();

      tracker.update(const VideoParams(w: 1920, h: 1080));

      expect(tracker.ratio, closeTo(16 / 9, 0.001));
    });
  });

  group('VideoAspectRatioTracker notifications', () {
    test('emits only when the ratio really changes', () async {
      final emitted = <double?>[];
      final subscription = tracker.changes.listen(emitted.add);
      addTearDown(subscription.cancel);

      tracker.update(const VideoParams(w: 1920, h: 1080));
      tracker.update(const VideoParams(w: 1920, h: 1080));
      await Future<void>.delayed(Duration.zero);

      expect(emitted, hasLength(1));
    });

    test('reset clears the ratio and notifies once', () async {
      final emitted = <double?>[];
      tracker.update(const VideoParams(w: 1920, h: 1080));
      final subscription = tracker.changes.listen(emitted.add);
      addTearDown(subscription.cancel);

      tracker.reset();
      tracker.reset();
      await Future<void>.delayed(Duration.zero);

      expect(tracker.ratio, isNull);
      expect(emitted, [null]);
    });
  });
}
