import 'package:app/data/repository/app_search_suggest_repository.dart';
import 'package:app/data/repository/channel_playlists_repository.dart';
import 'package:app/data/repository/channel_videos_repository.dart';
import 'package:app/data/repository/app_live_room_repository.dart';
import 'package:app/data/repository/creator_profile_repository.dart';
import 'package:app/data/repository/danmaku_repository.dart';
import 'package:app/data/repository/playlist_content_repository.dart';
import 'package:app/data/repository/search/app_creator_profile_search_repository.dart';
import 'package:app/data/repository/search/app_live_room_search_repository.dart';
import 'package:app/data/repository/search/app_video_search_repository.dart';
import 'package:app/data/repository/search_contents_repository.dart';
import 'package:app/data/repository/search_suggest_repository.dart';
import 'package:app/data/repository/video_comment_repository.dart';
import 'package:app/data/repository/video_detail_repository.dart';
import 'package:app/database/app_database.dart';
import 'package:app/database/dao/creator_profile_dao.dart';
import 'package:app/domain/data_source_config.dart';
import 'package:app/domain/product_feature.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/providers/service_source_providers.dart';
import 'package:data/data.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Page;
import 'package:model/model.dart';
import 'package:provider/provider.dart';

import '../helpers/danmaku_fakes.dart';
import '../helpers/source_clients.dart';

class _TrackingSource() extends MediaSource {
  @override
  String get id => 'tracking';

  @override
  SourceCapabilities get capabilities => const SourceCapabilities();

  bool closed = false;

  @override
  Future<void> close() async {
    closed = true;
  }
}

class _LiveDetailSource() extends LiveRoomDetailRemoteDataSource {
  @override
  String get sourceId => 'fake';

  @override
  Future<Result<LiveRoomDetail, Exception>> getLiveRoomDetail(
    int roomId,
  ) async => Result.success(
    LiveRoomDetail(
      roomId: roomId,
      title: 'Title',
      anchorName: 'Anchor',
      online: 0,
      isLive: true,
    ),
  );
}

class _LiveStreamSource() extends LiveRoomStreamRemoteDataSource {
  @override
  String get sourceId => 'fake';

  @override
  Future<Result<MediaStream, Exception>> getLiveRoomStream(
    int roomId, {
    int? preferQn,
  }) async => Result.success(
    MediaStream(videoUrl: 'https://example.com/live.m3u8', streamId: preferQn),
  );
}

class _CreatorProfileSource() extends CreatorProfileRemoteDataSource {
  @override
  String get sourceId => 'fake';

  @override
  Future<Result<CreatorProfile, Exception>> getProfile(String id) async =>
      Result.success(CreatorProfile(id: id, name: 'direct'));
}

class _CreatorSearchSource() extends CreatorProfileSearchRemoteDataSource {
  @override
  String get sourceId => 'fake';

  @override
  List<FilterGroup> get filters => const [];

  @override
  List<SortOption> get sortOptions => const [];

  @override
  Future<Result<Page<CreatorProfile>, Exception>> searchCreatorProfile(
    String query, {
    int? pageKey,
  }) async => Result.success(
    Page<CreatorProfile>(
      number: 1,
      totalPages: 1,
      data: [CreatorProfile(id: query, name: 'searched')],
    ),
  );
}

class _VideoDetailSource() extends VideoDetailRemoteDataSource {
  @override
  String get sourceId => 'fake';

  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  }) => throw UnimplementedError();
}

class _CapabilitySource(
  @override final String id,
  @override final SourceCapabilities capabilities,
) extends MediaSource {
  int closeCount = 0;

  bool get closed => closeCount > 0;

  @override
  Future<void> close() async => closeCount++;
}

class _ThrowingCapabilitiesSource() extends MediaSource {
  bool closed = false;

  @override
  String get id => 'fake';

  @override
  SourceCapabilities get capabilities =>
      throw StateError('broken capabilities');

  @override
  Future<void> close() async => closed = true;
}

