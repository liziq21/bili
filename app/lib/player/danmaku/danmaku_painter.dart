import 'dart:math' as math;

import 'package:data/data.dart';
import 'package:flutter/widgets.dart';

import 'danmaku_live_feed.dart';
import 'danmaku_settings.dart';

/// 弹幕浮层颜色配置（从主题角色取值，不构造任意颜色）。
typedef DanmakuColors = ({Color onScrim, Color outline});

/// 同一轨道上两条弹幕之间的空档（秒），避免文字首尾相接看不出分界。
///
/// 实际间隔再乘 [DanmakuDensity.gapScale]：密集档收紧、稀疏档拉开。
const double _laneGap = .25;

/// 参考高度下的滚动轨道数上限，避免一屏塞入过多弹幕。小窗按缩放系数递减，
/// 密度档位再乘 [DanmakuDensity.laneScale]。
const int _maxLanes = 8;

/// 弹幕字号与轨道数标定用的参考画面高度。
///
/// 全屏播放的画面高度大致在这个量级。内嵌播放器远小于它，字号与轨道数按
/// 高度等比缩小，弹幕在小窗里才不会占掉大半画面；比参考高度更大的画面不再
/// 放大，用户在设置页选定的字号在宽屏全屏下保持不变。
const double _referenceViewportHeight = 360;

/// 小窗缩字的下限比例：更小的画面不再继续缩字，保住可辨认的字号。
const double _minViewportScale = .55;

/// 单条弹幕最终字号的绝对下限（逻辑像素）。
const double _minReadableFontSize = 9;

/// 描边宽度的绝对下限（逻辑像素）：小窗缩字后描边不能细到看不见，
/// 否则亮画面上白色文字失去轮廓、和背景糊在一起。
const double _minOutlineWidth = 1;

/// 文字排版缓存默认上限：同时可见的弹幕通常不到 40 条，200 条足以覆盖
/// 一段滚动窗口内的复用，又不会让缓存无限增长。
const int _defaultTextPainterCacheSize = 200;

/// 一条待绘制的弹幕及其轨道号。
typedef DanmakuSlot = ({DanmakuComment comment, int lane});

/// 一条已经确定轨道的弹幕。轨道只由开始时刻与更早弹幕的占用决定，
/// 与当前播放位置无关，因此整段时间线可以跨帧复用。
typedef DanmakuTimelineEntry = ({
  DanmakuComment comment,
  int lane,
  double start,
});

/// 文字排版缓存的键：内容与影响排版/描边的全部样式。
typedef _TextPainterKey = ({
  String content,
  double fontSize,
  double opacity,
  double outlineWidth,
  Color onScrim,
  Color outline,
  double maxWidth,
});

/// 一条弹幕的填充与描边排版结果。
///
/// 描边为 null 表示不画轮廓（`DanmakuSettings.outlineRadius <= 0`）。描边与填充分开排版是
/// 因为 `TextStyle` 不能同时持有 `color` 与 `foreground`，而实心描边必须用
/// `Paint..style = PaintingStyle.stroke` 再叠一层。
typedef DanmakuTextPainters = ({TextPainter fill, TextPainter? outline});

/// 给当前时间点仍在画面上的弹幕分配轨道，按开始时间升序返回。
///
/// 所有弹幕一律按滚动处理：来源里的顶/底/逆向标记只保留在数据层，不再影响
/// 排版。同一轨道的后一条必须等前一条让出画面才能进入，否则同一行会叠字。
/// 所有轨道都被占满时该条直接丢弃——少一条弹幕比叠字好读。
///
/// 轨道分配必须从第一条已开始的弹幕算起，不能只算当前可见窗口。一条弹幕的
/// 轨道取决于它开始时刻更早的弹幕是否还占着轨道；把已经滚出画面的前序弹幕
/// 从输入里剔掉，会让还在画面上的弹幕在下一帧换到别的轨道，看起来就是突然
/// 跳行。
///
/// 纯函数：只读输入，不碰 canvas，便于单测「同轨道不重叠」与「轨道不跳变」。
/// 需要跨帧复用时用 [DanmakuLayoutCache] 缓存 [DanmakuTimeline]。
List<DanmakuSlot> planDanmakuSlots({
  required Iterable<DanmakuComment> comments,
  required double positionSeconds,
  required Size size,
  required DanmakuSettings settings,
}) {
  if (size.isEmpty) return const [];
  return DanmakuTimeline.build(
    comments: comments is List<DanmakuComment>
        ? comments
        : comments.toList(growable: false),
    size: size,
    settings: settings,
  ).slotsAt(positionSeconds);
}

