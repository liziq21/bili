import 'package:meta/meta.dart';

import 'network_youtube_search.dart';
import 'youtube_discovery_collector.dart';

/// Response of the trending gaming `browse` request
/// (`browseId=UCOpNcN46UbXVtpKMrmU4Abg`, `params=Egh0cmVuZGluZw==`).
///
/// Entries are `gridVideoRenderer`s inside a `gridRenderer`, unlike the live
/// directory's flat `videoRenderer`s; the shared parser reads both.
@immutable
final class NetworkYouTubeTrendingGamingResponse {
  const NetworkYouTubeTrendingGamingResponse({
    required this.videos,
    this.continuationToken,
  });

  factory NetworkYouTubeTrendingGamingResponse.fromJson(
    Map<String, dynamic> json,
  ) {
    final page = parseDiscoveryVideoPage(json);
    return NetworkYouTubeTrendingGamingResponse(
      videos: page.videos,
      continuationToken: page.continuationToken,
    );
  }

  final List<NetworkYouTubeVideoRenderer> videos;
  final String? continuationToken;
}
