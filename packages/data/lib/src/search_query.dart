import 'package:meta/meta.dart';

import 'model/filter_group.dart';
import 'model/sort_option.dart';

/// Distinguishes "argument omitted" from "explicitly cleared" for nullable
/// fields: `copyWith()` keeps the current value, `copyWith(sortOption: null)`
/// drops it.
const Object _unsetSortOption = Object();

@immutable
class const SearchQuery({
  required final String query,
  final int pageKey = 1,
  final SortOption? sortOption,
  final List<FilterGroup> filters = const [],
}) {
  Map<String, String> get parameters => <String, String>{
    ...?sortOption?.toQueryParams(),
    for (final filter in filters) ...filter.toQueryParams(),
  };

  SearchQuery copyWith({
    String? query,
    int? pageKey,
    Object? sortOption = _unsetSortOption,
    List<FilterGroup>? filters,
  }) => SearchQuery(
    query: query ?? this.query,
    pageKey: pageKey ?? this.pageKey,
    sortOption: identical(sortOption, _unsetSortOption)
        ? this.sortOption
        : sortOption as SortOption?,
    filters: filters ?? this.filters,
  );
}
