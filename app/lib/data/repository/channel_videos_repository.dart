import 'package:data/data.dart';
import 'package:model/model.dart';

/// 频道页投稿视频分页能力。
///
/// 与订阅 Feed 的增量落库不同，频道页按用户当前查看的频道直接翻页，
/// 不产生本地持久化副作用。
abstract interface class ChannelVideosRepository() {
  Future<Result<Page<VideoModel>, Exception>> fetchVideos({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  });
}

final class AppChannelVideosRepository(
  final UserVideosRemoteDataSource _remote, {
  final Duration rateLimitRetryDelay = const Duration(seconds: 1),
}) implements ChannelVideosRepository {
  @override
  Future<Result<Page<VideoModel>, Exception>> fetchVideos({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  }) async {
    final result = await _remote.fetchUserVideos(
      channelId: channelId,
      page: page,
      pageSize: pageSize,
    );
    // 412 / -352 是概率性风控拒绝，实测退避约 1 秒后重发一次通常能过；首屏与
    // 分页都经过这里，因此共用同一条策略，仍失败才把错误交给界面进入冷却。
    if (result case Error(:final error) when error is RateLimitedFailure) {
      await Future<void>.delayed(rateLimitRetryDelay);
      return _remote.fetchUserVideos(
        channelId: channelId,
        page: page,
        pageSize: pageSize,
      );
    }
    return result;
  }
}
