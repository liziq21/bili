import 'dart:async';

import 'package:data/data.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:provider/single_child_widget.dart';

import '../data/repository/app_search_suggest_repository.dart';
import '../data/repository/channel_playlists_repository.dart';
import '../data/repository/channel_videos_repository.dart';
import '../data/repository/creator_profile_repository.dart';
import '../data/repository/feed_repository.dart';
import '../data/repository/danmaku_repository.dart';
import '../data/repository/app_live_room_repository.dart';
import '../data/repository/playlist_content_repository.dart';
import '../data/repository/search/app_creator_profile_search_repository.dart';
import '../data/repository/search/app_live_room_search_repository.dart';
import '../data/repository/search/app_video_search_repository.dart';
import '../data/repository/search_contents_repository.dart';
import '../data/repository/search_suggest_repository.dart';
import '../data/repository/video_comment_repository.dart';
import '../data/repository/video_detail_repository.dart';
import 'media_sources_provider.dart';
import '../database/dao/creator_profile_dao.dart';
import '../database/dao/feed_dao.dart';
import '../database/dao/subscriptions_dao.dart';
import '../domain/data_source_config.dart';
import '../domain/effective_source_capabilities.dart';
import '../domain/feed_load_manager.dart';
import '../domain/feed_update_notifier.dart';
import '../domain/product_feature.dart';
import '../datastore/preferences_data_source.dart';

/// Injects one route-scoped [MediaSource] and the repositories for its
/// optional capabilities.
///
/// The source catalog owns factories; this widget owns the instance returned
/// by the selected factory. Concrete source packages never appear in this
/// file. Repository injection is driven by the capability bundles exposed by
/// [MediaSource], not by source-ID switches.
class const ServiceSourceProviders({
  super.key,
  required final String source,
  required final Widget child,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    if (source != normalizeMediaSourceId(source)) {
      throw ArgumentError.value(
        source,
        'source',
        'Source ID must be canonical',
      );
    }
    final definition = context.watch<MediaSourceCatalog>().find(source);
    if (definition == null) {
      throw ArgumentError.value(source, 'source', 'Unknown source ID');
    }
    // New routes are siblings under a Navigator, not nested source scopes.
    // Reject nesting rather than inheriting another source's missing capability.
    if (context.read<MediaSource?>() != null) {
      throw StateError('Source scopes must not be nested');
    }
    return _SourceScope(
      key: ValueKey(definition.id),
      definition: definition,
      child: child,
    );
  }
}

class const _SourceScope({
  super.key,
  required final MediaSourceDefinition definition,
  required final Widget child,
}) extends StatefulWidget {
  @override
  State<_SourceScope> createState() => _SourceScopeState();
}

class _SourceScopeState() extends State<_SourceScope> {
  MediaSource? _ownedSource;
  late final List<SingleChildWidget> _providers;
  final _log = Logger('ServiceSourceProviders');

  @override
  void initState() {
    super.initState();
    final mediaSource = widget.definition.create();
    _ownedSource = mediaSource;
    try {
      if (mediaSource.id != widget.definition.id) {
        throw StateError('Source factory returned a mismatched ID');
      }
      final config = context.read<DataSourceConfig?>() ?? DataSourceConfig();
      _providers = _buildProviders(mediaSource, config);
    } catch (_) {
      _closeSource();
      rethrow;
    }
  }

  void _closeSource() {
    final source = _ownedSource;
    _ownedSource = null;
    if (source != null) {
      unawaited(
        Future<void>.sync(source.close)
            .catchError((Object error, StackTrace stackTrace) {
              _log.warning(
                'Failed to close source ${source.id}',
                error,
                stackTrace,
              );
            }),
      );
    }
  }

  @override
  void dispose() {
    _closeSource();
    super.dispose();
  }