bool _isSortedByStart(List<DanmakuComment> comments) {
  for (var i = 1; i < comments.length; i++) {
    if (comments[i].startTime.compareTo(comments[i - 1].startTime) < 0) {
      return false;
    }
  }
  return true;
}

double _startSeconds(DanmakuComment comment) =>
    comment.startTime.inMicroseconds / Duration.microsecondsPerSecond;

/// 画面高度对应的弹幕缩放系数，夹紧在 [_minViewportScale] 与 1 之间。
double _viewportScale(Size size) =>
    (size.height / _referenceViewportHeight).clamp(_minViewportScale, 1);

double _baseFontSize(DanmakuSettings settings, Size size) =>
    math.max(_minReadableFontSize, settings.fontSize * _viewportScale(size));

/// 一条弹幕实际使用的描边宽度。
///
/// [DanmakuSettings.outlineRadius] 以用户选定的 [DanmakuSettings.fontSize] 为
/// 基准定义，绘制时按弹幕最终字号等比缩放：小窗整体缩字时描边跟着变细，
/// 否则固定宽度的描边压在缩小的文字上会把字糊成一团。缩放后不足
/// [_minOutlineWidth] 时保底，轮廓不会消失。
///
/// [baseFontSize] 必须是**未经视口缩放的**用户字号：传
/// `_baseFontSize(settings, size)` 会让视口系数在比值里抵消，小窗描边
/// 就停在全屏宽度上。
@visibleForTesting
double danmakuOutlineWidth({
  required double outlineRadius,
  required double fontSize,
  required double baseFontSize,
}) {
  if (outlineRadius <= 0) return 0;
  final scale = baseFontSize > 0 ? fontSize / baseFontSize : 1.0;
  return math.max(_minOutlineWidth, outlineRadius * 2 * scale);
}

/// 一条弹幕在当前画面上实际使用的字号。
///
/// 来源里的 `fontSize` 以 25 为基准（B 站默认值），按比例贴合用户设定的
/// 字号；再乘上画面高度缩放系数，内嵌小窗与全屏的弹幕视觉比例才一致。
@visibleForTesting
double danmakuFontSize(
  DanmakuComment comment,
  DanmakuSettings settings,
  Size size,
) {
  final base = _baseFontSize(settings, size);
  // 下限取 max(_minReadableFontSize, base * .75)：来源字号小于 25 时按比例
  // 缩小会跌破可读下限，小窗里尤其明显。
  return (base * (comment.fontSize / 25)).clamp(
    math.max(_minReadableFontSize, base * .75),
    base * 1.4,
  );
}

/// 轨道行高：与 [danmakuFontSize] 共用同一基准，字号缩小后轨道同步变窄。
@visibleForTesting
double danmakuLineHeight(DanmakuSettings settings, Size size) =>
    _baseFontSize(settings, size) * 1.5;

/// 剔除弹幕里无法渲染的字符。
///
/// 来源侧只过滤 C0/C1 控制字符，私用区字符、零宽与双向格式符、以及解码失败
/// 留下的 U+FFFD 仍会到达渲染层；系统字体没有对应字形时它们被画成 `□`。这里
/// 是所有来源共用的渲染边界，统一剔除这些字符，缺字方块就不会出现在画面上。
///
/// 没有字符需要剔除时返回原字符串实例，调用方据此跳过弹幕对象的复制。
String sanitizeDanmakuContent(String content) {
  if (!content.runes.any(_isUnrenderableRune)) return content;
  final buffer = StringBuffer();
  for (final rune in content.runes) {
    if (!_isUnrenderableRune(rune)) buffer.writeCharCode(rune);
  }
  return buffer.toString().trim();
}

