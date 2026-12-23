part of '../router.dart';

extension BuildContextVideo on BuildContext {
  void navigateToVideo(
    String id, {
    String? source,
    int? pageIndex,
    int? startAtSeconds,
  }) {
    if (source != null && read<MediaSourceCatalog>().find(source) == null) {
      ScaffoldMessenger.of(this).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(this)!.videoSourceUnavailable),
        ),
      );
      return;
    }

    // The route owns the source scope and performs the capability check after
    // creating the selected source. The caller may be outside that scope (for
    // example the media-library branch), so checking a context repository here
    // would incorrectly reject valid historical items.
    VideoRouteData(
      id: id,
      source: source,
      pageIndex: pageIndex,
      startAtSeconds: startAtSeconds,
    ).push(this);
  }

  /// 以队列方式打开本地播放列表：首屏是 [videoIds] 的第一条，队列里带上全部
  /// 条目，起播后可以连续切歌。
  ///
  /// 播放列表条目的 `originalId` 可能不是任何一条视频的有效标识（历史数据、
  /// 源侧已删除），解析失败由视频页逐条跳过并汇报，这里不做预检。
  void navigateToPlaylistQueue({
    required String source,
    required List<String> videoIds,
    int startIndex = 0,
  }) {
    if (videoIds.isEmpty) return;
    if (read<MediaSourceCatalog>().find(source) == null) {
      ScaffoldMessenger.of(this).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(this)!.videoSourceUnavailable),
        ),
      );
      return;
    }
    final start = startIndex.clamp(0, videoIds.length - 1).toInt();
    VideoRouteData(
      id: videoIds[start],
      source: source,
      queueVideoIds: videoIds,
      queueStartIndex: start,
    ).push(this);
  }
}

@TypedGoRoute<VideoRouteData>(path: '${Routes.video}/:id')
@immutable
class const VideoRouteData({
  required final String id,
  final String? source,
  final String? cid,
  final String? commentRootId,
  final String? commentSecondaryId,
  final String? dmProgress,

  /// 1 起算的分 P 序号。来自外部链接（`?p=`）的定位意图：非空时打开该分 P，
  /// 且不套用本地续播位置（那条进度可能属于别的分 P）。
  final int? pageIndex,

  /// 链接指定的起播秒数。非空时从该位置起播，优先于本地续播进度。
  final int? startAtSeconds,

  /// 非空时以队列方式打开：[queueVideoIds] 是完整队列，[id] 必须等于其中
  /// [queueStartIndex] 位置上的条目。
  ///
  /// 队列走查询参数而不是 `extra`：push 之后目的页是路由按 location 重新
  /// 构造的实例，只有写进 location 的字段才能到达页面，而 `extra` 也进不了
  /// 深链与 web 前进后退。
  final List<String>? queueVideoIds,
  final int? queueStartIndex,
}) extends GoRouteData with $VideoRouteData {
  /// 从地址还原队列请求；参数不自洽时返回 null（按单条打开）。
  ///
  /// 队列起播项必须就是路径里的视频：深链可以写成
  /// `/video/A?queue-video-ids=B`，那样播放的是 B，而详情、评论与续播进度
  /// 都来自 A，界面会自相矛盾。
  @visibleForTesting
  static VideoQueueRequest? queueRequestFor(
    List<String>? ids, {
    required int? queueStartIndex,
    required String routeId,
  }) {
    if (ids == null || ids.isEmpty) return null;
    final start = queueStartIndex ?? 0;
    if (start < 0 || start >= ids.length) return null;
    if (ids[start] != routeId) return null;
    return VideoQueueRequest(videoIds: ids, startIndex: start);
  }

  @override
  Widget build(BuildContext context, GoRouterState state) {
    final effectiveSource = _resolveSource(context, explicitSource: source);
    if (effectiveSource == null) {
      return NoMediaSourceScreen(
        message: AppLocalizations.of(context)!.videoSourceUnavailable,
        onGoHome: goHomeCallback(context),
      );
    }

    final queue = queueRequestFor(
      queueVideoIds,
      queueStartIndex: queueStartIndex,
      routeId: id,
    );

    return ServiceSourceProviders(
      key: ValueKey('video:${effectiveSource.id}'),
      source: effectiveSource.id,
      child: Builder(
        builder: (context) {
          if (context.read<VideoDetailRepository?>() == null) {
            return NoMediaSourceScreen(
              message: AppLocalizations.of(context)!
                  .videoDetailSourceUnsupported,
              onGoHome: goHomeCallback(context),
            );
          }
          return VideoScreen(
            // 同一路径只换定位参数时 go_router 复用同一个 page（pageKey 只看
            // 匹配路径），状态会留在上一集。key 让新的定位意图重建播放会话。
            key: ValueKey('video:$id:$pageIndex:$startAtSeconds'),
            videoId: id,
            pageIndex: pageIndex,
            startAtSeconds: startAtSeconds,
            queue: queue,
            onBackClick: () => popOrGo(context, Routes.home),
            // 选择器属于媒体库 Feature：在这里组装，视频页只接收回调。
            onAddToPlaylist: showLocalPlaylistPicker,
          );
        },
      ),
    );
  }
}
