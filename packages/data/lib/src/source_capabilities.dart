import 'package:meta/meta.dart';

import 'remote_data_source.dart';

/// The capabilities a media source provides, grouped by business domain.
///
/// A source declares a capability by assigning the corresponding field and
/// expresses its absence with `null` or an empty list. There is deliberately no
/// empty implementation for a capability a source does not support: callers
/// branch on presence instead of receiving a "succeeds but does nothing" object.
///
/// Grouping by domain keeps growth bounded: adding a capability extends one
/// domain bundle, never a single class that accumulates every capability.
@immutable
class const SourceCapabilities({
  final SearchCapabilities search = const SearchCapabilities(),
  final CreatorCapabilities creator = const CreatorCapabilities(),
  final VideoCapabilities video = const VideoCapabilities(),
  final LiveCapabilities live = const LiveCapabilities(),
  final ChannelCapabilities channel = const ChannelCapabilities(),
  final PlaylistCapabilities playlist = const PlaylistCapabilities(),
  final FeedCapabilities feeds = FeedCapabilities.empty,
});

/// Search-domain capabilities.
@immutable
class const SearchCapabilities({
  final AggregateSearchRemoteDataSource? aggregate,
  final CreatorProfileSearchRemoteDataSource? creatorProfiles,
  final LiveRoomSearchRemoteDataSource? liveRooms,
  final VideoSearchRemoteDataSource? videos,
  final SearchSuggestRemoteDataSource? suggest,
});

/// Creator-domain capabilities.
///
/// Direct lookup by creator ID is not a search operation: it uses no keyword
/// and does not share the search endpoint's rate limit. It stays independent
/// from [SearchCapabilities.creatorProfiles] so a source can offer either
/// without the other.
@immutable
class const CreatorCapabilities({
  final CreatorProfileRemoteDataSource? profile,
});

/// Video-domain capabilities.
@immutable
class const VideoCapabilities({
  final VideoDetailRemoteDataSource? detail,
  final VideoCommentRemoteDataSource? comments,
  final VideoCommentRepliesRemoteDataSource? replies,
  final DanmakuRemoteDataSource? danmaku,
  final MediaStreamRemoteDataSource? stream,
});

/// Live-stream-domain capabilities.
@immutable
class const LiveCapabilities({
  final LiveRoomDetailRemoteDataSource? detail,
  final LiveRoomStreamRemoteDataSource? stream,
  final LiveDanmakuRemoteDataSource? danmaku,
});

/// Channel-domain capabilities.
@immutable
class const ChannelCapabilities({
  final UserVideosRemoteDataSource? videos,
  final UserArticlesRemoteDataSource? articles,
  final ChannelPlaylistsRemoteDataSource? playlists,
});

/// Playlist-domain capabilities.
@immutable
class const PlaylistCapabilities({
  final PlaylistContentRemoteDataSource? content,
});

/// Feed-domain capabilities.
///
/// The lists are defensive copies so a caller cannot mutate a published
/// capability set after the source has been built. Feed instances are stateful
/// (they carry the next-page continuation token), so the source must hand out
/// stable instances across calls; the list wrapper only guards its structure.
@immutable
class const FeedCapabilities._({
  final List<VideoFeedRemoteDataSource> videos = const [],
  final List<LiveRoomFeedRemoteDataSource> liveRooms = const [],
}) {
  factory({
    List<VideoFeedRemoteDataSource> videos = const [],
    List<LiveRoomFeedRemoteDataSource> liveRooms = const [],
  }) => FeedCapabilities._(
    videos: List.unmodifiable(videos),
    liveRooms: List.unmodifiable(liveRooms),
  );

  static const empty = FeedCapabilities._();
}
