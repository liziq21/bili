import 'dart:collection';
import 'dart:ui' as ui;

import 'package:app/player/danmaku/danmaku_painter.dart';
import 'package:app/player/danmaku/danmaku_settings.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _size = Size(800, 600);
const _lineHeight = 27.0;

const _colors = (onScrim: Color(0xFFFFFFFF), outline: Color(0xFF000000));

final class _CountingComments(final List<DanmakuComment> _comments)
    extends ListBase<DanmakuComment> {
  int reads = 0;

  @override
  int get length => _comments.length;

  @override
  set length(int value) => throw UnsupportedError('read only');

  @override
  DanmakuComment operator [](int index) {
    reads++;
    return _comments[index];
  }

  @override
  void operator []=(int index, DanmakuComment value) =>
      throw UnsupportedError('read only');
}

/// 用码点拼出待清洗文本。
///
/// 不可见字符不直接写进源码：`golden_font_contract_test` 把字面量里的字符
/// 当作 golden 字体必须覆盖的字符，而这些字符本来就没有字形。
String _char(int rune) => String.fromCharCode(rune);

DanmakuComment _comment(
  DanmakuMode mode, {
  double startSeconds = 0,
  String content = 'hello world',
  int? rowId,
}) => DanmakuComment(
  startTime: Duration(milliseconds: (startSeconds * 1000).round()),
  mode: mode,
  fontSize: 25,
  colorArgb: 0xFFFFFF,
  content: content,
  rowId: rowId,
);

/// Paints into a throwaway picture so a layout or paint failure surfaces as a
/// test failure instead of silently rendering nothing.
void _paint(
  List<DanmakuComment> comments, {
  Duration position = const Duration(seconds: 1),
  Size size = _size,
  DanmakuSettings settings = const DanmakuSettings(),
  DanmakuRenderCache? cache,
}) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  DanmakuPainter(
    comments: comments,
    position: position,
    settings: settings,
    colors: _colors,
    cache: cache,
  ).paint(canvas, size);
  recorder.endRecording().dispose();
}

