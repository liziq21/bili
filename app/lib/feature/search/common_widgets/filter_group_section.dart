import 'package:data/data.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../search_label_resolver.dart';
import 'filter_chip_item.dart';

class const FilterGroupSection({
  super.key,
  required final String sourceId,
  required final FilterGroup group,
  required final ValueChanged<FilterGroup> onChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final labels = context.read<SearchLabelResolver?>();
    return Column(
      crossAxisAlignment: .start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 16.0),
          child: Text(
            labels?.filterGroupLabel(
                  context,
                  sourceId: sourceId,
                  group: group,
                ) ??
                group.label,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: .bold),
          ),
        ),
        switch (group) {
          final SingleFilterGroup g => _SingleFilterView(
            sourceId: sourceId,
            group: g,
            onChanged: onChanged,
          ),
          final MultiFilterGroup g => _MultiFilterView(
            sourceId: sourceId,
            filter: g,
            onChanged: onChanged,
          ),
          final DateRangeFilterGroup g => _DateRangeView(
            group: g,
            onChanged: onChanged,
          ),
        },
        const Divider(height: 1),
      ],
    );
  }
}

class const _SingleFilterView({
  required final String sourceId,
  required final SingleFilterGroup group,
  required final ValueChanged<FilterGroup> onChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final labels = context.read<SearchLabelResolver?>();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0),
      child: Wrap(
        spacing: 8.0,
        children: group.options.map((option) {
          final isSelected = group.selection == option;
          return FilterChipItem(
            key: ValueKey(option.value),
            label:
                labels?.filterOptionLabel(
                  context,
                  sourceId: sourceId,
                  groupKey: group.key,
                  option: option,
                ) ??
                option.label,
            isSelected: isSelected,
            selectionMode: FilterChipSelectionMode.single,
            onSelected: (selected) {
              if (selected) {
                onChanged(group.copyWith(selection: option));
              }
            },
          );
        }).toList(),
      ),
    );
  }
}

class const _MultiFilterView({
  required final String sourceId,
  required final MultiFilterGroup filter,
  required final ValueChanged<FilterGroup> onChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final labels = context.read<SearchLabelResolver?>();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0),
      child: Wrap(
        spacing: 8.0,
        children: filter.options.map((option) {
          final isSelected = filter.isSelected(option);
          return FilterChipItem(
            key: ValueKey(option.value),
            label:
                labels?.filterOptionLabel(
                  context,
                  sourceId: sourceId,
                  groupKey: filter.key,
                  option: option,
                ) ??
                option.label,
            isSelected: isSelected,
            selectionMode: FilterChipSelectionMode.multiple,
            onSelected: (selected) {
              final newSet = Set<FilterOption>.from(filter.selections);
              if (selected) {
                newSet.add(option);
              } else {
                newSet.remove(option);
              }
              onChanged(filter.copyWith(selections: newSet));
            },
          );
        }).toList(),
      ),
    );
  }
}

class const _DateRangeView({
  required final DateRangeFilterGroup group,
  required final ValueChanged<FilterGroup> onChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final range = group.range;
    final label = range == null
        ? l10n?.selectDateRange ?? 'Select date range'
        : '${range.start.year}-${range.end.year}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
      child: OutlinedButton.icon(
        icon: const Icon(AppIcons.calendar, size: 18),
        label: Text(label),
        onPressed: () async {
          final picked = await showDateRangePicker(
            context: context,
            firstDate: DateTime(2020),
            lastDate: DateTime.now(),
          );
          if (picked != null) {
            onChanged(
              group.copyWith(range: (start: picked.start, end: picked.end)),
            );
          }
        },
      ),
    );
  }
}
