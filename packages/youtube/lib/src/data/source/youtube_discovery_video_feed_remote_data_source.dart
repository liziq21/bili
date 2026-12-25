import 'dart:async';

import 'package:data/data.dart';
import 'package:model/model.dart';
import 'package:ypi/ypi.dart';

import '../../youtube_utils.dart';
import 'youtube_remote_data_source.dart';

/// 一页发现页数据：可播放的视频，加上续页令牌（没有下一页时为 null）。
typedef YouTubeDiscoveryPage = ({
  List<NetworkYouTubeVideoRenderer> videos,
  String? continuationToken,
});

/// YouTube 发现页 Feed 的公共骨架。
///
/// 这些 `browse` 端点只认 continuation token，不认页码；本 mixin 按页码记住
/// 上一页返回的令牌，子类只需提供端点自己的取页函数。
mixin _YouTubeDiscoveryFeed on VideoFeedRemoteDataSource {
  /// 拉取一页；[continuation] 为 null 时请求首屏。
  Future<YouTubeDiscoveryPage> _fetchPage({String? continuation});

  /// 每页的续页令牌：`_pageTokens[page]` 用来取第 `page + 1` 页。
  final Map<int, String> _pageTokens = {};

  /// 每次请求首屏就自增。响应回来时若序号已变，说明期间刷新过，它手里的
  /// 令牌属于已被替换的分页链，不能再写回去。
  int _epoch = 0;

  @override
  Future<Result<Page<VideoModel>, Exception>> fetchFeed({int? pageKey}) async {
    final page = pageKey ?? 1;
    if (page < 1) {
      return Result.error(Exception('pageKey must be positive'));
    }

    if (page == 1) {
      _epoch++;
      _pageTokens.clear();
    }

    final continuation = page > 1 ? _pageTokens[page - 1] : null;
    if (page > 1 && (continuation == null || continuation.isEmpty)) {
      // 首屏刚清过令牌表，这一页的令牌只能属于被替换掉的旧链；省略令牌去
      // 请求等于重新取首屏，会把第一页冒充成第 page 页。
      return Result.error(
        PaginationChainBrokenFailure(
          resource: 'youtube.discovery-feed',
          page: page,
        ),
      );
    }

    final epoch = _epoch;
    try {
      final pageData = await _fetchPage(continuation: continuation);
      final next = pageData.continuationToken;
      final hasNext = next != null && next.isNotEmpty;
      if (epoch != _epoch) {
        // 本请求在途期间首屏刷新替换了分页链：这一页的结果不属于新链，既不
        // 能当作「最后一页」交给消费方，也不能把令牌写回新链。
        return Result.error(
          PaginationChainBrokenFailure(
            resource: 'youtube.discovery-feed',
            page: page,
          ),
        );
      }
      // A fetch of this page replaces this page and everything after it, so drop
      // their tokens before storing the one this response brought.
      _pageTokens.removeWhere((cachedPage, _) => cachedPage >= page);
      if (hasNext) _pageTokens[page] = next;
      return Result.success(
        Page<VideoModel>(
          number: page,
          totalPages: hasNext ? page + 1 : page,
          data: [for (final video in pageData.videos) video.asFeedModel()],
        ),
      );
    } catch (error) {
      return Result.error(
        error is Exception ? error : Exception(error.toString()),
      );
    }
  }
}

/// YouTube 直播目录（`browseId=UC4R8DWoMoI7CAwX8_LjQHig`）。
final class YouTubeLiveDirectoryVideoFeedRemoteDataSource(
  final YoutubeService service,
) extends VideoFeedRemoteDataSource
    with YouTubeRemoteDataSource, _YouTubeDiscoveryFeed {
  @override
  String get id => 'live';

  @override
  String get title => '直播';

  @override
  Future<YouTubeDiscoveryPage> _fetchPage({String? continuation}) async {
    final response = await service.browseLiveDirectory(
      continuation: continuation,
    );
    return (
      videos: response.videos,
      continuationToken: response.continuationToken,
    );
  }
}

/// YouTube 游戏热门（`browseId=UCOpNcN46UbXVtpKMrmU4Abg` 的 trending tab）。
final class YouTubeTrendingGamingVideoFeedRemoteDataSource(
  final YoutubeService service,
) extends VideoFeedRemoteDataSource
    with YouTubeRemoteDataSource, _YouTubeDiscoveryFeed {
  @override
  String get id => 'gaming';

  @override
  String get title => '游戏';

  @override
  Future<YouTubeDiscoveryPage> _fetchPage({String? continuation}) async {
    final response = await service.browseTrendingGamingVideos(
      continuation: continuation,
    );
    return (
      videos: response.videos,
      continuationToken: response.continuationToken,
    );
  }
}

/// YouTube 热门播客单集（`browseId=FEpodcasts_destination` 的 popular 页）。
final class YouTubeTrendingPodcastEpisodesVideoFeedRemoteDataSource(
  final YoutubeService service,
) extends VideoFeedRemoteDataSource
    with YouTubeRemoteDataSource, _YouTubeDiscoveryFeed {
  @override
  String get id => 'podcasts';

  @override
  String get title => '播客';

  @override
  Future<YouTubeDiscoveryPage> _fetchPage({String? continuation}) async {
    final response = await service.browseTrendingPodcasts(
      continuation: continuation,
    );
    return (
      videos: response.videos,
      continuationToken: response.continuationToken,
    );
  }
}

extension _VideoRendererFeedX on NetworkYouTubeVideoRenderer {
  VideoModel asFeedModel() {
    final thumbnails = thumbnail?.thumbnails;
    final published = parseYoutubePublicationTime(publishedTimeText?.value);
    return VideoModel(
      id: videoId,
      title: title?.value ?? videoId,
      url: buildYoutubeWatchUrl(videoId),
      thumbnailUrl: normalizeYoutubeUrl(
        thumbnails == null || thumbnails.isEmpty ? null : thumbnails.last.url,
      ),
      viewCount: parseYoutubeCount(viewCountText?.value),
      uploadDate: published.date,
      publishedAtPrecision: published.precision,
      duration: parseYoutubeDuration(lengthText?.value),
      creatorProfileName: owner?.text.value,
      creatorProfileId: owner?.browseId,
    );
  }
}
