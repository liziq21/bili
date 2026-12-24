import 'dart:async';

import 'package:data/data.dart';
import 'package:model/model.dart';
import 'package:ypi/ypi.dart';

import '../../youtube_utils.dart';
import 'youtube_remote_data_source.dart';

/// YouTube 频道投稿桥接：InnerTube `browse` 端点（视频 tab）→ 分页视频列表。
///
/// `browse` 只认 continuation token，不认页码；本类按 `channelId:page` 记住
/// 上一页返回的令牌。频道视频 tab 的条目以 `lockupViewModel` 返回。
final class YouTubeUserVideosRemoteDataSource(
  final YoutubeService _youtubeService,
) extends UserVideosRemoteDataSource with YouTubeRemoteDataSource {
  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');

  /// InnerTube 频道「视频」tab 的固定 params。不传时 browse 返回频道首页，
  /// 其条目混有 shelf、shorts 与推荐内容，不是按时间排列的投稿列表。
  static const String _videosTabParams = 'EgZ2aWRlb3PyBgQKAjoA';

  /// 令牌按 `(channelId, page)` 归属：第 `page` 页返回的令牌用于第 `page + 1` 页。
  final Map<({String channelId, int page}), String> _continuationTokens = {};

  /// 每个频道当前分页链的序号：首屏刷新时推进，旧响应回来时序号已变就不能
  /// 再写回令牌，否则会把已作废的链重新接到新链上。
  final Map<String, int> _chainEpochs = {};

  @override
  Future<Result<Page<VideoModel>, Exception>> fetchUserVideos({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  }) async {
    final sanitizedChannelId = channelId.replaceAll(_controlChars, '').trim();
    if (sanitizedChannelId.isEmpty) {
      return Result.error(Exception('channelId cannot be empty'));
    }
    if (page < 1 || pageSize < 1) {
      return Result.error(Exception('page and pageSize must be positive'));
    }

    try {
      final int requestEpoch;
      final String? continuation;
      if (page > 1) {
        requestEpoch = _chainEpochs[sanitizedChannelId] ?? 0;
        continuation =
            _continuationTokens[(
              channelId: sanitizedChannelId,
              page: page - 1,
            )];
        if (continuation == null || continuation.isEmpty) {
          // 续页令牌已被刷新或另一个实例替换，省略令牌请求会重新取首屏。
          return Result.error(
            PaginationChainBrokenFailure(
              resource: 'youtube.channel-videos',
              page: page,
            ),
          );
        }
      } else {
        // 新首屏替换该频道的旧链：先推进序号并清掉旧令牌，再发网络请求。
        requestEpoch = (_chainEpochs[sanitizedChannelId] ?? 0) + 1;
        _chainEpochs[sanitizedChannelId] = requestEpoch;
        _continuationTokens.removeWhere(
          (key, _) => key.channelId == sanitizedChannelId,
        );
        continuation = null;
      }

      final response = await _youtubeService.browseChannel(
        browseId: continuation == null ? sanitizedChannelId : null,
        continuation: continuation,
        params: continuation == null ? _videosTabParams : null,
      );

      final nextToken = response.continuationToken;
      if ((_chainEpochs[sanitizedChannelId] ?? 0) != requestEpoch) {
        // 本请求在途期间该频道的首屏刷新替换了分页链：这一页的结果既不属于
        // 新链，也不是「最后一页」。
        return Result.error(
          PaginationChainBrokenFailure(
            resource: 'youtube.channel-videos',
            page: page,
          ),
        );
      }
      // 这一页替换同一频道的这一页及其之后的令牌，旧链不再可达。
      _continuationTokens.removeWhere(
        (key, _) => key.channelId == sanitizedChannelId && key.page >= page,
      );
      if (nextToken != null && nextToken.isNotEmpty) {
        _continuationTokens[(channelId: sanitizedChannelId, page: page)] =
            nextToken;
      }

      final channelName =
          response.header?.title ?? response.channelMetadata?.title;
      final responseChannelId = response.channelMetadata?.channelId;
      final videos = response.items
          .where((item) => _isPlayableVideoId(item.contentId))
          .map(
            (item) => _toVideoModel(
              item,
              channelName: channelName,
              channelId: responseChannelId,
            ),
          )
          .toList(growable: false);

      return Result.success(
        Page<VideoModel>(
          number: page,
          totalPages: nextToken != null && nextToken.isNotEmpty
              ? page + 1
              : page,
          data: videos,
        ),
      );
    } catch (error) {
      return Result.error(
        error is Exception ? error : Exception(error.toString()),
      );
    }
  }

  /// `PXC_` 前缀是播放器状态使用的内部 ID，不是 watch 页可用的视频 ID。
  bool _isPlayableVideoId(String contentId) =>
      contentId.isNotEmpty && !contentId.startsWith('PXC_');

  VideoModel _toVideoModel(
    NetworkYouTubeLockupItem item, {
    String? channelName,
    String? channelId,
  }) {
    final thumbnail = item.thumbnail;
    return VideoModel(
      id: item.contentId,
      title: item.title ?? '',
      url: buildYoutubeWatchUrl(item.contentId),
      thumbnailUrl: normalizeYoutubeUrl(
        thumbnail == null || thumbnail.thumbnails.isEmpty
            ? null
            : thumbnail.thumbnails.last.url,
      ),
      viewCount: _viewCountOf(item.metadataRows),
      uploadDate: _uploadDateOf(item.metadataRows),
      creatorProfileName: channelName,
      creatorProfileId: channelId,
    );
  }

  int? _viewCountOf(List<String> metadataRows) {
    for (final row in metadataRows) {
      final lower = row.toLowerCase();
      if (lower.contains('观看') || lower.contains('view')) {
        return parseYoutubeCount(row);
      }
    }
    return null;
  }

  DateTime? _uploadDateOf(List<String> metadataRows) {
    for (final row in metadataRows) {
      if (row.contains('前') || row.toLowerCase().contains('ago')) {
        return parseYoutubeRelativeDate(row);
      }
    }
    return null;
  }
}
