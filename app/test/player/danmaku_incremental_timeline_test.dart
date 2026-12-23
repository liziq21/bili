import 'package:app/player/danmaku/danmaku_live_feed.dart';
import 'package:app/player/danmaku/danmaku_painter.dart';
import 'package:app/player/danmaku/danmaku_settings.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _size = Size(800, 600);

DanmakuComment _comment(
  String content, {
  double startSeconds = 0,
  int? rowId,
  DanmakuMode mode = DanmakuMode.scrolling,
}) => DanmakuComment(
  startTime: Duration(microseconds: (startSeconds * 1e6).round()),
  mode: mode,
  fontSize: 25,
  colorArgb: 0xFFFFFF,
  content: content,
  rowId: rowId,
);

/// 把绘制槽位压成可比较的形状（[DanmakuComment] 没有值相等）。
List<(String, int, Duration)> _shape(List<DanmakuSlot> slots) => [
  for (final slot in slots)
    (slot.comment.content, slot.lane, slot.comment.startTime),
];

/// 覆盖一段滚动窗口的采样位置，用于逐帧比较两条时间线。
Iterable<double> _samplePositions() sync* {
  for (var position = 0.0; position <= 14.0; position += 0.5) {
    yield position;
  }
}

void main() {
  group('DanmakuIncrementalTimeline', () {
    test('matches DanmakuTimeline.build for the same ordered input', () {
      // Given 一份含同时间戳、空内容、超长文本与轨道饱和的有序输入。
      final comments = <DanmakuComment>[
        _comment('first', startSeconds: 0, rowId: 0),
        for (var i = 0; i < 20; i++)
          _comment('burst $i', startSeconds: 0, rowId: i),
        _comment(String.fromCharCode(0xE000), startSeconds: 0.2, rowId: 1),
        _comment('middle', startSeconds: 1, rowId: 0),
        _comment('long ${'x' * 200}', startSeconds: 3, rowId: 2),
        _comment('last', startSeconds: 6, rowId: 3),
      ];
      const settings = DanmakuSettings();

      // When 分别用全量与增量构建同一份输入。
      final full = DanmakuTimeline.build(
        comments: comments,
        size: _size,
        settings: settings,
      );
      final incremental = DanmakuIncrementalTimeline.build(
        comments: comments,
        size: _size,
        settings: settings,
      );

      // Then 排入的条目数与每一帧的可视窗口都完全一致。
      expect(incremental.scheduledCount, full.scheduledCount);
      for (final position in _samplePositions()) {
        expect(
          _shape(incremental.slotsAt(position)),
          _shape(full.slotsAt(position)),
          reason: 'position $position',
        );
      }
    });

    test('schedules nothing for an empty viewport like the full builder', () {
      // Given 一份正常输入。
      final comments = [
        _comment('a', startSeconds: 0, rowId: 0),
        _comment('b', startSeconds: 1, rowId: 1),
      ];
      const settings = DanmakuSettings();

      // When 用空视口构建全量与增量时间线。
      final incremental = DanmakuIncrementalTimeline.build(
        comments: comments,
        size: Size.zero,
        settings: settings,
      );
      final full = DanmakuTimeline.build(
        comments: comments,
        size: Size.zero,
        settings: settings,
      );

      // Then 两者都不排任何弹幕，增量构建与全量行为保持一致。
      expect(incremental.scheduledCount, 0);
      expect(full.scheduledCount, 0);
      expect(incremental.slotsAt(1), isEmpty);
    });

    test('returns false and keeps state for a non-monotonic append', () {
      // Given 时间线已有开始于 5 秒的弹幕。
      final timeline = DanmakuIncrementalTimeline(
        size: _size,
        settings: const DanmakuSettings(),
      )..append(_comment('later', startSeconds: 5, rowId: 0));

      // When 追加一条开始于 4 秒的弹幕。
      final accepted = timeline.append(
        _comment('earlier', startSeconds: 4, rowId: 1),
      );

      // Then 被拒绝且状态不变，调用方据此回退全量构建。
      expect(accepted, isFalse);
      expect(timeline.scheduledCount, 1);
      expect(_shape(timeline.slotsAt(6)).map((slot) => slot.$1), ['later']);
    });

    test('keeps on-screen comments on their lanes across a prune', () {
      // Given 两条同偏好轨道的弹幕，后一条因为前一条仍占轨而被挤到第 1 轨。
      final timeline =
          DanmakuIncrementalTimeline(
              size: _size,
              settings: const DanmakuSettings(),
            )
            ..append(_comment('leading', startSeconds: 0, rowId: 0))
            ..append(_comment('following', startSeconds: 0.5, rowId: 0));

      int laneOf(String content, double position) => timeline
          .slotsAt(position)
          .singleWhere((slot) => slot.comment.content == content)
          .lane;
      final before = laneOf('following', 2);

      // When 绘制到 8.3 秒裁剪掉开始早于窗口下界（0.3 秒）的前序弹幕。
      timeline.pruneBefore(8.3 - 8);

      // Then 仍在屏上的后一条保持原轨道，不会因为移除前序弹幕而跳行。
      expect(before, isNot(0));
      expect(laneOf('following', 8.3), before);
      // 对照：只从剩余弹幕全量重建会把它放回第 0 轨——增量路径避免了这次跳变。
      expect(
        DanmakuTimeline.build(
          comments: [_comment('following', startSeconds: 0.5, rowId: 0)],
          size: _size,
          settings: const DanmakuSettings(),
        ).slotsAt(8.3).single.lane,
        0,
      );
    });

    test('keeps the entry whose start equals the prune boundary', () {
      // Given 一条开始于 2 秒的弹幕。
      final timeline = DanmakuIncrementalTimeline(
        size: _size,
        settings: const DanmakuSettings(),
      )..append(_comment('boundary', startSeconds: 2, rowId: 0));

      // When 以该开始时刻为裁剪边界。
      timeline.pruneBefore(2);

      // Then 边界条目保留（窗口下界是开区间）。
      expect(timeline.retainedCount, 1);
      expect(timeline.slotsAt(3).map((slot) => slot.comment.content), [
        'boundary',
      ]);
    });

    test('bounds the retained buffer across a long append/prune stream', () {
      // Given 以 10 条/秒持续 100 秒的流，只保留 8 秒滚动窗口。
      final timeline = DanmakuIncrementalTimeline(
        size: _size,
        settings: const DanmakuSettings(),
      );
      var retainedPeak = 0;
      for (var i = 0; i < 1000; i++) {
        final now = i * 0.1;
        timeline.append(_comment('c $i', startSeconds: now, rowId: i));
        timeline.pruneBefore(now - 8);
        retainedPeak = timeline.retainedCount > retainedPeak
            ? timeline.retainedCount
            : retainedPeak;
      }

      // Then 保留条目被窗口约束，不随直播时长无限增长。
      expect(timeline.scheduledCount, greaterThan(50));
      expect(timeline.scheduledCount, lessThanOrEqualTo(1000));
      expect(retainedPeak, lessThan(120));
    });
  });

  group('DanmakuLiveFeed', () {
    test('exposes retained comments and absolute indices after pruning', () {
      // Given 追加 10 条从 0 开始、每秒一条的弹幕。
      final feed = DanmakuLiveFeed();
      for (var i = 0; i < 10; i++) {
        feed.append(_comment('c $i', startSeconds: i.toDouble()));
      }

      // When 裁掉开始早于 5 秒的弹幕。
      feed.pruneBefore(const Duration(seconds: 5));
      final snapshot = feed.snapshot();

      // Then 快照只保留 5..9 秒的条目，且按绝对序号可定位。
      expect(snapshot.length, 5);
      expect(snapshot.map((comment) => comment.content), [
        for (var i = 5; i < 10; i++) 'c $i',
      ]);
      expect(snapshot.commentAt(5).content, 'c 5');
      expect(snapshot.prunedThrough, 5);
      expect(snapshot.totalAppended, 10);
    });

    test('clear opens a new epoch and empties the retained view', () {
      // Given 缓冲里有几条弹幕。
      final feed = DanmakuLiveFeed()
        ..append(_comment('a', startSeconds: 0))
        ..append(_comment('b', startSeconds: 1));
      final epochBefore = feed.snapshot().epoch;

      // When 清空缓冲。
      feed.clear();
      final cleared = feed.snapshot();

      // Then 保留视图为空、代数前进，历史绝对序号仍然连续。
      expect(cleared.length, 0);
      expect(cleared.epoch, greaterThan(epochBefore));
      expect(cleared.prunedThrough, cleared.totalAppended);

      // And 之后追加的弹幕从头开始，绝对序号可定位。
      feed.append(_comment('c', startSeconds: 2));
      final again = feed.snapshot();
      expect(again.length, 1);
      expect(again.commentAt(again.totalAppended - 1).content, 'c');
    });

    test('compacts the backing store while keeping absolute indexing', () {
      // Given 100 条弹幕。
      final feed = DanmakuLiveFeed();
      for (var i = 0; i < 100; i++) {
        feed.append(_comment('c $i', startSeconds: i.toDouble()));
      }

      // When 裁掉前 90 条，触发物理回收前缀。
      feed.pruneBefore(const Duration(seconds: 90));
      final snapshot = feed.snapshot();

      // Then 剩余条目仍能按绝对序号读到正确内容。
      expect(snapshot.length, 10);
      expect(snapshot.retainedComments.map((c) => c.content), [
        for (var i = 90; i < 100; i++) 'c $i',
      ]);
      expect(snapshot.commentAt(95).content, 'c 95');
    });

    test('rejects absolute indexes outside the retained range', () {
      // Given 5 条弹幕，裁掉前 2 条。
      final feed = DanmakuLiveFeed();
      for (var i = 0; i < 5; i++) {
        feed.append(_comment('c $i', startSeconds: i.toDouble()));
      }
      feed.pruneBefore(const Duration(seconds: 2));
      final snapshot = feed.snapshot();

      // Then 保留区间内的序号可读，已裁剪或尚未追加的序号抛 RangeError。
      expect(snapshot.prunedThrough, 2);
      expect(snapshot.commentAt(2).content, 'c 2');
      expect(() => snapshot.commentAt(1), throwsRangeError);
      expect(
        () => snapshot.commentAt(snapshot.totalAppended),
        throwsRangeError,
      );
    });

    test('last is the latest-starting retained comment', () {
      // Given 追加、裁剪后仍有保留条目的缓冲。
      final feed = DanmakuLiveFeed();
      for (var i = 0; i < 5; i++) {
        feed.append(_comment('c $i', startSeconds: i.toDouble()));
      }
      feed.pruneBefore(const Duration(seconds: 2));

      // Then 最后一条的开始时刻等于保留条目的最大值，浮层据此判断是否清屏。
      final maxStart = feed
          .snapshot()
          .retainedComments
          .map((comment) => comment.startTime)
          .reduce((a, b) => a > b ? a : b);
      expect(feed.last!.startTime, maxStart);
      expect(feed.last!.content, 'c 4');
    });
  });

  group('DanmakuLayoutCache live path', () {
    const settings = DanmakuSettings();

    List<DanmakuSlot> liveSlots(
      DanmakuLayoutCache cache,
      DanmakuLiveFeedSnapshot snapshot,
      double position, {
      Size size = _size,
      DanmakuSettings style = settings,
    }) => cache.slotsAt(
      comments: snapshot,
      size: size,
      settings: style,
      positionSeconds: position,
    );

    test('appends incrementally instead of rebuilding each arrival', () {
      // Given 一个持续到达的直播流。
      final cache = DanmakuLayoutCache();
      final feed = DanmakuLiveFeed();

      // When 每到达一条就绘制一帧。
      for (var i = 0; i < 100; i++) {
        final now = i * 0.1;
        feed.append(_comment('c $i', startSeconds: now, rowId: i));
        final slots = liveSlots(cache, feed.snapshot(), now);
        // Then 每一帧与全量构建的结果一致。
        final expected = DanmakuTimeline.build(
          comments: feed.snapshot().retainedComments.toList(),
          size: _size,
          settings: settings,
        ).slotsAt(now);
        expect(_shape(slots), _shape(expected), reason: 'frame $i');
      }

      // And 只发生过一次全量重建，其余都是增量追加。
      expect(cache.buildCount, 1);
      expect(cache.liveAppendCount, greaterThan(0));
    });

    test('keeps on-screen lanes when the cache prunes by position', () {
      // Given 一条前序弹幕与一条因它仍占轨而被挤到第 1 轨的后续弹幕。
      final cache = DanmakuLayoutCache();
      final feed = DanmakuLiveFeed()
        ..append(_comment('leading', startSeconds: 0, rowId: 0))
        ..append(_comment('following', startSeconds: 0.5, rowId: 0));
      final snapshot = feed.snapshot();

      int laneOf(List<DanmakuSlot> slots, String content) =>
          slots.singleWhere((slot) => slot.comment.content == content).lane;
      final before = laneOf(liveSlots(cache, snapshot, 2), 'following');

      // When 绘制到 8.3 秒，窗口下界 0.3 秒使前序弹幕被裁掉。
      final after = laneOf(liveSlots(cache, snapshot, 8.3), 'following');

      // Then 仍在屏上的后续弹幕保持原轨道，不跳行。
      expect(before, isNot(0));
      expect(after, before);
    });

    test('rebuilds when the viewport size or settings change', () {
      // Given 一份已缓存的直播时间线。
      final cache = DanmakuLayoutCache();
      final feed = DanmakuLiveFeed()
        ..append(_comment('a', startSeconds: 0, rowId: 0))
        ..append(_comment('b', startSeconds: 1, rowId: 1));
      final snapshot = feed.snapshot();
      liveSlots(cache, snapshot, 2);
      expect(cache.buildCount, 1);

      // When 换成不同尺寸重新绘制。
      liveSlots(cache, snapshot, 2, size: const Size(320, 150));

      // Then 触发一次全量重建，结果与新尺寸下的全量构建一致。
      expect(cache.buildCount, 2);
      final expected = DanmakuTimeline.build(
        comments: snapshot.retainedComments.toList(),
        size: const Size(320, 150),
        settings: settings,
      ).slotsAt(2);
      expect(
        _shape(liveSlots(cache, snapshot, 2, size: const Size(320, 150))),
        _shape(expected),
      );

      // When 再换弹幕设置。
      liveSlots(
        cache,
        snapshot,
        2,
        size: const Size(320, 150),
        style: const DanmakuSettings(density: DanmakuDensity.dense),
      );
      // Then 再次全量重建。
      expect(cache.buildCount, 3);
    });

    test('falls back to a sorted full rebuild for out-of-order input', () {
      // Given 已按顺序排好的时间线。
      final cache = DanmakuLayoutCache();
      final feed = DanmakuLiveFeed()
        ..append(_comment('a', startSeconds: 1, rowId: 0))
        ..append(_comment('b', startSeconds: 2, rowId: 1))
        ..append(_comment('c', startSeconds: 3, rowId: 2));
      liveSlots(cache, feed.snapshot(), 3);
      expect(cache.buildCount, 1);

      // When 乱序追加一条开始更早的弹幕。
      feed.append(_comment('late', startSeconds: 2, rowId: 3));
      final snapshot = feed.snapshot();

      // Then 增量前提失效，回退全量构建，结果与排序后的全量构建一致。
      final slots = liveSlots(cache, snapshot, 3);
      expect(cache.buildCount, 2);
      final expected = DanmakuTimeline.build(
        comments: snapshot.retainedComments.toList(),
        size: _size,
        settings: settings,
      ).slotsAt(3);
      expect(_shape(slots), _shape(expected));
    });

    test('rebuilds when the position rewinds so retained comments return', () {
      // Given 两条分别在 0 秒和 5 秒到达、都仍在缓冲里的弹幕。
      final cache = DanmakuLayoutCache();
      final feed = DanmakuLiveFeed()
        ..append(_comment('early', startSeconds: 0, rowId: 0))
        ..append(_comment('late', startSeconds: 5, rowId: 1));
      final snapshot = feed.snapshot();

      // When 先绘制到 9 秒，早的一条已滑出窗口并被增量裁剪。
      expect(
        liveSlots(cache, snapshot, 9).map((slot) => slot.comment.content),
        ['late'],
      );
      expect(cache.buildCount, 1);

      // Then 系统时钟回退到 7 秒时，仍在缓冲里的早条应重新出现。
      // （复用同一快照实例，验证回退判定不依赖列表身份变化。）
      final rewound = liveSlots(cache, snapshot, 7);

      expect(rewound.map((slot) => slot.comment.content), ['early', 'late']);
      expect(cache.buildCount, 2);
      expect(
        _shape(rewound),
        _shape(
          DanmakuTimeline.build(
            comments: snapshot.retainedComments.toList(),
            size: _size,
            settings: settings,
          ).slotsAt(7),
        ),
      );
    });

    test('resets the timeline when the feed is cleared', () {
      // Given 一份已缓存的直播时间线。
      final cache = DanmakuLayoutCache();
      final feed = DanmakuLiveFeed()
        ..append(_comment('a', startSeconds: 0, rowId: 0));
      expect(liveSlots(cache, feed.snapshot(), 1), isNotEmpty);
      expect(cache.buildCount, 1);

      // When 清空缓冲后绘制一帧。
      feed.clear();
      expect(liveSlots(cache, feed.snapshot(), 2), isEmpty);

      // Then 全量重建为空时间线。
      expect(cache.buildCount, 2);

      // And 之后的新弹幕重新增量累积，不再触发全量重建。
      feed.append(_comment('b', startSeconds: 3, rowId: 1));
      expect(liveSlots(cache, feed.snapshot(), 3), isNotEmpty);
      expect(cache.buildCount, 2);
    });
  });
}
