import 'dart:async';

import 'package:data/data.dart';
import 'package:model/model.dart';

/// 视频详情 Repository 接口
///
/// 只读能力：视频详情与播放地址。点赞、平台侧收藏与关注属于对平台的写操作，
/// 不在产品范围内（见 `docs/product-boundary.md` §3），因此这里不提供写方法。
/// 本地收藏/书签由 `LocalLibraryRepository` 承担，与平台收藏不是同一件事。
abstract interface class VideoDetailRepository() {
  /// 获取指定 ID 视频的详细信息
  ///
  /// [pageIndex] 为 1 起算的分 P 序号，null 表示默认（第一）分 P。它只决定
  /// 分 P 专属的附属数据（章节）取哪一集；序号到源内标识的映射由来源完成。
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  });

  /// 解析指定视频的可播放地址
  ///
  /// [preferHeight] 为期望的画面高度，源按自身可用清晰度就近选取；为
  /// null 时由源取默认档。播放地址带签名时效，调用方取到即播。
  ///
  /// [pageIndex] 为 1 起算的分 P 序号，null 表示取默认（第一）分 P。
  /// 序号到源内播放标识（如 cid）的映射属于来源视频详情数据，由源完成。
  Future<Result<MediaStream, Exception>> getMediaStream(
    String id, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  });
}

/// [VideoDetailRepository] 的默认应用实现
///
/// 依赖可选的 [VideoDetailRemoteDataSource] 与 [MediaStreamRemoteDataSource]
/// 能力接口。当当前数据源未实现该能力时返回错误：假成功比失败更糟，调用方
/// 会据此显示一个从未被持久化的状态。
class AppVideoDetailRepository([
  final VideoDetailRemoteDataSource? _remoteDataSource,
  final MediaStreamRemoteDataSource? _mediaStreamDataSource,
]) implements VideoDetailRepository {
  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  }) async {
    if (_remoteDataSource != null) {
      return _remoteDataSource.getVideoDetail(id, pageIndex: pageIndex);
    }
    return Result.error(
      Exception('Current source does not support video details'),
    );
  }

  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String id, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) async {
    if (_mediaStreamDataSource != null) {
      return _mediaStreamDataSource.getMediaStream(
        id,
        preferHeight: preferHeight,
        preferStreamId: preferStreamId,
        pageIndex: pageIndex,
      );
    }
    return Result.error(
      Exception('Current source does not support playback URLs'),
    );
  }
}