void main() {
  Widget buildWithCatalog(Widget child) => Provider<MediaSourceCatalog>.value(
    value: createDefaultMediaSourceCatalog(testSourceClients),
    child: MaterialApp(home: child),
  );

  Future<Map<Type, Object?>> pumpSource(
    WidgetTester tester,
    MediaSource source, {
    DataSourceConfig? config,
  }) async {
    final found = <Type, Object?>{};
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MediaSourceCatalog>.value(
            value: MediaSourceCatalog([
              MediaSourceDefinition(
                id: source.id,
                fallbackName: 'Fake',
                create: () => source,
              ),
            ]),
          ),
          Provider<DataSourceConfig>.value(value: config ?? DataSourceConfig()),
        ],
        child: MaterialApp(
          home: ServiceSourceProviders(
            source: source.id,
            child: Builder(
              builder: (context) {
                found[DanmakuRepository] = context.read<DanmakuRepository?>();
                found[VideoDetailRepository] = context
                    .read<VideoDetailRepository?>();
                found[AppLiveRoomRepository] = context
                    .read<AppLiveRoomRepository?>();
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      ),
    );
    return found;
  }

  MediaSource sourceWith({
    bool videoDanmaku = false,
    bool liveDanmaku = false,
    bool detail = false,
    bool liveDetail = false,
    bool liveStream = false,
    bool creatorProfile = false,
    bool creatorSearch = false,
  }) => _CapabilitySource(
    'fake',
    SourceCapabilities(
      creator: CreatorCapabilities(
        profile: creatorProfile ? _CreatorProfileSource() : null,
      ),
      search: SearchCapabilities(
        creatorProfiles: creatorSearch ? _CreatorSearchSource() : null,
      ),
      video: VideoCapabilities(
        detail: detail ? _VideoDetailSource() : null,
        danmaku: videoDanmaku
            ? const FakeDanmakuRemoteDataSource(sourceId: 'fake')
            : null,
      ),
      live: LiveCapabilities(
        detail: liveDetail ? _LiveDetailSource() : null,
        stream: liveStream ? _LiveStreamSource() : null,
        danmaku: liveDanmaku
            ? const FakeLiveDanmakuRemoteDataSource(sourceId: 'fake')
            : null,
      ),
    ),
  );

  Future<void> expectDanmakuMatrix(
    WidgetTester tester, {
    required bool videoDanmaku,
    required bool liveDanmaku,
    required bool videoSupported,
    required bool liveSupported,
    DataSourceConfig? config,
  }) async {
    final found = await pumpSource(
      tester,
      sourceWith(videoDanmaku: videoDanmaku, liveDanmaku: liveDanmaku),
      config: config,
    );
    final repository = found[DanmakuRepository] as DanmakuRepository?;
    expect(repository, isNotNull);
    expect(
      await repository!.getDanmaku('v1'),
      videoSupported
          ? isA<Success<List<DanmakuComment>, Exception>>()
          : isA<Error<List<DanmakuComment>, Exception>>(),
    );
    await expectLater(
      repository.liveDanmaku(1),
      liveSupported ? emitsDone : emitsError(isA<UnsupportedError>()),
    );
  }

  testWidgets('injects repositories from the selected source capabilities', (
    tester,
  ) async {
    final found = <Type, Object?>{};
    await tester.pumpWidget(
      buildWithCatalog(
        ServiceSourceProviders(
          source: 'bilibili',
          child: Builder(
            builder: (context) {
              found[MediaSource] = context.read<MediaSource>();
              found[VideoSearchRepository] = context
                  .read<VideoSearchRepository>();
              found[CreatorProfileSearchRepository] = context
                  .read<CreatorProfileSearchRepository>();
              found[SearchSuggestRepository] = context
                  .read<SearchSuggestRepository>();
              found[LiveRoomSearchRepository] = context
                  .read<LiveRoomSearchRepository>();
              found[VideoDetailRepository] = context
                  .read<VideoDetailRepository>();
              found[VideoCommentRepository] = context
                  .read<VideoCommentRepository>();
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    expect(found[MediaSource], isA<MediaSource>());
    expect(found[VideoSearchRepository], isA<AppVideoSearchRepository>());
    expect(
      found[CreatorProfileSearchRepository],
      isA<AppCreatorProfileSearchRepository>(),
    );
    expect(found[SearchSuggestRepository], isA<AppSearchSuggestRepository>());
    expect(found[LiveRoomSearchRepository], isA<AppLiveRoomSearchRepository>());
    expect(found[VideoDetailRepository], isA<AppVideoDetailRepository>());
    expect(found[VideoCommentRepository], isA<AppVideoCommentRepository>());
  });

  testWidgets('injects every YouTube capability the source implements', (
    tester,
  ) async {
    final found = <Type, Object?>{};
    await tester.pumpWidget(
      buildWithCatalog(
        ServiceSourceProviders(
          source: 'youtube',
          child: Builder(
            builder: (context) {
              found[VideoSearchRepository] = context
                  .read<VideoSearchRepository>();
              found[CreatorProfileSearchRepository] = context
                  .read<CreatorProfileSearchRepository>();
              found[SearchSuggestRepository] = context
                  .read<SearchSuggestRepository>();
              found[VideoDetailRepository] = context
                  .read<VideoDetailRepository>();
              found[VideoCommentRepository] = context
                  .read<VideoCommentRepository>();
              found[PlaylistContentRepository] = context
                  .read<PlaylistContentRepository>();
              found[ChannelVideosRepository] = context
                  .read<ChannelVideosRepository>();
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    expect(found[VideoSearchRepository], isA<AppVideoSearchRepository>());
    expect(
      found[CreatorProfileSearchRepository],
      isA<AppCreatorProfileSearchRepository>(),
    );
    expect(found[SearchSuggestRepository], isA<AppSearchSuggestRepository>());
    expect(found[VideoDetailRepository], isA<AppVideoDetailRepository>());
    expect(found[VideoCommentRepository], isA<AppVideoCommentRepository>());
    expect(
      found[PlaylistContentRepository],
      isA<AppPlaylistContentRepository>(),
    );
    expect(found[ChannelVideosRepository], isA<AppChannelVideosRepository>());
  });

  testWidgets('does not inject repositories for absent capabilities', (
    tester,
  ) async {
    final found = <Type, Object?>{};
    await tester.pumpWidget(
      buildWithCatalog(
        ServiceSourceProviders(
          source: 'youtube',
          child: Builder(
            builder: (context) {
              found[LiveRoomSearchRepository] = context
                  .read<LiveRoomSearchRepository?>();
              found[DanmakuRepository] = context.read<DanmakuRepository?>();
              found[ChannelPlaylistsRepository] = context
                  .read<ChannelPlaylistsRepository?>();
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    expect(found[LiveRoomSearchRepository], isNull);
    expect(found[DanmakuRepository], isNull);
    expect(found[ChannelPlaylistsRepository], isNull);
  });

  testWidgets('unknown sources fail before a route child is built', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildWithCatalog(
        ServiceSourceProviders(
          source: 'unknown',
          child: const Text('should not render'),
        ),
      ),
    );

    expect(tester.takeException(), isArgumentError);
    expect(find.text('should not render'), findsNothing);
  });

  testWidgets('empty catalogs do not create source instances', (tester) async {
    final catalog = MediaSourceCatalog(const []);
    await tester.pumpWidget(
      Provider<MediaSourceCatalog>.value(
        value: catalog,
        child: const MaterialApp(home: Text('empty catalog')),
      ),
    );

    expect(find.text('empty catalog'), findsOneWidget);
    expect(catalog.resolvePersisted(null), isNull);
  });

  testWidgets('nested source scopes are rejected', (tester) async {
    await tester.pumpWidget(
      buildWithCatalog(
        ServiceSourceProviders(
          source: 'bilibili',
          child: ServiceSourceProviders(
            source: 'youtube',
            child: const Text('nested scope'),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isStateError);
    expect(find.text('nested scope'), findsNothing);
  });

  testWidgets('route scope closes the source it created', (tester) async {
    late _TrackingSource created;
    final catalog = MediaSourceCatalog([
      MediaSourceDefinition(
        id: 'tracking',
        fallbackName: 'Tracking',
        create: () => created = _TrackingSource(),
      ),
    ]);

    await tester.pumpWidget(
      Provider<MediaSourceCatalog>.value(
        value: catalog,
        child: const MaterialApp(
          home: ServiceSourceProviders(
            source: 'tracking',
            child: Text('mounted'),
          ),
        ),
      ),
    );
    expect(created.closed, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(created.closed, isTrue);
  });

  group('creator profile capability split', () {
    Future<Map<Type, Object?>> pumpCreator(
      WidgetTester tester,
      MediaSource source,
    ) async {
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final found = <Type, Object?>{};
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<MediaSourceCatalog>.value(
              value: MediaSourceCatalog([
                MediaSourceDefinition(
                  id: source.id,
                  fallbackName: 'Fake',
                  create: () => source,
                ),
              ]),
            ),
            Provider<CreatorProfileDao>.value(
              value: database.creatorProfileDao,
            ),
          ],
          child: MaterialApp(
            home: ServiceSourceProviders(
              source: source.id,
              child: Builder(
                builder: (context) {
                  found[CreatorProfileRepository] = context
                      .read<CreatorProfileRepository?>();
                  found[CreatorProfileSearchRepository] = context
                      .read<CreatorProfileSearchRepository?>();
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        ),
      );
      return found;
    }

    testWidgets(
      'direct lookup without search registers and reads the profile',
      (tester) async {
        final found = await pumpCreator(
          tester,
          sourceWith(creatorProfile: true),
        );

        expect(found[CreatorProfileSearchRepository], isNull);
        final repository =
            found[CreatorProfileRepository] as CreatorProfileRepository?;
        expect(repository, isNotNull);
        expect(
          await repository!.getProfile('42'),
          isA<Success<CreatorProfile, Exception>>(),
        );
      },
    );

    testWidgets('search without direct lookup still answers, via fallback', (
      tester,
    ) async {
      final found = await pumpCreator(tester, sourceWith(creatorSearch: true));

      expect(
        found[CreatorProfileSearchRepository],
        isA<CreatorProfileSearchRepository>(),
      );
      final repository =
          found[CreatorProfileRepository] as CreatorProfileRepository?;
      expect(repository, isNotNull);
      expect(
        await repository!.getProfile('42'),
        isA<Success<CreatorProfile, Exception>>(),
      );
    });

    testWidgets('neither capability registers no profile repository', (
      tester,
    ) async {
      final found = await pumpCreator(tester, sourceWith());

      expect(found[CreatorProfileRepository], isNull);
      expect(found[CreatorProfileSearchRepository], isNull);
    });
  });

  group('live view capability split', () {
    testWidgets(
      'detail-only registers a repository whose stream is unavailable',
      (tester) async {
        final found = await pumpSource(tester, sourceWith(liveDetail: true));
        final repository = found[AppLiveRoomRepository];
        expect(repository, isA<AppLiveRoomRepository>());
        repository as AppLiveRoomRepository;

        expect(await repository.getLiveRoomDetail(1), isA<Success>());
        expect(await repository.getLiveRoomStream(1), isA<Error>());
      },
    );

    testWidgets('detail and stream serve both requests', (tester) async {
      final found = await pumpSource(
        tester,
        sourceWith(liveDetail: true, liveStream: true),
      );
      final repository = found[AppLiveRoomRepository];
      expect(repository, isA<AppLiveRoomRepository>());
      repository as AppLiveRoomRepository;

      expect(await repository.getLiveRoomDetail(1), isA<Success>());
      expect(await repository.getLiveRoomStream(1), isA<Success>());
    });

    testWidgets('stream without detail does not register a repository', (
      tester,
    ) async {
      final found = await pumpSource(tester, sourceWith(liveStream: true));

      expect(found[AppLiveRoomRepository], isNull);
    });

    testWidgets('disabling live view removes detail and stream', (
      tester,
    ) async {
      final found = await pumpSource(
        tester,
        sourceWith(liveDetail: true, liveStream: true),
        config: DataSourceConfig().withFeatureEnabled(
          sourceId: 'fake',
          feature: ProductFeature.liveView,
          enabled: false,
        ),
      );

      expect(found[AppLiveRoomRepository], isNull);
    });
  });

  group('danmaku capability matrix', () {
    testWidgets('video-only registers a repository that rejects live', (
      tester,
    ) async {
      await expectDanmakuMatrix(
        tester,
        videoDanmaku: true,
        liveDanmaku: false,
        videoSupported: true,
        liveSupported: false,
      );
    });

    testWidgets('live-only registers a repository that rejects video', (
      tester,
    ) async {
      await expectDanmakuMatrix(
        tester,
        videoDanmaku: false,
        liveDanmaku: true,
        videoSupported: false,
        liveSupported: true,
      );
    });

    testWidgets('both capabilities share one repository', (tester) async {
      await expectDanmakuMatrix(
        tester,
        videoDanmaku: true,
        liveDanmaku: true,
        videoSupported: true,
        liveSupported: true,
      );
    });

    testWidgets('neither capability registers no repository', (tester) async {
      final found = await pumpSource(tester, sourceWith());

      expect(found[DanmakuRepository], isNull);
    });

    testWidgets('disabling video danmaku keeps live danmaku', (tester) async {
      await expectDanmakuMatrix(
        tester,
        videoDanmaku: true,
        liveDanmaku: true,
        videoSupported: false,
        liveSupported: true,
        config: DataSourceConfig().withFeatureEnabled(
          sourceId: 'fake',
          feature: ProductFeature.videoDanmaku,
          enabled: false,
        ),
      );
    });

    testWidgets('disabling live danmaku keeps video danmaku', (tester) async {
      await expectDanmakuMatrix(
        tester,
        videoDanmaku: true,
        liveDanmaku: true,
        videoSupported: true,
        liveSupported: false,
        config: DataSourceConfig().withFeatureEnabled(
          sourceId: 'fake',
          feature: ProductFeature.liveDanmaku,
          enabled: false,
        ),
      );
    });

    testWidgets('a disabled source registers no capability repositories', (
      tester,
    ) async {
      final found = await pumpSource(
        tester,
        sourceWith(videoDanmaku: true, liveDanmaku: true, detail: true),
        config: DataSourceConfig().withSourceEnabled('fake', false),
      );

      expect(found[DanmakuRepository], isNull);
      expect(found[VideoDetailRepository], isNull);
      expect(found[AppLiveRoomRepository], isNull);
    });

    testWidgets('a failing capability read closes the source and rethrows', (
      tester,
    ) async {
      final source = _ThrowingCapabilitiesSource();

      await pumpSource(tester, source);

      expect(tester.takeException(), isStateError);
      expect(source.closed, isTrue);
    });

    testWidgets('a disabled source is still created and closed once', (
      tester,
    ) async {
      final source = _CapabilitySource(
        'fake',
        SourceCapabilities(
          video: VideoCapabilities(
            danmaku: const FakeDanmakuRemoteDataSource(sourceId: 'fake'),
          ),
        ),
      );
      final found = await pumpSource(
        tester,
        source,
        config: DataSourceConfig().withSourceEnabled('fake', false),
      );

      expect(found[DanmakuRepository], isNull);
      expect(source.closed, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      expect(source.closed, isTrue);
      expect(source.closeCount, 1);
    });

    testWidgets('disabling one feature leaves other repositories intact', (
      tester,
    ) async {
      final found = await pumpSource(
        tester,
        sourceWith(videoDanmaku: true, detail: true),
        config: DataSourceConfig().withFeatureEnabled(
          sourceId: 'fake',
          feature: ProductFeature.videoDanmaku,
          enabled: false,
        ),
      );

      expect(found[DanmakuRepository], isNull);
      expect(found[VideoDetailRepository], isNotNull);
    });
  });
}
