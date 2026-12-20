import 'package:app/app_scaffold.dart';
import 'package:app/feature/media_library/widgets/library_scope_bar.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/l10n/source_name_resolver.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../helpers/media_source_fakes.dart';

MediaSourceDefinition _definition(String id, String name) =>
    MediaSourceDefinition(
      id: id,
      fallbackName: name,
      create: () => const TestMediaSource(),
    );

void main() {
  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(LibraryScopeBar)))!;

  Widget harness({
    String? sourceName,
    List<MediaSourceDefinition>? definitions,
    required ValueChanged<String?> onSourceChanged,
  }) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('zh'),
    home: Provider<MediaSourceCatalog>.value(
      value: MediaSourceCatalog(
        definitions ??
            [
              _definition('bilibili', 'Bilibili'),
              _definition('youtube', 'YouTube'),
            ],
      ),
      child: AppScaffold(
        child: Scaffold(
          body: LibraryScopeBar(
            sourceName: sourceName,
            onSourceChanged: onSourceChanged,
          ),
        ),
      ),
    ),
  );

  String optionLabel(WidgetTester tester, String id, String fallbackName) =>
      fallbackSourceNameResolver.sourceName(
        tester.element(find.byType(LibraryScopeBar)),
        id,
        fallback: fallbackName,
      );

  testWidgets('shows the current scope and opens a SimpleDialog', (
    tester,
  ) async {
    // 调用方传入的是已解析的显示名（`local_library_screen._sourceName`），
    // 组件只负责套上「来源：」前缀。
    await tester.pumpWidget(
      harness(sourceName: 'YouTube', onSourceChanged: (_) {}),
    );

    final l10n = l10nOf(tester);
    expect(find.text(l10n.sourceLabel('YouTube')), findsOneWidget);

    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();

    expect(find.byType(SimpleDialog), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text(l10n.selectSource), findsOneWidget);
    expect(find.text(l10n.allSources), findsOneWidget);
    expect(
      find.text(optionLabel(tester, 'bilibili', 'Bilibili')),
      findsOneWidget,
    );
    expect(
      find.text(optionLabel(tester, 'youtube', 'YouTube')),
      findsOneWidget,
    );
  });

  testWidgets('reports the chosen source id', (tester) async {
    String? reported = 'unchanged';
    await tester.pumpWidget(harness(onSourceChanged: (id) => reported = id));

    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text(optionLabel(tester, 'bilibili', 'Bilibili')));
    await tester.pumpAndSettle();

    expect(reported, 'bilibili');
    expect(find.byType(SimpleDialog), findsNothing);
  });

  testWidgets('choosing all sources reports a null id', (tester) async {
    String? reported = 'unchanged';
    await tester.pumpWidget(
      harness(sourceName: 'YouTube', onSourceChanged: (id) => reported = id),
    );

    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10nOf(tester).allSources));
    await tester.pumpAndSettle();

    expect(reported, isNull);
  });

  testWidgets('dismissing the dialog changes nothing', (tester) async {
    var calls = 0;
    await tester.pumpWidget(harness(onSourceChanged: (_) => calls++));

    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();
    // 点击对话框外的遮罩即取消：返回值是 null，不能当成「全部来源」。
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();

    expect(find.byType(SimpleDialog), findsNothing);
    expect(calls, 0);
  });

  testWidgets('scrolls instead of overflowing with many sources', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      harness(
        definitions: [
          for (var i = 0; i < 14; i++) _definition('source$i', 'Source $i'),
        ],
        onSourceChanged: (_) {},
      ),
    );

    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final dialogHeight = tester.getSize(find.byType(SimpleDialog)).height;
    expect(dialogHeight, lessThanOrEqualTo(480));

    // `SimpleDialogOption` 全部一次建进树里，`find.text` 在视口外也能命中，
    // 所以只能用 `hitTestable` 判断「真的滚到了」。
    final lastOption = find.text(optionLabel(tester, 'source13', 'Source 13'));
    expect(lastOption.hitTestable(), findsNothing);

    await tester.drag(find.byType(SimpleDialog), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(lastOption.hitTestable(), findsOneWidget);
  });

  testWidgets('fits a landscape phone at 2x text', (tester) async {
    tester.view.physicalSize = const Size(480, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // 弹窗是根 Navigator 上的独立路由，`home` 里的 `MediaQuery` 覆盖传不进去，
    // 必须改整个测试视图的字号。
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    String? reported;
    await tester.pumpWidget(
      harness(
        definitions: [
          for (var i = 0; i < 14; i++) _definition('source$i', 'Source $i'),
        ],
        onSourceChanged: (id) => reported = id,
      ),
    );

    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final dialog = tester.getRect(find.byType(SimpleDialog));
    expect(dialog.height, lessThanOrEqualTo(320));
    expect(dialog.width, lessThanOrEqualTo(480));

    final lastOption = find.text(optionLabel(tester, 'source13', 'Source 13'));
    // 弹窗里的元素实际按 2 倍字号排版（`SystemTextScaler` 与 `linear` 是两种
    // 实现，比较缩放结果而不是类型）。
    expect(MediaQuery.textScalerOf(tester.element(lastOption)).scale(100), 200);
    expect(lastOption.hitTestable(), findsNothing);

    await tester.drag(find.byType(SimpleDialog), const Offset(0, -1200));
    await tester.pumpAndSettle();
    await tester.tap(lastOption);
    await tester.pumpAndSettle();
    expect(reported, 'source13');
  });

  testWidgets('the picker button is disabled without a source catalog', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Provider<MediaSourceCatalog>.value(
          value: MediaSourceCatalog(const <MediaSourceDefinition>[]),
          child: AppScaffold(
            child: Scaffold(
              body: LibraryScopeBar(sourceName: null, onSourceChanged: (_) {}),
            ),
          ),
        ),
      ),
    );

    expect(
      tester.widget<TextButton>(find.byType(TextButton)).onPressed,
      isNull,
    );
  });
}
