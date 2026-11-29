import 'dart:async';

import 'package:data/data.dart';
import 'package:model/model.dart';

/// 视频评论 Repository 接口
///
/// 提供视频评论列表的分页获取功能。
abstract interface class VideoCommentRepository() {
  /// 当前来源是否声明了二级回复能力。
  ///
  /// 为 false 时界面不提供「查看回复」入口：请求只会命中「不支持」分支，
  /// 把确定性缺失显示成「暂时失败 + Retry」，重试永远不会成功。
  bool get supportsReplies;

  /// 分页获取指定视频的评论列表
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  });

  /// 分页获取指定评论的二级回复列表。
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  });
}

/// [VideoCommentRepository] 的默认应用实现
///
/// 依赖可选的 [VideoCommentRemoteDataSource] 能力接口。
/// 当当前数据源未实现评论功能时，安全返回错误结果。
class AppVideoCommentRepository([
  final VideoCommentRemoteDataSource? _remoteDataSource,
  final VideoCommentRepliesRemoteDataSource? _repliesDataSource,
]) implements VideoCommentRepository {
  @override
  bool get supportsReplies => _repliesDataSource != null;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async {
    if (_remoteDataSource != null) {
      return _remoteDataSource.getVideoComments(
        videoId,
        page: page,
        pageSize: pageSize,
      );
    }
    return Result.error(Exception('Current source does not support comments'));
  }

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async {
    if (_repliesDataSource != null) {
      return _repliesDataSource.getVideoCommentReplies(
        videoId,
        rootCommentId,
        page: page,
        pageSize: pageSize,
      );
    }
    return Result.error(
      Exception('Current source does not support comment replies'),
    );
  }
}
