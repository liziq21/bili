part of '../router.dart';

/// Feed 条目详情页的路由。
///
/// 参数走查询串而不是 `extra`：push 之后目的页是路由按 location 重新构造的
/// 实例，只有写进 location 的字段才能到达页面，深链与前进后退也才成立。
@TypedGoRoute<FeedEntryDetailRouteData>(path: Routes.feedEntryDetail)
@immutable
class const FeedEntryDetailRouteData({
  required final String source,
  required final String channel,
  required final String entry,
}) extends GoRouteData with $FeedEntryDetailRouteData {
  @override
  Widget build(BuildContext context, GoRouterState state) {
    return BlocProvider<FeedEntryDetailCubit>(
      create: (context) => FeedEntryDetailCubit(
        feedDao: context.read(),
        library: context.read<LocalLibraryRepository>(),
        sourceId: source,
        channelId: channel,
        entryId: entry,
      ),
      child: FeedEntryDetailScreen(
        // 深链冷启动时这个页面就是栈底，`pop` 无处可退，改回 Feed 分支。
        onBackClick: () =>
            context.canPop() ? context.pop() : context.go(Routes.feed),
        // 视频条目从深链直接进来时仍走现有播放流程；条目自带来源，不能用
        // 全局选中的来源。
        onOpenVideo: (entry) =>
            context.navigateToVideo(entry.entryId, source: entry.sourceId),
      ),
    );
  }
}