/// 系统字体必然没有字形的字符：控制字符、零宽与双向格式符、私用区，以及
/// 解码失败留下的替换字符。组合字符（U+200C/U+200D）与变体选择符保留，
/// emoji 序列才能正常渲染。
bool _isUnrenderableRune(int rune) =>
    rune < 0x20 ||
    (rune >= 0x7F && rune <= 0x9F) ||
    rune == 0x200B ||
    (rune >= 0x200E && rune <= 0x200F) ||
    (rune >= 0x202A && rune <= 0x202E) ||
    (rune >= 0x2060 && rune <= 0x206F) ||
    rune == 0xFEFF ||
    rune == 0xFFFD ||
    (rune >= 0xE000 && rune <= 0xF8FF) ||
    (rune >= 0xF0000 && rune <= 0x10FFFD);

/// 估算单行文字宽度：按最宽的中日韩全角字（1em/字）算。
///
/// 拉丁字母与数字实际更窄，估算只会偏大；偏大意味着轨道留得更松，不会让
/// 两条弹幕撞在一起。这里刻意不做 TextPainter 排版——已经滚出画面但仍占着
/// 轨道的弹幕也要参与估算。
double _estimatedWidth(String content, double fontSize) =>
    content.characters.length * fontSize;

/// 一条轨道上最后一条弹幕的开始时刻与估算宽度。
typedef _LaneOccupancy = ({double start, double width});

/// 该轨道最早能接纳宽度为 [width] 的弹幕的时刻。
///
/// 放行时刻取两个条件的较大值：
///
///  * 上一条的尾巴已经进入画面，否则首尾相接；
///  * 新弹幕在上一条离场前追不上它——[danmakuTextOffset] 让更长的弹幕跑得
///    更快（同样的时长里要走更远的路），只按「尾巴进画面」放行，后到的长
///    弹幕会在画面里穿过前面的短弹幕。
double _laneFreeAt(
  _LaneOccupancy? previous,
  double width, {
  required double duration,
  required double screenWidth,
  required double laneGap,
}) {
  if (previous == null) return double.negativeInfinity;
  final tailEntered =
      previous.start +
      duration * previous.width / (screenWidth + previous.width);
  final noCatchUp =
      previous.start +
      duration -
      duration * screenWidth / (screenWidth + width);
  return math.max(tailEntered, noCatchUp) + laneGap;
}

/// 选一条可用轨道：先用弹幕自身指定的轨道，被占用时顺延。
///
/// 返回 null 表示所有轨道都还没空出来。
int? _claimLane(
  List<_LaneOccupancy?> lanes,
  int laneCount,
  DanmakuComment comment,
  double start,
  double width, {
  required double duration,
  required double screenWidth,
  required double laneGap,
}) {
  final preferred =
      (comment.rowId ?? comment.content.hashCode).abs() % laneCount;
  for (var offset = 0; offset < laneCount; offset++) {
    final lane = (preferred + offset) % laneCount;
    final freeAt = _laneFreeAt(
      lanes[lane],
      width,
      duration: duration,
      screenWidth: screenWidth,
      laneGap: laneGap,
    );
    if (freeAt <= start) return lane;
  }
  return null;
}

/// 轨道规划参数：可用轨道数与同轨间隔。
typedef _LanePlan = ({int laneCount, double laneGap});

/// 画面尺寸与设置对应的轨道规划参数。
_LanePlan _lanePlan({required Size size, required DanmakuSettings settings}) {
  final lineHeight = danmakuLineHeight(settings, size);
  // 轨道数上限也随画面高度收缩：小窗保持 8 条轨道会占掉大半画面，而轨道
  // 挤在更窄的行高里也读不清。密度档位在此基础上再缩放。
  final laneCap = math.max(
    1,
    (_maxLanes * settings.density.laneScale * _viewportScale(size)).round(),
  );
  final laneCount = math.max(
    1,
    math.min(laneCap, (size.height / lineHeight).floor()),
  );
  return (laneCount: laneCount, laneGap: _laneGap * settings.density.gapScale);
}

/// 把 [comments] 按开始时刻做稳定排序；已经有序时原样返回。
///
/// 稳定排序保证开始时刻相同的弹幕保持输入顺序，有限轨道里被接纳的条目
/// 不随后续乱序条目而改变。
List<DanmakuComment> _orderedByStart(List<DanmakuComment> comments) {
  if (_isSortedByStart(comments)) return comments;
  final order = List<int>.generate(comments.length, (index) => index)
    ..sort((a, b) {
      final byStart = comments[a].startTime.compareTo(comments[b].startTime);
      return byStart != 0 ? byStart : a.compareTo(b);
    });
  return [for (final index in order) comments[index]];
}

