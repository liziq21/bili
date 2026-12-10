import 'package:data/data.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../search_label_resolver.dart';

class const SortBar({
  super.key,
  required final String sourceId,
  required final List<SortOption> sortOptions,
  final SortOption? current,
  final void Function(SortOption?)? onChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    if (sortOptions.isEmpty) return const SizedBox.shrink();
    final labels = context.read<SearchLabelResolver?>();
    return DropdownButton<SortOption>(
      value: current ?? sortOptions.first,
      onChanged: onChanged,
      items: sortOptions.map((option) {
        return DropdownMenuItem<SortOption>(
          value: option,
          child: Text(
            labels?.sortLabel(context, sourceId: sourceId, option: option) ??
                option.label,
          ),
        );
      }).toList(),
    );
  }
}
