import 'package:data/data.dart';

/// Bilibili article search sort orders.
///
/// [value] (the enum name) is the stable identifier and the `order` request
/// value. [label] is display-safe fallback copy only; the localized text comes
/// from the Bilibili ARB.
enum ArticleSearchSort(@override final String label) implements SortOption {
  totalrank('综合排序'),
  attention('最多关注'),
  click('最多点击'),
  dm('最多弹幕'),
  pubdate('最新发布'),
  scores('最多评论'),
  stow('最多收藏');

  @override
  String get value => name;

  @override
  Map<String, String> toQueryParams() => {'order': name};
}

enum PhotoOrVideoSearchSort(@override final String label)
    implements SortOption {
  totalrank('综合'),
  click('最多播放'),
  dm('最多弹幕'),
  pubdate('最新发布'),
  scores('最多评论'),
  stow('最多收藏');

  @override
  String get value => name;

  @override
  Map<String, String> toQueryParams() => {'order': name};
}

/// Bilibili live-room search sort orders.
///
/// [value] is the stable identifier; the `order` request value is mapped
/// separately. [label] is display-safe fallback copy only.
enum LiveRoomSearchSort(@override final String label) implements SortOption {
  online('人气排序'),
  liveTime('开播时间');

  @override
  String get value => name;

  @override
  Map<String, String> toQueryParams() => {
    'order': switch (this) {
      liveTime => 'live_time',
      _ => name,
    },
  };
}

/// Bilibili user search sort orders.
///
/// [value] is the stable identifier. [label] is display-safe fallback copy
/// only.
enum UserSearchSort(
  @override final String label,
  final UserSearchOrder? order,
  final OrderSort? orderSort,
) implements SortOption {
  defaultSort('默认排序', null, null),
  fonsDescending('粉丝数从高到低', UserSearchOrder.fons, OrderSort.descending),
  fonsAscending('粉丝数从低到高', UserSearchOrder.fons, OrderSort.ascending),
  levelDescending('等级从高到低', UserSearchOrder.level, OrderSort.descending),
  levelAscending('等级从低到高', UserSearchOrder.level, OrderSort.ascending);

  @override
  String get value => name;

  @override
  Map<String, String> toQueryParams() => {
    ...?order?.toQueryParams(),
    ...?orderSort?.toQueryParams(),
  };
}

enum UserSearchOrder() {
  defaultOrder,
  fons,
  level;

  Map<String, String> toQueryParams() => {
    'order': switch (this) {
      defaultOrder => '0',
      _ => name,
    },
  };
}

enum OrderSort() {
  descending,
  ascending;

  Map<String, String> toQueryParams() => {'order_sort': '$index'};
}
