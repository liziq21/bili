/// 分页链已不可达：来源没有为这一页保留续页令牌。
///
/// 中立契约：基于续页令牌的分页来源按「资源身份 + 页码」保存令牌，链一旦被
/// 替换（换了查询/排序、首屏刷新、另一个实例接手续页）就再也取不回。这是永久
/// 状态，用同一个页码重试不会成功，界面不应再提供重试入口；消费方应当保留已
/// 加载的数据、结束该链，只有重新请求首屏才能建立新链。
///
/// [resource] 是资源类别的稳定标识（如 `youtube.video-search`），[page] 是请求
/// 的页码；两者用于诊断日志，不得放入搜索词、续页令牌或鉴权信息。
class const PaginationChainBrokenFailure({
  required final String resource,
  required final int page,
}) implements Exception {
  @override
  String toString() => 'PaginationChainBrokenFailure($resource, page: $page)';
}
