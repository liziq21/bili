import 'package:meta/meta.dart';

import 'network_youtube_search.dart';
import 'youtube_discovery_collector.dart';

/// Response of the live directory `browse` request
/// (`browseId=UC4R8DWoMoI7CAwX8_LjQHig`).
///
/// Its entries are `videoRenderer`s; the parser is shared with the other
/// discovery endpoints, see `youtube_discovery_collector.dart`.
@immutable
final class NetworkYouTubeLiveDirectoryResponse {
  const NetworkYouTubeLiveDirectoryResponse({
    required this.videos,
    this.continuationToken,
  });

  factory NetworkYouTubeLiveDirectoryResponse.fromJson(
    Map<String, dynamic> json,
  ) {
    final page = parseDiscoveryVideoPage(json);
    return NetworkYouTubeLiveDirectoryResponse(
      videos: page.videos,
      continuationToken: page.continuationToken,
    );
  }

  final List<NetworkYouTubeVideoRenderer> videos;
  final String? continuationToken;
}
