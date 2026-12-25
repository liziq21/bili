import 'package:app/domain/data_source_config.dart';
import 'package:app/domain/effective_source_capabilities.dart';
import 'package:app/domain/product_feature.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model/model.dart';

const _sourceId = 'test';

class _VideoDetail() extends VideoDetailRemoteDataSource {
  @override
  String get sourceId => _sourceId;

  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  }) => throw UnimplementedError();
}

class _MediaStream() extends MediaStreamRemoteDataSource {
  @override
  String get sourceId => _sourceId;

  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String videoId, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) => throw UnimplementedError();
}

class _Comments() extends VideoCommentRemoteDataSource {
  @override
  String get sourceId => _sourceId;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) => throw UnimplementedError();
}

class _Replies() extends VideoCommentRepliesRemoteDataSource {
  @override
  String get sourceId => _sourceId;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) => throw UnimplementedError();
}

class _VideoDanmaku() extends DanmakuRemoteDataSource {
  @override
  String get sourceId => _sourceId;

  @override
  Future<Result<List<DanmakuComment>, Exception>> getDanmaku(
    String videoId, {
    int? pageIndex,
  }) => throw UnimplementedError();
}

class _LiveDanmaku() extends LiveDanmakuRemoteDataSource {
  @override
  String get sourceId => _sourceId;

  @override
  Stream<DanmakuComment> liveDanmaku(int roomId) => const Stream.empty();
}

class _LiveDetail() extends LiveRoomDetailRemoteDataSource {
  @override
  String get sourceId => _sourceId;

  @override
  Future<Result<LiveRoomDetail, Exception>> getLiveRoomDetail(int roomId) =>
      throw UnimplementedError();
}

class _LiveStream() extends LiveRoomStreamRemoteDataSource {
  @override
  String get sourceId => _sourceId;

  @override
  Future<Result<MediaStream, Exception>> getLiveRoomStream(
    int roomId, {
    int? preferQn,
  }) => throw UnimplementedError();
}

class _VideoFeed(@override final String id) extends VideoFeedRemoteDataSource {
  @override
  String get sourceId => _sourceId;

  @override
  String get title => id;

  @override
  Future<Result<Page<VideoModel>, Exception>> fetchFeed({int? pageKey}) =>
      throw UnimplementedError();
}

class _LiveFeed(@override final String id)
    extends LiveRoomFeedRemoteDataSource {
  @override
  String get sourceId => _sourceId;

  @override
  String get title => id;

  @override
  Future<Result<Page<LiveRoomModel>, Exception>> fetchFeed({int? pageKey}) =>
      throw UnimplementedError();
}

SourceCapabilities _capabilities({
  bool detail = true,
  bool stream = false,
  bool comments = false,
  bool replies = false,
  bool videoDanmaku = false,
  bool liveDanmaku = false,
  bool liveDetail = false,
  bool liveStream = false,
  List<VideoFeedRemoteDataSource> videoFeeds = const [],
  List<LiveRoomFeedRemoteDataSource> liveFeeds = const [],
}) => SourceCapabilities(
  video: VideoCapabilities(
    detail: detail ? _VideoDetail() : null,
    stream: stream ? _MediaStream() : null,
    comments: comments ? _Comments() : null,
    replies: replies ? _Replies() : null,
    danmaku: videoDanmaku ? _VideoDanmaku() : null,
  ),
  live: LiveCapabilities(
    detail: liveDetail ? _LiveDetail() : null,
    stream: liveStream ? _LiveStream() : null,
    danmaku: liveDanmaku ? _LiveDanmaku() : null,
  ),
  feeds: FeedCapabilities(videos: videoFeeds, liveRooms: liveFeeds),
);

EffectiveSourceCapabilities _resolve(
  SourceCapabilities capabilities, [
  DataSourceConfig? config,
]) => resolveEffectiveSourceCapabilities(
  sourceId: _sourceId,
  capabilities: capabilities,
  config: config ?? DataSourceConfig(),
);