/// 把一条弹幕规划进 [lanes]，成功时返回条目并更新轨道占用。
///
/// [DanmakuTimeline.build] 与 [DanmakuIncrementalTimeline] 共用这份逻辑，
/// 两者的轨道分配、清洗与宽度估算必须完全一致。返回 null 表示这条弹幕没有
/// 可渲染文字，或所有轨道都被占满（后者不更新占用状态）。
DanmakuTimelineEntry? _placeComment(
  DanmakuComment comment,
  List<_LaneOccupancy?> lanes, {
  required _LanePlan plan,
  required DanmakuSettings settings,
  required Size size,
}) {
  final content = sanitizeDanmakuContent(comment.content);
  // 清洗后没有可渲染文字的弹幕直接丢弃，不再占轨道。
  if (content.isEmpty) return null;
  final renderable = identical(content, comment.content)
      ? comment
      : DanmakuComment(
          startTime: comment.startTime,
          mode: comment.mode,
          fontSize: comment.fontSize,
          colorArgb: comment.colorArgb,
          content: content,
          rowId: comment.rowId,
        );
  final start = _startSeconds(renderable);
  final width = _estimatedWidth(
    renderable.content,
    danmakuFontSize(renderable, settings, size),
  );
  final lane = _claimLane(
    lanes,
    plan.laneCount,
    renderable,
    start,
    width,
    duration: settings.regularDuration,
    screenWidth: size.width,
    laneGap: plan.laneGap,
  );
  if (lane == null) return null;

  lanes[lane] = (start: start, width: width);
  return (comment: renderable, lane: lane, start: start);
}

/// 预规划好的弹幕时间线。
///
/// 轨道规划必须从第一条已开始的弹幕算起（见 [planDanmakuSlots]），所以它
/// 天然是累积的：每条弹幕的轨道取决于更早的弹幕。把整段结果缓存下来后，
/// 重绘只按固定长度的可见窗口切片，不再每帧从时间轴起点重扫全量弹幕。
@immutable
final class const DanmakuTimeline(
  final List<DanmakuTimelineEntry> _entries,
  final double regularDuration,
) {
  factory build({
    required List<DanmakuComment> comments,
    required Size size,
    required DanmakuSettings settings,
  }) {
    if (size.isEmpty) {
      return DanmakuTimeline(const [], settings.regularDuration);
    }

    final plan = _lanePlan(size: size, settings: settings);
    final lanes = List<_LaneOccupancy?>.filled(plan.laneCount, null);
    final entries = <DanmakuTimelineEntry>[];
    for (final comment in _orderedByStart(comments)) {
      final entry = _placeComment(
        comment,
        lanes,
        plan: plan,
        settings: settings,
        size: size,
      );
      if (entry != null) entries.add(entry);
    }
    return DanmakuTimeline(
      List<DanmakuTimelineEntry>.unmodifiable(entries),
      settings.regularDuration,
    );
  }

  /// 时间线里成功分到轨道的弹幕总数，包含已经滚出画面的那些。
  @visibleForTesting
  int get scheduledCount => _entries.length;

  /// 返回 [positionSeconds] 这一刻仍在滚动的弹幕。
  ///
  /// 所有弹幕的滚动时长都是 [regularDuration]，可见窗口长度因此固定；
  /// 用两次二分定位窗口，成本是 O(log n + 可见条数)。
  List<DanmakuSlot> slotsAt(double positionSeconds) {
    final first = _lowerBound(positionSeconds - regularDuration);
    final end = _upperBound(positionSeconds);
    if (first >= end) return const [];
    return [
      for (var i = first; i < end; i++)
        (comment: _entries[i].comment, lane: _entries[i].lane),
    ];
  }

  int _lowerBound(double value) {
    var low = 0;
    var high = _entries.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (_entries[mid].start < value) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }

  int _upperBound(double value) {
    var low = 0;
    var high = _entries.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (_entries[mid].start <= value) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }
}

