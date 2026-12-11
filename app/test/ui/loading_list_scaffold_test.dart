import 'package:app/app_scaffold.dart';
import 'package:app/ui/common/loading_list_scaffold.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _build({required bool loading}) => MaterialApp(
  home: AppScaffold(
    child: LoadingListScaffold(
      title: 'Settings',
      loading: loading,
      children: const [Text('First'), Text('Second')],
    ),
  ),
);

void main() {
  testWidgets('shows the title and children once loaded', (tester) async {
    // When the page is no longer loading.
    await tester.pumpWidget(_build(loading: false));

    // Then the title and every child are visible.
    expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget);
    expect(find.text('First'), findsOneWidget);
    expect(find.text('Second'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('shows a spinner instead of the children while loading', (
    tester,
  ) async {
    // When the page is loading.
    await tester.pumpWidget(_build(loading: true));

    // Then the spinner replaces the list contents.
    expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('First'), findsNothing);
    expect(find.text('Second'), findsNothing);
  });
}
