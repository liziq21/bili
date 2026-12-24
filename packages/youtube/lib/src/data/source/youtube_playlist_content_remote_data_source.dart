import 'dart:async';

import 'package:data/data.dart';
import 'package:model/model.dart';
import 'package:ypi/ypi.dart';

import '../../youtube_utils.dart';
import 'youtube_remote_data_source.dart';

/// YouTube 远端播放列表桥接：InnerTube `browse` 端点（`browseId=VL<id>`）。
///
/// `browse` 只认 continuation token，不认页码；本类按 `playlistId:page`
/// 记住上一页返回的令牌。列表信息头只在首屏返回，后续页仍从响应里读取，
/// 取不到时退回请求参数中的列表标识。
final class YouTubePlaylistContentRemoteDataSource(
  final YoutubeService _youtubeService,
) extends PlaylistContentRemoteDataSource with YouTubeRemoteDataSource {
  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');

  /// 令牌按 `(playlistId, page)` 归属：第 `page` 页返回的令牌用于第 `page + 1` 页。
  final Map<({String playlistId, int page}), String> _continuationTokens = {};

  /// 每个播放列表当前分页链的序号：首屏刷新时推进，旧响应回来时序号已变就
  /// 不能再写回令牌，否则会把已作废的链重新接到新链上。
  final Map<String, int> _chainEpochs = {};

  @override
  Future<Result<Page<PlaylistDetail>, Exception>> fetchPlaylistContent({
    required String playlistId,
    int page = 1,
    int pageSize = 30,
  }) async {
    final sanitizedPlaylistId = playlistId.replaceAll(_controlChars, '').trim();
    if (sanitizedPlaylistId.isEmpty) {
      return Result.error(Exception('playlistId cannot be empty'));
    }
    if (page < 1 || pageSize < 1) {
      return Result.error(Exception('page and pageSize must be positive'));
    }

    try {
      final int requestEpoch;
      final String? continuation;
      if (page > 1) {
        requestEpoch = _chainEpochs[sanitizedPlaylistId] ?? 0;
        continuation =
            _continuationTokens[(
              playlistId: sanitizedPlaylistId,
              page: page - 1,
            )];
        if (continuation == null || continuation.isEmpty) {
          // 续页令牌已被刷新或另一个实例替换，省略令牌请求会重新取首屏。
          return Result.error(
            PaginationChainBrokenFailure(
              resource: 'youtube.playlist-content',
              page: page,
            ),
          );
        }
      } else {
        // 新首屏替换该列表的旧链：先推进序号并清掉旧令牌，再发网络请求。
        requestEpoch = (_chainEpochs[sanitizedPlaylistId] ?? 0) + 1;
        _chainEpochs[sanitizedPlaylistId] = requestEpoch;
        _continuationTokens.removeWhere(
          (key, _) => key.playlistId == sanitizedPlaylistId,
        );
        continuation = null;
      }

      final response = await _youtubeService.browsePlaylist(
        playlistId: continuation == null ? sanitizedPlaylistId : null,
        continuation: continuation,
      );

      final nextToken = response.continuationToken;
      if ((_chainEpochs[sanitizedPlaylistId] ?? 0) != requestEpoch) {
        // 本请求在途期间该播放列表的首屏刷新替换了分页链：这一页的结果既
        // 不属于新链，也不是「最后一页」。
        return Result.error(
          PaginationChainBrokenFailure(
            resource: 'youtube.playlist-content',
            page: page,
          ),
        );
      }
      // 这一页替换同一列表的这一页及其之后的令牌，旧链不再可达。
      _continuationTokens.removeWhere(
        (key, _) => key.playlistId == sanitizedPlaylistId && key.page >= page,
      );
      if (nextToken != null && nextToken.isNotEmpty) {
        _continuationTokens[(playlistId: sanitizedPlaylistId, page: page)] =
            nextToken;
      }

      final header = response.header;
      final owner = header?.owner;
      final thumbnail = header?.thumbnail;
      final detail = PlaylistDetail(
        id: header?.playlistId ?? sanitizedPlaylistId,
        title: header?.title ?? '',
        description: header?.description,
        coverUrl: normalizeYoutubeUrl(
          thumbnail == null || thumbnail.thumbnails.isEmpty
              ? null
              : thumbnail.thumbnails.last.url,
        ),
        creatorName: owner?.text.value,
        creatorId: owner?.browseId,
        totalCount: parseYoutubeCount(header?.videoCountText),
        items: response.items
            .map(
              (item) => _toVideoModel(
                item,
                channelName: owner?.text.value,
                channelId: owner?.browseId,
              ),
            )
            .toList(growable: false),
      );

      return Result.success(
        Page<PlaylistDetail>(
          number: page,
          totalPages: nextToken != null && nextToken.isNotEmpty
              ? page + 1
              : page,
          data: [detail],
        ),
      );
    } catch (error) {
      return Result.error(
        error is Exception ? error : Exception(error.toString()),
      );
    }
  }

  VideoModel _toVideoModel(
    NetworkYouTubePlaylistVideoItem item, {
    String? channelName,
    String? channelId,
  }) {
    final thumbnail = item.thumbnail;
    return VideoModel(
      id: item.videoId,
      title: item.title ?? '',
      url: buildYoutubeWatchUrl(item.videoId),
      thumbnailUrl: normalizeYoutubeUrl(
        thumbnail == null || thumbnail.thumbnails.isEmpty
            ? null
            : thumbnail.thumbnails.last.url,
      ),
      viewCount: _viewCountOf(item.metadataRows),
      uploadDate: _uploadDateOf(item.metadataRows),
      duration: parseYoutubeDuration(item.lengthText),
      creatorProfileName: item.author?.text.value ?? channelName,
      creatorProfileId: item.author?.browseId ?? channelId,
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
