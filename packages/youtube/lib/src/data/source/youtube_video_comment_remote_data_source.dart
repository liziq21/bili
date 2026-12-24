import 'dart:async';

import 'package:data/data.dart';
import 'package:model/model.dart';
import 'package:ypi/ypi.dart';

import '../../youtube_utils.dart';
import 'youtube_remote_data_source.dart';

/// YouTube 视频评论桥接：Watch Next 取评论续页令牌，再用 `next` 端点翻页。
///
/// InnerTube 的评论列表没有页码，只有 continuation token。能力接口按页码
/// 调用，因此本类按 `videoId:page` 记住上一页返回的令牌；第一页的令牌来自
/// Watch Next 的评论区段落。
///
/// 二级回复暂不实现：回复续页与评论列表的响应形态不同，仓库内没有对应的
/// 真实 fixture，按 `packages/AGENTS.md` 的 endpoint 规则不实现未验证的路径。
final class YouTubeVideoCommentRemoteDataSource(
  final YoutubeService _youtubeService,
) extends VideoCommentRemoteDataSource with YouTubeRemoteDataSource {
  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');

  /// 令牌按 `(videoId, page)` 归属：第 `page` 页返回的令牌用于第 `page + 1` 页。
  final Map<({String videoId, int page}), String> _continuationTokens = {};

  /// 每个视频当前分页链的序号：首屏刷新时推进，旧响应回来时序号已变就不能
  /// 再写回令牌，否则会把已作废的链重新接到新链上。
  final Map<String, int> _chainEpochs = {};

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async {
    try {
      final sanitizedVideoId = videoId.replaceAll(_controlChars, '').trim();
      if (sanitizedVideoId.isEmpty) {
        return Result.error(Exception('Video ID cannot be empty'));
      }
      if (page < 1) {
        // 非法页码是输入错误：不能落进首屏分支去清掉一条有效的分页链。
        return Result.error(Exception('page must be positive'));
      }

      final String? token;
      final int requestEpoch;
      if (page <= 1) {
        // 新首屏替换该视频的旧链：先推进序号并清掉旧令牌，再发网络请求。
        requestEpoch = (_chainEpochs[sanitizedVideoId] ?? 0) + 1;
        _chainEpochs[sanitizedVideoId] = requestEpoch;
        _continuationTokens.removeWhere(
          (key, _) => key.videoId == sanitizedVideoId,
        );
        final watchNext = await _youtubeService.getWatchNext(
          videoId: sanitizedVideoId,
        );
        token = watchNext.commentsContinuationToken;
      } else {
        requestEpoch = _chainEpochs[sanitizedVideoId] ?? 0;
        token =
            _continuationTokens[(videoId: sanitizedVideoId, page: page - 1)];
        if (token == null || token.isEmpty) {
          // 续页令牌已被刷新或另一个实例替换，省略令牌请求会重新取首屏。
          return Result.error(
            PaginationChainBrokenFailure(
              resource: 'youtube.video-comments',
              page: page,
            ),
          );
        }
      }

      if (token == null || token.isEmpty) {
        if ((_chainEpochs[sanitizedVideoId] ?? 0) != requestEpoch) {
          // 首屏响应在途期间已被新的首屏请求取代：结论同样已作废。
          return Result.error(
            PaginationChainBrokenFailure(
              resource: 'youtube.video-comments',
              page: page,
            ),
          );
        }
        // 首屏没有评论 continuation：评论区关闭或没有评论，保持既有业务语义。
        return Result.success(
          Page<VideoComment>(number: page, totalPages: page, data: const []),
        );
      }

      final response = await _youtubeService.getComments(token);
      final nextToken = response.continuationToken;
      if ((_chainEpochs[sanitizedVideoId] ?? 0) != requestEpoch) {
        // 本请求在途期间该视频的首屏刷新替换了分页链：这一页的结果既不属于
        // 新链，也不是「最后一页」。
        return Result.error(
          PaginationChainBrokenFailure(
            resource: 'youtube.video-comments',
            page: page,
          ),
        );
      }
      // 这一页替换同一视频的这一页及其之后的令牌，旧链不再可达。
      _continuationTokens.removeWhere(
        (key, _) => key.videoId == sanitizedVideoId && key.page >= page,
      );
      if (nextToken != null && nextToken.isNotEmpty) {
        _continuationTokens[(videoId: sanitizedVideoId, page: page)] =
            nextToken;
      }

      return Result.success(
        Page<VideoComment>(
          number: page,
          totalPages: nextToken != null && nextToken.isNotEmpty
              ? page + 1
              : page,
          data: response.items.map(_toVideoComment).toList(growable: false),
        ),
      );
    } catch (error) {
      return Result.error(
        error is Exception ? error : Exception(error.toString()),
      );
    }
  }

  VideoComment _toVideoComment(NetworkYouTubeCommentThread thread) {
    final avatar = thread.author?.avatar;
    return VideoComment(
      id: thread.commentId,
      authorName: thread.author?.displayName ?? '',
      authorAvatar: normalizeYoutubeUrl(
        avatar == null || avatar.thumbnails.isEmpty
            ? null
            : avatar.thumbnails.last.url,
      ),
      content: thread.text ?? '',
      likeCount: parseYoutubeCount(thread.likeCountText) ?? 0,
      createdAt: parseYoutubeRelativeDate(thread.publishedTimeText),
      replyCount: thread.replyCount ?? 0,
    );
  }
}
