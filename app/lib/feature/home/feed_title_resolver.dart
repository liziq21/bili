import 'package:flutter/widgets.dart';

/// 首页 Feed 标签的展示标题来源。
///
/// `FeedRemoteDataSource.title` 由数据层持有，是创建配置时的快照，不跟随
/// locale；标签配置里持久化的 `label` 同理。凡是把标题渲染给用户的地方都要
/// 先经过这里，按 `(sourceId, feedId)` 取当前语言的文案，取不到才回退到数据层
/// 标题（见 #778）。
abstract interface class FeedTitleResolver() {
  String resolve(
    BuildContext context, {
    required String sourceId,
    required String feedId,
    required String fallback,
  });
}

/// 没有注册解析器时的实现：原样使用数据层标题。
const fallbackFeedTitleResolver = _FallbackFeedTitleResolver();

class const _FallbackFeedTitleResolver() implements FeedTitleResolver {
  @override
  String resolve(
    BuildContext context, {
    required String sourceId,
    required String feedId,
    required String fallback,
  }) => fallback;
}
