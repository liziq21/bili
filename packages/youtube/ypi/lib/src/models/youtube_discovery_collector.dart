import '../exception/ypi_exception.dart';
import 'network_youtube_search.dart';

/// Renderer keys that carry a playable video in a discovery response.
///
/// The live directory and the podcast list return `videoRenderer`; the gaming
/// trending grid returns `gridVideoRenderer`. Both expose the same `videoId`,
/// title, thumbnail, view count, publish time and byline fields, so one
/// collector reads either shape.
const _videoRendererKeys = ['videoRenderer', 'gridVideoRenderer'];

/// A parsed discovery page: the playable videos plus the next-page token.
typedef DiscoveryVideoPage = ({
  List<NetworkYouTubeVideoRenderer> videos,
  String? continuationToken,
});

/// Parses a discovery `browse` response body shared by the per-endpoint DTOs.
///
/// Throws [YpiInnerTubeException] for a top-level InnerTube `error` envelope:
/// These endpoints can answer HTTP 200 with an error object instead of
/// content, and reporting an empty list would hide a real failure.
///
/// Throws [FormatException] when no video renderer is present.
DiscoveryVideoPage parseDiscoveryVideoPage(Map<String, dynamic> json) {
  final error = _map(json['error']);
  if (error != null) {
    throw YpiInnerTubeException(
      code: error['code'] is int ? error['code'] as int : null,
      continuation: null,
      reason: _string(error['message']) ?? _string(error['status']),
    );
  }

  final videos = <NetworkYouTubeVideoRenderer>[];
  _collectVideoRenderers(json, videos, <String>{});
  if (videos.isEmpty) {
    throw const FormatException('discovery response carries no video entries');
  }

  return (
    videos: List.unmodifiable(videos),
    continuationToken: _findContinuationToken(json),
  );
}

/// Collects every video renderer under [value], keeping first-seen order and
/// dropping duplicate IDs.
///
/// Entries without a `videoId` cannot be opened and are skipped.
void _collectVideoRenderers(
  Object? value,
  List<NetworkYouTubeVideoRenderer> videos,
  Set<String> seen,
) {
  if (value is Map) {
    for (final key in _videoRendererKeys) {
      final renderer = _map(value[key]);
      if (renderer == null) continue;
      try {
        final video = NetworkYouTubeVideoRenderer.fromJson(renderer);
        if (seen.add(video.videoId)) videos.add(video);
      } on FormatException {
        // A video without an id cannot be opened; skip it like other entries.
      }
    }
    for (final child in value.values) {
      _collectVideoRenderers(child, videos, seen);
    }
  } else if (value is List) {
    for (final child in value) {
      _collectVideoRenderers(child, videos, seen);
    }
  }
}

/// Finds the first continuation token anywhere in [value].
String? _findContinuationToken(Object? value) {
  if (value is Map) {
    final renderer = _map(value['continuationItemRenderer']);
    final endpoint = _map(renderer?['continuationEndpoint']);
    final command = _map(endpoint?['continuationCommand']);
    final token = _string(command?['token']);
    if (token != null) return token;
    for (final child in value.values) {
      final token = _findContinuationToken(child);
      if (token != null) return token;
    }
  } else if (value is List) {
    for (final child in value) {
      final token = _findContinuationToken(child);
      if (token != null) return token;
    }
  }
  return null;
}

Map<String, dynamic>? _map(Object? value) {
  if (value is! Map) return null;
  return Map<String, dynamic>.from(value);
}

String? _string(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return value;
}