/// 增量维护的弹幕时间线，供直播这类持续追加的场景使用。
///
/// [DanmakuTimeline.build] 每次都从第一条弹幕重扫并重新分配轨道，因此
/// [DanmakuLayoutCache] 只能在弹幕列表实例不变时命中。直播每到达一条弹幕就换
/// 一次列表实例，全量重建的代价随保留条数增长。本类型保留轨道占用状态与已排
/// 条目：追加一条只需 O(laneCount)，裁剪只推进可视条目的起点而**不重排仍在
/// 屏上的弹幕**。
///
/// 复用前提（不满足时由调用方回退全量 [DanmakuTimeline.build]）：输入按开始
/// 时刻非降序到达。追加时刻早于此前任意一条会破坏轨道规划所依赖的顺序，此时
/// [append] 返回 false 且不修改状态。
final class DanmakuIncrementalTimeline({
  required final Size size,
  required final DanmakuSettings settings,
}) {
  /// 从完整序列构建，行为与 [DanmakuTimeline.build] 一致（含稳定排序）。
  factory build({
    required List<DanmakuComment> comments,
    required Size size,
    required DanmakuSettings settings,
  }) {
    final timeline = DanmakuIncrementalTimeline(size: size, settings: settings);
    // 与 DanmakuTimeline.build 一致：空视口不排任何弹幕。
    if (size.isEmpty) return timeline;
    for (final comment in _orderedByStart(comments)) {
      timeline.append(comment);
    }
    return timeline;
  }

  late final _LanePlan _plan = _lanePlan(size: size, settings: settings);
  late final List<_LaneOccupancy?> _lanes = List<_LaneOccupancy?>.filled(
    _plan.laneCount,
    null,
  );
  final List<DanmakuTimelineEntry> _entries = [];

  /// [_entries] 里下标小于 [_head] 的条目已被裁剪，只在物理回收前缀前用于定位。
  int _head = 0;
  double _lastStart = double.negativeInfinity;
  int _appendCount = 0;

  /// 仍保留在缓冲里（未被裁剪）的条目数，用于验证内存有界。
  @visibleForTesting
  int get retainedCount => _entries.length - _head;

  /// 成功分到轨道的弹幕累计数，含已被裁剪的条目；与全量
  /// [DanmakuTimeline.scheduledCount] 语义一致。
  @visibleForTesting
  int get scheduledCount => _appendCount;

  /// 追加一条弹幕。
  ///
  /// 返回 false 表示它破坏了「开始时刻非降序」前提，状态未改变，调用方应改用
  /// 全量 [DanmakuTimeline.build]。没有可渲染文字或所有轨道占满的弹幕不会进入
  /// 时间线，但这不构成前提失效。
  bool append(DanmakuComment comment) {
    final start = _startSeconds(comment);
    if (start < _lastStart) return false;
    _lastStart = start;
    final entry = _placeComment(
      comment,
      _lanes,
      plan: _plan,
      settings: settings,
      size: size,
    );
    if (entry != null) {
      _entries.add(entry);
      _appendCount++;
    }
    return true;
  }

  /// 丢弃开始时刻早于 [cutoffSeconds] 的条目。
  ///
  /// 只推进可视条目的起点并回收缓冲前缀；轨道占用状态保持不变，所以仍留在
  /// 窗口内的弹幕不会因为移除前序条目而重新排轨、跳行。
  void pruneBefore(double cutoffSeconds) {
    var advanced = 0;
    while (_head + advanced < _entries.length &&
        _entries[_head + advanced].start < cutoffSeconds) {
      advanced++;
    }
    if (advanced == 0) return;
    _head += advanced;
    // 摊还 O(1)：前缀至少占一半时才搬移，避免每次裁剪都移动整个缓冲。
    if (_head * 2 >= _entries.length) {
      _entries.removeRange(0, _head);
      _head = 0;
    }
  }

  /// 返回 [positionSeconds] 这一刻仍在滚动的弹幕，语义同
  /// [DanmakuTimeline.slotsAt]。
  List<DanmakuSlot> slotsAt(double positionSeconds) {
    final first = _lowerBound(positionSeconds - settings.regularDuration);
    final end = _upperBound(positionSeconds);
    if (first >= end) return const [];
    return [
      for (var i = first; i < end; i++)
        (comment: _entries[i].comment, lane: _entries[i].lane),
    ];
  }

  int _lowerBound(double value) {
    var low = _head;
    var high = _entries.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (_entries[mid].start < value) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }

  int _upperBound(double value) {
    var low = _head;
    var high = _entries.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (_entries[mid].start <= value) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }
}

