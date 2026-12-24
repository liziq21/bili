import 'package:meta/meta.dart';

import 'model/filter_group.dart';
import 'model/sort_option.dart';

/// Stands in for "argument omitted" in [SearchQuery.copyWith].
///
/// It implements [SortOption] so the parameter stays typed and only this
/// private instance can mean "unset"; any accessor throws, so it can never
/// reach [SearchQuery.parameters] unnoticed.
class const _UnsetSortOption() implements SortOption {
  Never get _leaked =>
      throw StateError('_UnsetSortOption must never be used as a sort option');

  @override
  String get value => _leaked;

  @override
  String get label => _leaked;

  @override
  Map<String, String> toQueryParams() => _leaked;
}

const _unsetSortOption = _UnsetSortOption();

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

  /// [sortOption] distinguishes "omitted" from "cleared": leaving it out keeps
  /// the current sort, passing `null` clears it.
  SearchQuery copyWith({
    String? query,
    int? pageKey,
    SortOption? sortOption = _unsetSortOption,
    List<FilterGroup>? filters,
  }) => SearchQuery(
    query: query ?? this.query,
    pageKey: pageKey ?? this.pageKey,
    sortOption: identical(sortOption, _unsetSortOption)
        ? this.sortOption
        : sortOption,
    filters: filters ?? this.filters,
  );
}
