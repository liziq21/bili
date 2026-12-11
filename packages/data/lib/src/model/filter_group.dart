/// A selectable value of a [FilterGroup].
///
/// [value] is the stable machine identity used for comparisons, persistence and
/// request parameters; it never changes with the locale. [label] is only a
/// display-safe fallback for the case where no source localization resolved the
/// option. It must be human-readable copy, never a translation key, an API
/// token or a stable identifier. Localized copy is owned by the source package
/// and resolved in the active locale by the application's label resolver.
abstract interface class const FilterOption({required final String label}) {
  String get value;

  @override
  bool operator ==(Object other) =>
      other is FilterOption &&
      runtimeType == other.runtimeType &&
      value == other.value;

  @override
  int get hashCode => value.hashCode;
}

/// A neutral search filter group.
///
/// [key] is the stable machine identity. A picked group is rebuilt as a neutral
/// `SingleFilterGroup`/`MultiFilterGroup`, so [copyWith] preserves it and no
/// resolution may rely on the concrete runtime type. [label] is only a
/// display-safe fallback, with the same constraints as [FilterOption.label].
sealed class const FilterGroup({
  required final String key,
  required final String label,
}) {
  Map<String, String> toQueryParams();

  FilterGroup copyWith();
}

class const SingleFilterGroup({
  required super.key,
  required super.label,
  required final List<FilterOption> options,
  final FilterOption? selection,
}) extends FilterGroup {
  @override
  Map<String, String> toQueryParams() => {key: ?selection?.value};

  @override
  SingleFilterGroup copyWith({FilterOption? selection, bool clear = false}) {
    return SingleFilterGroup(
      key: key,
      label: label,
      options: options,
      selection: clear ? null : (selection ?? this.selection),
    );
  }
}

class const MultiFilterGroup({
  required super.key,
  required super.label,
  required final List<FilterOption> options,
  final Set<FilterOption> selections = const {},
}) extends FilterGroup {
  bool isSelected(FilterOption option) => selections.contains(option);

  @override
  Map<String, String> toQueryParams() {
    return {
      if (selections.isNotEmpty) key: selections.map((e) => e.value).join(','),
    };
  }

  @override
  MultiFilterGroup copyWith({Set<FilterOption>? selections}) {
    return MultiFilterGroup(
      key: key,
      label: label,
      options: options,
      selections: selections ?? this.selections,
    );
  }
}

typedef DateRange = ({DateTime start, DateTime end});

class const DateRangeFilterGroup({
  required super.key,
  required super.label,
  final DateRange? range,
}) extends FilterGroup {
  @override
  DateRangeFilterGroup copyWith({DateRange? range}) {
    return .new(key: key, label: label, range: range);
  }

  @override
  Map<String, String> toQueryParams() {
    final current = range;
    return {if (current != null) key: current.toString()};
  }
}
