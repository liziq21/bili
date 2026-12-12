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
import '../domain/feed_load_manager.dart';
import '../feature/notification/feed_update_notifier.dart';
import '../datastore/preferences_data_source.dart';

/// Injects one route-scoped [MediaSource] and the repositories for its
/// optional capabilities.
///
/// The source catalog owns factories; this widget owns the instance returned
/// by the selected factory. Concrete source packages never appear in this
/// file. Repository injection is driven by the nullable capability interfaces
/// exposed by [MediaSource], not by source-ID switches.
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
      _providers = _buildProviders(mediaSource);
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

  List<SingleChildWidget> _buildProviders(MediaSource source) {
    final creatorProfileSearchDataSource =
        source.creatorProfileSearchDataSource;
    final videoCommentDataSource = source.videoCommentDataSource;
    final repliesDataSource = source.videoCommentRepliesDataSource;

    return [
      // State owns this instance even when no descendant reads the provider.
      RepositoryProvider<MediaSource>.value(value: source),
      RepositoryProvider<MediaSourceDefinition>.value(value: widget.definition),
      if (source.videoSearchDataSource case final videoSearchDataSource?)
        RepositoryProvider<VideoSearchRepository>(
          create: (_) => AppVideoSearchRepository(videoSearchDataSource),
        ),
      if (creatorProfileSearchDataSource != null)
        RepositoryProvider<CreatorProfileSearchRepository>(
          create: (_) =>
              AppCreatorProfileSearchRepository(creatorProfileSearchDataSource),
        ),
      if (creatorProfileSearchDataSource != null ||
          source.creatorProfileDataSource != null)
        RepositoryProvider<CreatorProfileRepository>(
          create: (context) => AppCreatorProfileRepository(
            source.id,
            context.read<CreatorProfileDao>(),
            creatorProfileSearchDataSource == null
                ? null
                : context.read<CreatorProfileSearchRepository>(),
            source.creatorProfileDataSource,
          ),
        ),
      if (source.searchSuggestDataSource case final searchSuggestDataSource?)
        RepositoryProvider<SearchSuggestRepository>(
          create: (_) => AppSearchSuggestRepository(searchSuggestDataSource),
        ),
      if (source.liveRoomSearchDataSource case final liveRoomSearchDataSource?)
        RepositoryProvider<LiveRoomSearchRepository>(
          create: (_) => AppLiveRoomSearchRepository(liveRoomSearchDataSource),
        ),
      if (source.videoDetailDataSource case final videoDetailDataSource?)
        RepositoryProvider<VideoDetailRepository>(
          create: (_) => AppVideoDetailRepository(
            videoDetailDataSource,
            source.mediaStreamDataSource,
          ),
        ),
      if (videoCommentDataSource != null || repliesDataSource != null)
        RepositoryProvider<VideoCommentRepository>(
          create: (_) => AppVideoCommentRepository(
            videoCommentDataSource,
            repliesDataSource,
          ),
        ),
      if (source.danmakuDataSource case final danmakuDataSource?)
        RepositoryProvider<DanmakuRepository>(
          create: (_) => AppDanmakuRepository(
            danmakuDataSource,
            source.liveDanmakuDataSource,
          ),
        ),
      if (source.liveRoomDetailDataSource case final liveRoomDetailDataSource?)
        RepositoryProvider<AppLiveRoomRepository>(
          create: (_) => AppLiveRoomRepository(liveRoomDetailDataSource),
        ),
      if (source.playlistContentDataSource
          case final playlistContentDataSource?)
        RepositoryProvider<PlaylistContentRepository>(
          create: (_) =>
              AppPlaylistContentRepository(playlistContentDataSource),
        ),
      if (source.channelPlaylistsDataSource
          case final channelPlaylistsDataSource?)
        RepositoryProvider<ChannelPlaylistsRepository>(
          create: (_) =>
              AppChannelPlaylistsRepository(channelPlaylistsDataSource),
        ),
      if (source.userVideosDataSource case final userVideosDataSource?)
        RepositoryProvider<ChannelVideosRepository>(
          create: (_) => AppChannelVideosRepository(userVideosDataSource),
        ),
      // Feed 只要求两种频道分页能力之一：只提供视频或只提供专栏的来源都能
      // 建出自己的订阅流；两者都没有时不注册 Feed provider，页面走不支持分支。
      if (source.userVideosDataSource != null ||
          source.userArticlesDataSource != null) ...[
        RepositoryProvider<FeedRepository>(
          create: (context) => FeedRepository(
            feedDao: context.read<FeedDao>(),
            subscriptionsDao: context.read<SubscriptionsDao>(),
            videoDataSource: source.userVideosDataSource,
            articleDataSource: source.userArticlesDataSource,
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
