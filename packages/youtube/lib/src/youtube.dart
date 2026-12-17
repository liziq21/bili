import 'package:data/data.dart';
import 'package:http/http.dart' as http;
import 'package:ypi/ypi.dart';

import 'data/source/search/youtube_creator_profile_search_remote_data_source.dart';
import 'data/source/search/youtube_search_suggest_remote_data_source.dart';
import 'data/source/search/youtube_video_search_remote_data_source.dart';
import 'data/source/youtube_discovery_video_feed_remote_data_source.dart';
import 'data/source/youtube_media_stream_remote_data_source.dart';
import 'data/source/youtube_playlist_content_remote_data_source.dart';
import 'data/source/youtube_user_videos_remote_data_source.dart';
import 'data/source/youtube_video_comment_remote_data_source.dart';
import 'data/source/youtube_video_detail_remote_data_source.dart';

class YouTube({
  /// HTTP client owned by the app root; [close] does not close it.
  required http.Client httpClient,

  /// A pre-assembled service for tests; production builds one from [httpClient].
  YoutubeService? youtubeService,
}) implements MediaSource {
  this
    : _youtubeService =
          youtubeService ?? YoutubeService(httpClient: httpClient);

  final YoutubeService _youtubeService;

  YoutubeService get youtubeService => _youtubeService;

  @override
  String get id => 'youtube';

  // The discovery feeds keep the next-page continuation token per page, so the
  // instances must outlive a single capability read: the home bloc reads the
  // feed list again when it asks for page 2.
  late final List<VideoFeedRemoteDataSource> _videoFeedDataSources = [
    YouTubeLiveDirectoryVideoFeedRemoteDataSource(_youtubeService),
    YouTubeTrendingGamingVideoFeedRemoteDataSource(_youtubeService),
    YouTubeTrendingPodcastEpisodesVideoFeedRemoteDataSource(_youtubeService),
  ];

  @override
  late final SourceCapabilities capabilities = SourceCapabilities(
    search: SearchCapabilities(
      videos: YouTubeVideoSearchRemoteDataSource(_youtubeService),
      creatorProfiles: YouTubeCreatorProfileSearchRemoteDataSource(
        _youtubeService,
      ),
      suggest: YouTubeSearchSuggestRemoteDataSource(_youtubeService),
    ),
    video: VideoCapabilities(
      detail: YouTubeVideoDetailRemoteDataSource(_youtubeService),
      comments: YouTubeVideoCommentRemoteDataSource(_youtubeService),
      stream: YouTubeMediaStreamRemoteDataSource(
        _youtubeService,
        _youtubeService.playerUserAgent,
      ),
    ),
    channel: ChannelCapabilities(
      videos: YouTubeUserVideosRemoteDataSource(_youtubeService),
    ),
    playlist: PlaylistCapabilities(
      content: YouTubePlaylistContentRemoteDataSource(_youtubeService),
    ),
    feeds: FeedCapabilities(videos: _videoFeedDataSources),
  );

  @override
  Future<void> close() async {
    _youtubeService.close();
  }
}
