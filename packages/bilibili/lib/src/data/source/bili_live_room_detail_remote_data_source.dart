import 'package:bpi/bpi.dart';
import 'package:data/data.dart';
import 'package:model/model.dart';

import '../../bili_utils.dart';
import 'bili_remote_data_source.dart';

/// B站直播间详情数据源。
///
/// 把 B 站的直播间详情 DTO（`NetworkLiveRoomDetail`）收敛为中立的
/// [LiveRoomDetail]，app 层不感知 roomInfo/anchorInfo/watchedShow 结构。
/// 直播流地址是独立的 [BiliLiveRoomStreamRemoteDataSource]。
final class BiliLiveRoomDetailRemoteDataSource({
  required final NetworkLiveDataSource network,
}) extends LiveRoomDetailRemoteDataSource with BiliRemoteDataSource {
  @override
  Future<Result<LiveRoomDetail, Exception>> getLiveRoomDetail(
    int roomId,
  ) async {
    try {
      if (roomId <= 0) {
        return Result.error(Exception('Live room ID must be positive'));
      }
      final detail = await network.getLiveRoomDetail(roomId: roomId);
      final roomInfo = detail.roomInfo;
      if (roomInfo == null) {
        return Result.error(Exception('直播间 $roomId 未返回房间信息'));
      }
      final anchorName = detail.anchorInfo?.baseInfo?.uname ?? '未知主播';
      final online = detail.watchedShow?.num ?? roomInfo.online ?? 0;
      final isLive = roomInfo.liveStatus == 1;
      return Result.success(
        LiveRoomDetail(
          roomId: roomId,
          title: roomInfo.title ?? '未知标题',
          anchorName: anchorName,
          online: online,
          coverUrl: normalizeBiliUrl(roomInfo.cover),
          isLive: isLive,
          areaName: roomInfo.parentAreaName ?? roomInfo.areaName,
        ),
      );
    } catch (e) {
      return Result.error(e is Exception ? e : Exception(e.toString()));
    }
  }
}
