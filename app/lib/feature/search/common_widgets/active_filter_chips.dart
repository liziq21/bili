import 'package:data/data.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../search_label_resolver.dart';

/// Shows the filters the user has applied, as removable chips.
///
/// Only groups whose selection differs from the source's defaults are shown:
/// the bilibili duration filter defaults to "any", and rendering a chip for
/// every default would turn the header into noise. Clearing a chip resets that
/// group to its default, so the chip disappears and the results widen back.
class const ActiveFilterChips({
  super.key,
  required final String sourceId,
  required final List<FilterGroup> filters,
  required final ValueChanged<List<FilterGroup>> onChanged,
  final List<FilterGroup> defaults = const [],
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final active = _activeFilters(context);
    if (active.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, filter) in active.indexed) ...[
          if (index > 0) SizedBox(width: $styles.insets.xs),
          _chip(l10n, filter),
        ],
      ],
    );
  }

  Widget _chip(AppLocalizations? l10n, _ActiveFilter filter) {
    final removeLabel =
        l10n?.removeFilterNamed(filter.label) ??
        'Remove filter: ${filter.label}';
    return InputChip(
      // Both the chip body and its delete button clear the filter, so name the
      // action on both: a row of identical "Delete" buttons tells a
      // screen-reader user nothing about which filter goes.
      label: Text(filter.label, semanticsLabel: removeLabel),
      tooltip: removeLabel,
      onPressed: () => _clear(filter),
      onDeleted: () => _clear(filter),
      deleteIcon: const Icon(AppIcons.close, size: 18),
      deleteButtonTooltipMessage: removeLabel,
    );
  }

  List<_ActiveFilter> _activeFilters(BuildContext context) {
    final resolver = context.read<SearchLabelResolver?>();
    final defaultsByKey = {for (final group in defaults) group.key: group};
    final active = <_ActiveFilter>[];

    for (final group in filters) {
      final defaultGroup = defaultsByKey[group.key];
      switch (group) {
        case SingleFilterGroup(:final selection):
          if (selection == null) continue;
          final defaultSelection = defaultGroup is SingleFilterGroup
              ? defaultGroup.selection
              : null;
          if (selection == defaultSelection) continue;
          active.add(
            _ActiveFilter(
              original: group,
              label:
                  resolver?.filterOptionLabel(
                    context,
                    sourceId: sourceId,
                    groupKey: group.key,
                    option: selection,
                  ) ??
                  selection.label,
              cleared: defaultSelection == null
                  ? group.copyWith(clear: true)
                  : group.copyWith(selection: defaultSelection),
            ),
          );
        case MultiFilterGroup(:final selections):
          final defaultSelections = defaultGroup is MultiFilterGroup
              ? defaultGroup.selections
              : const <FilterOption>{};
          for (final option in selections) {
            if (defaultSelections.contains(option)) continue;
            active.add(
              _ActiveFilter(
                original: group,
                label:
                    resolver?.filterOptionLabel(
                      context,
                      sourceId: sourceId,
                      groupKey: group.key,
                      option: option,
                    ) ??
                    option.label,
                cleared: group.copyWith(
                  selections: {...selections}..remove(option),
                ),
              ),
            );
          }
        case DateRangeFilterGroup(:final range):
          if (range == null) continue;
          final defaultRange = defaultGroup is DateRangeFilterGroup
              ? defaultGroup.range
              : null;
          if (range == defaultRange) continue;
          active.add(
            _ActiveFilter(
              original: group,
              label: '${range.start.year}-${range.end.year}',
              cleared: DateRangeFilterGroup(
                key: group.key,
                label: group.label,
                range: defaultRange,
              ),
            ),
          );
      }
    }

    return active;
  }

  void _clear(_ActiveFilter filter) {
    final updated = <FilterGroup>[
      for (final group in filters)
        if (identical(group, filter.original)) filter.cleared else group,
    ];
    onChanged(List.unmodifiable(updated));
  }
}

@immutable
class const _ActiveFilter({
  required final FilterGroup original,
  required final String label,
  required final FilterGroup cleared,
});
