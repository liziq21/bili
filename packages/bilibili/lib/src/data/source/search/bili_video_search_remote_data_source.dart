import 'dart:async';

import 'package:bpi/bpi.dart';
import 'package:data/data.dart';
import 'package:model/model.dart';

import '../../../search/search_filter.dart';
import '../../../search/sort.dart';
import '../../model/search_results.dart';
import '../bili_remote_data_source.dart';
import '../bili_result.dart';

final class const BiliVideoSearchRemoteDataSource({
  required final NetworkSearchDataSource _network,
}) extends VideoSearchRemoteDataSource with BiliRemoteDataSource {
  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');

  /// Stable option values to the numeric `duration` request parameter. The
  /// `all` option and an empty selection omit the parameter.
  static final Map<String, String> _durationParams = {
    VideoDurationFilterOption.below10Minutes.value: '1',
    VideoDurationFilterOption.tenTo30Minutes.value: '2',
    VideoDurationFilterOption.thirtyTo60Minutes.value: '3',
    VideoDurationFilterOption.above60Minutes.value: '4',
  };

  @override
  List<FilterGroup> get filters => const [VideoDurationFilter()];
  @override
  List<SortOption> get sortOptions => PhotoOrVideoSearchSort.values;

  @override
  Future<Result<Page<VideoModel>, Exception>> searchVideo(
    SearchQuery searchQuery,
  ) {
    final cleanQuery = searchQuery.query.replaceAll(_controlChars, '').trim();
    if (cleanQuery.isEmpty) {
      final targetPage = searchQuery.pageKey;
      return Future.value(
        Result.success(
          Page<VideoModel>(
            number: targetPage,
            totalPages: targetPage,
            data: const [],
          ),
        ),
      );
    }
    return _network
        .searchVideo(
          cleanQuery,
          page: searchQuery.pageKey,
          order: searchQuery.sortOption?.toQueryParams()['order'],
          duration: _durationParam(searchQuery.filters),
        )
        .then((it) => it.asPagedVideos())
        .toBiliResult();
  }

  /// B 站时长筛选值：1 为 10 分钟以下，2 为 10–30 分钟，3 为 30–60 分钟，
  /// 4 为 60 分钟以上；不限时不传该参数。
  ///
  /// 按稳定 [FilterOption.value] 映射，而不是按枚举运行时类型：过滤器在选中
  /// 后会被重建为中立的 `SingleFilterGroup`，只有 value 是可靠的
  /// （ADR-0001 §4.6）。
  String? _durationParam(List<FilterGroup> filters) {
    for (final filter in filters) {
      if (filter is! SingleFilterGroup ||
          filter.key != VideoDurationFilter.groupKey) {
        continue;
      }
      return _durationParams[filter.selection?.value];
    }
    return null;
  }
}
