import 'dart:async';
import 'dart:convert';

import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/domain/data_source_config.dart';
import 'package:app/domain/product_feature.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:model/model.dart';

import '../helpers/preferences_fakes.dart';

/// A single object that can stand in for any capability interface. Tests only
/// assert on the presence of a capability, so nothing is ever invoked.
final class _Capability()
    implements
        VideoDetailRemoteDataSource,
        MediaStreamRemoteDataSource,
        VideoCommentRemoteDataSource,
        VideoCommentRepliesRemoteDataSource,
        DanmakuRemoteDataSource,
        LiveRoomDetailRemoteDataSource,
        LiveRoomStreamRemoteDataSource,
        LiveDanmakuRemoteDataSource,
        UserVideosRemoteDataSource,
        UserArticlesRemoteDataSource,
        ChannelPlaylistsRemoteDataSource,
        PlaylistContentRemoteDataSource,
        CreatorProfileRemoteDataSource,
        CreatorProfileSearchRemoteDataSource,
        LiveRoomSearchRemoteDataSource,
        VideoSearchRemoteDataSource,
        SearchSuggestRemoteDataSource {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

SourceCapabilities _capabilities({
  bool videoSearch = false,
  bool creatorSearch = false,
  bool creatorProfile = false,
  bool liveRoomSearch = false,
  bool searchSuggest = false,
  bool videoDetail = false,
  bool videoStream = false,
  bool videoComments = false,
  bool videoReplies = false,
  bool videoDanmaku = false,
  bool liveDetail = false,
  bool liveStream = false,
  bool liveDanmaku = false,
  bool channelVideos = false,
  bool channelArticles = false,
  bool channelPlaylists = false,
  bool playlistContent = false,
}) {
  final capability = _Capability();
  return SourceCapabilities(
    search: SearchCapabilities(
      videos: videoSearch ? capability : null,
      creatorProfiles: creatorSearch ? capability : null,
      liveRooms: liveRoomSearch ? capability : null,
      suggest: searchSuggest ? capability : null,
    ),
    creator: CreatorCapabilities(profile: creatorProfile ? capability : null),
    video: VideoCapabilities(
      detail: videoDetail ? capability : null,
      stream: videoStream ? capability : null,
      comments: videoComments ? capability : null,
      replies: videoReplies ? capability : null,
      danmaku: videoDanmaku ? capability : null,
    ),
    live: LiveCapabilities(
      detail: liveDetail ? capability : null,
      stream: liveStream ? capability : null,
      danmaku: liveDanmaku ? capability : null,
    ),
    channel: ChannelCapabilities(
      videos: channelVideos ? capability : null,
      articles: channelArticles ? capability : null,
      playlists: channelPlaylists ? capability : null,
    ),
    playlist: PlaylistCapabilities(
      content: playlistContent ? capability : null,
    ),
  );
}

void _expectSource(DataSourceConfig config, String sourceId, bool enabled) =>
    expect(config.isSourceEnabled(sourceId), enabled, reason: sourceId);

void _expectFeature(
  DataSourceConfig config,
  ProductFeature feature,
  String sourceId,
  bool enabled,
) => expect(
  config.isFeatureEnabled(feature, sourceId: sourceId),
  enabled,
  reason: '${feature.id}@$sourceId',
);

void _expectFeed(
  DataSourceConfig config, {
  required String sourceId,
  required FeedKind kind,
  required String feedId,
  required bool enabled,
}) => expect(
  config.isFeedEnabled(sourceId: sourceId, kind: kind, feedId: feedId),
  enabled,
  reason: '$sourceId/${kind.id}/$feedId',
);

DataSourceConfig _disabledFeatureAndFeed(
  ProductFeature feature,
  FeedKind kind,
  String feedId,
) => DataSourceConfig()
    .withFeatureEnabled(sourceId: 'bilibili', feature: feature, enabled: false)
    .withFeedEnabled(
      sourceId: 'bilibili',
      kind: kind,
      feedId: feedId,
      enabled: false,
    );

void _expectFeatureAndFeedDisabled(
  DataSourceConfig config,
  ProductFeature feature,
  FeedKind kind,
  String feedId,
) {
  _expectFeature(config, feature, 'bilibili', false);
  _expectFeed(
    config,
    sourceId: 'bilibili',
    kind: kind,
    feedId: feedId,
    enabled: false,
  );
}

Future<void> _expectConcurrentUpdatesLand(
  FakePreferencesDataSource preferences,
  DataSourceConfigStore firstStore,
  DataSourceConfigStore secondStore,
) async {
  final gate = Completer<void>();
  preferences.writeGate = gate;

  final first = firstStore.update(
    (config) => config.withSourceEnabled('bilibili', false),
  );
  final second = secondStore.update(
    (config) => config.withFeatureEnabled(
      sourceId: 'youtube',
      feature: ProductFeature.videoView,
      enabled: false,
    ),
  );

  gate.complete();
  expect(await first, isA<Success<DataSourceConfig, Exception>>());
  expect(await second, isA<Success<DataSourceConfig, Exception>>());

  final config = (await firstStore.load() as DataSourceConfigLoaded).config;
  _expectSource(config, 'bilibili', false);
  _expectFeature(config, ProductFeature.videoView, 'youtube', false);
}

const _expectedFeatureIds = {
  'video_search',
  'creator_search',
  'creator_profile',
  'live_room_search',
  'search_suggest',
  'video_view',
  'video_comments',
  'comment_replies',
  'video_danmaku',
  'live_view',
  'live_danmaku',
  'channel_videos',
  'channel_articles',
  'channel_playlists',
  'playlist_content',
  'subscription_videos',
  'subscription_articles',
};

void main() {
  group('ProductFeature catalog', () {
    test('exposes exactly the stable V1 ids', () {
      expect(
        ProductFeature.values.map((feature) => feature.id).toSet(),
        _expectedFeatureIds,
      );
    });

    test('resolves known ids and returns null for unknown ids', () {
      for (final feature in ProductFeature.values) {
        expect(ProductFeature.fromId(feature.id), same(feature));
      }
      expect(ProductFeature.fromId('aggregate_search'), isNull);
      expect(ProductFeature.fromId('future_feature'), isNull);
    });

    test('video_view needs video.detail but not video.stream', () {
      expect(
        ProductFeature.videoView.isSupportedBy(
          _capabilities(videoDetail: true),
        ),
        isTrue,
      );
      expect(
        ProductFeature.videoView.isSupportedBy(
          _capabilities(videoDetail: true, videoStream: true),
        ),
        isTrue,
      );
      expect(
        ProductFeature.videoView.isSupportedBy(
          _capabilities(videoStream: true),
        ),
        isFalse,
      );
    });

    test('comment_replies needs both comments and replies', () {
      expect(
        ProductFeature.commentReplies.isSupportedBy(
          _capabilities(videoComments: true),
        ),
        isFalse,
      );
      expect(
        ProductFeature.commentReplies.isSupportedBy(
          _capabilities(videoComments: true, videoReplies: true),
        ),
        isTrue,
      );
    });

    test('creator_profile is independent of creator_search', () {
      expect(
        ProductFeature.creatorProfile.isSupportedBy(
          _capabilities(creatorProfile: true),
        ),
        isTrue,
      );
      expect(
        ProductFeature.creatorProfile.isSupportedBy(
          _capabilities(creatorSearch: true),
        ),
        isFalse,
      );
    });

    test('subscription features follow channel capabilities', () {
      final capabilities = _capabilities(
        channelVideos: true,
        channelArticles: true,
      );
      expect(
        ProductFeature.subscriptionVideos.isSupportedBy(capabilities),
        isTrue,
      );
      expect(
        ProductFeature.subscriptionArticles.isSupportedBy(capabilities),
        isTrue,
      );
      expect(ProductFeature.channelVideos.isSupportedBy(capabilities), isTrue);
      expect(
        ProductFeature.subscriptionVideos.isSupportedBy(_capabilities()),
        isFalse,
      );
    });

    test('live danmaku and video danmaku are independent capabilities', () {
      expect(
        ProductFeature.liveDanmaku.isSupportedBy(
          _capabilities(liveDanmaku: true),
        ),
        isTrue,
      );
      expect(
        ProductFeature.videoDanmaku.isSupportedBy(
          _capabilities(liveDanmaku: true),
        ),
        isFalse,
      );
    });

    test('only comment_replies declares a parent dependency', () {
      expect(ProductFeature.commentReplies.dependencies, {
        ProductFeature.videoComments,
      });
      for (final feature in ProductFeature.values) {
        if (feature == ProductFeature.commentReplies) continue;
        expect(feature.dependencies, isEmpty, reason: feature.id);
      }
    });
  });

  group('Feed identity', () {
    test('exposes stable feed kind ids', () {
      expect(FeedKind.videos.id, 'videos');
      expect(FeedKind.liveRooms.id, 'liveRooms');
      expect(FeedKind.fromId('videos'), FeedKind.videos);
      expect(FeedKind.fromId('liveRooms'), FeedKind.liveRooms);
      expect(FeedKind.fromId('futureKind'), isNull);
    });
  });

  group('resolution defaults and overrides', () {
    test('absent config enables every source, feature and feed', () {
      final config = DataSourceConfig();
      _expectSource(config, 'bilibili', true);
      expect(
        config.isFeatureEnabled(ProductFeature.videoView, sourceId: 'bilibili'),
        isTrue,
      );
      _expectFeature(config, ProductFeature.commentReplies, 'bilibili', true);
      _expectFeed(
        config,
        sourceId: 'bilibili',
        kind: FeedKind.videos,
        feedId: 'popular',
        enabled: true,
      );
    });

    test('explicit false disables a source, feature and feed', () {
      final config = _disabledFeatureAndFeed(
        ProductFeature.videoDanmaku,
        FeedKind.liveRooms,
        'live',
      ).withSourceEnabled('bilibili', false);

      _expectSource(config, 'bilibili', false);
      _expectFeatureAndFeedDisabled(
        config,
        ProductFeature.videoDanmaku,
        FeedKind.liveRooms,
        'live',
      );
    });

    test('disabling a source keeps child overrides for re-enable', () {
      final disabled = _disabledFeatureAndFeed(
        ProductFeature.videoDanmaku,
        FeedKind.videos,
        'popular',
      ).withSourceEnabled('bilibili', false);

      final reenabled = disabled.withSourceEnabled('bilibili', true);

      _expectSource(reenabled, 'bilibili', true);
      _expectFeatureAndFeedDisabled(
        reenabled,
        ProductFeature.videoDanmaku,
        FeedKind.videos,
        'popular',
      );
    });

    test('comment_replies is disabled while video_comments is disabled', () {
      final config = DataSourceConfig().withFeatureEnabled(
        sourceId: 'bilibili',
        feature: ProductFeature.videoComments,
        enabled: false,
      );

      _expectFeature(config, ProductFeature.videoComments, 'bilibili', false);
      _expectFeature(config, ProductFeature.commentReplies, 'bilibili', false);
    });

    test('comment_replies keeps its own value across a parent toggle', () {
      final repliesOff = DataSourceConfig().withFeatureEnabled(
        sourceId: 'bilibili',
        feature: ProductFeature.commentReplies,
        enabled: false,
      );
      final commentsOff = repliesOff.withFeatureEnabled(
        sourceId: 'bilibili',
        feature: ProductFeature.videoComments,
        enabled: false,
      );
      final commentsBack = commentsOff.withFeatureEnabled(
        sourceId: 'bilibili',
        feature: ProductFeature.videoComments,
        enabled: true,
      );

      _expectFeature(
        commentsBack,
        ProductFeature.commentReplies,
        'bilibili',
        false,
      );
    });

    test('same feed id under different sources and kinds is distinct', () {
      final config = DataSourceConfig()
          .withFeedEnabled(
            sourceId: 'bilibili',
            kind: FeedKind.videos,
            feedId: 'shared',
            enabled: false,
          )
          .withFeedEnabled(
            sourceId: 'bilibili',
            kind: FeedKind.liveRooms,
            feedId: 'shared',
            enabled: true,
          )
          .withFeedEnabled(
            sourceId: 'youtube',
            kind: FeedKind.videos,
            feedId: 'shared',
            enabled: true,
          );

      _expectFeed(
        config,
        sourceId: 'bilibili',
        kind: FeedKind.videos,
        feedId: 'shared',
        enabled: false,
      );
      _expectFeed(
        config,
        sourceId: 'bilibili',
        kind: FeedKind.liveRooms,
        feedId: 'shared',
        enabled: true,
      );
      _expectFeed(
        config,
        sourceId: 'youtube',
        kind: FeedKind.videos,
        feedId: 'shared',
        enabled: true,
      );
    });
  });

  group('serialization', () {
    test('absent config decodes to enabled defaults', () {
      final config = DataSourceConfig.fromJson(const {});
      expect(config.version, DataSourceConfig.currentVersion);
      _expectSource(config, 'bilibili', true);
    });

    test('explicit false round-trips through JSON', () {
      final original = _disabledFeatureAndFeed(
        ProductFeature.videoComments,
        FeedKind.videos,
        'popular',
      ).withSourceEnabled('bilibili', false);

      final restored = DataSourceConfig.fromJson(
        jsonDecode(jsonEncode(original.toJson())) as Map<String, Object?>,
      );

      _expectSource(restored, 'bilibili', false);
      _expectFeatureAndFeedDisabled(
        restored,
        ProductFeature.videoComments,
        FeedKind.videos,
        'popular',
      );
    });

    test('unknown ids survive a read-modify-write round trip', () {
      final stored = {
        'version': 1,
        'sources': {
          'future_source': {
            'enabled': false,
            'features': {'future_feature': false},
            'feeds': {
              'futureKind': {'future_feed': false},
            },
          },
          'bilibili': {
            'features': {'video_view': true},
          },
        },
      };

      final config = DataSourceConfig.fromJson(stored);
      // A mutation on a known source must not drop the unknown entries.
      final mutated = config.withSourceEnabled('bilibili', false);
      final written = jsonDecode(jsonEncode(mutated.toJson())) as Map;

      final futureSource = (written['sources'] as Map)['future_source'] as Map;
      expect(futureSource['enabled'], isFalse);
      expect((futureSource['features'] as Map)['future_feature'], isFalse);
      expect(
        ((futureSource['feeds'] as Map)['futureKind'] as Map)['future_feed'],
        isFalse,
      );
      expect(
        ((written['sources'] as Map)['bilibili'] as Map)['enabled'],
        isFalse,
      );
    });

    test('unknown JSON fields survive at top level and source level', () {
      final stored = {
        'version': 1,
        'futureTopLevel': {'nested': 1},
        'sources': {
          'bilibili': {
            'enabled': false,
            'futureSourceField': ['a', 'b'],
          },
        },
      };

      final written = jsonDecode(
        jsonEncode(DataSourceConfig.fromJson(stored).toJson()),
      ) as Map;

      expect(written['futureTopLevel'], {'nested': 1});
      expect(
        ((written['sources'] as Map)['bilibili'] as Map)['futureSourceField'],
        ['a', 'b'],
      );
    });

    test('missing version is treated as the current schema', () {
      final config = DataSourceConfig.fromJson({
        'sources': {
          'bilibili': {'enabled': false},
        },
      });
      expect(config.version, DataSourceConfig.currentVersion);
      _expectSource(config, 'bilibili', false);
    });
  });

  group('load classification', () {
    late FakePreferencesDataSource preferences;

    setUp(() {
      preferences = FakePreferencesDataSource();
    });

    test('missing preference loads enabled defaults', () async {
      final result = await DataSourceConfig.load(preferences);
      expect(result, isA<DataSourceConfigLoaded>());
      final config = (result as DataSourceConfigLoaded).config;
      _expectSource(config, 'bilibili', true);
    });

    test(
      'malformed JSON recovers without throwing and logs diagnostics',
      () async {
        preferences.seed(PreferencesKey.dataSourceConfig, '{not json');

        final records = <LogRecord>[];
        final previousLevel = Logger.root.level;
        Logger.root.level = Level.ALL;
        final subscription = Logger.root.onRecord.listen(records.add);
        addTearDown(() {
          subscription.cancel();
          Logger.root.level = previousLevel;
        });

        final result = await DataSourceConfig.load(preferences);

        expect(result, isA<DataSourceConfigCorrupt>());
        expect((result as DataSourceConfigCorrupt).raw, '{not json');
        expect(
          records.where(
            (record) =>
                record.loggerName == 'DataSourceConfig' &&
                record.level >= Level.WARNING,
          ),
          isNotEmpty,
        );

        final fallback = await DataSourceConfig.loadOrDefault(preferences);
        _expectSource(fallback, 'bilibili', true);
      },
    );

    test('future schema version is reported with its raw payload', () async {
      const raw = '{"version":2,"sources":{"bilibili":{"enabled":false}}}';
      preferences.seed(PreferencesKey.dataSourceConfig, raw);

      final result = await DataSourceConfig.load(preferences);
      expect(result, isA<DataSourceConfigUnsupportedVersion>());
      final unsupported = result as DataSourceConfigUnsupportedVersion;
      expect(unsupported.version, 2);
      expect(unsupported.raw, raw);
    });

    test('type-invalid source fields are treated as corrupt', () async {
      const payloads = [
        '{"version":1,"sources":{"bilibili":{"enabled":"yes"}}}',
        '{"version":1,"sources":{"bilibili":{"features":[]}}}',
        '{"version":1,"sources":{"bilibili":{"features":{"video_view":1}}}}',
        '{"version":1,"sources":{"bilibili":{"feeds":{"videos":[]}}}}',
        '{"version":1,"sources":{"bilibili":{"feeds":{"videos":{"popular":"no"}}}}}',
      ];
      for (final payload in payloads) {
        preferences.seed(PreferencesKey.dataSourceConfig, payload);
        expect(
          await DataSourceConfig.load(preferences),
          isA<DataSourceConfigCorrupt>(),
          reason: payload,
        );
      }
    });

    test('a preference read failure is not treated as corruption', () async {
      preferences.failReads = true;

      final loaded = await DataSourceConfig.load(preferences);
      expect(loaded, isA<DataSourceConfigLoadFailed>());

      final store = DataSourceConfigStore(preferences);
      final result = await store.update(
        (config) => config.withSourceEnabled('bilibili', false),
      );
      expect(result, isA<Error<DataSourceConfig, Exception>>());
      expect(preferences.writes, isEmpty);
    });

    test('saved config round-trips through the preference store', () async {
      final store = DataSourceConfigStore(preferences);
      final saved = await store.update(
        (config) => config.withSourceEnabled('bilibili', false),
      );
      expect(saved, isA<Success<DataSourceConfig, Exception>>());

      final loaded = await DataSourceConfig.load(preferences);
      expect(loaded, isA<DataSourceConfigLoaded>());
      _expectSource(
        (loaded as DataSourceConfigLoaded).config,
        'bilibili',
        false,
      );
    });
  });

  ({
    FakePreferencesDataSource preferences,
    Future<Result<DataSourceConfig, Exception>> result,
  })
  seededStoreUpdate(String raw) {
    final preferences = FakePreferencesDataSource()
      ..seed(PreferencesKey.dataSourceConfig, raw);
    final result = DataSourceConfigStore(preferences)
        .update((config) => config.withSourceEnabled('bilibili', false));
    return (preferences: preferences, result: result);
  }

  group('DataSourceConfigStore', () {
    test('serializes concurrent updates on one store', () async {
      final preferences = FakePreferencesDataSource();
      final store = DataSourceConfigStore(preferences);
      await _expectConcurrentUpdatesLand(preferences, store, store);
    });

    test('serializes updates across stores sharing preferences', () async {
      final preferences = FakePreferencesDataSource();
      await _expectConcurrentUpdatesLand(
        preferences,
        DataSourceConfigStore(preferences),
        DataSourceConfigStore(preferences),
      );
    });

    test('recovers from a corrupt payload by writing valid defaults', () async {
      final (:preferences, :result) = seededStoreUpdate('broken');

      expect(await result, isA<Success<DataSourceConfig, Exception>>());
      final stored = preferences.storedValue('DATA_SOURCE_CONFIG') as String;
      expect(jsonDecode(stored), isA<Map<String, dynamic>>());
    });

    test('refuses to mutate an unsupported future version', () async {
      const raw = '{"version":2,"sources":{}}';
      final (:preferences, :result) = seededStoreUpdate(raw);

      expect(await result, isA<Error<DataSourceConfig, Exception>>());
      expect(preferences.storedValue('DATA_SOURCE_CONFIG'), raw);
    });
  });
}
