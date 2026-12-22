import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/semantics.dart' show SemanticsConfiguration;
import 'package:material_ui/material_ui.dart';

/// 一行元信息里的一个字段。
///
/// [priority] 越高越重要。一行放不下时，[MetadataLine] 先截断 [truncatable]
/// 的字段，再丢掉分值最低的字段，而不是把整串文字交给省略号：多个字段拼成
/// 一个字符串再截断，被吃掉的总是排在末尾的那几个，而它们常常正是读者最需要
/// 的数字（#682）。
///
/// [truncatable] 标出长度不受控、信息量又最低的字段（创作者名）。放不下时它
/// 先被截断并在结尾渐隐；连最小宽度都留不出时它整个退出，把位置让给排在它后面
/// 的播放量与时间。截断只影响绘制：语义标签始终是完整文字，读屏不会读到半截
/// 名字。
///
/// [icon] 是可选的字段前置图标，用 Material 图标字体绘制在 [text] 之前。它只
/// 参与排版与绘制，不进入语义标签——屏幕阅读器读的是字段文字本身。
@immutable
class const MetadataPart(
  final String text, {
  final IconData? icon,
  final int priority = 0,
  final bool truncatable = false,
}) extends Equatable {
  @override
  List<Object?> get props => [text, icon, priority, truncatable];
}

/// 单行元信息：字段按给定顺序排列，宽度不够时先截断 [MetadataPart.truncatable]
/// 字段，再按 [MetadataPart.priority] 从低到高逐个丢弃，直到剩下的字段能完整
/// 排下。
///
/// 保留的字段各自排版、依次绘制：图标要落在正文的光学中心上，被截断的字段要在
/// 结尾做透明度渐隐，这两件事只有分开画才做得到。只剩一个字段仍放不下时
/// （例如卡片宽度小于一个播放量），那一个字段本身才允许被省略号截断，而不是
/// 连带前面已经排下的字段一起消失。
///
/// 之所以不用 `LayoutBuilder` 取宽度：这些卡片也会出现在按固有尺寸测量的
/// 容器里（golden 用例的 `Table`、`IntrinsicHeight`），而 `LayoutBuilder`
/// 无法回答固有尺寸查询，会直接抛异常。这里改用自定义渲染对象，在
/// [RenderBox.performLayout] 里量宽度，固有尺寸按「全部字段」回答——固有
/// 尺寸只用于分配空间，给上界即可。
class const MetadataLine({
  required final List<MetadataPart> parts,
  required final String separator,
  required final TextStyle style,
  super.key,
}) extends LeafRenderObjectWidget {
  /// 卡片里的 `Text` 会把自身样式合并到环境样式上，量测必须用同一份结果，
  /// 否则继承来的字体、字距与行高会让预算偏小；系统的「粗体文字」辅助功能
  /// 也是 `Text` 自己加的，这里照做，否则开启后元信息会比标题细。
  TextStyle _resolveStyle(BuildContext context) {
    final resolved = DefaultTextStyle.of(context).style.merge(style);
    return MediaQuery.boldTextOf(context)
        ? resolved.merge(const TextStyle(fontWeight: FontWeight.bold))
        : resolved;
  }

  @override
  RenderMetadataLine createRenderObject(BuildContext context) =>
      RenderMetadataLine(
        parts: parts,
        separator: separator,
        style: _resolveStyle(context),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
        // `Text` 会把应用语言区域交给 `TextPainter` 选字形；CJK 的回退字体
        // 随语言区域变化，缺了它会和同一屏里的其它文字不一致。
        locale: Localizations.maybeLocaleOf(context),
      );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderMetadataLine renderObject,
  ) {
    renderObject
      ..parts = parts
      ..separator = separator
      ..style = _resolveStyle(context)
      ..textScaler = MediaQuery.textScalerOf(context)
      ..textDirection = Directionality.of(context)
      ..locale = Localizations.maybeLocaleOf(context);
  }
}

/// 一行文字按哪一档墨迹对齐图标。
enum _InkTier() {
  /// 行内有汉字：墨迹更高，图标也要更高。
  ideograph,

  /// 只有数字或拉丁字母：对齐它们较低的墨迹，图标不会显得虚大。
  latin,
}

