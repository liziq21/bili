import 'package:app/design/design.dart';
import 'package:app/ui/common/empty_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('renders icon, message and action', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _host(
        EmptyState(
          icon: AppIcons.searchOff,
          message: 'Nothing here',
          action: TextButton(
            onPressed: () => tapped = true,
            child: const Text('Retry'),
          ),
        ),
      ),
    );

    expect(find.byIcon(AppIcons.searchOff), findsOneWidget);
    expect(find.text('Nothing here'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    expect(tapped, isTrue);
  });

  testWidgets('renders loading without an icon', (tester) async {
    await tester.pumpWidget(
      _host(const EmptyState(message: 'Loading', loading: true)),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets('exposes a single semantics node when a label is provided', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(
        const EmptyState(
          message: 'Nothing here',
          semanticLabel: 'Nothing here',
        ),
      ),
    );

    expect(find.bySemanticsLabel('Nothing here'), findsOneWidget);
    handle.dispose();
  });
}
