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
    // 换来源后旧来源的排序值可能已不在新清单里：只把真实存在的选项交给
    // DropdownButton，否则 value 与 items 不匹配会触发断言。
    final active = current;
    final selected = active != null && sortOptions.contains(active)
        ? active
        : sortOptions.first;
    return DropdownButton<SortOption>(
      value: selected,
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
