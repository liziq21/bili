import 'package:data/data.dart';

/// 搜索结果的稳定类别身份。
///
/// 由搜索路由等组合点显式提供：同一个泛型 bloc 或同一个 repository 不能被
/// 推断成某一类结果，身份也不得靠 `runtimeType` 猜测类别。
enum SearchKind() {
  video,
  channel,
  live,
}

/// 一次搜索查询的稳定身份：`sourceId + searchKind + 规范化关键词 + 排序 + 筛选`。
///
/// 身份只描述「查什么」，不描述「查到哪」：页码、请求世代与续页令牌都不属于
/// 查询身份。搜索状态用它比较「用户当前选择」与「现有 pages 所属的查询」，
/// 从而区分旧结果与当前结果（见 docs/architecture-principles.md §10）。
///
/// 构造入口只有 [SearchQueryIdentity.fromSelection]：规范化（trim、筛选排序与
/// 冻结）必须发生在所有路径上，不能留一个接受原始值的公开构造函数。
final class SearchQueryIdentity._({
  required final String sourceId,
  required final SearchKind searchKind,
  required final String query,
  final String? sortValue,
  final Map<String, String> filterValues = const {},
}) {
  /// 从用户当前选择构造身份。
  ///
  /// 关键词只做首尾空白处理，不做大小写折叠：大小写是否等价取决于来源契约，
  /// 来源没有证明时 App 不得自行推断。筛选按 [FilterGroup.key] 稳定排序，多选
  /// 值也按稳定顺序拼接，因此内容相同的选择不会因为插入顺序不同而得到不同
  /// 身份。
  factory fromSelection({
    required String sourceId,
    required SearchKind searchKind,
    required String query,
    SortOption? sortOption,
    List<FilterGroup> filters = const [],
  }) {
    final values = <String, String>{};
    final groups = [...filters]
      ..sort((left, right) => left.key.compareTo(right.key));
    for (final group in groups) {
      final value = _canonicalFilterValue(group);
      if (value != null) values[group.key] = value;
    }
    return SearchQueryIdentity._(
      sourceId: sourceId,
      searchKind: searchKind,
      query: query.trim(),
      sortValue: sortOption?.value,
      filterValues: Map.unmodifiable(values),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SearchQueryIdentity &&
      sourceId == other.sourceId &&
      searchKind == other.searchKind &&
      query == other.query &&
      sortValue == other.sortValue &&
      _sameFilterValues(filterValues, other.filterValues);

  @override
  int get hashCode {
    final keys = filterValues.keys.toList()..sort();
    return Object.hash(
      sourceId,
      searchKind,
      query,
      sortValue,
      Object.hashAll([for (final key in keys) (key, filterValues[key])]),
    );
  }

  @override
  String toString() =>
      'SearchQueryIdentity($sourceId, ${searchKind.name}, "$query", '
      'sort: $sortValue, filters: $filterValues)';
}

/// 只把「有实际选择」的筛选计入身份：未选择的分组不改变请求参数，也不应
/// 改变查询身份。
String? _canonicalFilterValue(FilterGroup group) => switch (group) {
  SingleFilterGroup(:final selection) => selection?.value,
  MultiFilterGroup(:final selections) =>
    selections.isEmpty
        ? null
        : ([for (final option in selections) option.value]..sort()).join(','),
  DateRangeFilterGroup(:final range) => range?.toString(),
};

bool _sameFilterValues(Map<String, String> left, Map<String, String> right) {
  if (left.length != right.length) return false;
  for (final entry in left.entries) {
    if (right[entry.key] != entry.value) return false;
  }
  return true;
}
