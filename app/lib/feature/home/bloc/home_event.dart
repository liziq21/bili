part of 'home_bloc.dart';

sealed class HomeEvent();

class ServiceSourceChanged(final String sourceId) extends HomeEvent;

/// 拉取当前数据源的全部 Feed 首页数据
///
/// [retry] 是用户点区块里的重试：即使已经切走也只重试点击时的那个 Feed，
/// 并允许重新拉它失败的首页。既没有 [retry] 也没有 [refresh] 的事件只补从未
/// 加载过的区块。
class FeedsRequested({final bool refresh = false, final HomeFilter? retry})
    extends HomeEvent;

/// 首页 tab 配置（可见性 / 顺序 / 主 tab）在设置页被改写
class HomeConfigChanged() extends HomeEvent;

/// 切换主页筛选项
class FilterSelected(final String filterId) extends HomeEvent;

/// 为指定 Feed 追加下一页
class FeedNextPageRequested(final String feedId) extends HomeEvent;

/// 本地内容过滤规则从设置存储加载或更新
class ContentFilterRulesChanged(final ContentFilterRules rules)
    extends HomeEvent;