/// Counts pixels with a non-zero alpha so a painter that silently draws nothing
/// fails instead of merely returning without throwing.
Future<int> _paintedPixelCount(
  List<DanmakuComment> comments, {
  Duration position = const Duration(seconds: 1),
  Size size = _size,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  DanmakuPainter(
    comments: comments,
    position: position,
    settings: const DanmakuSettings(),
    colors: _colors,
  ).paint(canvas, size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.toInt(), size.height.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  picture.dispose();
  if (data == null) return 0;
  final bytes = data.buffer.asUint8List();
  var count = 0;
  for (var i = 3; i < bytes.length; i += 4) {
    if (bytes[i] != 0) count++;
  }
  return count;
}

/// Counts opaque pixels darker than mid-gray in a single rendered comment.
///
/// With the white fill used by [_colors], dark pixels can only come from the
/// outline layer, so this proves the stroke reaches the canvas.
Future<int> _darkPixelCount(
  DanmakuComment comment, {
  required double outlineRadius,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  DanmakuPainter(
    comments: [comment],
    position: const Duration(seconds: 4),
    settings: DanmakuSettings(outlineRadius: outlineRadius, opacity: 1),
    colors: _colors,
  ).paint(canvas, _size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    _size.width.toInt(),
    _size.height.toInt(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  picture.dispose();
  if (data == null) return 0;
  final bytes = data.buffer.asUint8List();
  var count = 0;
  for (var i = 0; i < bytes.length; i += 4) {
    if (bytes[i + 3] > 0 &&
        bytes[i] < 64 &&
        bytes[i + 1] < 64 &&
        bytes[i + 2] < 64) {
      count++;
    }
  }
  return count;
}

/// 规划时使用的宽度估算：与 [DanmakuTimeline] 内部一致（按全角字 1em/字）。
double _plannedWidth(
  DanmakuComment comment,
  DanmakuSettings settings,
  Size size,
) => comment.content.runes.length * danmakuFontSize(comment, settings, size);

/// 按真实滚动几何在整段时间线上采样，返回同轨重叠的描述。
///
/// 只比较同一轨道上相邻的两条：只要相邻不重叠，整条轨道就不会叠字。
List<String> _sameLaneOverlaps(
  DanmakuTimeline timeline, {
  required Size size,
  required DanmakuSettings settings,
}) {
  final duration = settings.regularDuration;
  final conflicts = <String>[];
  for (var step = 0; step <= duration * 60; step++) {
    final now = step / 10;
    final byLane = <int, List<DanmakuSlot>>{};
    for (final slot in timeline.slotsAt(now)) {
      byLane.putIfAbsent(slot.lane, () => []).add(slot);
    }
    for (final entry in byLane.entries) {
      final slots = entry.value
        ..sort((a, b) => a.comment.startTime.compareTo(b.comment.startTime));
      for (var i = 1; i < slots.length; i++) {
        final previous = slots[i - 1].comment;
        final current = slots[i].comment;
        final previousWidth = _plannedWidth(previous, settings, size);
        final currentWidth = _plannedWidth(current, settings, size);
        final previousLeft = danmakuTextOffset(
          size: size,
          textWidth: previousWidth,
          lane: entry.key,
          lineHeight: danmakuLineHeight(settings, size),
          progress:
              ((now -
                          previous.startTime.inMicroseconds /
                              Duration.microsecondsPerSecond) /
                      duration)
                  .clamp(0.0, 1.0),
        ).dx;
        final currentLeft = danmakuTextOffset(
          size: size,
          textWidth: currentWidth,
          lane: entry.key,
          lineHeight: danmakuLineHeight(settings, size),
          progress:
              ((now -
                          current.startTime.inMicroseconds /
                              Duration.microsecondsPerSecond) /
                      duration)
                  .clamp(0.0, 1.0),
        ).dx;
        if (currentLeft < previousLeft + previousWidth) {
          conflicts.add(
            'lane ${entry.key} @${now.toStringAsFixed(1)}s: '
            '${current.content} over ${previous.content}',
          );
        }
      }
    }
  }
  return conflicts;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('danmakuTextOffset', () {
    test('scrolling enters at the right edge and leaves on the left', () {
      // Given a scrolling comment of known width.
      const textWidth = 120.0;

      // When computing the offsets at the start and end of its life.
      final enter = danmakuTextOffset(
        size: _size,
        textWidth: textWidth,
        lane: 0,
        lineHeight: _lineHeight,
        progress: 0,
      );
      final leave = danmakuTextOffset(
        size: _size,
        textWidth: textWidth,
        lane: 0,
        lineHeight: _lineHeight,
        progress: 1,
      );

      // Then it starts just off the right edge and ends just off the left.
      expect(enter.dx, _size.width);
      expect(leave.dx, -textWidth);
      expect(enter.dy, 0);
    });

    test('every mode moves along the scrolling path', () {
      // Given a comment on the second lane.
      const textWidth = 200.0;

      // When computing its offset at two different moments.
      final first = danmakuTextOffset(
        size: _size,
        textWidth: textWidth,
        lane: 2,
        lineHeight: _lineHeight,
        progress: .2,
      );
      final later = danmakuTextOffset(
        size: _size,
        textWidth: textWidth,
        lane: 2,
        lineHeight: _lineHeight,
        progress: .8,
      );

      // Then it moves left and keeps its lane.
      expect(later.dx, lessThan(first.dx));
      expect(first.dy, 2 * _lineHeight);
      expect(later.dy, first.dy);
    });
  });

  group('danmakuFontSize', () {
    test('keeps the configured size on a full-screen viewport', () {
      // Given 高度不小于参考高度的全屏画面。
      const size = Size(800, 400);
      final comment = _comment(DanmakuMode.scrolling);

      // When 计算字号。
      final fontSize = danmakuFontSize(comment, const DanmakuSettings(), size);

      // Then 仍是用户在设置页选定的字号。
      expect(fontSize, 18);
    });

    test('does not grow the text on a viewport taller than the reference', () {
      // Given 高度远超参考高度的画面。
      const size = Size(1280, 720);
      final comment = _comment(DanmakuMode.scrolling);

      // When 计算字号。
      final fontSize = danmakuFontSize(comment, const DanmakuSettings(), size);

      // Then 用户选定的字号不会被悄悄放大。
      expect(fontSize, 18);
    });

    test('shrinks the text inside a small embedded player', () {
      // Given 高度只有参考高度四分之一的画面。
      const size = Size(320, 90);
      final comment = _comment(DanmakuMode.scrolling);

      // When 计算字号与行高。
      final fontSize = danmakuFontSize(comment, const DanmakuSettings(), size);
      final lineHeight = danmakuLineHeight(const DanmakuSettings(), size);

      // Then 两者都按缩放下限等比缩小，小窗里的弹幕不再占满画面。
      expect(fontSize, closeTo(18 * .55, 1e-9));
      expect(lineHeight, closeTo(18 * .55 * 1.5, 1e-9));
    });

    test('never shrinks below the readable floor', () {
      // Given 小窗加上最小字号设置，等比缩小后会低于可辨认字号。
      const size = Size(320, 90);
      final comment = _comment(DanmakuMode.scrolling);

      // When 用 12px 的设置计算字号。
      final fontSize = danmakuFontSize(
        comment,
        const DanmakuSettings(fontSize: 12),
        size,
      );

      // Then 字号停在绝对下限，不再继续缩小。
      expect(fontSize, 9);
    });

    test('keeps a source that asks for a smaller font above the floor', () {
      // Given 小窗里来源字号只有 18（基准 25 的 0.72 倍）。
      const size = Size(320, 150);
      final comment = DanmakuComment(
        startTime: Duration.zero,
        mode: DanmakuMode.scrolling,
        fontSize: 18,
        colorArgb: 0xFFFFFF,
        content: 'small',
      );

      // When 用最小字号设置计算字号。
      final fontSize = danmakuFontSize(
        comment,
        const DanmakuSettings(fontSize: 12),
        size,
      );
      final lineHeight = danmakuLineHeight(
        const DanmakuSettings(fontSize: 12),
        size,
      );

      // Then 按比例缩小不会跌破可读下限，行高仍然容得下这个字号。
      expect(fontSize, 9);
      expect(lineHeight, greaterThanOrEqualTo(fontSize));
    });

    test('keeps the relative size asked by the source', () {
      // Given 来源要求放大字号的弹幕，与一条默认弹幕在同一小窗里。
      const size = Size(320, 90);
      final base = danmakuFontSize(
        _comment(DanmakuMode.scrolling),
        const DanmakuSettings(),
        size,
      );
      final enlarged = danmakuFontSize(
        DanmakuComment(
          startTime: Duration.zero,
          mode: DanmakuMode.scrolling,
          fontSize: 35,
          colorArgb: 0xFFFFFF,
          content: 'big',
        ),
        const DanmakuSettings(),
        size,
      );

      // Then 来源的相对字号仍然生效。
      expect(enlarged, greaterThan(base));
    });
  });

  group('danmakuOutlineWidth', () {
    test('keeps the default outline thinner than the old 4px stroke', () {
      // Given 默认设置与全屏画面（缩放系数 1）。
      const settings = DanmakuSettings();

      // When 计算描边宽度。
      final width = danmakuOutlineWidth(
        outlineRadius: settings.outlineRadius,
        fontSize: danmakuFontSize(
          _comment(DanmakuMode.scrolling),
          settings,
          const Size(800, 400),
        ),
        baseFontSize: 18,
      );

      // Then 18px 字号下是 2px（旧默认是 4px），外环 1px 仍能闭合轮廓。
      expect(settings.outlineRadius, 1);
      expect(width, closeTo(2, 1e-9));
    });

    test('scales the outline down with the font in a small window', () {
      // Given 高度只有参考高度四分之一的画面，字号缩到 0.55 倍。
      const size = Size(320, 90);
      const settings = DanmakuSettings();
      final fontSize = danmakuFontSize(
        _comment(DanmakuMode.scrolling),
        settings,
        size,
      );

      // When 计算描边宽度。
      final width = danmakuOutlineWidth(
        outlineRadius: settings.outlineRadius,
        fontSize: fontSize,
        baseFontSize: settings.fontSize,
      );

      // Then 描边按同一比例缩放，而不是保留全屏的 2px。
      expect(fontSize, closeTo(18 * .55, 1e-9));
      expect(width, closeTo(2 * .55, 1e-9));
      expect(width, lessThan(2));
    });

    test('floors a scaled outline at one pixel', () {
      // Given 极小的字号（来源字号只有基准的 0.75 倍，再叠上小窗缩放）。
      // When 计算描边宽度。
      final width = danmakuOutlineWidth(
        outlineRadius: 1,
        fontSize: 4,
        baseFontSize: 18,
      );

      // Then 轮廓不会细到消失。
      expect(width, 1);
    });

    test('returns no outline when the radius is zero', () {
      // When 用 0 半径计算描边宽度。
      final width = danmakuOutlineWidth(
        outlineRadius: 0,
        fontSize: 18,
        baseFontSize: 18,
      );

      // Then 没有描边层（下限不适用于「用户主动关掉描边」）。
      expect(width, 0);
    });

    test('scales linearly with a custom radius', () {
      // When 用两倍半径计算同一字号下的描边宽度。
      final width = danmakuOutlineWidth(
        outlineRadius: 2,
        fontSize: 18,
        baseFontSize: 18,
      );

      // Then 宽度随半径线性放大。
      expect(width, closeTo(4, 1e-9));
    });
  });

  group('danmaku lane density', () {
    test('admits fewer lanes on a small viewport than on a full screen', () {
      // Given 十二条同一秒开始的弹幕。
      final comments = [
        for (var i = 0; i < 12; i++)
          _comment(DanmakuMode.scrolling, content: 'crowded $i', rowId: i),
      ];

      // When 分别在小窗与全屏画面上规划同一帧。
      List<DanmakuSlot> plan(Size size) => planDanmakuSlots(
        comments: comments,
        positionSeconds: .2,
        size: size,
        settings: const DanmakuSettings(),
      );
      final small = plan(const Size(320, 150));
      final full = plan(_size);

      // Then 小窗的轨道数按画面高度收缩，不再用八条轨道铺满小画面。
      expect(full, hasLength(8));
      expect(small, hasLength(4));
    });

    test('schedules more comments as density increases', () {
      // Given 三十条同一秒开始的弹幕，远超任何一档的轨道数。
      final comments = [
        for (var i = 0; i < 30; i++)
          _comment(DanmakuMode.scrolling, content: 'crowded $i', rowId: i),
      ];
      int scheduled(DanmakuDensity density) => DanmakuTimeline.build(
        comments: comments,
        size: _size,
        settings: DanmakuSettings(density: density),
      ).scheduledCount;

      // When 分别用三档规划同一条时间线。
      final sparse = scheduled(DanmakuDensity.sparse);
      final standard = scheduled(DanmakuDensity.standard);
      final dense = scheduled(DanmakuDensity.dense);

      // Then 三档结果两两不同，且稀疏档不会比标准档更密、密集档不会更稀。
      expect(sparse, lessThan(standard));
      expect(standard, lessThan(dense));
    });

    test('never lets a long comment overtake a short one in the same lane', () {
      // Given 单轨道画面：短弹幕之后紧跟一条 20 倍长的弹幕。
      // 更长的弹幕在同一时长里要走更远的路，因此跑得更快。
      const size = Size(800, 14);
      final comments = [
        _comment(DanmakuMode.scrolling, content: 'a', rowId: 0),
        _comment(
          DanmakuMode.scrolling,
          startSeconds: .4,
          content: 'a' * 20,
          rowId: 0,
        ),
      ];

      // When 三档密度分别规划整段时间线。
      for (final density in DanmakuDensity.values) {
        final settings = DanmakuSettings(density: density);
        final timeline = DanmakuTimeline.build(
          comments: comments,
          size: size,
          settings: settings,
        );

        // Then 任何时刻同轨都不叠字：放行时刻同时考虑了后一条会不会追上。
        expect(
          _sameLaneOverlaps(timeline, size: size, settings: settings),
          isEmpty,
          reason: '$density',
        );
      }
    });

    test('keeps mixed-length comments apart at every density', () {
      // Given 长短交替的弹幕流，同一轨道上必然出现「长追短」的组合。
      final comments = [
        for (var i = 0; i < 120; i++)
          _comment(
            DanmakuMode.scrolling,
            startSeconds: i * .12,
            content: i.isEven ? 'short' : 'a much longer comment $i',
            rowId: i % 4,
          ),
      ];

      // When 三档密度分别规划整段时间线。
      for (final density in DanmakuDensity.values) {
        final settings = DanmakuSettings(density: density);
        final timeline = DanmakuTimeline.build(
          comments: comments,
          size: _size,
          settings: settings,
        );

        // Then 每条轨道在整段时间里都不出现重叠。
        expect(
          _sameLaneOverlaps(timeline, size: _size, settings: settings),
          isEmpty,
          reason: '$density',
        );
      }
    });

    test('never puts fewer comments on screen as density increases', () {
      // Given 一条等间隔、等长的稳态弹幕流（速度相同，不触发追及约束）。
      final comments = [
        for (var i = 0; i < 600; i++)
          _comment(
            DanmakuMode.scrolling,
            startSeconds: i * .1,
            content: 'steady',
            rowId: i,
          ),
      ];
      int peakOnScreen(DanmakuDensity density) {
        final timeline = DanmakuTimeline.build(
          comments: comments,
          size: _size,
          settings: DanmakuSettings(density: density),
        );
        var peak = 0;
        for (var step = 0; step <= 600; step++) {
          final visible = timeline.slotsAt(step / 10).length;
          if (visible > peak) peak = visible;
        }
        return peak;
      }

      // When 三档密度各跑完整条流。
      final sparse = peakOnScreen(DanmakuDensity.sparse);
      final standard = peakOnScreen(DanmakuDensity.standard);
      final dense = peakOnScreen(DanmakuDensity.dense);

      // Then 同屏容量随密度单调不减，且三档确实拉开差距。
      expect(sparse, lessThan(standard));
      expect(standard, lessThan(dense));
    });

    test('keeps every lane inside the viewport at the densest preset', () {
      // Given 密集档下大量同时出现的弹幕。
      final comments = [
        for (var i = 0; i < 40; i++)
          _comment(DanmakuMode.scrolling, content: 'dense $i', rowId: i),
      ];
      const settings = DanmakuSettings(density: DanmakuDensity.dense);

      // When 在小窗与全屏画面上规划。
      List<DanmakuSlot> plan(Size size) => planDanmakuSlots(
        comments: comments,
        positionSeconds: .2,
        size: size,
        settings: settings,
      );

      // Then 轨道号与行高相乘不越过画面下边缘，小窗不会因为加密而溢出。
      for (final size in [_size, const Size(320, 150)]) {
        final lineHeight = danmakuLineHeight(settings, size);
        final slots = plan(size);
        expect(slots, isNotEmpty);
        for (final slot in slots) {
          expect((slot.lane + 1) * lineHeight, lessThanOrEqualTo(size.height));
        }
      }
    });

    test('invalidates the layout cache when the density changes', () {
      // Given 一份按标准档缓存的布局。
      final comments = [
        for (var i = 0; i < 12; i++)
          _comment(DanmakuMode.scrolling, content: 'cached $i', rowId: i),
      ];
      final cache = DanmakuRenderCache();
      addTearDown(cache.dispose);
      cache.layout.timelineFor(
        comments: comments,
        size: _size,
        settings: const DanmakuSettings(),
      );

      // When 密度换成密集档再取一次。
      final dense = cache.layout.timelineFor(
        comments: comments,
        size: _size,
        settings: const DanmakuSettings(density: DanmakuDensity.dense),
      );

      // Then 缓存失效并重新规划，结果与标准档不同。
      expect(cache.layout.buildCount, 2);
      expect(
        dense.scheduledCount,
        greaterThan(
          DanmakuTimeline.build(
            comments: comments,
            size: _size,
            settings: const DanmakuSettings(),
          ).scheduledCount,
        ),
      );
    });
  });

  group('sanitizeDanmakuContent', () {
    test('removes control, format, and private-use characters', () {
      // Given 弹幕里混有控制字符、零宽空格、双向标记与私用区字符。
      final raw =
          'a${_char(0x0001)}b${_char(0x200B)}c'
          '${_char(0xE000)}d${_char(0x202E)}e';

      // When 清洗文本。
      final cleaned = sanitizeDanmakuContent(raw);

      // Then 只留下可渲染的文字，缺字方块不会再出现。
      expect(cleaned, 'abcde');
    });

    test('keeps emoji and its joiners', () {
      // Given 由零宽连接符拼成的 emoji 序列。
      final raw = '👨${_char(0x200D)}👩${_char(0x200D)}👧';

      // When 清洗文本。
      // Then 序列原样保留，emoji 不会被拆成单个字符。
      expect(sanitizeDanmakuContent(raw), raw);
    });

    test('returns the same instance when nothing needs removing', () {
      // Given 不含异常字符的文本。
      const raw = 'hello world';

      // Then 返回同一实例，时间线构建据此跳过弹幕对象复制。
      expect(identical(sanitizeDanmakuContent(raw), raw), isTrue);
    });

    test('drops a comment that has no renderable text', () {
      // Given 一条只有私用区字符的弹幕，与一条正常弹幕同时开始。
      final timeline = DanmakuTimeline.build(
        comments: [
          _comment(
            DanmakuMode.scrolling,
            content: '${_char(0xE000)}${_char(0x200B)}',
            rowId: 0,
          ),
          _comment(DanmakuMode.scrolling, content: 'normal', rowId: 1),
        ],
        size: _size,
        settings: const DanmakuSettings(),
      );

      // When 取这一帧的弹幕。
      final slots = timeline.slotsAt(.5);

      // Then 只剩可渲染的那条，空弹幕不占轨道。
      expect(timeline.scheduledCount, 1);
      expect(slots.single.comment.content, 'normal');
    });

    test('hands the cleaned content to the painter', () {
      // Given 一条中间夹着私用区字符的弹幕。
      final timeline = DanmakuTimeline.build(
        comments: [
          _comment(DanmakuMode.scrolling, content: 'a${_char(0xE000)}b'),
        ],
        size: _size,
        settings: const DanmakuSettings(),
      );

      // When 取这一帧的弹幕。
      // Then 绘制用的内容已经清洗，宽度估算与排版用的是同一份文本。
      expect(timeline.slotsAt(.5).single.comment.content, 'ab');
    });

    test('paints a comment that carries control characters', () async {
      // Given 一条带控制字符的弹幕。
      // When 光栅化这一帧。
      final painted = await _paintedPixelCount([
        _comment(DanmakuMode.scrolling, content: 'a${_char(0x0000)}b'),
      ]);

      // Then 清洗后的文字照常绘制，而不是整条被丢弃。
      expect(painted, greaterThan(0));
    });
  });

  group('DanmakuPainter.paint', () {
    test('paints every source mode as a scrolling comment', () {
      // Given one comment per mode, all on screen at the same moment.
      final comments = [
        _comment(DanmakuMode.scrolling, rowId: 0),
        _comment(DanmakuMode.top, rowId: 1),
        _comment(DanmakuMode.bottom, rowId: 2),
        _comment(DanmakuMode.reverse, rowId: 3),
        _comment(DanmakuMode.special, rowId: 4),
      ];

      // When painting a frame.
      // Then no mode trips layout or paint.
      expect(() => _paint(comments), returnsNormally);
    });

    test('paints an empty canvas when the viewport has no size', () {
      // Given a zero-sized viewport, which happens before first layout.
      // When painting.
      // Then it returns early instead of dividing by zero.
      expect(
        () => _paint([_comment(DanmakuMode.scrolling)], size: Size.zero),
        returnsNormally,
      );
    });

    test('draws visible pixels for an on-screen comment', () async {
      // Given a comment that should be visible one second in.
      // When rasterising the frame.
      final painted = await _paintedPixelCount([
        _comment(DanmakuMode.scrolling),
      ]);

      // Then the painter actually wrote pixels, not just returned.
      expect(painted, greaterThan(0));
    });

    test('leaves the canvas blank when there are no comments', () async {
      // Given an empty comment list.
      // When rasterising the frame.
      final painted = await _paintedPixelCount(const []);

      // Then nothing is drawn, so the positive case above is meaningful.
      expect(painted, 0);
    });

    test('paints a dense frame of over one thousand comments', () {
      // Given 1200 comments crowding the same second, more than the eight
      // lanes can hold at once.
      final comments = [
        for (var i = 0; i < 1200; i++)
          _comment(DanmakuMode.scrolling, content: 'dense $i', rowId: i),
      ];

      // When planning and painting that frame.
      final slots = planDanmakuSlots(
        comments: comments,
        positionSeconds: .5,
        size: _size,
        settings: const DanmakuSettings(),
      );

      // Then only the lanes that fit are drawn, and painting them is safe.
      expect(slots.length, lessThanOrEqualTo(8));
      expect(() => _paint(comments), returnsNormally);
    });

    test('always reports that it should repaint', () {
      // Given two painters with different positions.
      final first = DanmakuPainter(
        comments: [_comment(DanmakuMode.scrolling)],
        position: Duration.zero,
        settings: const DanmakuSettings(),
        colors: _colors,
      );
      final second = DanmakuPainter(
        comments: first.comments,
        position: const Duration(seconds: 1),
        settings: first.settings,
        colors: _colors,
      );

      // Then the overlay keeps animating between frames.
      expect(second.shouldRepaint(first), isTrue);
    });

    test('skips repaint when nothing it renders changed', () {
      // Given two painters built from the same inputs.
      final comments = [_comment(DanmakuMode.scrolling)];
      final cache = DanmakuRenderCache();
      addTearDown(cache.dispose);

      DanmakuPainter painter({
        Duration position = const Duration(seconds: 1),
        DanmakuSettings settings = const DanmakuSettings(),
        List<DanmakuComment>? list,
      }) => DanmakuPainter(
        comments: list ?? comments,
        position: position,
        settings: settings,
        colors: _colors,
        cache: cache,
      );

      // Then identical state does not schedule another frame.
      expect(painter().shouldRepaint(painter()), isFalse);

      // And any input the painter reads does.
      expect(
        painter(position: const Duration(seconds: 2)).shouldRepaint(painter()),
        isTrue,
      );
      expect(
        painter(settings: const DanmakuSettings(fontSize: 30))
            .shouldRepaint(painter()),
        isTrue,
      );
      expect(painter(list: [...comments]).shouldRepaint(painter()), isTrue);
    });
  });

  group('DanmakuTimeline', () {
    test('slices the visible window from a precomputed timeline', () {
      // Given comments at 0, 5 and 10 seconds with an 8 second scroll.
      final comments = [
        _comment(DanmakuMode.scrolling, startSeconds: 0, content: 'a'),
        _comment(DanmakuMode.scrolling, startSeconds: 5, content: 'b'),
        _comment(DanmakuMode.scrolling, startSeconds: 10, content: 'c'),
      ];
      final timeline = DanmakuTimeline.build(
        comments: comments,
        size: _size,
        settings: const DanmakuSettings(),
      );

      // Then each position sees only the comments still on screen.
      expect(timeline.slotsAt(3).map((slot) => slot.comment.content), ['a']);
      expect(timeline.slotsAt(10).map((slot) => slot.comment.content), [
        'b',
        'c',
      ]);
      expect(timeline.slotsAt(18).map((slot) => slot.comment.content), ['c']);
      expect(timeline.slotsAt(18.1), isEmpty);
    });

    test('keeps lane assignments stable across the whole timeline', () {
      // Given a comment forced off its preferred lane by the one before it.
      final comments = [
        _comment(
          DanmakuMode.scrolling,
          startSeconds: 0,
          content: 'leading',
          rowId: 0,
        ),
        _comment(
          DanmakuMode.scrolling,
          startSeconds: .5,
          content: 'following',
          rowId: 0,
        ),
      ];
      final timeline = DanmakuTimeline.build(
        comments: comments,
        size: _size,
        settings: const DanmakuSettings(),
      );

      // When sampling the same comment early and late in its life.
      final early = timeline
          .slotsAt(1)
          .singleWhere((slot) => slot.comment.content == 'following');
      final late = timeline
          .slotsAt(8.3)
          .singleWhere((slot) => slot.comment.content == 'following');

      // Then its lane never changes.
      expect(early.lane, isNot(0));
      expect(late.lane, early.lane);
    });

    test(
      'keeps source order for simultaneous comments in an unsorted list',
      () {
        // Given 13 comments at the same instant, followed by later comments in
        // reverse order so the whole list is not sorted.
        final comments = [
          for (var i = 0; i < 13; i++)
            _comment(
              DanmakuMode.scrolling,
              startSeconds: 0,
              content: 'burst $i',
              rowId: i,
            ),
          for (var i = 0; i < 100; i++)
            _comment(
              DanmakuMode.scrolling,
              startSeconds: 100.0 - i,
              content: 'later $i',
              rowId: i,
            ),
        ];

        // When planning the first frame.
        final slots = planDanmakuSlots(
          comments: comments,
          positionSeconds: .3,
          size: _size,
          settings: const DanmakuSettings(),
        );

        // Then the eight source-order leaders keep the lanes, as before.
        expect(slots.map((slot) => slot.comment.content), [
          for (var i = 0; i < 8; i++) 'burst $i',
        ]);
      },
    );
  });

  group('DanmakuRenderCache', () {
    test(
      'reuses one timeline across playback frames instead of rescanning',
      () {
        // Given 200 comments wrapped in a list that counts every read.
        final comments = _CountingComments([
          for (var i = 0; i < 200; i++)
            _comment(
              DanmakuMode.scrolling,
              startSeconds: i * .25,
              content: 'cached $i',
              rowId: i,
            ),
        ]);
        final cache = DanmakuRenderCache();
        addTearDown(cache.dispose);

        // When painting 100 frames across the timeline.
        for (var frame = 0; frame < 100; frame++) {
          _paint(
            comments,
            position: Duration(milliseconds: frame * 120),
            cache: cache,
          );
        }

        // Then the comments were scanned once, not once per frame.
        expect(cache.layout.buildCount, 1);
        expect(comments.reads, lessThan(comments.length * 3));
      },
    );

    test('reuses a laid-out text painter on the next frame', () {
      // Given one comment that stays visible across two frames.
      final comments = [
        _comment(DanmakuMode.scrolling, content: 'reused layout'),
      ];
      final cache = DanmakuRenderCache();
      addTearDown(cache.dispose);

      // When painting two positions.
      _paint(comments, position: const Duration(seconds: 1), cache: cache);
      _paint(comments, position: const Duration(seconds: 2), cache: cache);

      // Then only the first frame paid for text layout.
      expect(cache.textPainters.missCount, 1);
      expect(cache.textPainters.hitCount, 1);
    });

    test('resolves a viewport-scaled outline width when painting', () {
      // Given 小窗（视口系数 0.55）与一条可见弹幕。
      const size = Size(320, 90);
      const settings = DanmakuSettings();
      final comment = _comment(DanmakuMode.scrolling, content: 'small outline');
      final cache = DanmakuRenderCache();
      addTearDown(cache.dispose);

      // When 画一帧。
      _paint([comment], size: size, cache: cache);

      // Then 排版缓存里用的正是按视口缩放后的宽度：以同一宽度再取一次
      // 必须是命中，说明生产路径传的不是全屏的 2px。
      final fontSize = danmakuFontSize(comment, settings, size);
      expect(fontSize, closeTo(18 * .55, 1e-9));
      final expected = danmakuOutlineWidth(
        outlineRadius: settings.outlineRadius,
        fontSize: fontSize,
        baseFontSize: settings.fontSize,
      );
      expect(expected, closeTo(2 * .55, 1e-9));
      final hits = cache.textPainters.hitCount;
      final painters = cache.textPainters.obtain(
        content: comment.content,
        fontSize: fontSize,
        opacity: settings.opacity,
        outlineWidth: expected,
        onScrim: _colors.onScrim,
        outline: _colors.outline,
        maxWidth: size.width * 1.5,
      );
      expect(cache.textPainters.hitCount, hits + 1);
      // Paint 的 strokeWidth 以单精度存储，比较留一点容差。
      expect(
        painters.outline!.text!.style!.foreground!.strokeWidth,
        closeTo(expected, 1e-5),
      );
    });

    test('invalidates a text painter when the outline width changes', () {
      // Given 同一内容按同一字号排版过两次。
      final cache = DanmakuTextPainterCache();
      addTearDown(cache.dispose);
      DanmakuTextPainters obtain(double width) => cache.obtain(
        content: 'width change',
        fontSize: 18,
        opacity: .9,
        outlineWidth: width,
        onScrim: _colors.onScrim,
        outline: _colors.outline,
        maxWidth: _size.width * 1.5,
      );

      final narrow = obtain(2);
      final again = obtain(2);
      expect(identical(again, narrow), isTrue);
      expect(cache.hitCount, 1);

      // When 宽度变化（例如小窗缩字）后重新取同一内容。
      final wide = obtain(4);

      // Then 宽度是缓存键的一部分：重新排版而不是复用旧描边。
      expect(cache.missCount, 2);
      expect(identical(wide, narrow), isFalse);
      expect(
        wide.outline!.text!.style!.foreground!.strokeWidth,
        closeTo(4, 1e-5),
      );
      expect(
        narrow.outline!.text!.style!.foreground!.strokeWidth,
        closeTo(2, 1e-5),
      );
    });

    test('invalidates the timeline when any input changes', () {
      // Given a cached timeline for one set of inputs.
      final comments = [_comment(DanmakuMode.scrolling)];
      final cache = DanmakuRenderCache();
      addTearDown(cache.dispose);
      final first = cache.layout.timelineFor(
        comments: comments,
        size: _size,
        settings: const DanmakuSettings(),
      );
      final same = cache.layout.timelineFor(
        comments: comments,
        size: _size,
        settings: const DanmakuSettings(),
      );
      expect(identical(first, same), isTrue);
      expect(cache.layout.buildCount, 1);

      // When the viewport, settings, or comment list instance changes.
      final resized = cache.layout.timelineFor(
        comments: comments,
        size: const Size(640, 480),
        settings: const DanmakuSettings(),
      );
      final restyled = cache.layout.timelineFor(
        comments: comments,
        size: const Size(640, 480),
        settings: const DanmakuSettings(fontSize: 30),
      );
      final reloaded = cache.layout.timelineFor(
        comments: [...comments],
        size: const Size(640, 480),
        settings: const DanmakuSettings(fontSize: 30),
      );

      // Then each change produced a fresh timeline.
      expect(identical(first, resized), isFalse);
      expect(identical(resized, restyled), isFalse);
      expect(identical(restyled, reloaded), isFalse);
      expect(cache.layout.buildCount, 4);
    });

    test(
      'bounds the text painter cache and evicts the least recently used',
      () {
        // Given a cache that can hold two layouts.
        final cache = DanmakuTextPainterCache(maxEntries: 2);
        addTearDown(cache.dispose);
        DanmakuTextPainters obtain(String content) => cache.obtain(
          content: content,
          fontSize: 18,
          opacity: .9,
          outlineWidth: 4,
          onScrim: _colors.onScrim,
          outline: _colors.outline,
          maxWidth: _size.width * 1.5,
        );

        // When obtaining two entries and then the first one again.
        final first = obtain('a');
        final second = obtain('b');
        final again = obtain('a');

        // Then each content has its own layout, and the repeat is a hit.
        expect(first.fill.text!.toPlainText(), 'a');
        expect(second.fill.text!.toPlainText(), 'b');
        expect(cache.missCount, 2);
        expect(cache.hitCount, 1);
        expect(identical(again, first), isTrue);
        expect(again.fill.text!.toPlainText(), 'a');

        // And a third distinct entry evicts the least recently used one.
        obtain('c');
        expect(cache.length, 2);
        expect(cache.missCount, 3);
        expect(identical(obtain('a'), first), isTrue);
        expect(cache.hitCount, 2);
        expect(identical(obtain('b'), second), isFalse);
        expect(cache.missCount, 4);
      },
    );

    test('renders the outline as a solid stroke, not a blurred shadow', () {
      // Given a cache entry with a resolved outline width.
      final cache = DanmakuTextPainterCache();
      addTearDown(cache.dispose);
      DanmakuTextPainters obtain(String content, double width) => cache.obtain(
        content: content,
        fontSize: 18,
        opacity: .9,
        outlineWidth: width,
        onScrim: _colors.onScrim,
        outline: _colors.outline,
        maxWidth: _size.width * 1.5,
      );

      // When laying out a comment with an outline.
      final painters = obtain('outline', 4);

      // Then the outline is a stroke of exactly that width, fully opaque, and
      // the fill has no blurred shadow.
      final stroke = painters.outline!.text!.style!.foreground!;
      expect(stroke.style, PaintingStyle.stroke);
      expect(stroke.strokeWidth, 4);
      expect(stroke.strokeJoin, StrokeJoin.round);
      expect(stroke.color.toARGB32(), _colors.outline.toARGB32());
      expect(painters.fill.text!.style!.shadows, isNull);
    });

    test('omits the outline layer when the width is zero', () {
      // Given a resolved outline width of zero.
      final cache = DanmakuTextPainterCache();
      addTearDown(cache.dispose);

      // When laying out a comment.
      final painters = cache.obtain(
        content: 'no outline',
        fontSize: 18,
        opacity: .9,
        outlineWidth: 0,
        onScrim: _colors.onScrim,
        outline: _colors.outline,
        maxWidth: _size.width * 1.5,
      );

      // Then only the fill layer exists.
      expect(painters.outline, isNull);
    });

    test('paints the solid outline onto the canvas', () async {
      // Given the same comment rendered with and without an outline.
      final comment = _comment(DanmakuMode.scrolling, content: 'outline');

      // When rasterizing both frames past the middle of the comment's life.
      final plain = await _darkPixelCount(comment, outlineRadius: 0);
      final outlined = await _darkPixelCount(comment, outlineRadius: 2);

      // Then the outline layer actually reaches the canvas: the frame with an
      // outline contains dark pixels while the plain white text has none.
      expect(plain, 0);
      expect(outlined, greaterThan(0));
    });
  });
}