/// 缓存 `(comments, size, settings)` 对应的轨道规划结果。
///
/// 普通弹幕列表（点播）走全量路径：[comments] 必须是稳定实例，内容变化时要换
/// 一个新列表，缓存才会失效，原地修改同一个列表不会被发现。
///
/// 直播使用 [DanmakuLiveFeedSnapshot]，走 [slotsAt] 的增量路径：只处理上次以来
/// 追加的弹幕，并按可视窗口裁剪已过期条目，配置变化或前提失效时才全量重建。
final class DanmakuLayoutCache() {
  List<DanmakuComment>? _comments;
  Size? _size;
  DanmakuSettings? _settings;
  DanmakuTimeline? _timeline;
  int _builds = 0;

  DanmakuIncrementalTimeline? _live;
  DanmakuLiveFeedSnapshot? _liveSnapshot;
  Size? _liveSize;
  DanmakuSettings? _liveSettings;
  int _liveEpoch = 0;

  /// 上次增量消费到的追加序号（绝对、单调递增）。
  int _appliedUpTo = 0;

  /// 上次绘制位置；位置回退时增量时间线已按更大位置裁掉了仍在缓冲里的
  /// 条目，必须从快照重建，否则回退后会漏画。
  double _liveLastPosition = double.negativeInfinity;

  /// 全量重建次数。增量追加不计入，因此可用于断言「不随每条到达线性增长」。
  @visibleForTesting
  int get buildCount => _builds;

  /// 增量路径成功追加的条目数，测试用来确认走的是增量而非全量重建。
  @visibleForTesting
  int get liveAppendCount => _live?.scheduledCount ?? 0;

  DanmakuTimeline timelineFor({
    required List<DanmakuComment> comments,
    required Size size,
    required DanmakuSettings settings,
  }) {
    final cached = _timeline;
    if (cached != null &&
        identical(comments, _comments) &&
        size == _size &&
        settings == _settings) {
      return cached;
    }

    final timeline = DanmakuTimeline.build(
      comments: comments,
      size: size,
      settings: settings,
    );
    _comments = comments;
    _size = size;
    _settings = settings;
    _timeline = timeline;
    _builds++;
    return timeline;
  }

  /// 返回 [positionSeconds] 这一刻要绘制的弹幕。
  ///
  /// [comments] 为 [DanmakuLiveFeedSnapshot] 时走增量路径，其余列表走全量缓存。
  List<DanmakuSlot> slotsAt({
    required List<DanmakuComment> comments,
    required Size size,
    required DanmakuSettings settings,
    required double positionSeconds,
  }) {
    if (comments is! DanmakuLiveFeedSnapshot) {
      return timelineFor(
        comments: comments,
        size: size,
        settings: settings,
      ).slotsAt(positionSeconds);
    }
    if (size.isEmpty) return const [];

    // 位置回退（系统时钟被调回）时，增量时间线已按先前更大的位置裁掉了
    // 仍在缓冲里的条目；从快照重建才能把它们放回可见窗口，行为与全量路径一致。
    final rewind = positionSeconds < _liveLastPosition;
    final timeline = _liveTimeline(
      comments,
      size: size,
      settings: settings,
      rewind: rewind,
    );
    _liveLastPosition = positionSeconds;
    // 窗口是 (position - duration, position]，严格早于下界的条目已经离屏，
    // 裁剪它们不会影响仍在屏上的弹幕。
    timeline.pruneBefore(positionSeconds - settings.regularDuration);
    return timeline.slotsAt(positionSeconds);
  }

