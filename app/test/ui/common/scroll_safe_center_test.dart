import 'package:app/ui/common/scroll_safe_center.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('centers content that fits the bounded viewport', (tester) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(const ScrollSafeCenter(child: SizedBox(height: 100, width: 50))),
    );

    final box = tester.getRect(find.byType(SizedBox));
    expect(box.center.dy, closeTo(300, 1));
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scrollable.position.maxScrollExtent, 0);
  });

  testWidgets('scrolls content taller than a bounded viewport', (tester) async {
    tester.view.physicalSize = const Size(400, 200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(
        const ScrollSafeCenter(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: 300, width: 100),
              SizedBox(height: 40, child: Text('action')),
            ],
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scrollable.position.maxScrollExtent, greaterThan(0));

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();

    expect(tester.getRect(find.text('action')).bottom, lessThanOrEqualTo(200));
    expect(tester.takeException(), isNull);
  });

  testWidgets('does not nest a scrollable inside an unbounded parent', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(
        SingleChildScrollView(
          child: ScrollSafeCenter(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: const [SizedBox(height: 900, width: 100)],
            ),
          ),
        ),
      ),
    );

    expect(find.byType(Scrollable), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
