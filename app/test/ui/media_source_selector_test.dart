import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/l10n/localization_file/app_localizations_en.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/ui/media_source_selector.dart';
import 'package:data/data.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class const FakeMediaSource(@override final String id) extends MediaSource {
  @override
  SourceCapabilities get capabilities => const SourceCapabilities();
}

void main() {
  final sources = [
    MediaSourceDefinition(
      id: 'bilibili',
      fallbackName: 'Bilibili',
      create: () => const FakeMediaSource('bilibili'),
    ),
    MediaSourceDefinition(
      id: 'youtube',
      fallbackName: 'YouTube',
      create: () => const FakeMediaSource('youtube'),
    ),
  ];

  Widget buildSelector(ValueChanged<String> onSourceChanged) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: const [
      ...AppLocalizations.localizationsDelegates,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      appBar: AppBar(
        title: MediaSourceSelector(
          sources: sources,
          activeSourceId: 'bilibili',
          onSourceChanged: onSourceChanged,
        ),
      ),
    ),
  );

  testWidgets('renders with tooltip and semantics', (
    WidgetTester tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final l10n = AppLocalizationsEn();

    await tester.pumpWidget(buildSelector((_) {}));

    expect(find.text('Bilibili'), findsOneWidget);
    final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
    expect(tooltip.message, l10n.switchDataSource);

    final data = tester
        .getSemantics(find.byType(DropdownButton<String>))
        .getSemanticsData();
    expect(data.label, contains(l10n.switchDataSource));
    expect(data.label, contains('Bilibili'));
    expect(data.hint, l10n.switchVideoMediaSource);
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    expect(data.flagsCollection.isButton, isTrue);
    semantics.dispose();
  });

  testWidgets('keeps a 48dp tap target in the app bar', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(buildSelector((_) {}));

    final target = tester.getRect(find.byType(DropdownButton<String>));
    expect(target.height, greaterThanOrEqualTo(kMinInteractiveDimension));
  });

  testWidgets('keeps a 48dp tap target for a one-character source name', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          appBar: AppBar(
            title: MediaSourceSelector(
              sources: [
                MediaSourceDefinition(
                  id: 'bilibili',
                  fallbackName: 'B',
                  create: () => const FakeMediaSource('bilibili'),
                ),
                MediaSourceDefinition(
                  id: 'youtube',
                  fallbackName: 'Y',
                  create: () => const FakeMediaSource('youtube'),
                ),
              ],
              activeSourceId: 'bilibili',
              onSourceChanged: (_) {},
            ),
          ),
        ),
      ),
    );

    final target = tester.getRect(find.byType(DropdownButton<String>));
    expect(target.width, greaterThanOrEqualTo(kMinInteractiveDimension));
    expect(target.height, greaterThanOrEqualTo(kMinInteractiveDimension));
  });

  group('with unusable input', () {
    Widget buildWith({
      required List<MediaSourceDefinition> sources,
      required String? activeSourceId,
      ValueChanged<String>? onSourceChanged,
    }) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        appBar: AppBar(
          title: MediaSourceSelector(
            sources: sources,
            activeSourceId: activeSourceId,
            onSourceChanged: onSourceChanged ?? (_) {},
          ),
        ),
      ),
    );

    testWidgets('renders no selector when there are no sources', (
      WidgetTester tester,
    ) async {
      // 空清单下没有可选项：不渲染空下拉，也不能去取 first。
      await tester.pumpWidget(
        buildWith(sources: const [], activeSourceId: 'bilibili'),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(DropdownButton<String>), findsNothing);
      expect(find.byType(MediaSourceSelector), findsOneWidget);
    });

    testWidgets('does not assert when the active source is gone', (
      WidgetTester tester,
    ) async {
      final semantics = tester.ensureSemantics();
      // 持久化的来源被移除后，value 不在 items 里：显示「选择来源」而不是崩。
      await tester.pumpWidget(
        buildWith(sources: sources, activeSourceId: 'removed'),
      );

      expect(tester.takeException(), isNull);
      final dropdown = tester.widget<DropdownButton<String>>(
        find.byType(DropdownButton<String>),
      );
      expect(dropdown.value, isNull);
      expect(find.text('Select source'), findsOneWidget);
      // 没有有效选中值时仍要保留「可点击换源」的语义。
      final data = tester
          .getSemantics(find.byType(DropdownButton<String>))
          .getSemanticsData();
      expect(data.label, contains(AppLocalizationsEn().switchDataSource));
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      semantics.dispose();
    });

    testWidgets('accepts a null active source without asserting', (
      WidgetTester tester,
    ) async {
      // null 表示还没有有效选中值：显示提示，菜单仍可打开。
      await tester.pumpWidget(
        buildWith(sources: sources, activeSourceId: null),
      );

      expect(tester.takeException(), isNull);
      expect(
        tester
            .widget<DropdownButton<String>>(find.byType(DropdownButton<String>))
            .value,
        isNull,
      );
      expect(find.text('Select source'), findsOneWidget);
    });

    testWidgets('falls back to the generated English copy without delegates', (
      WidgetTester tester,
    ) async {
      // 没有注册本地化委托时仍要显示文案，且文案来自 ARB 生成的资源。
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              title: MediaSourceSelector(
                sources: sources,
                activeSourceId: null,
                onSourceChanged: (_) {},
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text(AppLocalizationsEn().selectSource), findsOneWidget);
      expect(
        tester.widget<Tooltip>(find.byType(Tooltip)).message,
        AppLocalizationsEn().switchDataSource,
      );
    });

    testWidgets('switches from the menu when the active source is gone', (
      WidgetTester tester,
    ) async {
      // 修复只能靠用户操作触发换源，不能静默调用 onSourceChanged。
      String? changed;
      await tester.pumpWidget(
        buildWith(
          sources: sources,
          activeSourceId: 'removed',
          onSourceChanged: (sourceId) => changed = sourceId,
        ),
      );
      expect(changed, isNull);

      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('YouTube').last);
      await tester.pumpAndSettle();

      expect(changed, 'youtube');
      expect(tester.takeException(), isNull);
    });
  });

  group('with a width limit', () {
    Widget buildBounded(double maxWidth) => MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Align(
          alignment: AlignmentDirectional.centerStart,
          child: MediaSourceSelector(
            sources: [
              MediaSourceDefinition(
                id: 'bilibili',
                fallbackName: '哔哩哔哩哔哩哔哩',
                create: () => const FakeMediaSource('bilibili'),
              ),
              MediaSourceDefinition(
                id: 'youtube',
                fallbackName: 'YouTube',
                create: () => const FakeMediaSource('youtube'),
              ),
            ],
            activeSourceId: 'bilibili',
            maxWidth: maxWidth,
            onSourceChanged: (_) {},
          ),
        ),
      ),
    );

    testWidgets('ellipsizes a long name inside the limit', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildBounded(96));

      // 名称超出上限时在约束内省略，选择器整体不越过上限。
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byType(MediaSourceSelector)).width,
        lessThanOrEqualTo(96),
      );
      final paragraph = tester.renderObject<RenderParagraph>(
        find.text('哔哩哔哩哔哩哔哩'),
      );
      expect(paragraph.didExceedMaxLines, isTrue);
      // 截断只影响绘制：完整名称仍是选中值，读屏语义不变。
      expect(
        tester
            .getSemantics(find.byType(DropdownButton<String>))
            .getSemanticsData()
            .label,
        contains('哔哩哔哩哔哩哔哩'),
      );
    });

    testWidgets('shrinks to the name when the limit is generous', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildBounded(280));
      final bounded = tester.getRect(find.byType(MediaSourceSelector)).width;

      // 上限高于名称宽度时按内容收缩，不占满整个上限。
      expect(bounded, lessThan(280));
      expect(
        tester
            .renderObject<RenderParagraph>(find.text('哔哩哔哩哔哩哔哩'))
            .didExceedMaxLines,
        isFalse,
      );
    });

    testWidgets('keeps the full name readable in the menu', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildBounded(96));

      // 按钮按预算截断，菜单按最宽名称定宽：选择列表里的来源名仍然完整，
      // 否则同名开头的来源在窄屏 + 大字号下分不出来。
      final buttonName = tester.renderObject<RenderParagraph>(
        find.text('哔哩哔哩哔哩哔哩'),
      );
      expect(buttonName.didExceedMaxLines, isTrue);

      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();

      final menuName = tester.renderObject<RenderParagraph>(
        find.text('哔哩哔哩哔哩哔哩').last,
      );
      expect(menuName.didExceedMaxLines, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('keeps a 48dp tap target', (WidgetTester tester) async {
      await tester.pumpWidget(buildBounded(96));

      final target = tester.getRect(find.byType(DropdownButton<String>));
      expect(target.height, greaterThanOrEqualTo(kMinInteractiveDimension));
    });
  });

  /// 在顶栏中线 [offset] 处点击换源入口，断言菜单打开。
  ///
  /// 56dp 高的顶栏中线上下 20dp 落在 48dp 命中区内，但落在旧 24dp 命中区
  /// （中线 ±12dp）外，因此这个位置能区分「整块可点」和「只有文字行可点」。
  Future<void> expectMenuOpensAt(WidgetTester tester, double offset) async {
    await tester.pumpWidget(buildSelector((_) {}));
    final x = tester.getCenter(find.byType(DropdownButton<String>)).dx;
    final y = tester.getCenter(find.byType(AppBar)).dy + offset;
    expect(find.text('YouTube'), findsNothing);

    await tester.tapAt(Offset(x, y));
    await tester.pumpAndSettle();

    expect(find.text('YouTube'), findsOneWidget);
  }

  testWidgets('opens the menu from a tap above the text line', (
    WidgetTester tester,
  ) async {
    await expectMenuOpensAt(tester, -20);
  });

  testWidgets('opens the menu from a tap below the text line', (
    WidgetTester tester,
  ) async {
    await expectMenuOpensAt(tester, 20);
  });

  testWidgets('opens the menu and switches source from the screen reader', (
    WidgetTester tester,
  ) async {
    final semantics = tester.ensureSemantics();
    String? changed;
    await tester.pumpWidget(buildSelector((sourceId) => changed = sourceId));

    final node = tester.getSemantics(find.byType(DropdownButton<String>));
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);

    node.owner!.performAction(node.id, SemanticsAction.tap);
    await tester.pumpAndSettle();

    // Select the entry the same way a screen reader does, so a menu item that
    // lost its tap action would fail this test too.
    final item = tester.getSemantics(find.text('YouTube').last);
    expect(item.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    item.owner!.performAction(item.id, SemanticsAction.tap);
    await tester.pumpAndSettle();

    expect(changed, 'youtube');
    semantics.dispose();
  });
}
