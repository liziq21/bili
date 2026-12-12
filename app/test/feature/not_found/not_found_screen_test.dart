import 'package:app/feature/not_found/no_media_source_screen.dart';
import 'package:app/feature/not_found/not_found_screen.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/l10n/localization_file/app_localizations_zh.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget home, {TextScaler textScaler = TextScaler.noScaling}) =>
    MaterialApp(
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
    final body = l10n.notFoundBody('/video/BV1', '/video/BV1');

    await tester.pumpWidget(
      _app(NotFoundScreen(uri: '/video/BV1', path: '/video/BV1', l10n: l10n)),
    );
    await tester.pumpAndSettle();

    final rect = tester.getRect(find.text(body));
    expect(rect.left, greaterThanOrEqualTo(32));
    expect(rect.right, lessThanOrEqualTo(800 - 32));
  });

  testWidgets('scrolls a long no-source body in a short window', (
    tester,
  ) async {
    await _useShortSurface(tester);
    const message = 'no source available for this route';

    await tester.pumpWidget(
      _app(
        const NoMediaSourceScreen(message: message),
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
