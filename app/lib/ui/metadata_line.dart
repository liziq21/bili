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

/// 排版后的一个字段：图标（可选）与正文各自一个 painter，宽度是两者之和。
final class _Segment(
  final MetadataPart part,

  /// 实际排版的文字。截断发生时它是原文的前缀。
  final String text, {
  required final TextPainter painter,
  required final TextPainter? iconPainter,

  /// 结尾做了渐隐（只影响绘制，语义标签仍是完整文字）。
  required final bool truncated,
}) {
  double get iconWidth => iconPainter?.width ?? 0;

  double get width => iconWidth + painter.width;

  void dispose() {
    painter.dispose();
    iconPainter?.dispose();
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

  /// 拉丁数字的大写字高（cap height）相对字号的近似比例。
  ///
  /// Roboto 与 Noto Sans 的大写字高都在 0.7em 附近；这里只用来把图标对准
  /// 数字墨迹的中心，不参与任何宽度预算。
  static const double _capHeightRatio = 0.72;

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
      iconPainter: icon == null ? null : _buildIconPainter(icon),
      truncated: truncated,
    );
  }

  /// 图标字形 + 一个空格：宽度与正文的「图标 + 间隔」一致，不需要另设间距
  /// 常量，也随字号一起缩放。
  TextPainter _buildIconPainter(IconData icon) {
    return TextPainter(
      text: TextSpan(
        text: '${String.fromCharCode(icon.codePoint)} ',
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          // 与正文同号：MaterialIcons 的墨迹约为 0.9em，同号时图标的视觉
          // 高度与相邻汉字相当。放大到 1.1em 会让图标顶端高出数字一截，
          // 整行读起来像「图标比文字大一号」（#1118）。
          fontSize: _style.fontSize ?? 14,
          height: 1,
          color: _style.color,
        ),
      ),
      textDirection: _textDirection,
      textScaler: _textScaler,
      locale: _locale,
      maxLines: 1,
    )..layout();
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
  List<_Segment> _fit(List<_Segment> segments, double maxWidth) {
    if (!maxWidth.isFinite || segments.length < 2) return segments;

    final separatorWidth = _measure(_separator);
    var total = _totalWidthOf(segments, separatorWidth);
    while (total > maxWidth && segments.length > 1) {
      final flexible = _flexibleIndex(segments);
      if (flexible != null) {
        final target = segments[flexible];
        final available = maxWidth - (total - target.width) - target.iconWidth;
        final text = available < _textScaler.scale(_minTruncatedTextWidth)
            ? ''
            : _truncate(target.part.text, available);
        if (text.isNotEmpty) {
          final replacement = _buildSegment(
            target.part,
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
    var segments = _fit([
      for (final part in _visible) _buildSegment(part),
    ], maxWidth);

    if (segments.length == 1 &&
        _totalWidthOf(segments, separatorWidth) > maxWidth) {
      // 只剩一个字段仍放不下：省略号是唯一还能表达「这里还有内容」的手段。
      final single = _buildSegment(
        segments.single.part,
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
    final segments = [for (final part in _visible) _buildSegment(part)];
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
    final segment = _buildSegment(best);
    final width = segment.width;
    segment.dispose();
    return width;
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    if (_visible.isEmpty) return 0;
    final segments = [for (final part in _visible) _buildSegment(part)];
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

  /// 第 [index] 个字段里图标、正文与文字大写字高区域的绘制矩形（本地坐标）。
  ///
  /// 图标对准的是数字墨迹的中心（[cap]），不是整行行框的中心：断言图标
  /// 中心与 [cap] 中心重合，比断言某个具体偏移更能说明这条规则。
  @visibleForTesting
  ({Rect? icon, Rect text, Rect cap}) fieldRects(int index) {
    final placed = _place(_segments[index], 0);
    return (icon: placed.icon, text: placed.text, cap: placed.cap);
  }

  /// 字段在游标 [cursor] 处的图标 / 正文矩形，以及下一个字段的起始位置。
  ({Rect? icon, Rect text, Rect cap, double next}) _place(
    _Segment segment,
    double cursor,
  ) {
    final rtl = _textDirection == TextDirection.rtl;
    final left = rtl ? cursor - segment.width : cursor;
    final iconPainter = segment.iconPainter;
    final textTop =
        _baselineValue -
        segment.painter.computeDistanceToActualBaseline(
          TextBaseline.alphabetic,
        );
    final textLeft = rtl ? left : left + segment.iconWidth;
    final iconLeft = rtl ? left + segment.painter.width : left;
    // 图标对准数字的视觉中心，而不是整行行框的中心。数字没有下伸部，
    // 行框中心落在数字下方（行高越大偏得越多），图标若按行框居中就会
    // 浮在数字与上一行之间，看起来像一支指向数字的箭头。这里用基线与
    // 大写字高（cap height）算出数字墨迹的中心。
    final textBaseline =
        textTop +
        segment.painter.computeDistanceToActualBaseline(
          TextBaseline.alphabetic,
        );
    final capHeight =
        _textScaler.scale(_style.fontSize ?? 14) * _capHeightRatio;
    return (
      icon: iconPainter == null
          ? null
          : Rect.fromLTWH(
              iconLeft,
              textBaseline - capHeight / 2 - iconPainter.height / 2,
              iconPainter.width,
              iconPainter.height,
            ),
      text: Rect.fromLTWH(
        textLeft,
        textTop,
        segment.painter.width,
        segment.painter.height,
      ),
      cap: Rect.fromLTWH(
        textLeft,
        textBaseline - capHeight,
        segment.painter.width,
        capHeight,
      ),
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
        segment.iconPainter!.paint(canvas, offset + iconRect.topLeft);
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
