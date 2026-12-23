/// 分页消费会话的请求世代。
///
/// 每次「重新查询 / 刷新首屏」开启新世代；在途请求带着发起时的世代号回来，
/// 只有仍是当前世代才允许写状态。旧世代的结果无论成功还是失败都要丢弃，
/// 否则晚到的响应会把旧查询的数据写到新条件下面（#1266、#1267）。
final class RequestGeneration([var int _current = 0]) {
  /// 当前世代号，0 表示还没有发起过请求。
  int get current => _current;

  /// 开启新世代并返回它的编号。
  int begin() => ++_current;

  /// [generation] 是否仍是当前世代。
  bool isCurrent(int generation) => generation == _current;
}

/// 来源分页契约：`Page.totalPages` 是「已知可达页上界」，不是保证存在的总页数。
///
/// 来源按自己的 `noMore` / 续页令牌决定这个上界，消费方不得把它当成精确
/// 总数展示，也不得以「没有下一页」为由重新请求首屏。
bool hasNextSourcePage({required int pageKey, required int totalPages}) =>
    pageKey >= 1 && pageKey < totalPages;
