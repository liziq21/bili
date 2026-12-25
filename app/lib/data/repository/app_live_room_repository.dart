import 'package:data/data.dart';
import 'package:model/model.dart';

/// 直播间详情与直播流地址的应用层仓库。
///
/// 详情是一般能力、流地址是可选子能力：只提供房间详情的来源仍能正常显示
/// 页面，只有播放地址请求返回明确失败。直接透传中立能力接口的 [Result]，
/// 不做额外包装——错误语义已在 bpi 适配层收敛，这里没有新信息可加。
class const AppLiveRoomRepository(
  final LiveRoomDetailRemoteDataSource _detailDataSource,
  final LiveRoomStreamRemoteDataSource? _streamDataSource,
) {
  Future<Result<LiveRoomDetail, Exception>> getLiveRoomDetail(int roomId) =>
      _detailDataSource.getLiveRoomDetail(roomId);

  Future<Result<MediaStream, Exception>> getLiveRoomStream(
    int roomId, {
    int? preferQn,
  }) {
    final stream = _streamDataSource;
    if (stream == null) {
      return Future.value(
        Result.error(
          Exception('Current source does not support live stream URLs'),
        ),
      );
    }
    return stream.getLiveRoomStream(roomId, preferQn: preferQn);
  }
}
