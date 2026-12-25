import 'package:data/data.dart';
import 'package:meta/meta.dart';

import 'data_source_config.dart';
import 'product_feature.dart';

/// Immutable, source-scoped view of what the user may actually use.
///
/// It combines the source's technical declaration with the V1 product catalog
/// and the persisted user configuration (ADR-0003 §3.3–3.5). Business and UI
/// code reads this view instead of [SourceCapabilities]; only the composition
/// root, diagnostics and support display may inspect raw capabilities.
///
/// [videoFeeds] and [liveFeeds] are filtered subsets of the source's original
/// feed instances, not copies: feed objects are stateful (they carry the next
/// page continuation token), so filtering must keep the same references.
@immutable
final class const EffectiveSourceCapabilities._({
  required final String sourceId,
  required final bool sourceEnabled,
  required final Set<ProductFeature> features,
  required final List<VideoFeedRemoteDataSource> videoFeeds,
  required final List<LiveRoomFeedRemoteDataSource> liveFeeds,
  required final bool videoStreamAvailable,
  required final bool liveStreamAvailable,
}) {
  /// Wraps the supplied collections so callers cannot mutate the snapshot.
  // 工厂需要先做不可变拷贝，不能写成 primary constructor。
  // ignore: unnecessary_type_name_in_constructor
  factory EffectiveSourceCapabilities({
    required String sourceId,
    required bool sourceEnabled,
    required Iterable<ProductFeature> features,
    required Iterable<VideoFeedRemoteDataSource> videoFeeds,
    required Iterable<LiveRoomFeedRemoteDataSource> liveFeeds,
    required bool videoStreamAvailable,
    required bool liveStreamAvailable,
  }) => EffectiveSourceCapabilities._(
    sourceId: sourceId,
    sourceEnabled: sourceEnabled,
    features: Set.unmodifiable(features),
    videoFeeds: List.unmodifiable(videoFeeds),
    liveFeeds: List.unmodifiable(liveFeeds),
    videoStreamAvailable: videoStreamAvailable,
    liveStreamAvailable: liveStreamAvailable,
  );

  /// Whether [feature] is supported, user-enabled and has all its parent
  /// features enabled.
  bool allows(ProductFeature feature) => features.contains(feature);
}

/// Pure projection of raw capabilities and user configuration.
///
/// Must not create a source, perform I/O, read preferences or touch Flutter.
/// A feature is effective when it is technically supported, the source is
/// enabled, its own override allows it and every dependency is effective.
/// Feeds are filtered by their `(sourceId, feedKind, feedId)` switch while
/// retaining the original stateful instances.
EffectiveSourceCapabilities resolveEffectiveSourceCapabilities({
  required String sourceId,
  required SourceCapabilities capabilities,
  required DataSourceConfig config,
}) {
  final sourceEnabled = config.isSourceEnabled(sourceId);
  final features = Set.unmodifiable({
    for (final feature in ProductFeature.values)
      if (feature.isSupportedBy(capabilities) &&
          config.isFeatureEnabled(feature, sourceId: sourceId))
        feature,
  });

  return EffectiveSourceCapabilities._(
    sourceId: sourceId,
    sourceEnabled: sourceEnabled,
    features: features,
    videoFeeds: List.unmodifiable(
      capabilities.feeds.videos.where(
        (feed) => config.isFeedEnabled(
          sourceId: sourceId,
          kind: FeedKind.videos,
          feedId: feed.id,
        ),
      ),
    ),
    liveFeeds: List.unmodifiable(
      capabilities.feeds.liveRooms.where(
        (feed) => config.isFeedEnabled(
          sourceId: sourceId,
          kind: FeedKind.liveRooms,
          feedId: feed.id,
        ),
      ),
    ),
    // Stream is a sub-capability of video view, not a product feature: it has
    // no user switch and only controls whether a playback entry can exist.
    // A disabled or unsupported video view also removes playback.
    videoStreamAvailable:
        sourceEnabled &&
        features.contains(ProductFeature.videoView) &&
        capabilities.video.stream != null,
    // Live stream is a sub-capability of live view, with no user switch of its
    // own. A source without it still browses room details; only playback is
    // unavailable.
    liveStreamAvailable:
        sourceEnabled &&
        features.contains(ProductFeature.liveView) &&
        capabilities.live.stream != null,
  );
}
