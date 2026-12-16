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
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: MetadataLine(
                  parts: parts,
                  separator: _separator,
                  style: _style,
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

  testWidgets('aligns a field icon with the text it introduces', (
    WidgetTester tester,
  ) async {
    await pumpLine(
      tester,
      width: 200,
      parts: const [
        MetadataPart('21', icon: AppIcons.play, priority: 3),
        MetadataPart('4d', priority: 1),
      ],
    );

    final rects = renderObject(tester).fieldRects(0);
    expect(rects.icon, isNotNull);
    // 图标对准数字的大写字高区域中心，而不是整行行框中心：行框含下伸部与
    // 行距，按行框居中会让图标浮在数字上方，看起来像指向数字的箭头。
    expect(rects.icon!.center.dy, closeTo(rects.cap.center.dy, 0.5));
    expect(rects.icon!.height, greaterThan(rects.text.height * 0.6));
    // 图标与正文同号：`height: 1` 让行框高度正好是字号。放大到 1.1 倍会让
    // 图标顶端高出数字一截，整行读起来像图标比文字大一号（#1118）。
    expect(rects.icon!.height, closeTo(_style.fontSize!, 0.01));
  });

  testWidgets('keeps the icon aligned with scaled text', (
    WidgetTester tester,
  ) async {
    await pumpLine(
      tester,
      width: 200,
      textScale: 2,
      parts: const [MetadataPart('21', icon: AppIcons.play, priority: 3)],
    );

    final rects = renderObject(tester).fieldRects(0);
    expect(rects.icon, isNotNull);
    // 字体放大后 cap height 也要跟着放大，否则图标会按未缩放的数字高度
    // 居中，在大字号下重新偏到数字上方。
    expect(rects.icon!.center.dy, closeTo(rects.cap.center.dy, 0.5));
    // 图标随系统字号一起缩放，与放大后的正文保持同号。
    expect(rects.icon!.height, closeTo(_style.fontSize! * 2, 0.01));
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
