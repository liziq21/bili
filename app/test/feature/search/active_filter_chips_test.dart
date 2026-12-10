import 'dart:ui' show SemanticsAction;

import 'package:app/design/design.dart';
import 'package:app/feature/search/common_widgets/active_filter_chips.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Minimal [FilterOption] for chips; equality is by value, matching the
/// production options.
class const _Option(@override final String label) implements FilterOption {
  @override
  String get value => label;
}

Widget _host({
  required List<FilterGroup> filters,
  List<FilterGroup> defaults = const [],
  required ValueChanged<List<FilterGroup>> onChanged,
}) => MaterialApp(
  home: Scaffold(
    body: ActiveFilterChips(
      sourceId: 'bilibili',
      filters: filters,
      defaults: defaults,
      onChanged: onChanged,
    ),
  ),
);

void main() {
  testWidgets('renders no chip when the selection matches the default', (
    tester,
  ) async {
    final filters = [
      SingleFilterGroup(
        key: 'duration',
        label: 'Duration',
        options: const [_Option('Any'), _Option('10-30 min')],
        selection: const _Option('Any'),
      ),
    ];

    await tester.pumpWidget(
      _host(filters: filters, defaults: filters, onChanged: (_) {}),
    );

    expect(find.byType(InputChip), findsNothing);
  });

  testWidgets('shows a chip for a non-default single selection and clears it', (
    tester,
  ) async {
    List<FilterGroup>? changed;
    final filters = [
      SingleFilterGroup(
        key: 'duration',
        label: 'Duration',
        options: const [_Option('Any'), _Option('10-30 min')],
        selection: const _Option('10-30 min'),
      ),
    ];
    final defaults = [
      SingleFilterGroup(
        key: 'duration',
        label: 'Duration',
        options: const [_Option('Any'), _Option('10-30 min')],
        selection: const _Option('Any'),
      ),
    ];

    await tester.pumpWidget(
      _host(
        filters: filters,
        defaults: defaults,
        onChanged: (value) => changed = value,
      ),
    );

    expect(find.widgetWithText(InputChip, '10-30 min'), findsOneWidget);

    await tester.tap(find.widgetWithText(InputChip, '10-30 min'));
    await tester.pump();

    // 清除即回到默认选择，而不是留一个空选择。
    expect(
      (changed!.single as SingleFilterGroup).selection,
      const _Option('Any'),
    );
  });

  testWidgets('renders one chip per multi selection and clears only that one', (
    tester,
  ) async {
    List<FilterGroup>? changed;
    final filters = [
      MultiFilterGroup(
        key: 'feature',
        label: 'Feature',
        options: const [_Option('4K'), _Option('HD')],
        selections: const {_Option('4K'), _Option('HD')},
      ),
    ];

    await tester.pumpWidget(
      _host(filters: filters, onChanged: (value) => changed = value),
    );

    expect(find.widgetWithText(InputChip, '4K'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'HD'), findsOneWidget);

    await tester.tap(find.widgetWithText(InputChip, '4K'));
    await tester.pump();

    expect((changed!.single as MultiFilterGroup).selections, const {
      _Option('HD'),
    });
  });

  testWidgets('shows a chip for a date range and clears it', (tester) async {
    List<FilterGroup>? changed;
    final filters = [
      DateRangeFilterGroup(
        key: 'date',
        label: 'Upload date',
        range: (start: DateTime(2023), end: DateTime(2024)),
      ),
    ];

    await tester.pumpWidget(
      _host(filters: filters, onChanged: (value) => changed = value),
    );

    expect(find.widgetWithText(InputChip, '2023-2024'), findsOneWidget);

    await tester.tap(find.widgetWithText(InputChip, '2023-2024'));
    await tester.pump();

    expect((changed!.single as DateRangeFilterGroup).range, isNull);
  });

  testWidgets('keeps the chip at least 44dp tall', (tester) async {
    final filters = [
      SingleFilterGroup(
        key: 'duration',
        label: 'Duration',
        options: const [_Option('Any'), _Option('10-30 min')],
        selection: const _Option('10-30 min'),
      ),
    ];

    await tester.pumpWidget(_host(filters: filters, onChanged: (_) {}));

    final size = tester.getSize(find.widgetWithText(InputChip, '10-30 min'));
    expect(size.width, greaterThanOrEqualTo(44));
    expect(size.height, greaterThanOrEqualTo(44));
  });

  testWidgets('names the removed filter on the chip body and delete button', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final filters = [
      MultiFilterGroup(
        key: 'feature',
        label: 'Feature',
        options: const [_Option('4K'), _Option('HD')],
        selections: const {_Option('4K'), _Option('HD')},
      ),
    ];

    await tester.pumpWidget(_host(filters: filters, onChanged: (_) {}));

    // A bare "Delete" on every chip cannot tell a screen-reader user which
    // filter each button removes.
    expect(find.byTooltip('Delete'), findsNothing);
    expect(find.byTooltip('Remove filter: 4K'), findsWidgets);
    expect(find.byTooltip('Remove filter: HD'), findsWidgets);

    for (final label in const ['4K', 'HD']) {
      final body = tester.getSemantics(find.text(label)).getSemanticsData();
      expect(body.label, 'Remove filter: $label');
      expect(body.tooltip, 'Remove filter: $label');
    }

    final closeIcons = find.byIcon(AppIcons.close);
    expect(closeIcons, findsNWidgets(2));
    for (final (index, label) in const ['4K', 'HD'].indexed) {
      final deleteNode = tester.getSemantics(closeIcons.at(index));
      final delete = deleteNode.getSemanticsData();
      expect(delete.tooltip, 'Remove filter: $label');
      expect(delete.hasAction(SemanticsAction.tap), isTrue);
      expect(deleteNode.rect.width, greaterThanOrEqualTo(44));
      expect(deleteNode.rect.height, greaterThanOrEqualTo(44));
    }
    semantics.dispose();
  });
}
