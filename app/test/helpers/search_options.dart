import 'package:data/data.dart';

/// 搜索测试用的排序选项：[value] 是稳定机器标识，[label] 只用于展示。
enum TestSortOption(@override final String label) implements SortOption {
  relevance('Relevance'),
  newest('Newest');

  @override
  String get value => name;

  @override
  Map<String, String> toQueryParams() => {'sort': name};
}

/// 搜索测试用的筛选选项，同样把稳定 [value] 与展示 [label] 分开。
enum TestFilterOption(@override final String label) implements FilterOption {
  short('Short'),
  long('Long');

  @override
  String get value => name;
}
