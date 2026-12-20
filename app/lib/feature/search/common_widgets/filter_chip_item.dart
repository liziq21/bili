import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// How a [FilterChipItem] caller interprets the `false` that the chip reports
/// when the already-selected chip is tapped again.
///
/// Both [ChoiceChip] and [FilterChip] report `false` when the selected chip is
/// tapped again: [ChoiceChip] has nothing left to select, [FilterChip] treats
/// it as a deselection. Whether that `false` is a state change therefore
/// depends entirely on the caller.
enum FilterChipSelectionMode() {
  /// The caller keeps its selection when it receives `false`, so re-tapping the
  /// selected chip changes nothing.
  single,

  /// The caller removes the option when it receives `false`, so re-tapping the
  /// selected chip is a deselection.
  multiple,
}

class const FilterChipItem({
  super.key,
  required final String label,
  required final bool isSelected,
  required final FilterChipSelectionMode selectionMode,
  required final ValueChanged<bool> onSelected,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    void handleSelected(bool selected) {
      // Under [FilterChipSelectionMode.single] the `false` arrives when the
      // already-selected chip is tapped again and the caller keeps its
      // selection, so nothing changed and a confirmation haptic would be a
      // lie. Under [FilterChipSelectionMode.multiple] the same `false` is a
      // deselection, a real change that deserves the same feedback as a
      // selection.
      final isStateChange = switch (selectionMode) {
        FilterChipSelectionMode.single => selected,
        FilterChipSelectionMode.multiple => true,
      };
      if (isStateChange) HapticFeedback.selectionClick();
      onSelected(selected);
    }

    // 单选用 ChoiceChip（语义是「从一组里挑一个」），多选用 FilterChip
    // （语义是「独立开关的筛选条件」，选中态自带勾选标记）。
    return switch (selectionMode) {
      FilterChipSelectionMode.single => ChoiceChip(
        label: Text(label),
        selected: isSelected,
        tooltip: label,
        onSelected: handleSelected,
      ),
      FilterChipSelectionMode.multiple => FilterChip(
        label: Text(label),
        selected: isSelected,
        tooltip: label,
        onSelected: handleSelected,
      ),
    };
  }
}