EffectiveSourceCapabilities _withFeatureDisabled(
  ProductFeature feature, {
  bool comments = false,
  bool replies = false,
  bool videoDanmaku = false,
  bool liveDanmaku = false,
}) => _resolve(
  _capabilities(
    comments: comments,
    replies: replies,
    videoDanmaku: videoDanmaku,
    liveDanmaku: liveDanmaku,
  ),
  DataSourceConfig().withFeatureEnabled(
    sourceId: _sourceId,
    feature: feature,
    enabled: false,
  ),
);

void main() {
  test('a disabled source yields no effective capabilities', () {
    final effective = _resolve(
      _capabilities(
        stream: true,
        videoDanmaku: true,
        liveDanmaku: true,
        videoFeeds: [_VideoFeed('popular')],
        liveFeeds: [_LiveFeed('popular')],
      ),
      DataSourceConfig().withSourceEnabled(_sourceId, false),
    );

    expect(effective.sourceEnabled, isFalse);
    expect(effective.features, isEmpty);
    expect(effective.videoFeeds, isEmpty);
    expect(effective.liveFeeds, isEmpty);
    expect(effective.videoStreamAvailable, isFalse);
    expect(effective.liveStreamAvailable, isFalse);
  });

  test('a feature switch removes only that feature', () {
    final effective = _withFeatureDisabled(
      ProductFeature.videoDanmaku,
      videoDanmaku: true,
      liveDanmaku: true,
    );

    expect(effective.allows(ProductFeature.videoView), isTrue);
    expect(effective.allows(ProductFeature.videoDanmaku), isFalse);
    expect(effective.allows(ProductFeature.liveDanmaku), isTrue);
  });

  test('unsupported features are absent, not user-disabled', () {
    final effective = _resolve(_capabilities(detail: false));

    expect(effective.sourceEnabled, isTrue);
    expect(effective.allows(ProductFeature.liveView), isFalse);
    expect(effective.allows(ProductFeature.videoView), isFalse);
  });

  test('comment replies cannot bypass disabled comments', () {
    final commentsDisabled = _withFeatureDisabled(
      ProductFeature.videoComments,
      comments: true,
      replies: true,
    );
    expect(commentsDisabled.allows(ProductFeature.videoComments), isFalse);
    expect(commentsDisabled.allows(ProductFeature.commentReplies), isFalse);

    final repliesDisabled = _withFeatureDisabled(
      ProductFeature.commentReplies,
      comments: true,
      replies: true,
    );
    expect(repliesDisabled.allows(ProductFeature.videoComments), isTrue);
    expect(repliesDisabled.allows(ProductFeature.commentReplies), isFalse);
  });

  test('stream is optional for video view and reported separately', () {
    final withoutStream = _resolve(_capabilities());
    expect(withoutStream.allows(ProductFeature.videoView), isTrue);
    expect(withoutStream.videoStreamAvailable, isFalse);

    final withStream = _resolve(_capabilities(stream: true));
    expect(withStream.allows(ProductFeature.videoView), isTrue);
    expect(withStream.videoStreamAvailable, isTrue);
  });

  test('live stream is optional for live view and reported separately', () {
    final withoutStream = _resolve(_capabilities(liveDetail: true));
    expect(withoutStream.allows(ProductFeature.liveView), isTrue);
    expect(withoutStream.liveStreamAvailable, isFalse);

    final withStream = _resolve(
      _capabilities(liveDetail: true, liveStream: true),
    );
    expect(withStream.allows(ProductFeature.liveView), isTrue);
    expect(withStream.liveStreamAvailable, isTrue);

    // Stream alone does not make the live-view feature effective.
    final streamOnly = _resolve(_capabilities(liveStream: true));
    expect(streamOnly.allows(ProductFeature.liveView), isFalse);
    expect(streamOnly.liveStreamAvailable, isFalse);
  });

  test('a disabled live view removes the live stream sub-capability', () {
    final effective = _resolve(
      _capabilities(liveDetail: true, liveStream: true),
      DataSourceConfig().withFeatureEnabled(
        sourceId: _sourceId,
        feature: ProductFeature.liveView,
        enabled: false,
      ),
    );

    expect(effective.allows(ProductFeature.liveView), isFalse);
    expect(effective.liveStreamAvailable, isFalse);
  });

  test('video and live danmaku switch independently', () {
    final noVideo = _withFeatureDisabled(
      ProductFeature.videoDanmaku,
      videoDanmaku: true,
      liveDanmaku: true,
    );
    expect(noVideo.allows(ProductFeature.videoDanmaku), isFalse);
    expect(noVideo.allows(ProductFeature.liveDanmaku), isTrue);

    final noLive = _withFeatureDisabled(
      ProductFeature.liveDanmaku,
      videoDanmaku: true,
      liveDanmaku: true,
    );
    expect(noLive.allows(ProductFeature.videoDanmaku), isTrue);
    expect(noLive.allows(ProductFeature.liveDanmaku), isFalse);
  });

  test('feed filtering keeps the original stateful instances', () {
    final popular = _VideoFeed('popular');
    final ranking = _VideoFeed('ranking');
    final live = _LiveFeed('popular');
    final capabilities = _capabilities(
      videoFeeds: [popular, ranking],
      liveFeeds: [live],
    );

    final all = _resolve(capabilities);
    expect(all.videoFeeds, hasLength(2));
    expect(identical(all.videoFeeds[0], popular), isTrue);
    expect(identical(all.videoFeeds[1], ranking), isTrue);
    expect(identical(all.liveFeeds.single, live), isTrue);

    final filtered = _resolve(
      capabilities,
      DataSourceConfig()
          .withFeedEnabled(
            sourceId: _sourceId,
            kind: FeedKind.videos,
            feedId: 'ranking',
            enabled: false,
          )
          .withFeedEnabled(
            sourceId: _sourceId,
            kind: FeedKind.liveRooms,
            feedId: 'popular',
            enabled: false,
          ),
    );
    expect(filtered.videoFeeds, hasLength(1));
    expect(identical(filtered.videoFeeds.single, popular), isTrue);
    expect(filtered.liveFeeds, isEmpty);
  });

  test('the snapshot copies and freezes caller-owned collections', () {
    final features = <ProductFeature>{ProductFeature.videoView};
    final videos = <VideoFeedRemoteDataSource>[_VideoFeed('popular')];
    final effective = EffectiveSourceCapabilities(
      sourceId: _sourceId,
      sourceEnabled: true,
      features: features,
      videoFeeds: videos,
      liveFeeds: const [],
      videoStreamAvailable: false,
      liveStreamAvailable: false,
    );

    features.add(ProductFeature.videoDanmaku);
    videos.clear();

    expect(effective.allows(ProductFeature.videoDanmaku), isFalse);
    expect(effective.videoFeeds, hasLength(1));
    expect(
      () => effective.features.add(ProductFeature.videoDanmaku),
      throwsUnsupportedError,
    );
    expect(() => effective.videoFeeds.clear(), throwsUnsupportedError);
  });

  test('the same feed id under different kinds is filtered independently', () {
    final video = _VideoFeed('home');
    final live = _LiveFeed('home');
    final capabilities = _capabilities(videoFeeds: [video], liveFeeds: [live]);

    final effective = _resolve(
      capabilities,
      DataSourceConfig().withFeedEnabled(
        sourceId: _sourceId,
        kind: FeedKind.videos,
        feedId: 'home',
        enabled: false,
      ),
    );

    expect(effective.videoFeeds, isEmpty);
    expect(identical(effective.liveFeeds.single, live), isTrue);
  });

  test('the same feed id under two sources is configured independently', () {
    final feed = _VideoFeed('home');
    final config = DataSourceConfig().withFeedEnabled(
      sourceId: 'source_a',
      kind: FeedKind.videos,
      feedId: 'home',
      enabled: false,
    );

    final disabled = resolveEffectiveSourceCapabilities(
      sourceId: 'source_a',
      capabilities: _capabilities(videoFeeds: [feed]),
      config: config,
    );
    final enabled = resolveEffectiveSourceCapabilities(
      sourceId: 'source_b',
      capabilities: _capabilities(videoFeeds: [feed]),
      config: config,
    );

    expect(disabled.videoFeeds, isEmpty);
    expect(enabled.videoFeeds, [same(feed)]);
  });
}
