import 'package:data/data.dart';
import 'package:model/model.dart';

/// Application boundary for the optional danmaku capability.
abstract interface class DanmakuRepository() {
  /// 加载指定视频的弹幕。
  ///
  /// [pageIndex] 为 1 起算的分 P 序号，null 表示默认（第一）分 P；分 P 到
  /// 源内标识（如 cid）的映射由来源完成。越界由来源返回错误，不静默退回
  /// 第一分 P 的弹幕。
  Future<Result<List<DanmakuComment>, Exception>> getDanmaku(
    String videoId, {
    int? pageIndex,
  });

  /// 订阅指定直播间的实时弹幕流。
  ///
  /// 取消订阅即断开 WebSocket 连接。
  Stream<DanmakuComment> liveDanmaku(int roomId);
}

final class AppDanmakuRepository(
  final DanmakuRemoteDataSource? _remoteDataSource,
  final LiveDanmakuRemoteDataSource? _liveDanmakuDataSource,
) implements DanmakuRepository {
  @override
  Future<Result<List<DanmakuComment>, Exception>> getDanmaku(
    String videoId, {
    int? pageIndex,
  }) {
    final remote = _remoteDataSource;
    if (remote == null) {
      return Future.value(
        Result.error(Exception('Current source does not support danmaku')),
      );
    }
    return remote.getDanmaku(videoId, pageIndex: pageIndex);
  }

  @override
  Stream<DanmakuComment> liveDanmaku(int roomId) {
    final live = _liveDanmakuDataSource;
    if (live == null) {
      // 空流会让调用方以为订阅成功但永远没有弹幕；明确报不支持。
      return Stream.error(
        UnsupportedError('Current source does not support live danmaku'),
      );
    }
    return live.liveDanmaku(roomId);
  }
}
