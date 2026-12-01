import 'package:meta/meta.dart';

import 'network_youtube_search.dart';
import 'youtube_discovery_collector.dart';

/// Response of a discovery `browse` endpoint that lists playable videos.
///
/// Used by the gaming trending grid (`gridVideoRenderer` items) and the
/// podcast popular-episodes list (`videoRenderer` items). Both shapes are read
/// by one collector; see `youtube_discovery_collector.dart`.
@immutable
final class NetworkYouTubeVideoListResponse {
  const NetworkYouTubeVideoListResponse({
    required this.videos,
    this.continuationToken,
  });

  factory NetworkYouTubeVideoListResponse.fromJson(Map<String, dynamic> json) {
    throwOnInnerTubeError(json);

    final videos = <NetworkYouTubeVideoRenderer>[];
    collectVideoRenderers(json, videos, <String>{});
    if (videos.isEmpty) {
      throw const FormatException(
        'discovery response carries no video entries',
      );
    }

    return NetworkYouTubeVideoListResponse(
      videos: List.unmodifiable(videos),
      continuationToken: findContinuationToken(json),
    );
  }

  final List<NetworkYouTubeVideoRenderer> videos;
  final String? continuationToken;
}