  DanmakuIncrementalTimeline _liveTimeline(
    DanmakuLiveFeedSnapshot snapshot, {
    required Size size,
    required DanmakuSettings settings,
    required bool rewind,
  }) {
    final cached = _live;
    if (!rewind &&
        cached != null &&
        identical(snapshot, _liveSnapshot) &&
        size == _liveSize &&
        settings == _liveSettings) {
      return cached;
    }

    final live = cached;
    if (!rewind &&
        live != null &&
        size == _liveSize &&
        settings == _liveSettings &&
        snapshot.epoch == _liveEpoch) {
      // 只消费上次以来追加的弹幕。已在本帧之前被裁剪掉的（绝对序号小于
      // prunedThrough）无需补排：它们开始时刻早于裁剪点，已离屏，而且按
      // _laneFreeAt 的几何在任何新弹幕到达时都已让出轨道，跳过不改变后续
      // 弹幕的轨道分配。
      final from = math.max(_appliedUpTo, snapshot.prunedThrough);
      var appended = true;
      for (var absolute = from; absolute < snapshot.totalAppended; absolute++) {
        if (!live.append(snapshot.commentAt(absolute))) {
          appended = false;
          break;
        }
      }
      if (appended) {
        _appliedUpTo = snapshot.totalAppended;
        _liveSnapshot = snapshot;
        return live;
      }
      // 非单调输入：落到全量重建。
    }

    final rebuilt = DanmakuIncrementalTimeline.build(
      comments: [for (final comment in snapshot.retainedComments) comment],
      size: size,
      settings: settings,
    );
    _live = rebuilt;
    _liveSnapshot = snapshot;
    _liveSize = size;
    _liveSettings = settings;
    _liveEpoch = snapshot.epoch;
    _appliedUpTo = snapshot.totalAppended;
    _builds++;
    return rebuilt;
  }
}

/// 按文字内容与样式缓存已经排版好的 [TextPainter]。
///
/// 可见弹幕只有十几到几十条，但每帧都重新 `layout()` 仍会重复做字形排版
/// 与描边计算；命中缓存时可以直接 `paint`。超过 [maxEntries] 时淘汰最久
/// 未使用的一条并释放它。
final class DanmakuTextPainterCache({
  final int maxEntries = _defaultTextPainterCacheSize,
}) {
  final Map<_TextPainterKey, DanmakuTextPainters> _painters = {};
  int _hits = 0;
  int _misses = 0;

  @visibleForTesting
  int get hitCount => _hits;

  @visibleForTesting
  int get missCount => _misses;

  @visibleForTesting
  int get length => _painters.length;

  int get _limit => math.max(1, maxEntries);

  DanmakuTextPainters obtain({
    required String content,
    required double fontSize,
    required double opacity,
    required double outlineWidth,
    required Color onScrim,
    required Color outline,
    required double maxWidth,
  }) {
    final key = (
      content: content,
      fontSize: fontSize,
      opacity: opacity,
      outlineWidth: outlineWidth,
      onScrim: onScrim,
      outline: outline,
      maxWidth: maxWidth,
    );

    final cached = _painters.remove(key);
    if (cached != null) {
      _painters[key] = cached;
      _hits++;
      return cached;
    }

    _misses++;
    final painters = _layoutTextPainters(
      content: content,
      fontSize: fontSize,
      opacity: opacity,
      outlineWidth: outlineWidth,
      onScrim: onScrim,
      outline: outline,
      maxWidth: maxWidth,
    );
    _painters[key] = painters;
    if (_painters.length > _limit) {
      final oldest = _painters.remove(_painters.keys.first);
      if (oldest != null) {
        oldest.fill.dispose();
        oldest.outline?.dispose();
      }
    }
    return painters;
  }

  void dispose() {
    for (final painters in _painters.values) {
      painters.fill.dispose();
      painters.outline?.dispose();
    }
    _painters.clear();
  }
}

/// 一次弹幕渲染会话共享的缓存。
///
/// 由浮层的 `State` 持有：`CustomPainter` 实例每次 build 都会重建，
/// 缓存不能放在 painter 内部。
final class DanmakuRenderCache({
  final int maxTextPainters = _defaultTextPainterCacheSize,
}) {
  this : textPainters = DanmakuTextPainterCache(maxEntries: maxTextPainters);

  final DanmakuLayoutCache layout = DanmakuLayoutCache();
  final DanmakuTextPainterCache textPainters;

  void dispose() => textPainters.dispose();
}