/// 字段里图标的绘制信息。
///
/// 字形墨迹既不铺满 em 框，宽度也不等于字形的步进宽度：三角形的墨迹只有
/// 0.58em 高、0.46em 宽，四周还留着空白。为了把 0.58em 高的三角形撑到汉字
/// 墨迹的高度，字号要放大到约 1.6 倍，步进宽度也随之变宽。所以占位按墨迹
/// 宽度加一个空格推进，绘制时再按墨迹偏移回退，图标的左右间距就与字号无关。
final class _IconSlot(
  final TextPainter painter, {

  /// 本字段里图标占用的横向宽度：墨迹宽度 + 一个空格。
  required final double advance,
}) {
  void dispose() => painter.dispose();
}

/// 排版后的一个字段：图标（可选）与正文各自一个 painter，宽度是两者之和。
final class _Segment(
  final MetadataPart part,

  /// 实际排版的文字。截断发生时它是原文的前缀。
  final String text, {
  required final TextPainter painter,
  required final _IconSlot? icon,

  /// 结尾做了渐隐（只影响绘制，语义标签仍是完整文字）。
  required final bool truncated,
}) {
  _Segment withIcon(_IconSlot? icon) =>
      _Segment(part, text, painter: painter, icon: icon, truncated: truncated);

  double get iconAdvance => icon?.advance ?? 0;

  double get width => iconAdvance + painter.width;

  void dispose() {
    painter.dispose();
    icon?.dispose();
  }
}

/// [MetadataLine] 的渲染对象：先按「截断 → 丢字段」的顺序挑出放得下的字段，
/// 再把它们各自排版、依次绘制。
class RenderMetadataLine extends RenderBox {
  // 字段要在 `updateRenderObject` 里改写，primary constructor 只能生成 final
  // 字段，所以这个构造函数只能是普通构造函数（同 `_VerticalDrag` 的处理）。
  // ignore: use_primary_constructors, unnecessary_type_name_in_constructor
  RenderMetadataLine({
    required List<MetadataPart> parts,
    required this._separator,
    required this._style,
    required this._textScaler,
    required this._textDirection,
    this._locale,
  }) : _visible = _withoutEmpty(parts);

  static List<MetadataPart> _withoutEmpty(List<MetadataPart> parts) =>
      parts.where((part) => part.text.isNotEmpty).toList(growable: false);

  // lib 里不许出现非 ASCII 字面量（见 hardcoded_copy_test），所以省略号按码位
  // 构造，和 `app/lib/utils/text.dart` 的做法一致。
  static final String _ellipsis = String.fromCharCode(0x2026);

  /// 截断后的正文至少要留下的宽度：再短就认不出是谁，不如整条让位给播放量
  /// 与时间。
  static const double _minTruncatedTextWidth = 32;

  /// 结尾渐隐的长度。
  static const double _fadeWidth = 16;

  /// 汉字墨迹相对基线的上下边界（Noto Sans SC 在 100px 下实测 0.85em / 0.09em）。
  ///
  /// 汉字墨迹跨在基线上，既不从基线起算、也不对称于基线：图标要与它上下都
  /// 对齐，就必须同时知道这两个边界，而不是只把底边压在基线上。
  static const double _ideographInkAboveBaseline = 0.85;
  static const double _ideographInkBelowBaseline = 0.09;

  /// 拉丁数字墨迹相对基线的上下边界（Roboto 实测 0.75em / 0.01em）。
  ///
  /// 行里没有汉字时图标对齐这一档，避免在纯英文副信息里放大到汉字高度。
  static const double _latinInkAboveBaseline = 0.75;
  static const double _latinInkBelowBaseline = 0.01;

  /// 图标字形（`AppIcons.playOutline` 的镂空三角形）墨迹在 em 框内的位置，
  /// 100px 下实测：上 0.21em、高 0.58em、左 0.33em、宽 0.46em。
  ///
  /// 墨迹在框内上下居中（0.21 + 0.58 / 2 = 0.5），所以按「框心对准墨迹带
  /// 中心」落笔即可。这些比例只描述这一个字形，换字形要重新实测。
  static const double _iconInkTopRatio = 0.21;
  static const double _iconInkHeightRatio = 0.58;
  static const double _iconInkLeftRatio = 0.33;
  static const double _iconInkWidthRatio = 0.46;

