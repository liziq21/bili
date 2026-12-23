import 'dart:ui' show SemanticsAction, Tristate;

import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/ui/common/quality_chip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    localizationsDelegates: const [
      ...AppLocalizations.localizationsDelegates,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  testWidgets('shows the current label and opens the picker on tap', (
    tester,
  ) async {
    var opened = 0;
    await _pump(
      tester,
      QualityChip(
        label: 'Select quality',
        currentLabel: 'HD',
        isBusy: false,
        onOpen: () => opened++,
      ),
    );

    expect(find.text('HD'), findsOneWidget);

    await tester.tap(find.text('HD'));
    await tester.pump();

    expect(opened, 1);
  });

  testWidgets('announces the full label with one tap action', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      QualityChip(
        label: 'Select quality',
        currentLabel: 'HD',
        isBusy: false,
        onOpen: () {},
      ),
    );

    final node = tester.getSemantics(
      find.bySemanticsLabel('Select quality HD'),
    );
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);

    semantics.dispose();
  });

  testWidgets('shows a spinner and drops the tap action while busy', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      QualityChip(
        label: 'Select quality',
        currentLabel: 'HD',
        isBusy: true,
        onOpen: () {},
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('HD'), findsNothing);
    final node = tester.getSemantics(
      find.bySemanticsLabel('Select quality HD'),
    );
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);

    semantics.dispose();
  });

  testWidgets('option tile renders its subtitle and selected state', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      QualityOptionTile(
        label: '1080P low',
        subtitle: '1.0 Mbps | AVC',
        selected: true,
        onSelected: () {},
      ),
    );

    expect(find.text('1.0 Mbps | AVC'), findsOneWidget);
    expect(
      tester
          .getSemantics(find.text('1080P low'))
          .getSemanticsData()
          .flagsCollection
          .isSelected,
      Tristate.isTrue,
    );

    semantics.dispose();
  });

  testWidgets('option tile reports the selection callback', (tester) async {
    var selected = 0;
    await _pump(
      tester,
      QualityOptionTile(
        label: '720P',
        selected: false,
        onSelected: () => selected++,
      ),
    );

    await tester.tap(find.text('720P'));
    await tester.pump();

    expect(selected, 1);
  });

  testWidgets('a taller tap target leaves the pill size unchanged', (
    tester,
  ) async {
    var opened = 0;

    // given: 默认形态的命中盒等于药丸高度
    await _pump(
      tester,
      QualityChip(
        label: 'Select quality',
        currentLabel: 'HD',
        isBusy: false,
        onOpen: () => opened++,
      ),
    );
    final pillOnly = tester.getSize(find.byType(QualityChip));

    // when: 请求 48dp 命中高度
    await _pump(
      tester,
      QualityChip(
        label: 'Select quality',
        currentLabel: 'HD',
        isBusy: false,
        minTapTargetHeight: 48,
        onOpen: () => opened++,
      ),
    );

    // then: 命中盒撑到 48dp，可见药丸维持原尺寸
    expect(tester.getSize(find.byType(QualityChip)).height, 48);
    expect(tester.getSize(find.byType(Ink)), pillOnly);

    await tester.tap(find.byType(QualityChip));
    await tester.pump();
    expect(opened, 1);
  });
  testWidgets('the tooltip carries the full quality label', (tester) async {
    await _pump(
      tester,
      QualityChip(
        label: 'Select quality',
        currentLabel: '1080P 高码率',
        isBusy: false,
        onOpen: () {},
      ),
    );

    expect(find.byTooltip('Select quality 1080P 高码率'), findsOneWidget);
  });

  testWidgets('a narrow box truncates the label instead of overflowing', (
    tester,
  ) async {
    var opened = 0;
    // given: 只剩 60dp 可用（紧凑行里长档位名遇到的情形）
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
              width: 60,
              child: QualityChip(
                label: 'Select quality',
                currentLabel: '1080P 高码率',
                isBusy: false,
                minTapTargetHeight: 48,
                onOpen: () => opened++,
              ),
            ),
          ),
        ),
      ),
    );

    // then: 标签按单行省略号排版（`find.text` 与 `takeException` 都看不出
    // 文本画到盒子外面，必须断言排版参数与实际宽度），点击照常打开选择器
    final text = tester.widget<Text>(
      find.descendant(
        of: find.byType(QualityChip),
        matching: find.byType(Text),
      ),
    );
    expect(text.data, '1080P 高码率');
    expect(text.maxLines, 1);
    expect(text.overflow, TextOverflow.ellipsis);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(Ink)).width, lessThanOrEqualTo(60));
    expect(
      tester
          .getSize(
            find.descendant(
              of: find.byType(QualityChip),
              matching: find.byType(Text),
            ),
          )
          .width,
      lessThanOrEqualTo(40),
    );

    await tester.tap(find.byType(QualityChip));
    await tester.pump();
    expect(opened, 1);
  });
}