DanmakuTextPainters _layoutTextPainters({
  required String content,
  required double fontSize,
  required double opacity,
  required double outlineWidth,
  required Color onScrim,
  required Color outline,
  required double maxWidth,
}) {
  TextPainter layout(TextStyle style) => TextPainter(
    text: TextSpan(text: content, style: style),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout(maxWidth: maxWidth);

  final fill = layout(
    TextStyle(
      color: onScrim.withValues(alpha: opacity),
      fontSize: fontSize,
      fontWeight: FontWeight.w500,
    ),
  );

  final stroke = outlineWidth <= 0
      ? null
      : layout(
          TextStyle(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = outlineWidth
              ..strokeJoin = StrokeJoin.round
              // 描边不乘 opacity：轮廓的作用是保证任意画面亮度下都可读，
              // 跟着填充一起变淡会在亮画面上重新糊掉（#857）。
              ..color = outline,
            fontSize: fontSize,
            fontWeight: FontWeight.w500,
          ),
        );

  return (fill: fill, outline: stroke);
}

/// 单条弹幕在画面上的落点。
///
/// 所有弹幕都从右向左穿过画面；`progress` 为 0 时在右边缘外，1 时在左边缘外。
@visibleForTesting
Offset danmakuTextOffset({
  required Size size,
  required double textWidth,
  required int lane,
  required double lineHeight,
  required double progress,
}) =>
    Offset(size.width - progress * (size.width + textWidth), lane * lineHeight);

/// 共享弹幕画家：视频弹幕浮层与直播弹幕浮层复用。
///
/// [position] 是当前时间轴位置（Duration），[comments] 中的每条弹幕
/// 以 [DanmakuComment.startTime] 标记其出现时刻。可见性窗口与轨道分配
/// 见 [planDanmakuSlots]。
///
/// [cache] 由调用方的 `State` 持有并跨帧传入；不传时每帧重新规划、
/// 重新排版，行为与旧实现一致，只是没有跨帧复用。
///
/// [comments] 必须是不可变快照：内容变化时换一个新列表。原地修改同一个
/// 列表不会被 `shouldRepaint` 或缓存发现，画面会停留在旧内容。
final class DanmakuPainter({
  required final List<DanmakuComment> comments,
  required final Duration position,
  required final DanmakuSettings settings,
  required final DanmakuColors colors,
  final DanmakuRenderCache? cache,
}) extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final currentSeconds =
        position.inMicroseconds / Duration.microsecondsPerSecond;
    final lineHeight = danmakuLineHeight(settings, size);
    final layoutCache = cache;
    final slots = layoutCache != null
        ? layoutCache.layout.slotsAt(
            comments: comments,
            size: size,
            settings: settings,
            positionSeconds: currentSeconds,
          )
        : DanmakuTimeline.build(
            comments: comments,
            size: size,
            settings: settings,
          ).slotsAt(currentSeconds);
    for (final slot in slots) {
      _paintComment(
        canvas,
        size,
        slot.comment,
        lineHeight,
        slot.lane,
        danmakuFontSize(slot.comment, settings, size),
        currentSeconds,
      );
    }
  }

  void _paintComment(
    Canvas canvas,
    Size size,
    DanmakuComment comment,
    double lineHeight,
    int lane,
    double fontSize,
    double currentSeconds,
  ) {
    final outlineWidth = danmakuOutlineWidth(
      outlineRadius: settings.outlineRadius,
      fontSize: fontSize,
      baseFontSize: settings.fontSize,
    );
    final textCache = cache?.textPainters;
    final painters =
        textCache?.obtain(
          content: comment.content,
          fontSize: fontSize,
          opacity: settings.opacity,
          outlineWidth: outlineWidth,
          onScrim: colors.onScrim,
          outline: colors.outline,
          maxWidth: size.width * 1.5,
        ) ??
        _layoutTextPainters(
          content: comment.content,
          fontSize: fontSize,
          opacity: settings.opacity,
          outlineWidth: outlineWidth,
          onScrim: colors.onScrim,
          outline: colors.outline,
          maxWidth: size.width * 1.5,
        );

    final elapsed = currentSeconds - _startSeconds(comment);
    final progress = (elapsed / settings.regularDuration).clamp(0.0, 1.0);
    final offset = danmakuTextOffset(
      size: size,
      textWidth: painters.fill.width,
      lane: lane,
      lineHeight: lineHeight,
      progress: progress,
    );

    painters.outline?.paint(canvas, offset);
    painters.fill.paint(canvas, offset);
    if (textCache == null) {
      painters.fill.dispose();
      painters.outline?.dispose();
    }
  }

  @override
  bool shouldRepaint(DanmakuPainter oldDelegate) =>
      position != oldDelegate.position ||
      !identical(comments, oldDelegate.comments) ||
      settings != oldDelegate.settings ||
      colors != oldDelegate.colors ||
      cache != oldDelegate.cache;
}
