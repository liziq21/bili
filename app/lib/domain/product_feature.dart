import 'package:data/data.dart';
import 'package:meta/meta.dart';

/// App-owned, user-understandable product features (ADR-0003 §3.3).
///
/// [id] is the persisted contract: it must stay stable and must never be
/// derived from a display label, ARB key, enum name or list index. Adding a
/// value requires the App composition root to own a consumer chain for it.
///
/// Technical capabilities stay in [SourceCapabilities]; this enum only maps a
/// product feature onto the capabilities it needs.
enum ProductFeature(final String id) {
  videoSearch('video_search'),
  creatorSearch('creator_search'),
  creatorProfile('creator_profile'),
  liveRoomSearch('live_room_search'),
  searchSuggest('search_suggest'),
  videoView('video_view'),
  videoComments('video_comments'),
  commentReplies('comment_replies'),
  videoDanmaku('video_danmaku'),
  liveView('live_view'),
  liveDanmaku('live_danmaku'),
  channelVideos('channel_videos'),
  channelArticles('channel_articles'),
  channelPlaylists('channel_playlists'),
  playlistContent('playlist_content'),
  subscriptionVideos('subscription_videos'),
  subscriptionArticles('subscription_articles');

  /// Returns the feature for a persisted [id], or `null` for an unknown id.
  ///
  /// Unknown ids are retained by the configuration model but have no runtime
  /// meaning, so callers must tolerate a null result instead of guessing.
  static ProductFeature? fromId(String id) => _byId[id];

  static final Map<String, ProductFeature> _byId = {
    for (final feature in values) feature.id: feature,
  };

  /// Whether [capabilities] declares everything this feature depends on.
  ///
  /// `video_view` only needs `video.detail`: a source without `video.stream`
  /// still browses details and merely cannot start playback. `comment_replies`
  /// needs both `video.comments` and `video.replies`; the runtime dependency on
  /// the [videoComments] toggle is expressed by [dependencies], not here.
  bool isSupportedBy(SourceCapabilities capabilities) => switch (this) {
    ProductFeature.videoSearch => capabilities.search.videos != null,
    ProductFeature.creatorSearch => capabilities.search.creatorProfiles != null,
    ProductFeature.creatorProfile => capabilities.search.creatorProfile != null,
    ProductFeature.liveRoomSearch => capabilities.search.liveRooms != null,
    ProductFeature.searchSuggest => capabilities.search.suggest != null,
    ProductFeature.videoView => capabilities.video.detail != null,
    ProductFeature.videoComments => capabilities.video.comments != null,
    ProductFeature.commentReplies =>
      capabilities.video.comments != null && capabilities.video.replies != null,
    ProductFeature.videoDanmaku => capabilities.video.danmaku != null,
    ProductFeature.liveView => capabilities.live.detail != null,
    ProductFeature.liveDanmaku => capabilities.live.danmaku != null,
    ProductFeature.channelVideos => capabilities.channel.videos != null,
    ProductFeature.channelArticles => capabilities.channel.articles != null,
    ProductFeature.channelPlaylists => capabilities.channel.playlists != null,
    ProductFeature.playlistContent => capabilities.playlist.content != null,
    ProductFeature.subscriptionVideos => capabilities.channel.videos != null,
    ProductFeature.subscriptionArticles =>
      capabilities.channel.articles != null,
  };

  /// Parent product features that must also be enabled for this one to take
  /// effect. Disabling a parent keeps this feature's own preference value so it
  /// resumes when the parent is re-enabled.
  Set<ProductFeature> get dependencies => switch (this) {
    ProductFeature.commentReplies => const {ProductFeature.videoComments},
    _ => const {},
  };
}

/// Stable, source-local feed kinds (ADR-0003 §3.4).
///
/// A feed's configuration identity is `(sourceId, feedKind, feedId)`: the same
/// `feedId` may legitimately appear under both `videos` and `liveRooms`.
enum FeedKind(final String id) {
  videos('videos'),
  liveRooms('liveRooms');

  /// Persisted JSON key under `sources.<sourceId>.feeds`.
  static FeedKind? fromId(String id) => _byId[id];

  static final Map<String, FeedKind> _byId = {
    for (final kind in values) kind.id: kind,
  };
}

/// Marker so callers can distinguish an unsupported schema from a storage error.
@immutable
final class const UnsupportedDataSourceConfigVersionException(
  final int storedVersion,
  final int supportedVersion,
) implements Exception {
  @override
  String toString() =>
      'UnsupportedDataSourceConfigVersionException: stored version '
      '$storedVersion is newer than supported version $supportedVersion';
}