  /// 本行按哪一档墨迹对齐图标：行内有汉字时取汉字档，只剩数字或拉丁字母时
  /// 取拉丁档。
  ///
  /// 档位按**最终留在行里的文字**定：窄卡片丢掉中文作者名后只剩数字，图标
  /// 就得跟着降到数字高度，否则它仍比旁边的数字高出一截。
  _InkTier _tier = _InkTier.ideograph;

  static final RegExp _ideograph = RegExp(
    r'[\u2E80-\u9FFF\uF900-\uFAFF\uFF00-\uFFEF]',
  );

  static _InkTier _tierOf(Iterable<String> texts) =>
      texts.any(_ideograph.hasMatch) ? _InkTier.ideograph : _InkTier.latin;

  static double _inkAbove(_InkTier tier) => tier == _InkTier.ideograph
      ? _ideographInkAboveBaseline
      : _latinInkAboveBaseline;

  static double _inkBelow(_InkTier tier) => tier == _InkTier.ideograph
      ? _ideographInkBelowBaseline
      : _latinInkBelowBaseline;

  double get _inkAboveBaseline => _inkAbove(_tier);

  double get _inkBelowBaseline => _inkBelow(_tier);

  double get _fontSize => _style.fontSize ?? 14;

  /// [tier] 档正文最高的墨迹高度，已按 [TextScaler] 缩放。
  ///
  /// 缩放必须作用在字号上再乘比例，不能把「比例 × 字号」整体交给 scaler：
  /// 非线性 scaler 下 `scale(ratio × F) != ratio × scale(F)`，图标会与正文
  /// 缩成不同比例（#1177 事项 A 第 7 条）。
  double _scaledInkHeight(_InkTier tier) =>
      (_inkAbove(tier) + _inkBelow(tier)) * _textScaler.scale(_fontSize);

  final TextPainter _scratch = TextPainter(maxLines: 1);

  /// 字段之间的分隔符。排版时按 [_separator] 建一次，绘制时复用它，
  /// 保证绘制宽度与 `_totalWidthOf` 计入的宽度一致。
  TextPainter? _separatorPainter;

  List<_Segment> _segments = const [];
  String _rendered = '';
  bool _textWasClipped = false;
  double _lineHeightValue = 0;
  double _baselineValue = 0;
  int _layoutCount = 0;

  List<MetadataPart> _visible;
  String _separator;
  TextStyle _style;
  TextScaler _textScaler;
  TextDirection _textDirection;
  Locale? _locale;

  // 语义标签由 `_visible` 和 `_separator` 拼成，改了它们就得让语义树重算，
  // 否则屏幕阅读器会继续播报改动前的那一串。
  set parts(List<MetadataPart> value) {
    final visible = _withoutEmpty(value);
    if (listEquals(_visible, visible)) return;
    _visible = visible;
    markNeedsLayout();
    markNeedsSemanticsUpdate();
  }

  set separator(String value) {
    if (_separator == value) return;
    _separator = value;
    markNeedsLayout();
    markNeedsSemanticsUpdate();
  }

  set style(TextStyle value) {
    if (_style == value) return;
    _style = value;
    markNeedsLayout();
  }

  set textScaler(TextScaler value) {
    if (_textScaler == value) return;
    _textScaler = value;
    markNeedsLayout();
  }

  set textDirection(TextDirection value) {
    if (_textDirection == value) return;
    _textDirection = value;
    markNeedsLayout();
    markNeedsSemanticsUpdate();
  }

  set locale(Locale? value) {
    if (_locale == value) return;
    _locale = value;
    markNeedsLayout();
  }

  /// 实际排进这一行的文字：宽度不够时它是截断 / 丢掉低分字段后的结果。
  @visibleForTesting
  String get renderedText => _rendered;

  /// 这一行的文字是否被省略号截断（只剩一个字段仍放不下才会发生）。
  @visibleForTesting
  bool get textWasClipped => _textWasClipped;

