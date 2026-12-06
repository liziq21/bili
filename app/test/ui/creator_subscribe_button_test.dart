import 'dart:ui' show SemanticsAction, Tristate;

import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/ui/creator_subscribe_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _pumpButton({
  required bool isSubscribed,
  required VoidCallback onPressed,
}) => MaterialApp(
  localizationsDelegates: const [
    ...AppLocalizations.localizationsDelegates,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: Center(
      child: CreatorSubscribeButton(
        isSubscribed: isSubscribed,
        onPressed: onPressed,
      ),
    ),
  ),
);

Finder _semanticsWithLabel(String label) => find.byWidgetPredicate(
  (widget) => widget is Semantics && widget.properties.label == label,
);

void main() {
  group('CreatorSubscribeButton semantics', () {
    testWidgets(
      'announces the subscribe action once without duplicating the label as a tooltip',
      (tester) async {
        // 外层 Tooltip 与内层 Semantics 曾各自写入同一个字符串：label 报一次、
        // tooltip 再报一次（LIZ-319）。排除 Tooltip 语义并去掉重复 tooltip 后，
        // 语义节点上只保留 label。
        final handle = tester.ensureSemantics();
        var tapped = 0;
        await tester.pumpWidget(
          _pumpButton(isSubscribed: false, onPressed: () => tapped++),
        );
        await tester.pumpAndSettle();

        final node = tester.getSemantics(_semanticsWithLabel('Subscribe'));
        final data = node.getSemanticsData();
        expect(data.label, 'Subscribe');
        expect(data.tooltip, isEmpty);
        expect(data.flagsCollection.isButton, isTrue);
        expect(data.flagsCollection.isSelected, Tristate.isFalse);
        expect(data.hasAction(SemanticsAction.tap), isTrue);

        // Activate through the semantics action (what a screen reader triggers),
        // not the visual button, so a broken semantics handler fails the test.
        node.owner!.performAction(node.id, SemanticsAction.tap);
        await tester.pump();
        expect(tapped, 1);

        handle.dispose();
      },
    );

    testWidgets('exposes the unsubscribe action when already subscribed', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var tapped = 0;
      await tester.pumpWidget(
        _pumpButton(isSubscribed: true, onPressed: () => tapped++),
      );
      await tester.pumpAndSettle();

      final node = tester.getSemantics(_semanticsWithLabel('Unsubscribe'));
      final data = node.getSemanticsData();
      expect(data.label, 'Unsubscribe');
      expect(data.tooltip, isEmpty);
      expect(data.flagsCollection.isSelected, Tristate.isTrue);
      expect(data.hasAction(SemanticsAction.tap), isTrue);

      node.owner!.performAction(node.id, SemanticsAction.tap);
      await tester.pump();
      expect(tapped, 1);

      handle.dispose();
    });
  });
}
