import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/ui/common/name_input_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child) => MaterialApp(
  localizationsDelegates: const [
    ...AppLocalizations.localizationsDelegates,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(body: child),
);

Widget _dialogHost({
  required void Function(String?) onResult,
  bool allowEmpty = false,
}) => MaterialApp(
  localizationsDelegates: const [
    ...AppLocalizations.localizationsDelegates,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Builder(
    builder: (context) => TextButton(
      onPressed: () async {
        final result = await showDialog<String>(
          context: context,
          builder: (_) => NameInputDialog(
            title: 'New playlist',
            label: 'Name',
            maxLength: 60,
            confirmLabel: 'Create',
            cancelLabel: 'Cancel',
            requiredMessage: allowEmpty ? null : 'Name is required',
            allowEmpty: allowEmpty,
          ),
        );
        onResult(result);
      },
      child: const Text('Open'),
    ),
  ),
);

void main() {
  testWidgets('disables confirm until a non-empty name is entered', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const NameInputDialog(
          title: 'New playlist',
          label: 'Name',
          maxLength: 60,
          confirmLabel: 'Create',
          cancelLabel: 'Cancel',
          requiredMessage: 'Name is required',
        ),
      ),
    );
    await tester.pump();

    final confirm = find.widgetWithText(FilledButton, 'Create');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'My list');
    await tester.pump();
    expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
  });

  testWidgets('shows the required message on keyboard submit', (tester) async {
    await tester.pumpWidget(
      _host(
        const NameInputDialog(
          title: 'New playlist',
          label: 'Name',
          maxLength: 60,
          confirmLabel: 'Create',
          cancelLabel: 'Cancel',
          requiredMessage: 'Name is required',
        ),
      ),
    );
    await tester.pump();

    await tester.enterText(find.byType(TextField), '   ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(find.text('Name is required'), findsOneWidget);
  });

  testWidgets('returns the trimmed name on confirm', (tester) async {
    String? result;
    await tester.pumpWidget(_dialogHost(onResult: (value) => result = value));

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  My list  ');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();

    expect(result, 'My list');
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('returns an empty string when empty input is allowed', (
    tester,
  ) async {
    String? result;
    await tester.pumpWidget(
      _dialogHost(onResult: (value) => result = value, allowEmpty: true),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();

    expect(result, '');
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('renders leading content and delegates confirmation', (
    tester,
  ) async {
    String? confirmed;
    await tester.pumpWidget(
      _host(
        NameInputDialog(
          title: 'New playlist',
          label: 'Name',
          maxLength: 60,
          confirmLabel: 'Create',
          cancelLabel: 'Cancel',
          leading: const Text('Source dropdown'),
          onConfirm: (name) => confirmed = name,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Source dropdown'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '  My list  ');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));

    expect(confirmed, 'My list');
  });
}
