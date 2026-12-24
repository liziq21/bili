/// 搜索分页链已不可达：来源没有为这一页保留续页令牌。
///
/// 中立契约：续页令牌按「查询身份 + 页码」归属来源实例，链一旦被替换（换了
/// 排序或筛选、首屏刷新、另一个实例接手续页）就再也取不回。这是永久状态，
/// 用同一个页码重试不会成功，界面不应再提供重试入口；消费方可以结束该链，
/// 或重新查询首屏以重建分页链。
class const SearchPageChainBrokenFailure(final String message)
    implements Exception {
  @override
  String toString() => 'SearchPageChainBrokenFailure: $message';
}
