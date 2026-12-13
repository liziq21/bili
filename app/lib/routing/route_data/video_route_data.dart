part of '../router.dart';

extension BuildContextVideo on BuildContext {
  void navigateToVideo(String id, {String? source}) {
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
    VideoRouteData(id: id, source: source).push(this);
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
    push(
      VideoRouteData(id: videoIds[start], source: source).location,
      extra: VideoQueueRequest(videoIds: videoIds, startIndex: start),
    );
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
}) extends GoRouteData with $VideoRouteData {
  /// 播放队列只随本次 push 的 `extra` 传入，不进 URL。
  ///
  /// 写进 URL 会让刷新把整队重新解流一遍：几十条的播放列表就是几十次取流
  /// 请求。代价是刷新或直接打开链接只播当前这一条，队列从 `navigateToPlaylistQueue`
  /// 重新进入。条目解析失败由视频页逐条跳过并汇报。
  @visibleForTesting
  static VideoQueueRequest? queueOf(GoRouterState state) =>
      switch (state.extra) {
        final VideoQueueRequest request => request,
        _ => null,
      };

  @override
  Widget build(BuildContext context, GoRouterState state) {
    final effectiveSource = _resolveSource(context, explicitSource: source);
    if (effectiveSource == null) {
      return NoMediaSourceScreen(
        message: AppLocalizations.of(context)!.videoSourceUnavailable,
      );
    }

    final queue = queueOf(state);

    return ServiceSourceProviders(
      key: ValueKey('video:${effectiveSource.id}'),
      source: effectiveSource.id,
      child: Builder(
        builder: (context) {
          if (context.read<VideoDetailRepository?>() == null) {
            return NoMediaSourceScreen(
              message: AppLocalizations.of(context)!
                  .videoDetailSourceUnsupported,
            );
          }
          return VideoScreen(
            videoId: id,
            queue: queue,
            onBackClick: () => context.pop(),
          );
        },
      ),
    );
  }
}