  List<SingleChildWidget> _buildProviders(
    MediaSource source,
    DataSourceConfig config,
  ) {
    final capabilities = source.capabilities;
    // The only runtime place that combines raw capabilities with user
    // configuration. Providers below are registered from this snapshot, so a
    // disabled or unsupported capability is not resolvable by descendants.
    final effective = resolveEffectiveSourceCapabilities(
      sourceId: source.id,
      capabilities: capabilities,
      config: config,
    );

    final videoSearchDataSource = effective.allows(ProductFeature.videoSearch)
        ? capabilities.search.videos
        : null;
    final creatorProfileSearchDataSource =
        effective.allows(ProductFeature.creatorSearch)
        ? capabilities.search.creatorProfiles
        : null;
    final creatorProfileDataSource =
        effective.allows(ProductFeature.creatorProfile)
        ? capabilities.creator.profile
        : null;
    final searchSuggestDataSource =
        effective.allows(ProductFeature.searchSuggest)
        ? capabilities.search.suggest
        : null;
    final liveRoomSearchDataSource =
        effective.allows(ProductFeature.liveRoomSearch)
        ? capabilities.search.liveRooms
        : null;
    final videoDetailDataSource = effective.allows(ProductFeature.videoView)
        ? capabilities.video.detail
        : null;
    final mediaStreamDataSource = effective.videoStreamAvailable
        ? capabilities.video.stream
        : null;
    final videoCommentDataSource =
        effective.allows(ProductFeature.videoComments)
        ? capabilities.video.comments
        : null;
    final repliesDataSource = effective.allows(ProductFeature.commentReplies)
        ? capabilities.video.replies
        : null;
    final videoDanmakuDataSource = effective.allows(ProductFeature.videoDanmaku)
        ? capabilities.video.danmaku
        : null;
    final liveDanmakuDataSource = effective.allows(ProductFeature.liveDanmaku)
        ? capabilities.live.danmaku
        : null;
    final liveRoomDetailDataSource = effective.allows(ProductFeature.liveView)
        ? capabilities.live.detail
        : null;
    final liveRoomStreamDataSource = effective.liveStreamAvailable
        ? capabilities.live.stream
        : null;
    final playlistContentDataSource =
        effective.allows(ProductFeature.playlistContent)
        ? capabilities.playlist.content
        : null;
    final channelPlaylistsDataSource =
        effective.allows(ProductFeature.channelPlaylists)
        ? capabilities.channel.playlists
        : null;
    final channelVideosDataSource =
        effective.allows(ProductFeature.channelVideos)
        ? capabilities.channel.videos
        : null;
    final subscriptionVideosDataSource =
        effective.allows(ProductFeature.subscriptionVideos)
        ? capabilities.channel.videos
        : null;
    final subscriptionArticlesDataSource =
        effective.allows(ProductFeature.subscriptionArticles)
        ? capabilities.channel.articles
        : null;

    return [
      // State owns this instance even when no descendant reads the provider.
      RepositoryProvider<MediaSource>.value(value: source),
      RepositoryProvider<MediaSourceDefinition>.value(value: widget.definition),
      // Business and UI read this view; raw capabilities stay available to
      // diagnostics and support display only.
      RepositoryProvider<EffectiveSourceCapabilities>.value(value: effective),
      if (videoSearchDataSource != null)
        RepositoryProvider<VideoSearchRepository>(
          create: (_) => AppVideoSearchRepository(videoSearchDataSource),
        ),
      if (creatorProfileSearchDataSource != null)
        RepositoryProvider<CreatorProfileSearchRepository>(
          create: (_) =>
              AppCreatorProfileSearchRepository(creatorProfileSearchDataSource),
        ),
      if (creatorProfileSearchDataSource != null ||
          creatorProfileDataSource != null)
        RepositoryProvider<CreatorProfileRepository>(
          create: (context) => AppCreatorProfileRepository(
            source.id,
            context.read<CreatorProfileDao>(),
            creatorProfileSearchDataSource == null
                ? null
                : context.read<CreatorProfileSearchRepository>(),
            creatorProfileDataSource,
          ),
        ),
      if (searchSuggestDataSource != null)
        RepositoryProvider<SearchSuggestRepository>(
          create: (_) => AppSearchSuggestRepository(searchSuggestDataSource),
        ),
      if (liveRoomSearchDataSource != null)
        RepositoryProvider<LiveRoomSearchRepository>(
          create: (_) => AppLiveRoomSearchRepository(liveRoomSearchDataSource),
        ),
      if (videoDetailDataSource != null)
        RepositoryProvider<VideoDetailRepository>(
          create: (_) => AppVideoDetailRepository(
            videoDetailDataSource,
            mediaStreamDataSource,
          ),
        ),
      if (videoCommentDataSource != null || repliesDataSource != null)
        RepositoryProvider<VideoCommentRepository>(
          create: (_) => AppVideoCommentRepository(
            videoCommentDataSource,
            repliesDataSource,
          ),
        ),
      // Video and live danmaku are independent: a live-only source must still
      // get a repository, and disabling one must not remove the other.
      if (videoDanmakuDataSource != null || liveDanmakuDataSource != null)
        RepositoryProvider<DanmakuRepository>(
          create: (_) => AppDanmakuRepository(
            videoDanmakuDataSource,
            liveDanmakuDataSource,
          ),
        ),
      // live_view 由详情能力决定；流地址是可选子能力，缺失时详情页照常
      // 工作，只有播放请求返回明确失败。
      if (liveRoomDetailDataSource != null)
        RepositoryProvider<AppLiveRoomRepository>(
          create: (_) => AppLiveRoomRepository(
            liveRoomDetailDataSource,
            liveRoomStreamDataSource,
          ),
        ),
      if (playlistContentDataSource != null)
        RepositoryProvider<PlaylistContentRepository>(
          create: (_) =>
              AppPlaylistContentRepository(playlistContentDataSource),
        ),
      if (channelPlaylistsDataSource != null)
        RepositoryProvider<ChannelPlaylistsRepository>(
          create: (_) =>
              AppChannelPlaylistsRepository(channelPlaylistsDataSource),
        ),
      if (channelVideosDataSource != null)
        RepositoryProvider<ChannelVideosRepository>(
          create: (_) => AppChannelVideosRepository(channelVideosDataSource),
        ),
      // Feed 只要求两种频道分页能力之一：只提供视频或只提供专栏的来源都能
      // 建出自己的订阅流；两者都没有时不注册 Feed provider，页面走不支持分支。
      if (subscriptionVideosDataSource != null ||
          subscriptionArticlesDataSource != null) ...[
        RepositoryProvider<FeedRepository>(
          create: (context) => FeedRepository(
            feedDao: context.read<FeedDao>(),
            subscriptionsDao: context.read<SubscriptionsDao>(),
            videoDataSource: subscriptionVideosDataSource,
            articleDataSource: subscriptionArticlesDataSource,
          ),
        ),
        RepositoryProvider<FeedLoadManager>(
          create: (context) => FeedLoadManager(
            repository: context.read<FeedRepository>(),
            notifier: context.read<FeedUpdateNotifier>(),
            preferences: context.read<PreferencesDataSource>(),
            coordinator: context.read<FeedLoadCoordinator?>(),
          ),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) =>
      MultiRepositoryProvider(providers: _providers, child: widget.child);
}
