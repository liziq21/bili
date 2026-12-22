import 'dart:ui' as ui;

import 'package:app/design/design.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/ui/metadata_line.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 测试字体里每个字形都是 1em 宽，因此 `fontSize: 10` 下每个字符正好 10dp，
/// 可以按字符数算出每一行放得下什么。
const _style = TextStyle(fontSize: 10);
const _separator = '|';

void main() {
  Future<void> pumpLine(
    WidgetTester tester, {
    required List<MetadataPart> parts,
    required double width,
    double textScale = 1,
    TextScaler? scaler,
    TextStyle style = _style,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: MediaQuery(
          data: MediaQueryData(
            textScaler: scaler ?? TextScaler.linear(textScale),
          ),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: MetadataLine(
                  parts: parts,
                  separator: _separator,
                  style: style,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  RenderMetadataLine renderObject(WidgetTester tester) =>
      tester.renderObject<RenderMetadataLine>(find.byType(MetadataLine));

  String rendered(WidgetTester tester) => renderObject(tester).renderedText;

  testWidgets('joins every field in the given order when it all fits', (
    WidgetTester tester,
  ) async {
    await pumpLine(
      tester,
      width: 200,
      parts: const [
        MetadataPart('aaaa', priority: 2),
        MetadataPart('bbbbbbbb', priority: 1),
      ],
    );

    expect(rendered(tester), 'aaaa|bbbbbbbb');
  });

  testWidgets('draws a declared icon before its field without changing text', (
    WidgetTester tester,
  ) async {
    final handle = tester.ensureSemantics();

    await pumpLine(
      tester,
      width: 200,
      parts: const [
        MetadataPart('21', icon: AppIcons.play, priority: 3),
        MetadataPart('4d', priority: 1),
      ],
    );

    // 图标只参与绘制：渲染文本与语义标签都保持纯文字。
    expect(rendered(tester), '21|4d');
    expect(
      tester.getSemantics(find.byType(MetadataLine)).getSemanticsData().label,
      '21|4d',
    );
    // 图标 + 一个空格占用额外宽度，因此比纯文字（5 字符 * 10dp）更宽。
    expect(
      renderObject(tester).getMaxIntrinsicWidth(double.infinity),
      greaterThan(50),
    );

    handle.dispose();
  });

  testWidgets('paints the separator between adjacent fields', (
    WidgetTester tester,
  ) async {
    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          backgroundColor: const Color(0xFFFFFFFF),
          body: Center(
            child: RepaintBoundary(
              key: boundaryKey,
              // RepaintBoundary 只截取自己的图层；白色背景必须画在它内部，
              // 否则未绘制处是透明黑，无法与画出来的字形区分。
              child: const ColoredBox(
                color: Color(0xFFFFFFFF),
                child: SizedBox(
                  width: 200,
                  child: MetadataLine(
                    parts: [
                      MetadataPart('aaaa', priority: 2),
                      MetadataPart('bbbb', priority: 1),
                    ],
                    separator: _separator,
                    style: TextStyle(fontSize: 10, color: Color(0xFF000000)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final render = renderObject(tester);
    final first = render.fieldRects(0).text;
    final separator = render.separatorRects.single;
    // 分隔符紧接在第一个字段之后，且占用真实宽度；字段不再粘连。
    expect(separator.left, closeTo(first.right, 0.01));
    expect(separator.width, greaterThan(0));

    final boundary =
        boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 1));
    final bytes = await tester.runAsync(
      () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
    );
    final x = separator.center.dx.round().clamp(0, image!.width - 1);
    final y = separator.center.dy.round().clamp(0, image.height - 1);
    final offset = (y * image.width + x) * 4;
    // Ahem 把每个字形画成实心方块；分隔符位置若不是背景白，说明它真的被
    // 绘制出来了，而不是只在宽度预算里占位。
    expect(bytes!.getUint8(offset), lessThan(128));
    image.dispose();
  });

  testWidgets('drops the lowest-priority field first', (
    WidgetTester tester,
  ) async {
    // 40 + 10 + 80 = 130 > 100：丢掉分值最低的 'bbbbbbbb'，而不是把整串
    // 交给省略号——那样连 'aaaa' 也读不全。
    await pumpLine(
      tester,
      width: 100,
      parts: const [
        MetadataPart('aaaa', priority: 2),
        MetadataPart('bbbbbbbb', priority: 1),
      ],
    );

    expect(rendered(tester), 'aaaa');
    expect(renderObject(tester).textWasClipped, isFalse);
  });

  testWidgets('keeps dropping until the rest fits', (
    WidgetTester tester,
  ) async {
    await pumpLine(
      tester,
      width: 100,
      parts: const [
        MetadataPart('aaa', priority: 3),
        MetadataPart('bbbb', priority: 2),
        MetadataPart('ccccc', priority: 1),
      ],
    );

    // 三个字段共 3+1+4+1+5 = 14 字符 = 140 > 100；先丢 'ccccc' 得
    // 'aaa|bbbb' = 80，放得下。
    expect(rendered(tester), 'aaa|bbbb');
  });

  testWidgets('drops the later field when two fields score the same', (
    WidgetTester tester,
  ) async {
    await pumpLine(
      tester,
      width: 60,
      parts: const [
        MetadataPart('aaaa', priority: 1),
        MetadataPart('bbbb', priority: 1),
      ],
    );

    expect(rendered(tester), 'aaaa');
  });

  testWidgets('never drops the last field, ellipsising it instead', (
    WidgetTester tester,
  ) async {
    // 丢掉低分字段后仍放不下：此时只剩一个字段，省略号是唯一还能表达
    // 「这里还有内容」的手段。
    await pumpLine(
      tester,
      width: 40,
      parts: const [
        MetadataPart('aaaaaaaaaa', priority: 2),
        MetadataPart('bb', priority: 1),
      ],
    );

    expect(rendered(tester), 'aaaaaaaaaa');
    expect(renderObject(tester).textWasClipped, isTrue);
  });

  testWidgets('truncates the truncatable field instead of dropping the date', (
    WidgetTester tester,
  ) async {
    final handle = tester.ensureSemantics();

    // 10 个字符的创作者名 + 播放量 + 时间共 190dp，可用宽度 130dp：
    // 创作者名被截到 3 个字符，播放量与时间完整留下——这正是读者要扫的
    // 数字，不该因为名字长就消失。
    await pumpLine(
      tester,
      width: 130,
      parts: const [
        MetadataPart('aaaaaaaaaa', priority: 2, truncatable: true),
        MetadataPart('bbbb', priority: 3),
        MetadataPart('ccc', priority: 1),
      ],
    );

    expect(rendered(tester), 'aaa|bbbb|ccc');
    expect(renderObject(tester).textWasTruncated, isTrue);
    expect(renderObject(tester).textWasClipped, isFalse);
    // 截断只影响绘制：读屏仍拿到完整的名字。
    expect(
      tester.getSemantics(find.byType(MetadataLine)).getSemanticsData().label,
      'aaaaaaaaaa|bbbb|ccc',
    );
    handle.dispose();
  });

  testWidgets('drops the truncatable field when it cannot stay readable', (
    WidgetTester tester,
  ) async {
    // 可用宽度只够播放量与时间（80dp）：创作者名截到 20dp 也认不出是谁，
    // 整条让位，而不是连带把时间挤掉。
    await pumpLine(
      tester,
      width: 100,
      parts: const [
        MetadataPart('aaaaaaaaaa', priority: 2, truncatable: true),
        MetadataPart('bbbb', priority: 3),
        MetadataPart('ccc', priority: 1),
      ],
    );

    expect(rendered(tester), 'bbbb|ccc');
    expect(renderObject(tester).textWasTruncated, isFalse);
  });

  testWidgets('stretches a field icon to the tallest glyph in the row', (
    WidgetTester tester,
  ) async {
    await pumpLine(
      tester,
      width: 200,
      parts: const [
        MetadataPart('1.2万', icon: AppIcons.playOutline, priority: 3),
        MetadataPart('3天前', priority: 1),
      ],
    );

    final rects = renderObject(tester).fieldRects(0);
    final iconInk = rects.iconInk;
    expect(iconInk, isNotNull);
    // 汉字墨迹比数字高：图标要跟这一行最高的字形齐平，否则旁边的汉字会让
    // 它显得小一号。墨迹带跨在基线上，上下各 0.85em / 0.09em。
    expect(rects.ink.height, closeTo(_style.fontSize! * 0.94, 0.01));
    // 上下边界都重合。只对齐底边、让顶端冒出一截（或反之）就是 #1118 里
    // 「上面高出一些、底部却对齐」的错位。容差取半像素：测试字体的 em 框
    // 按整像素取整，图标墨迹可能因此比正文墨迹带矮零点几像素。
    expect(iconInk!.top, closeTo(rects.ink.top, 0.5));
    expect(iconInk.bottom, closeTo(rects.ink.bottom, 0.5));
    expect(iconInk.height, closeTo(rects.ink.height, 0.5));
    // 墨迹落在字段起点与正文之间，图标没有被推到分隔符或正文上。
    expect(iconInk.left, greaterThanOrEqualTo(0));
    expect(iconInk.right, lessThanOrEqualTo(rects.text.left));
  });

  testWidgets('keeps the icon aligned with scaled text', (
    WidgetTester tester,
  ) async {
    await pumpLine(
      tester,
      width: 200,
      textScale: 2,
      parts: const [
        MetadataPart('21', icon: AppIcons.playOutline, priority: 3),
      ],
    );

    final rects = renderObject(tester).fieldRects(0);
    // 没有汉字时对齐的是数字墨迹（0.75em + 0.01em），同样要随字号缩放。
    expect(rects.ink.height, closeTo(_style.fontSize! * 2 * 0.76, 0.01));
    expect(rects.iconInk!.top, closeTo(rects.ink.top, 0.5));
    expect(rects.iconInk!.bottom, closeTo(rects.ink.bottom, 0.5));
  });

  testWidgets('sizes the icon to the digits when every CJK field is dropped', (
    WidgetTester tester,
  ) async {
    // 汉字档 0.94em 的图标只在行里真有汉字时才成立。窄到只剩播放量时，行里
    // 只有数字，图标若还顶着汉字高度就会比旁边的数字高出一截。
    await pumpLine(
      tester,
      width: 45,
      parts: const [
        MetadataPart('作者名字', truncatable: true, priority: 1),
        MetadataPart('21', icon: AppIcons.playOutline, priority: 3),
        MetadataPart('3天前', priority: 2),
      ],
    );

    final line = renderObject(tester);
    expect(line.renderedText, '21');
    final rects = line.fieldRects(0);
    expect(rects.ink.height, closeTo(_style.fontSize! * 0.76, 0.01));
    expect(rects.iconInk!.top, closeTo(rects.ink.top, 0.5));
    expect(rects.iconInk!.bottom, closeTo(rects.ink.bottom, 0.5));
  });

  testWidgets('keeps the icon at text height under a nonlinear text scaler', (
    WidgetTester tester,
  ) async {
    // Android 14+ 的大字号缩放不是线性的：图标字号若把「比例 × 字号」整体
    // 交给 scaler，就会与正文缩成不同比例。这里用一条「超过 12 就减半」的
    // 曲线验证图标与正文仍然等高。
    //
    // 字号取 14 而不是 10：14 已经越过阈值，`scale(0.94 × 14) = 12.58` 与
    // `0.94 × scale(14) = 12.22` 相差 0.36dp，图标若用前者会比正文墨迹带高
    // 出一截；字号 10 时两条算式都在阈值以下，测不出这条差异。
    const scaler = _HalvingScaler(12);
    const style = TextStyle(fontSize: 14);
    await pumpLine(
      tester,
      width: 400,
      scaler: scaler,
      style: style,
      parts: const [
        MetadataPart('1.2万', icon: AppIcons.playOutline, priority: 3),
        MetadataPart('3天前', priority: 1),
      ],
    );

    final rects = renderObject(tester).fieldRects(0);
    final scaledFontSize = scaler.scale(style.fontSize!);
    expect(rects.ink.height, closeTo(scaledFontSize * 0.94, 0.01));
    // 容差留给字形 em 框取整：图标按 0.58em 反推字号，框高落不到整像素时
    // 墨迹高度会有零点几 dp 的余量。0.36dp 的比例错位会被这条断言拦住。
    expect(rects.iconInk!.height, closeTo(scaledFontSize * 0.94, 0.1));
    expect(rects.iconInk!.top, closeTo(rects.ink.top, 0.1));
    expect(rects.iconInk!.bottom, closeTo(rects.ink.bottom, 0.1));
  });

  testWidgets('intrinsic width does not depend on the previous layout', (
    WidgetTester tester,
  ) async {
    // 固有宽度按被量的文字自己定档。读上一次排版留下的 `_tier`，窄布局把
    // 汉字字段全丢掉之后，再量同一串 CJK 内容会低估一个档位的图标宽度。
    const parts = [
      MetadataPart('作者名字', truncatable: true, priority: 1),
      MetadataPart('21', icon: AppIcons.playOutline, priority: 3),
      MetadataPart('3天前', priority: 2),
    ];

    await pumpLine(tester, width: 400, parts: parts);
    final wide = renderObject(tester);
    expect(wide.renderedText, '作者名字|21|3天前');
    final maxWidth = wide.computeMaxIntrinsicWidth(0);
    final minWidth = wide.computeMinIntrinsicWidth(0);

    await pumpLine(tester, width: 45, parts: parts);
    final narrow = renderObject(tester);
    expect(narrow.renderedText, '21');

    expect(narrow.computeMaxIntrinsicWidth(0), closeTo(maxWidth, 0.01));
    expect(narrow.computeMinIntrinsicWidth(0), closeTo(minWidth, 0.01));
  });

  test('intrinsic width of a digit-only line ignores the default tier', () {
    // 首次排版之前没有「上一次排版」可读，档位若取默认值就会按汉字墨迹给
    // 图标定尺寸，纯数字内容的固有宽度因此偏大。
    const parts = [MetadataPart('21', icon: AppIcons.playOutline, priority: 3)];
    RenderMetadataLine line() => RenderMetadataLine(
      parts: parts,
      separator: _separator,
      style: _style,
      textScaler: const TextScaler.linear(1),
      textDirection: TextDirection.ltr,
    );

    final beforeLayout = line();
    addTearDown(beforeLayout.dispose);
    final before = beforeLayout.computeMaxIntrinsicWidth(0);

    final afterLayout = line();
    addTearDown(afterLayout.dispose);
    afterLayout.layout(const BoxConstraints(maxWidth: 200));
    expect(afterLayout.renderedText, '21');

    expect(afterLayout.computeMaxIntrinsicWidth(0), closeTo(before, 0.01));
    expect(afterLayout.computeMinIntrinsicWidth(0), closeTo(before, 0.01));
  });

  testWidgets('skips empty fields and renders nothing when all are empty', (
    WidgetTester tester,
  ) async {
    await pumpLine(
      tester,
      width: 200,
      parts: const [
        MetadataPart('', priority: 3),
        MetadataPart('aaaa', priority: 2),
        MetadataPart('', priority: 1),
      ],
    );

    expect(rendered(tester), 'aaaa');

    await pumpLine(
      tester,
      width: 200,
      parts: const [MetadataPart('', priority: 1)],
    );

    expect(rendered(tester), '');
  });

  testWidgets('drops more fields as the system font grows', (
    WidgetTester tester,
  ) async {
    const parts = [
      MetadataPart('aaaa', priority: 2),
      MetadataPart('bbbb', priority: 1),
    ];

    await pumpLine(tester, width: 100, parts: parts);
    expect(rendered(tester), 'aaaa|bbbb');

    // 1.5 倍字号下同一行需要 135dp，只剩最高分的字段放得下。
    await pumpLine(tester, width: 100, parts: parts, textScale: 1.5);
    expect(rendered(tester), 'aaaa');
  });

  testWidgets('screen readers get every field, even the dropped ones', (
    WidgetTester tester,
  ) async {
    final handle = tester.ensureSemantics();

    await pumpLine(
      tester,
      width: 100,
      parts: const [
        MetadataPart('aaaa', priority: 2),
        MetadataPart('bbbbbbbb', priority: 1),
      ],
    );

    expect(rendered(tester), 'aaaa');
    // 丢字段只是宽度不够时的视觉取舍，语义标签保留完整的一串。
    final node = tester.getSemantics(find.byType(MetadataLine));
    expect(node.getSemanticsData().label, 'aaaa|bbbbbbbb');
    handle.dispose();
  });

  testWidgets('can be measured by intrinsic-size containers', (
    WidgetTester tester,
  ) async {
    // 卡片也会出现在按固有尺寸测量的容器里（`Table`、`IntrinsicHeight`）。
    // 用 `LayoutBuilder` 取宽度的实现会在这里直接抛异常。
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 100,
              child: IntrinsicHeight(
                child: Row(
                  children: [
                    const MetadataLine(
                      parts: [
                        MetadataPart('aaaa', priority: 2),
                        MetadataPart('bbbb', priority: 1),
                      ],
                      separator: _separator,
                      style: _style,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(rendered(tester), 'aaaa|bbbb');
  });

  testWidgets('rebuilding with value-equal parts does not relayout', (
    WidgetTester tester,
  ) async {
    final author = 'aaaa';
    final duration = 'bbbb';
    late StateSetter rebuild;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 200,
              child: StatefulBuilder(
                builder: (BuildContext context, StateSetter setState) {
                  rebuild = setState;
                  // 卡片每次 build 都会新建一份字段列表；值相等就不该重新排版。
                  return MetadataLine(
                    parts: [
                      MetadataPart(author, priority: 2),
                      MetadataPart(duration, priority: 1),
                    ],
                    separator: _separator,
                    style: _style,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    final before = renderObject(tester).layoutCount;
    expect(rendered(tester), 'aaaa|bbbb');

    rebuild(() {});
    await tester.pump();

    expect(renderObject(tester).layoutCount, before);
    expect(rendered(tester), 'aaaa|bbbb');
  });

  testWidgets('relayouts when a part value changes', (
    WidgetTester tester,
  ) async {
    var author = 'aaaa';
    final duration = 'bbbb';
    late StateSetter rebuild;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 200,
              child: StatefulBuilder(
                builder: (BuildContext context, StateSetter setState) {
                  rebuild = setState;
                  return MetadataLine(
                    parts: [
                      MetadataPart(author, priority: 2),
                      MetadataPart(duration, priority: 1),
                    ],
                    separator: _separator,
                    style: _style,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    final before = renderObject(tester).layoutCount;

    rebuild(() => author = 'cccc');
    await tester.pump();

    expect(renderObject(tester).layoutCount, greaterThan(before));
    expect(rendered(tester), 'cccc|bbbb');
  });
}

/// 大字号走减半曲线的非线性 scaler，用来复现 Android 14+ 的字号缩放。
class const _HalvingScaler(final double threshold) extends TextScaler {
  @override
  double scale(double fontSize) =>
      fontSize <= threshold ? fontSize : threshold + (fontSize - threshold) / 2;

  @override
  double get textScaleFactor => scale(14) / 14;
}