  /// 是否有字段被截断并以渐隐结尾。
  @visibleForTesting
  bool get textWasTruncated => _segments.any((segment) => segment.truncated);

  /// 已执行的排版次数，用来验证值相等的重建不会触发重新排版。
  @visibleForTesting
  int get layoutCount => _layoutCount;

  double _measure(String text) {
    _scratch
      ..text = TextSpan(text: text, style: _style)
      ..textDirection = _textDirection
      ..textScaler = _textScaler
      ..locale = _locale
      ..maxLines = 1
      ..ellipsis = null;
    _scratch.layout();
    return _scratch.width;
  }

  /// 一行文字在真实字体下的高度。样本同时含拉丁与 CJK 字形：行高由该行实际
  /// 用到的字体决定，只量 `M` 会漏掉更高的 CJK 回退字体。
  double _measureLineHeight() {
    _measure('${String.fromCharCode(0x4E2D)}M');
    return _scratch.height;
  }

  _Segment _buildSegment(
    MetadataPart part, {
    required _InkTier tier,
    String? text,
    double maxWidth = double.infinity,
    bool ellipsis = false,
    bool truncated = false,
  }) {
    final content = text ?? part.text;
    final painter = TextPainter(
      text: TextSpan(text: content, style: _style),
      textDirection: _textDirection,
      textScaler: _textScaler,
      locale: _locale,
      maxLines: 1,
      ellipsis: ellipsis ? _ellipsis : null,
    )..layout(maxWidth: maxWidth);
    final icon = part.icon;
    return _Segment(
      part,
      content,
      painter: painter,
      icon: icon == null ? null : _buildIconSlot(icon, tier),
      truncated: truncated,
    );
  }

