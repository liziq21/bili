import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/l10n/localization_file/app_localizations_en.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/ui/media_source_selector.dart';
import 'package:data/data.dart';
import 'package:flutter/semantics.dart';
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

  testWidgets('opens the menu from taps near the top and bottom edges', (
    WidgetTester tester,
  ) async {
    String? changed;
    await tester.pumpWidget(buildSelector((sourceId) => changed = sourceId));

    final target = tester.getRect(find.byType(DropdownButton<String>));
    // 命中区必须覆盖整个高度，而不是只有中间的文字行：距上下边缘 2dp 也要
    // 打开菜单。菜单打开时「YouTube」同时存在于按钮与菜单项里。
    for (final dy in [target.top + 2, target.bottom - 2]) {
      await tester.tapAt(Offset(target.center.dx, dy));
      await tester.pumpAndSettle();
      expect(find.text('YouTube'), findsNWidgets(2));

      await tester.tap(find.text('YouTube').last);
      await tester.pumpAndSettle();
      expect(find.text('YouTube'), findsOneWidget);
    }
    expect(changed, 'youtube');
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
