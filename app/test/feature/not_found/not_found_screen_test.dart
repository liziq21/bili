import 'package:app/feature/not_found/no_media_source_screen.dart';
import 'package:app/feature/not_found/not_found_screen.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/l10n/localization_file/app_localizations_zh.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(
  Widget home, {
  TextScaler textScaler = TextScaler.noScaling,
  ThemeData? theme,
}) => MaterialApp(
  theme: theme,
  localizationsDelegates: const [
    ...AppLocalizations.localizationsDelegates,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('zh'),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: textScaler),
    child: child!,
  ),
  home: home,
);

/// 主操作的落点由路由层注入；这里只关心按钮本身，故用 no-op。
VoidCallback _noop() => () {};

Future<void> _useShortSurface(WidgetTester tester) async {
  tester.view.physicalSize = const Size(480, 200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('scrolls the not-found body instead of clipping it', (
    tester,
  ) async {
    await _useShortSurface(tester);
    final l10n = AppLocalizationsZh();

    await tester.pumpWidget(
      _app(
        NotFoundScreen(
          uri: '/video/BV1?token=secret',
          path: '/video/BV1?token=secret',
          l10n: l10n,
          onGoHome: _noop(),
        ),
        textScaler: const TextScaler.linear(2),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), null);
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scrollable.position.maxScrollExtent, greaterThan(0));

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getRect(find.textContaining('REDACTED')).bottom,
      lessThanOrEqualTo(200),
    );
    expect(tester.takeException(), null);
  });

  testWidgets('keeps the not-found body off the screen edges', (tester) async {
    final l10n = AppLocalizationsZh();
    final body = l10n.notFoundBody;

    await tester.pumpWidget(
      _app(
        NotFoundScreen(
          uri: '/video/BV1',
          path: '/video/BV1',
          l10n: l10n,
          onGoHome: _noop(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final rect = tester.getRect(find.text(body));
    expect(rect.left, greaterThanOrEqualTo(32));
    expect(rect.right, lessThanOrEqualTo(800 - 32));
  });

  testWidgets('offers an enabled home action on the not-found screen', (
    tester,
  ) async {
    final l10n = AppLocalizationsZh();

    await tester.pumpWidget(
      _app(
        NotFoundScreen(
          uri: '/nope',
          path: '/nope',
          l10n: l10n,
          onGoHome: _noop(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final button = find.widgetWithText(FilledButton, l10n.backToHome);
    expect(button, findsOneWidget);
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    expect(
      tester.getSemantics(button),
      matchesSemantics(
        label: l10n.backToHome,
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
  });

  testWidgets('offers the same home action when no source is available', (
    tester,
  ) async {
    final l10n = AppLocalizationsZh();

    await tester.pumpWidget(_app(NoMediaSourceScreen(onGoHome: _noop())));
    await tester.pumpAndSettle();

    expect(find.text(l10n.sourceUnavailableBody), findsOneWidget);
    final button = find.widgetWithText(FilledButton, l10n.backToHome);
    expect(button, findsOneWidget);
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
  });

  testWidgets('keeps the not-found copy free of developer diagnostics', (
    tester,
  ) async {
    // Given 一条带 query 的深链。
    final l10n = AppLocalizationsZh();
    await tester.pumpWidget(
      _app(
        NotFoundScreen(
          uri: '/video/BV1?token=secret',
          path: '/video/BV1',
          l10n: l10n,
          onGoHome: _noop(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Then 面向用户的正文不出现开发诊断键名；debug 构建的地址块已脱敏。
    expect(find.text(l10n.notFoundBody), findsOneWidget);
    expect(find.textContaining('Host:'), findsNothing);
    expect(find.textContaining('Scheme:'), findsNothing);
    expect(find.textContaining('secret'), findsNothing);
  });

  testWidgets('diagnostics colour follows the dark theme without AppScaffold', (
    tester,
  ) async {
    // Given 暗色主题下、不经过 AppScaffold 渲染（errorBuilder 的真实路径：
    // 冷启动到未知深链时 AppScaffold 从未构建，`$styles` 还是亮色初始值）。
    final l10n = AppLocalizationsZh();
    final darkScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF6750A4),
      brightness: Brightness.dark,
    );
    await tester.pumpWidget(
      _app(
        NotFoundScreen(
          uri: '/no-such-page',
          path: '/no-such-page',
          l10n: l10n,
          onGoHome: _noop(),
        ),
        theme: ThemeData(colorScheme: darkScheme),
      ),
    );
    await tester.pumpAndSettle();

    // Then 诊断文字取暗色 ColorScheme，与暗色 Scaffold 背景保持 AA 对比度。
    final diagnostics = tester.widget<Text>(
      find.text(l10n.notFoundDiagnostics('/no-such-page', '/no-such-page')),
    );
    expect(diagnostics.style?.color, darkScheme.onSurfaceVariant);
  });

  testWidgets('scrolls a long no-source body in a short window', (
    tester,
  ) async {
    await _useShortSurface(tester);
    const message = 'no source available for this route';

    await tester.pumpWidget(
      _app(
        NoMediaSourceScreen(message: message, onGoHome: _noop()),
        textScaler: const TextScaler.linear(2),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), null);
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scrollable.position.maxScrollExtent, greaterThan(0));

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();

    expect(tester.getRect(find.text(message)).bottom, lessThanOrEqualTo(200));
    expect(tester.takeException(), null);
  });
}
