import '../exception/ypi_exception.dart';
import 'network_youtube_search.dart';

/// Renderer keys that carry a playable video in a discovery response.
///
/// The live directory and the podcast list return `videoRenderer`; the gaming
/// trending grid returns `gridVideoRenderer`. Both expose the same `videoId`,
/// title, thumbnail, view count, publish time and byline fields, so one
/// collector reads either shape.
const _videoRendererKeys = ['videoRenderer', 'gridVideoRenderer'];

/// Throws when the response carries a top-level InnerTube error envelope.
///
/// A discovery `browse` can answer HTTP 200 with an `error` object instead of
/// content; without this check the collector would report an empty list and
/// hide a real failure.
void throwOnInnerTubeError(Map<String, dynamic> json) {
  final error = _map(json['error']);
  if (error == null) return;
  throw YpiInnerTubeException(
    code: error['code'] is int ? error['code'] as int : null,
    continuation: null,
    reason: _string(error['message']) ?? _string(error['status']),
  );
}

/// Collects every video renderer under [value], keeping first-seen order and
/// dropping duplicate IDs.
///
/// Entries without a `videoId` cannot be opened and are skipped.
void collectVideoRenderers(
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
      collectVideoRenderers(child, videos, seen);
    }
  } else if (value is List) {
    for (final child in value) {
      collectVideoRenderers(child, videos, seen);
    }
  }
}

/// Finds the first continuation token anywhere in [value].
String? findContinuationToken(Object? value) {
  if (value is Map) {
    final renderer = _map(value['continuationItemRenderer']);
    final endpoint = _map(renderer?['continuationEndpoint']);
    final command = _map(endpoint?['continuationCommand']);
    final token = _string(command?['token']);
    if (token != null) return token;
    for (final child in value.values) {
      final token = findContinuationToken(child);
      if (token != null) return token;
    }
  } else if (value is List) {
    for (final child in value) {
      final token = findContinuationToken(child);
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
