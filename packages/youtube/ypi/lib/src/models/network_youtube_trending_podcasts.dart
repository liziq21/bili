import 'package:meta/meta.dart';

import 'network_youtube_search.dart';
import 'youtube_discovery_collector.dart';

/// Response of the popular podcast episodes `browse` request
/// (`browseId=FEpodcasts_destination`, `params=qgcCCAM=`).
///
/// Entries are `videoRenderer`s inside a `richGridRenderer`; every entry in the
/// captured page carries a `lengthText`, which live-directory entries only
/// sometimes have.
@immutable
final class NetworkYouTubeTrendingPodcastsResponse {
  const NetworkYouTubeTrendingPodcastsResponse({
    required this.videos,
    this.continuationToken,
  });

  factory NetworkYouTubeTrendingPodcastsResponse.fromJson(
    Map<String, dynamic> json,
  ) {
    final page = parseDiscoveryVideoPage(json);
    return NetworkYouTubeTrendingPodcastsResponse(
      videos: page.videos,
      continuationToken: page.continuationToken,
    );
  }

  final List<NetworkYouTubeVideoRenderer> videos;
  final String? continuationToken;
}