  /// 图标字形排成与正文最高墨迹等高的尺寸，占位宽度是墨迹宽度加一个空格。
  ///
  /// 不直接拿字形步进宽度当占位：为了把 0.58em 高的三角形撑到汉字墨迹的
  /// 高度，字号要放大到约 1.6 倍，步进宽度也随之变宽，左右各留一大段空白。
  /// 按墨迹宽度推进、落笔时回退墨迹左边距，图标的左右间距就与字号无关。
  _IconSlot _buildIconSlot(IconData icon, _InkTier tier) {
    final painter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          // 目标墨迹高度已经按平台 scaler 缩放过了，这里直接给出最终字号：
          // 再经一遍非线性 scaler 会把图标缩成另一个比例，与正文错开。
          fontSize: _scaledInkHeight(tier) / _iconInkHeightRatio,
          height: 1,
          color: _style.color,
        ),
      ),
      textDirection: _textDirection,
      textScaler: TextScaler.noScaling,
      locale: _locale,
      maxLines: 1,
    )..layout();
    final box = painter.height;
    return _IconSlot(
      painter,
      advance: box * _iconInkWidthRatio + _measure(' '),
    );
  }

  double _totalWidthOf(List<_Segment> segments, double separatorWidth) {
    if (segments.isEmpty) return 0;
    var total = separatorWidth * (segments.length - 1);
    for (final segment in segments) {
      total += segment.width;
    }
    return total;
  }

  /// 能完整排进 [maxWidth] 的字段子集，保持原有顺序。
  List<_Segment> _fit(List<_Segment> segments, double maxWidth, _InkTier tier) {
    if (!maxWidth.isFinite || segments.length < 2) return segments;

    final separatorWidth = _measure(_separator);
    var total = _totalWidthOf(segments, separatorWidth);
    while (total > maxWidth && segments.length > 1) {
      final flexible = _flexibleIndex(segments);
      if (flexible != null) {
        final target = segments[flexible];
        final available =
            maxWidth - (total - target.width) - target.iconAdvance;
        final text = available < _textScaler.scale(_minTruncatedTextWidth)
            ? ''
            : _truncate(target.part.text, available);
        if (text.isNotEmpty) {
          final replacement = _buildSegment(
            target.part,
            tier: tier,
            text: text,
            truncated: true,
          );
          target.dispose();
          segments[flexible] = replacement;
          break;
        }
        // 截断也留不出可读的宽度：这个字段整个退出，把位置让给排在它后面的
        // 播放量与时间。
        target.dispose();
        segments.removeAt(flexible);
      } else {
        // 没有可截断字段：丢掉分值最低的一个。同分时丢靠后的字段，阅读顺序
        // 上靠前的字段更重要。
        var dropIndex = 0;
        for (var i = 1; i < segments.length; i++) {
          if (segments[i].part.priority <= segments[dropIndex].part.priority) {
            dropIndex = i;
          }
        }
        segments[dropIndex].dispose();
        segments.removeAt(dropIndex);
      }
      total = _totalWidthOf(segments, separatorWidth);
    }
    return segments;
  }

  /// 丢掉字段后最高字形可能从汉字降到数字，按最终留下的文字重排一次图标。
  ///
  /// 只降不升：字段只会越丢越少，重排不会把丢掉的字段再拉回来，因此不会在
  /// 两档之间来回震荡。
  List<_Segment> _retuneInk(
    List<_Segment> segments,
    double maxWidth,
    _InkTier tier,
  ) {
    if (tier == _InkTier.latin) return segments;
    if (_tierOf(segments.map((segment) => segment.text)) ==
        _InkTier.ideograph) {
      return segments;
    }
    for (var i = 0; i < segments.length; i++) {
      final segment = segments[i];
      final icon = segment.part.icon;
      if (icon == null) continue;
      segment.icon?.dispose();
      segments[i] = segment.withIcon(_buildIconSlot(icon, _InkTier.latin));
    }
    return _fit(segments, maxWidth, _InkTier.latin);
  }

  /// 当前还能让位的可截断字段；同分时取靠后的那个。
  int? _flexibleIndex(List<_Segment> segments) {
    int? index;
    for (var i = 0; i < segments.length; i++) {
      final part = segments[i].part;
      if (!part.truncatable) continue;
      if (index == null || part.priority <= segments[index].part.priority) {
        index = i;
      }
    }
    return index;
  }

  /// [text] 能放进 [maxWidth] 的最长前缀。按字形簇切，避免劈开 emoji 的
  /// 代理对。
  String _truncate(String text, double maxWidth) {
    final characters = text.characters;
    var low = 0;
    var high = characters.length;
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      if (_measure(characters.take(middle).toString()) <= maxWidth) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return low == 0 ? '' : characters.take(low).toString();
  }

  void _disposeSegments() {
    for (final segment in _segments) {
      segment.dispose();
    }
    _segments = const [];
  }

  TextPainter? _buildSeparatorPainter() {
    if (_separator.isEmpty) return null;
    return TextPainter(
      text: TextSpan(text: _separator, style: _style),
      textDirection: _textDirection,
      textScaler: _textScaler,
      locale: _locale,
      maxLines: 1,
    )..layout();
  }

  @override
  void performLayout() {
    _layoutCount++;
    _disposeSegments();
    _separatorPainter?.dispose();
    _separatorPainter = _buildSeparatorPainter();
    _textWasClipped = false;
    _lineHeightValue = _measureLineHeight();

    if (_visible.isEmpty) {
      _rendered = '';
      _baselineValue = _lineHeightValue;
      size = constraints.constrain(Size(0, _lineHeightValue));
      return;
    }

    final maxWidth = constraints.hasBoundedWidth
        ? constraints.maxWidth
        : double.infinity;
    final separatorWidth = _measure(_separator);
    final tier = _tierOf(_visible.map((part) => part.text));
    var segments = _fit(
      [for (final part in _visible) _buildSegment(part, tier: tier)],
      maxWidth,
      tier,
    );
    segments = _retuneInk(segments, maxWidth, tier);
    // 绘制按最终留在行里的文字对齐：`_place` 读的就是这个字段。
    _tier = _tierOf(segments.map((segment) => segment.text));

    if (segments.length == 1 &&
        _totalWidthOf(segments, separatorWidth) > maxWidth) {
      // 只剩一个字段仍放不下：省略号是唯一还能表达「这里还有内容」的手段。
      final single = _buildSegment(
        segments.single.part,
        tier: _tier,
        maxWidth: maxWidth,
        ellipsis: true,
      );
      _textWasClipped = single.painter.didExceedMaxLines;
      segments.single.dispose();
      segments = [single];
    }

    _segments = segments;
    _rendered = segments.map((segment) => segment.text).join(_separator);
    _baselineValue = segments.first.painter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    size = constraints.constrain(
      Size(_totalWidthOf(segments, separatorWidth), _lineHeightValue),
    );
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final maxWidth = constraints.hasBoundedWidth
        ? constraints.maxWidth
        : double.infinity;
    final lineHeight = _measureLineHeight();
    if (_visible.isEmpty) return constraints.constrain(Size(0, lineHeight));

    final separatorWidth = _measure(_separator);
    final tier = _tierOf(_visible.map((part) => part.text));
    final segments = [
      for (final part in _visible) _buildSegment(part, tier: tier),
    ];
    var width = _totalWidthOf(segments, separatorWidth);
    for (final segment in segments) {
      segment.dispose();
    }
    if (width > maxWidth) width = maxWidth;
    return constraints.constrain(Size(width, lineHeight));
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    if (_visible.isEmpty) return 0;
    // 一行至少要有最高分那个字段的宽度，否则它也只能显示成省略号。
    final best = _visible.reduce((a, b) => b.priority > a.priority ? b : a);
    // 固有宽度必须按被量的文字自己定档：读上一次排版留下的 `_tier`，窄布局
    // 丢掉汉字之后会低估 CJK 内容，首次排版之前又会高估纯数字内容。
    final segment = _buildSegment(best, tier: _tierOf([best.text]));
    final width = segment.width;
    segment.dispose();
    return width;
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    if (_visible.isEmpty) return 0;
    final tier = _tierOf(_visible.map((part) => part.text));
    final segments = [
      for (final part in _visible) _buildSegment(part, tier: tier),
    ];
    final width = _totalWidthOf(segments, _measure(_separator));
    for (final segment in segments) {
      segment.dispose();
    }
    return width;
  }

  @override
  double computeMinIntrinsicHeight(double width) => _measureLineHeight();

  @override
  double computeMaxIntrinsicHeight(double width) => _measureLineHeight();

  @override
  double computeDistanceToActualBaseline(TextBaseline baseline) =>
      _baselineValue;

  @override
  bool hitTestSelf(Offset position) => true;

  /// 第 [index] 个字段里图标墨迹、正文与正文墨迹带的绘制矩形（本地坐标）。
  ///
  /// 断言图标墨迹与正文墨迹带的上下边界重合，比断言某个具体偏移更能说明
  /// 「图标与最高的字形等高、上下一致」这条规则。
  @visibleForTesting
  ({Rect? iconInk, Rect text, Rect ink}) fieldRects(int index) {
    final placed = _place(_segments[index], 0);
    return (iconInk: placed.iconInk, text: placed.text, ink: placed.ink);
  }

  /// 字段在游标 [cursor] 处的图标框 / 图标墨迹 / 正文矩形，以及下一个字段的
  /// 起始位置。
  ({Rect? icon, Rect? iconInk, Rect text, Rect ink, double next}) _place(
    _Segment segment,
    double cursor,
  ) {
    final rtl = _textDirection == TextDirection.rtl;
    final left = rtl ? cursor - segment.width : cursor;
    final slot = segment.icon;
    final textTop =
        _baselineValue -
        segment.painter.computeDistanceToActualBaseline(
          TextBaseline.alphabetic,
        );
    final textLeft = rtl ? left : left + segment.iconAdvance;
    // 行内所有字段共用同一条基线。正文墨迹带取「基线上方 [_inkAboveBaseline]
    // 到下方 [_inkBelowBaseline]」：这是这一行最高字形的墨迹范围，图标墨迹与
    // 它等高、同心，上下边界就都重合，不会出现顶端冒出一截、底部却对齐的错位。
    final em = _textScaler.scale(_fontSize);
    final inkTop = _baselineValue - _inkAboveBaseline * em;
    final inkHeight = (_inkAboveBaseline + _inkBelowBaseline) * em;
    Rect? iconRect;
    Rect? iconInkRect;
    if (slot != null) {
      final box = slot.painter.height;
      final iconInkWidth = box * _iconInkWidthRatio;
      final top = inkTop + (inkHeight - box) / 2;
      final inkLeft = rtl ? left + segment.width - iconInkWidth : left;
      iconRect = Rect.fromLTWH(
        inkLeft - box * _iconInkLeftRatio,
        top,
        box,
        box,
      );
      iconInkRect = Rect.fromLTWH(
        inkLeft,
        top + box * _iconInkTopRatio,
        iconInkWidth,
        box * _iconInkHeightRatio,
      );
    }
    return (
      icon: iconRect,
      iconInk: iconInkRect,
      text: Rect.fromLTWH(
        textLeft,
        textTop,
        segment.painter.width,
        segment.painter.height,
      ),
      ink: Rect.fromLTWH(textLeft, inkTop, segment.painter.width, inkHeight),
      next: rtl ? left : cursor + segment.width,
    );
  }

  /// 分隔符的绘制矩形（本地坐标），按字段之间的顺序。
  @visibleForTesting
  List<Rect> get separatorRects {
    final result = <Rect>[];
    final painter = _separatorPainter;
    if (painter == null) return result;
    var cursor = _textDirection == TextDirection.rtl ? size.width : 0.0;
    for (var i = 0; i < _segments.length; i++) {
      cursor = _place(_segments[i], cursor).next;
      if (i == _segments.length - 1) break;
      result.add(_separatorRect(painter, cursor));
      cursor += _advanceBy(painter.width);
    }
    return result;
  }

  Rect _separatorRect(TextPainter painter, double cursor) {
    final left = _textDirection == TextDirection.rtl
        ? cursor - painter.width
        : cursor;
    final top =
        _baselineValue -
        painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    return Rect.fromLTWH(left, top, painter.width, painter.height);
  }

  double _advanceBy(double width) =>
      _textDirection == TextDirection.rtl ? -width : width;

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final separatorPainter = _separatorPainter;
    var cursor = _textDirection == TextDirection.rtl ? size.width : 0.0;

    for (var i = 0; i < _segments.length; i++) {
      final segment = _segments[i];
      final placed = _place(segment, cursor);
      final iconRect = placed.icon;
      if (iconRect != null) {
        segment.icon!.painter.paint(canvas, offset + iconRect.topLeft);
      }
      final textOffset = offset + placed.text.topLeft;
      if (segment.truncated) {
        _paintFaded(canvas, segment.painter, textOffset);
      } else {
        segment.painter.paint(canvas, textOffset);
      }
      cursor = placed.next;
      if (i == _segments.length - 1 || separatorPainter == null) continue;
      final separatorRect = _separatorRect(separatorPainter, cursor);
      separatorPainter.paint(canvas, offset + separatorRect.topLeft);
      cursor += _advanceBy(separatorPainter.width);
    }
  }

  /// 画被截断的字段：整段按正常颜色画进一层，再用一张「不透明 → 透明」的
  /// 渐变遮罩把它在结尾吃掉，切口的硬边就不会露出来。
  void _paintFaded(Canvas canvas, TextPainter painter, Offset offset) {
    final color = _style.color;
    final textWidth = painter.width;
    final fade = math.min(_textScaler.scale(_fadeWidth), textWidth);
    if (color == null || fade <= 0) {
      painter.paint(canvas, offset);
      return;
    }

    final rtl = _textDirection == TextDirection.rtl;
    final from = offset + Offset(rtl ? fade : textWidth - fade, 0);
    final to = offset + Offset(rtl ? 0 : textWidth, 0);
    final bounds = Rect.fromLTWH(
      offset.dx,
      offset.dy,
      textWidth,
      painter.height,
    );

    canvas.saveLayer(bounds, Paint());
    painter.paint(canvas, offset);
    canvas.drawRect(
      bounds,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(
          from,
          to,
          [color, color.withValues(alpha: 0)],
          const [0, 1],
          ui.TileMode.clamp,
        ),
    );
    canvas.restore();
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    // 屏幕阅读器读完整的字段：截断与丢字段都只是宽度不够时的视觉取舍。
    config.label = _visible.map((part) => part.text).join(_separator);
    config.textDirection = _textDirection;
  }

  @override
  void dispose() {
    _disposeSegments();
    _separatorPainter?.dispose();
    _scratch.dispose();
    super.dispose();
  }
}
