import 'dart:async';

import 'package:app/data/repository/local_library_repository.dart';
import 'package:app/domain/content_filter_rules.dart';
import 'package:app/domain/content_filter_rules_repository.dart';
import 'package:app/data/repository/video_comment_repository.dart';
import 'package:app/data/repository/video_detail_repository.dart';
import 'package:app/database/app_database.dart';
import 'package:app/feature/video/bloc/video_bloc.dart';
import 'package:app/feature/video/bloc/video_comment_bloc.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:data/data.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model/model.dart';

import '../helpers/content_filter_test_support.dart';
import '../helpers/preferences_fakes.dart';

class FakeVideoDetailRemoteDataSource() extends VideoDetailRemoteDataSource {
  @override
  String get sourceId => 'fake';

  /// 置为 true 时 [getVideoDetail] 返回失败，用于覆盖加载失败态。
  bool failDetail = false;

  /// 详情失败对象；为 null 时用默认的 offline 异常。
  Exception? detailFailure;

  /// 置为 true 时详情不带互动计数（null），用于覆盖「未知计数」分支。
  bool unknownCounts = false;

  /// 置为未完成的 Completer 时详情请求挂起，用于覆盖「新详情到达前」的中间态。
  Completer<void>? detailGate;

  /// 每次详情请求带的分 P 序号，用于断言外链定位意图到达了能力层。
  final detailPageIndexes = <int?>[];

  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  }) async {
    detailPageIndexes.add(pageIndex);
    final gate = detailGate;
    if (gate != null) await gate.future;
    if (failDetail) {
      return Result.error(detailFailure ?? Exception('offline'));
    }
    final video = VideoModel(
      id: id,
      title: 'Test Video Title $id',
      url: 'https://example.com/$id',
    );
    final creator = CreatorProfile(id: 'creator_1', name: 'Creator 1');
    final detail = VideoDetail(
      video: video,
      creator: creator,
      likeCount: unknownCounts ? null : 10,
      favoriteCount: unknownCounts ? null : 5,
      isLiked: false,
      isFavorited: false,
      isSubscribed: false,
    );
    return Result.success(detail);
  }
}

/// 风控/限流的测试替身。
class const _RateLimited() implements RateLimitedFailure;

class _FailingStreamDataSource() extends MediaStreamRemoteDataSource {
  @override
  String get sourceId => 'failing-stream';

  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String id, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) async => Result.error(Exception('stream offline'));
}

/// 按分 P 分别挂起的详情数据源：让测试决定哪个分 P 的请求先返回。
class _PendingPartDetailDataSource() extends VideoDetailRemoteDataSource {
  @override
  String get sourceId => 'pending-parts';

  final pending = <int?, Completer<Result<VideoDetail, Exception>>>{};

  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  }) {
    final completer = Completer<Result<VideoDetail, Exception>>();
    pending[pageIndex] = completer;
    return completer.future;
  }

  void complete(int? pageIndex, String title) => pending[pageIndex]!.complete(
    Result.success(
      VideoDetail(
        video: VideoModel(
          id: 'BV1',
          title: title,
          url: 'https://example.com/BV1',
        ),
      ),
    ),
  );
}

/// 按分 P 分别挂起的播放地址数据源。
class _PendingPartStreamDataSource() extends MediaStreamRemoteDataSource {
  @override
  String get sourceId => 'pending-stream-parts';

  final pending = <int?, Completer<Result<MediaStream, Exception>>>{};

  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String id, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) {
    final completer = Completer<Result<MediaStream, Exception>>();
    pending[pageIndex] = completer;
    return completer.future;
  }

  void complete(int? pageIndex, String videoUrl) => pending[pageIndex]!
      .complete(Result.success(MediaStream(videoUrl: videoUrl)));
}

/// 按 id 分别挂起的详情数据源：让测试决定哪个请求先返回。
class _PendingDetailDataSource() extends VideoDetailRemoteDataSource {
  @override
  String get sourceId => 'pending';

  final pending = <String, Completer<Result<VideoDetail, Exception>>>{};

  /// 永不完成的数据源，用于覆盖超时。
  bool hang = false;

  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  }) {
    if (hang) return Completer<Result<VideoDetail, Exception>>().future;
    final completer = Completer<Result<VideoDetail, Exception>>();
    pending[id] = completer;
    return completer.future;
  }

  void complete(String id) {
    pending[id]!.complete(
      Result.success(
        VideoDetail(
          video: VideoModel(
            id: id,
            title: 'Detail $id',
            url: 'https://example.com/$id',
          ),
        ),
      ),
    );
  }
}

/// 本地写入必然失败的资料库：验证写失败会回滚乐观更新并上报失败类别。
///
/// 只覆写写方法，读方法仍走真实 DAO——测试里不存在的书签/订阅读出来就是
/// false，与「还没收藏过」的初始状态一致。
class _RejectingLocalLibrary({
  required super.bookmarksDao,
  required super.watchLaterDao,
  required super.subscriptionsDao,
  required super.playlistsDao,
}) extends LocalLibraryRepository {
  @override
  Future<void> setBookmark({
    required String sourceId,
    required VideoModel video,
    required bool bookmarked,
  }) async => throw Exception('local write rejected');

  @override
  Future<void> setSubscription({
    required String sourceId,
    required CreatorProfile creator,
    required bool subscribed,
  }) async => throw Exception('local write rejected');
}

class FakeVideoCommentRemoteDataSource() extends VideoCommentRemoteDataSource {
  @override
  String get sourceId => 'fake';

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async {
    final comment = VideoComment(
      id: 'c1',
      authorName: 'User 1',
      content: 'Comment 1',
      replies: [
        VideoComment(id: 'r1', authorName: 'Reply 1', content: 'Preview reply'),
      ],
      replyCount: 3,
    );
    return Result.success(
      Page<VideoComment>(number: page, totalPages: 2, data: [comment]),
    );
  }
}

/// 首屏评论永不返回，用于覆盖超时。
class _HangingVideoCommentRemoteDataSource()
    extends VideoCommentRemoteDataSource {
  @override
  String get sourceId => 'hanging';

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) => Completer<Result<Page<VideoComment>, Exception>>().future;
}

class FakeVideoCommentRepliesRemoteDataSource()
    extends VideoCommentRepliesRemoteDataSource {
  @override
  String get sourceId => 'fake';

  final calls = <(String, String, int, int)>[];

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async {
    calls.add((videoId, rootCommentId, page, pageSize));
    return Result.success(
      Page<VideoComment>(
        number: page,
        totalPages: 2,
        data: [
          if (page == 1)
            VideoComment(
              id: 'r1',
              authorName: 'Reply 1',
              content: 'Preview reply',
            ),
          if (page == 1)
            VideoComment(id: 'r2', authorName: 'Reply 2', content: 'Reply 2')
          else
            VideoComment(id: 'r3', authorName: 'Reply 3', content: 'Reply 3'),
        ],
      ),
    );
  }
}

class _SwitchingVideoCommentRepository() implements VideoCommentRepository {
  final staleResult = Completer<Result<Page<VideoComment>, Exception>>();

  @override
  bool get supportsReplies => true;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) {
    if (videoId == 'old') return staleResult.future;
    return Future.value(
      Result.success(
        Page<VideoComment>(
          number: page,
          totalPages: 1,
          data: [
            VideoComment(id: 'new-comment', authorName: 'New', content: 'new'),
          ],
        ),
      ),
    );
  }

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.error(Exception('unused'));
}

/// 中立的限流拒绝，用于验证 bloc 把原始失败对象透传到 state。
class _TestRateLimitedFailure() implements RateLimitedFailure;

/// 首屏评论总是返回一次风控/限流拒绝。
class _RateLimitedVideoCommentRepository(final Exception failure)
    implements VideoCommentRepository {
  @override
  bool get supportsReplies => true;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.error(failure);

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.error(failure);
}

void main() {
  group('VideoBloc Tests', () {
    late FakeVideoDetailRemoteDataSource fakeDataSource;
    late AppVideoDetailRepository detailRepo;
    late AppDatabase database;
    late LocalLibraryRepository localLibrary;
    late VideoBloc videoBloc;

    setUp(() {
      fakeDataSource = FakeVideoDetailRemoteDataSource();
      detailRepo = AppVideoDetailRepository(fakeDataSource);
      database = AppDatabase(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );
      localLibrary = LocalLibraryRepository(
        bookmarksDao: database.bookmarksDao,
        watchLaterDao: database.watchLaterDao,
        subscriptionsDao: database.subscriptionsDao,
        playlistsDao: database.playlistsDao,
      );
      // 默认 bloc 不带本地资料库：覆盖「收藏/关注没有本地能力」的场景。
      videoBloc = VideoBloc(repository: detailRepo);
    });

    tearDown(() async {
      await videoBloc.close();
      await database.close();
    });

    /// 带本地资料库的 bloc：收藏与关注只写这里。
    VideoBloc localCapableBloc({LocalLibraryRepository? library}) {
      final bloc = VideoBloc(
        repository: detailRepo,
        localLibraryRepository: library ?? localLibrary,
        sourceId: fakeDataSource.sourceId,
      );
      addTearDown(bloc.close);
      return bloc;
    }

    test('Initial state is correct', () {
      expect(videoBloc.state, const VideoState());
    });

    test(
      'content filter rules update and release subscription on close',
      () async {
        final preferences = useInMemoryPreferences();
        final rulesRepository = ContentFilterRulesRepository(preferences);
        final spoiler = ContentFilterRules.fromKeywords(['spoiler']);
        await saveFilterRules(rulesRepository, spoiler);
        final bloc = VideoBloc(
          repository: detailRepo,
          contentFilterRulesRepository: rulesRepository,
        );
        addTearDown(() async {
          if (!bloc.isClosed) await bloc.close();
        });

        await waitForFilterCondition(
          () => bloc.state.contentFilterRules == spoiler,
        );
        await saveFilterRules(rulesRepository, ContentFilterRules.empty);
        await waitForFilterCondition(
          () => bloc.state.contentFilterRules == ContentFilterRules.empty,
        );

        await bloc.close();
        await saveFilterRules(rulesRepository, spoiler);
        await settleFilterBloc();
        expect(bloc.state.contentFilterRules, ContentFilterRules.empty);
      },
    );

    test('actionFailure participates in equality', () {
      // Equatable 按 props 去重：actionFailure 若不在 props 里，换了类别的两次
      // 失败会被判为同一个状态，BlocListener 的 listenWhen 收不到变化。同类失败
      // 连续出现的情况由处理器先清空再上报覆盖（见下方「重复点击」用例）。
      const base = VideoState();

      expect(base, const VideoState());
      expect(
        base,
        isNot(const VideoState(actionFailure: VideoActionFailure.favorite)),
      );
      // copyWith 对三个错误字段都是「不传即保留，传 null 才清空」：详情、
      // 播放地址与写操作各自 emit，任何一次 emit 都不该顺手清掉别人的失败原因。
      expect(base.copyWith(isLoading: true).actionFailure, isNull);
      expect(
        base.copyWith(actionFailure: VideoActionFailure.favorite).actionFailure,
        VideoActionFailure.favorite,
      );
      expect(
        base
            .copyWith(actionFailure: VideoActionFailure.favorite)
            .copyWith(isLoading: true)
            .actionFailure,
        VideoActionFailure.favorite,
      );
      expect(
        base
            .copyWith(actionFailure: VideoActionFailure.favorite)
            .copyWith(actionFailure: null)
            .actionFailure,
        isNull,
      );
    });

    test(
      'preserves the detail failure object for rate-limit detection',
      () async {
        final failure = _RateLimited();
        fakeDataSource
          ..failDetail = true
          ..detailFailure = failure;

        videoBloc.add(const LoadVideoDetail('BV1limited'));

        final failed = await videoBloc.stream.firstWhere(
          (s) => s.error != null,
        );
        expect(failed.detailFailure, same(failure));
      },
    );

    test(
      'LoadVideoDetail forwards the requested part to the capability',
      () async {
        videoBloc.add(const LoadVideoDetail('BV1parts', pageIndex: 3));

        await videoBloc.stream.firstWhere((s) => s.videoDetail != null);

        expect(fakeDataSource.detailPageIndexes, [3]);
      },
    );

    test('a late detail response for the previous part does not win', () async {
      // 换分 P 与换视频一样会重发详情：旧分 P 的请求晚到，若照样写状态，
      // 章节就会又变回上一集的看点。
      final parts = _PendingPartDetailDataSource();
      final bloc = VideoBloc(
        repository: AppVideoDetailRepository(
          parts,
          _PendingPartStreamDataSource(),
        ),
      );
      addTearDown(bloc.close);

      bloc.add(const LoadVideoDetail('BV1', pageIndex: 3));
      await pumpEventQueue();
      bloc.add(const LoadVideoDetail('BV1', pageIndex: 4));
      await pumpEventQueue();

      parts.complete(4, 'part four');
      await pumpEventQueue();
      expect(bloc.state.videoDetail?.video.title, 'part four');

      parts.complete(3, 'part three');
      await pumpEventQueue();
      expect(bloc.state.videoDetail?.video.title, 'part four');
    });

    test('a late stream response for the previous part does not win', () async {
      // 播放地址同理：旧分 P 的地址晚到会把画面换成用户没选的那一集。
      final streams = _PendingPartStreamDataSource();
      final bloc = VideoBloc(
        repository: AppVideoDetailRepository(
          _PendingPartDetailDataSource(),
          streams,
        ),
      );
      addTearDown(bloc.close);

      bloc.add(const LoadMediaStream('BV1', pageIndex: 3));
      await pumpEventQueue();
      bloc.add(const LoadMediaStream('BV1', pageIndex: 4));
      await pumpEventQueue();

      streams.complete(4, 'https://example.com/part-four.m4s');
      await pumpEventQueue();
      expect(
        bloc.state.mediaStream?.videoUrl,
        'https://example.com/part-four.m4s',
      );

      streams.complete(3, 'https://example.com/part-three.m4s');
      await pumpEventQueue();
      expect(
        bloc.state.mediaStream?.videoUrl,
        'https://example.com/part-four.m4s',
      );
    });

    blocTest<VideoBloc, VideoState>(
      'LoadVideoDetail loads video detail successfully',
      build: () => VideoBloc(repository: detailRepo),
      act: (bloc) => bloc.add(const LoadVideoDetail('test_id')),
      expect: () => [
        const VideoState(isLoading: true, videoId: 'test_id'),
        predicate<VideoState>(
          (state) =>
              !state.isLoading &&
              state.videoDetail != null &&
              state.videoDetail!.video.id == 'test_id',
        ),
      ],
    );

    test(
      'switching videos drops the previous detail until the new one lands',
      () async {
        // 页头直接读 videoDetail。换视频时若保留旧详情，新请求回来之前页头会
        // 继续显示上一个视频的标题、播放量与版权。
        videoBloc.add(const LoadVideoDetail('first'));
        await videoBloc.stream.firstWhere((s) => s.videoDetail != null);

        final seen = <VideoState>[];
        final subscription = videoBloc.stream.listen(seen.add);
        addTearDown(subscription.cancel);

        final gate = Completer<void>();
        fakeDataSource.detailGate = gate;
        videoBloc.add(const LoadVideoDetail('second'));
        await pumpEventQueue();

        expect(seen.last.videoId, 'second');
        expect(seen.last.isLoading, isTrue);
        expect(seen.last.videoDetail, isNull);

        gate.complete();
        await pumpEventQueue();
        fakeDataSource.detailGate = null;

        expect(seen.last.videoDetail?.video.id, 'second');
      },
    );

    test('switching videos drops the previous stream failure', () async {
      // 换视频时若保留上一个视频的 streamError/streamFailure，播放器会继续
      // 显示旧错误（甚至旧的风控倒计时），新视频的详情还没回来就无路可走。
      final bloc = VideoBloc(
        repository: AppVideoDetailRepository(
          fakeDataSource,
          _FailingStreamDataSource(),
        ),
      );
      addTearDown(bloc.close);

      bloc.add(const LoadVideoDetail('BV1old'));
      await bloc.stream.firstWhere((s) => s.videoDetail != null);

      bloc.add(const LoadMediaStream('BV1old'));
      await bloc.stream.firstWhere((s) => s.streamError != null);
      expect(bloc.state.streamFailure, isNotNull);

      final gate = Completer<void>();
      fakeDataSource.detailGate = gate;
      bloc.add(const LoadVideoDetail('BV1new'));
      await pumpEventQueue();

      expect(bloc.state.streamError, isNull);
      expect(bloc.state.streamFailure, isNull);

      gate.complete();
      await pumpEventQueue();
      fakeDataSource.detailGate = null;
    });

    test(
      'a detail retry keeps the stream error so the player keeps its retry',
      () async {
        // 详情与播放地址是两个独立请求。详情重试若把 streamError 清掉，
        // 播放器既没有地址也没有错误，只会一直转圈且没有重试入口。
        final bloc = VideoBloc(
          repository: AppVideoDetailRepository(
            fakeDataSource,
            _FailingStreamDataSource(),
          ),
        );
        addTearDown(bloc.close);

        bloc.add(const LoadMediaStream('BV1stream'));
        await bloc.stream.firstWhere((s) => s.streamError != null);

        fakeDataSource.failDetail = true;
        bloc.add(const LoadVideoDetail('BV1stream'));
        await bloc.stream.firstWhere((s) => s.error != null);

        fakeDataSource.failDetail = false;
        bloc.add(const LoadVideoDetail('BV1stream'));
        final recovered = await bloc.stream.firstWhere(
          (s) => s.videoDetail != null,
        );

        expect(recovered.error, isNull);
        expect(recovered.streamError, isNotNull);
      },
    );

    test(
      'a failed load keeps the video id so the error state can retry',
      () async {
        fakeDataSource.failDetail = true;

        videoBloc.add(const LoadVideoDetail('BV1retry'));

        await expectLater(
          videoBloc.stream,
          emitsInOrder([
            const VideoState(isLoading: true, videoId: 'BV1retry'),
            predicate<VideoState>(
              (state) =>
                  !state.isLoading &&
                  state.error != null &&
                  state.videoId == 'BV1retry',
            ),
          ]),
        );
      },
    );

    test('an older detail response never overwrites a newer one', () async {
      final source = _PendingDetailDataSource();
      final bloc = VideoBloc(repository: AppVideoDetailRepository(source));
      addTearDown(bloc.close);

      bloc.add(const LoadVideoDetail('BV1old'));
      await pumpEventQueue();
      bloc.add(const LoadVideoDetail('BV1new'));
      await pumpEventQueue();

      // 新请求先返回，旧请求后返回：旧结果必须被丢弃。
      source.complete('BV1new');
      await pumpEventQueue();
      source.complete('BV1old');
      await pumpEventQueue();

      expect(bloc.state.videoId, 'BV1new');
      expect(bloc.state.videoDetail?.video.id, 'BV1new');
      expect(bloc.state.error, isNull);
    });

    test(
      'a detail request that never completes ends in a retryable error',
      () async {
        final source = _PendingDetailDataSource()..hang = true;
        final bloc = VideoBloc(
          repository: AppVideoDetailRepository(source),
          detailTimeout: const Duration(milliseconds: 20),
        );
        addTearDown(bloc.close);

        bloc.add(const LoadVideoDetail('BV1hang'));

        final failed = await bloc.stream.firstWhere((s) => s.error != null);
        expect(failed.isLoading, isFalse);
        // 保留 videoId，错误态才有可用的重试目标。
        expect(failed.videoId, 'BV1hang');
      },
    );

    test('ToggleVideoFavorite writes a local bookmark only', () async {
      final bloc = localCapableBloc();
      bloc.add(const LoadVideoDetail('test_id'));
      await bloc.stream.firstWhere((s) => !s.isLoading);
      final loaded = bloc.state.videoDetail!;

      bloc.add(const ToggleVideoFavorite());
      await expectLater(
        bloc.stream,
        emits(predicate<VideoState>((s) => s.videoDetail!.isFavorited == true)),
      );
      await pumpEventQueue();

      expect(
        await localLibrary.isBookmarked(fakeDataSource.sourceId, 'test_id'),
        isTrue,
      );
      // 收藏数是来源给的平台计数：本地书签不改变它。
      expect(bloc.state.videoDetail!.favoriteCount, loaded.favoriteCount);

      bloc.add(const ToggleVideoFavorite());
      await expectLater(
        bloc.stream,
        emits(
          predicate<VideoState>((s) => s.videoDetail!.isFavorited == false),
        ),
      );
      await pumpEventQueue();

      expect(
        await localLibrary.isBookmarked(fakeDataSource.sourceId, 'test_id'),
        isFalse,
      );
    });

    test('a local bookmark leaves an unknown platform count null', () async {
      // 来源不提供计数时（YouTube 详情不解析互动计数），收藏本地书签不能把
      // null 变成 +1 再显示成 0：未知仍然是未知。
      fakeDataSource.unknownCounts = true;
      final bloc = localCapableBloc();
      bloc.add(const LoadVideoDetail('test_id'));
      await bloc.stream.firstWhere((s) => !s.isLoading);
      expect(bloc.state.videoDetail!.favoriteCount, isNull);

      bloc.add(const ToggleVideoFavorite());
      await expectLater(
        bloc.stream,
        emits(predicate<VideoState>((s) => s.videoDetail!.isFavorited == true)),
      );

      expect(bloc.state.videoDetail!.favoriteCount, isNull);
    });

    test('ToggleCreatorSubscribe writes a local subscription only', () async {
      final bloc = localCapableBloc();
      bloc.add(const LoadVideoDetail('test_id'));
      await bloc.stream.firstWhere((s) => !s.isLoading);

      bloc.add(const ToggleCreatorSubscribe());
      await expectLater(
        bloc.stream,
        emits(predicate<VideoState>((s) => s.videoDetail!.isSubscribed)),
      );
      await pumpEventQueue();

      expect(
        await localLibrary.isSubscribed(fakeDataSource.sourceId, 'creator_1'),
        isTrue,
      );

      bloc.add(const ToggleCreatorSubscribe());
      await expectLater(
        bloc.stream,
        emits(predicate<VideoState>((s) => !s.videoDetail!.isSubscribed)),
      );
      await pumpEventQueue();

      expect(
        await localLibrary.isSubscribed(fakeDataSource.sourceId, 'creator_1'),
        isFalse,
      );
    });

    test('favorite without a local library reports the capability instead of '
        'touching the platform', () async {
      // 只读客户端没有平台写路径（docs/product-boundary.md §3）。本地资料库
      // 不在作用域里时收藏无处落地：不做乐观更新，也不退回远端写，而是上报
      // 「本地能力不可用」，让用户知道操作没有保存。
      videoBloc.add(const LoadVideoDetail('test_id'));
      await videoBloc.stream.firstWhere((s) => !s.isLoading);
      final loaded = videoBloc.state.videoDetail!;

      videoBloc.add(const ToggleVideoFavorite());
      await expectLater(
        videoBloc.stream,
        emits(
          predicate<VideoState>(
            (s) =>
                s.actionFailure == VideoActionFailure.localLibraryUnavailable &&
                s.videoDetail!.isFavorited == loaded.isFavorited,
          ),
        ),
      );
      expect(videoBloc.state.videoDetail!.favoriteCount, loaded.favoriteCount);
    });

    test('a repeated unavailable favorite is reported again', () async {
      // 连点两次必须提示两次：处理器先清空上一次的类别，再上报新的失败，
      // 否则 Equatable 会丢掉第二次 emit，BlocListener 收不到变化。
      videoBloc.add(const LoadVideoDetail('test_id'));
      await videoBloc.stream.firstWhere((s) => !s.isLoading);

      videoBloc.add(const ToggleVideoFavorite());
      await videoBloc.stream.firstWhere(
        (s) => s.actionFailure == VideoActionFailure.localLibraryUnavailable,
      );

      videoBloc.add(const ToggleVideoFavorite());
      await expectLater(
        videoBloc.stream.where((s) => s.actionFailure != null),
        emits(
          predicate<VideoState>(
            (s) =>
                s.actionFailure == VideoActionFailure.localLibraryUnavailable,
          ),
        ),
      );
    });

    test('subscribe without a local library reports the capability', () async {
      videoBloc.add(const LoadVideoDetail('test_id'));
      await videoBloc.stream.firstWhere((s) => !s.isLoading);
      final loaded = videoBloc.state.videoDetail!;

      videoBloc.add(const ToggleCreatorSubscribe());
      await expectLater(
        videoBloc.stream,
        emits(
          predicate<VideoState>(
            (s) =>
                s.actionFailure == VideoActionFailure.localLibraryUnavailable &&
                s.videoDetail!.isSubscribed == loaded.isSubscribed,
          ),
        ),
      );
    });

    test(
      'AppVideoDetailRepository returns error when no remote data source',
      () async {
        final repoWithoutSource = AppVideoDetailRepository();
        final result = await repoWithoutSource.getVideoDetail('test_id');
        expect(result.isError(), isTrue);
      },
    );

    // A failed local write must roll the optimistic update back. These handlers
    // used to discard the `Result` the repository returned, so a rejected write
    // left the button lit with nothing persisted and no message shown. They also
    // used to report the failure through `error`, but that field drives the
    // full-page "load failed" replacement in VideoInfoView; a write failure has
    // to use `actionFailure` instead or the user is shown a load error for an
    // action that succeeded in loading.
    test(
      'a failed favorite write rolls back and reports actionFailure',
      () async {
        final bloc = localCapableBloc(
          library: _RejectingLocalLibrary(
            bookmarksDao: database.bookmarksDao,
            watchLaterDao: database.watchLaterDao,
            subscriptionsDao: database.subscriptionsDao,
            playlistsDao: database.playlistsDao,
          ),
        );

        bloc.add(const LoadVideoDetail('test_id'));
        await bloc.stream.firstWhere((s) => !s.isLoading);
        final loaded = bloc.state.videoDetail!;

        bloc.add(const ToggleVideoFavorite());
        await expectLater(
          bloc.stream,
          emits(
            predicate<VideoState>((s) => s.videoDetail!.isFavorited == true),
          ),
        );

        await pumpEventQueue();

        expect(bloc.state.videoDetail!.isFavorited, isFalse);
        expect(bloc.state.videoDetail!.favoriteCount, loaded.favoriteCount);
        expect(bloc.state.actionFailure, VideoActionFailure.favorite);
        // The load-failure channel must stay clean, or the whole detail page is
        // replaced by "视频加载失败" for a failed bookmark.
        expect(bloc.state.error, isNull);
      },
    );

    test(
      'a failed subscribe write rolls back and reports actionFailure',
      () async {
        final bloc = localCapableBloc(
          library: _RejectingLocalLibrary(
            bookmarksDao: database.bookmarksDao,
            watchLaterDao: database.watchLaterDao,
            subscriptionsDao: database.subscriptionsDao,
            playlistsDao: database.playlistsDao,
          ),
        );

        bloc.add(const LoadVideoDetail('test_id'));
        await bloc.stream.firstWhere((s) => !s.isLoading);

        bloc.add(const ToggleCreatorSubscribe());
        await expectLater(
          bloc.stream,
          emits(predicate<VideoState>((s) => s.videoDetail!.isSubscribed)),
        );

        await pumpEventQueue();

        expect(bloc.state.videoDetail!.isSubscribed, isFalse);
        expect(bloc.state.actionFailure, VideoActionFailure.follow);
        expect(bloc.state.error, isNull);
      },
    );

    test(
      'a rejected write clears the previous actionFailure on the next toggle',
      () async {
        final bloc = localCapableBloc(
          library: _RejectingLocalLibrary(
            bookmarksDao: database.bookmarksDao,
            watchLaterDao: database.watchLaterDao,
            subscriptionsDao: database.subscriptionsDao,
            playlistsDao: database.playlistsDao,
          ),
        );

        bloc.add(const LoadVideoDetail('test_id'));
        await bloc.stream.firstWhere((s) => !s.isLoading);

        bloc.add(const ToggleVideoFavorite());
        await pumpEventQueue();
        expect(bloc.state.actionFailure, VideoActionFailure.favorite);

        // The next toggle first clears the stale category, then emits the
        // optimistic state; neither may carry the old message forward, or a
        // later successful toggle still shows the previous failure.
        bloc.add(const ToggleVideoFavorite());
        await expectLater(
          bloc.stream,
          emitsInOrder([
            predicate<VideoState>((s) => s.actionFailure == null),
            predicate<VideoState>(
              (s) =>
                  s.videoDetail!.isFavorited == true && s.actionFailure == null,
            ),
          ]),
        );
      },
    );
  });

  group('VideoCommentBloc Tests', () {
    late AppVideoCommentRepository commentRepo;
    late VideoCommentBloc commentBloc;
    late FakeVideoCommentRepliesRemoteDataSource repliesDataSource;

    setUp(() {
      repliesDataSource = FakeVideoCommentRepliesRemoteDataSource();
      commentRepo = AppVideoCommentRepository(
        FakeVideoCommentRemoteDataSource(),
        repliesDataSource,
      );
      commentBloc = VideoCommentBloc(repository: commentRepo);
    });

    tearDown(() {
      commentBloc.close();
    });

    test('Initial state is correct', () {
      expect(commentBloc.state, const VideoCommentState());
    });

    test('copyWith preserves error unless explicitly cleared', () {
      const state = VideoCommentState(error: 'old error');

      expect(state.copyWith(isLoading: true).error, 'old error');
      expect(state.copyWith(error: null).error, isNull);
      expect(
        () => state.copyWith(error: const Object()),
        throwsA(isA<TypeError>()),
      );
    });

    test(
      'keeps the raw failure so the view can classify rate limiting',
      () async {
        final failure = _TestRateLimitedFailure();
        final bloc = VideoCommentBloc(
          repository: _RateLimitedVideoCommentRepository(failure),
        );
        addTearDown(bloc.close);

        bloc.add(const LoadVideoComments('video-1'));

        final failed = await bloc.stream.firstWhere((s) => s.error != null);
        expect(failed.failure, same(failure));
        expect(failed.isLoading, isFalse);
        expect(failed.videoId, 'video-1');
      },
    );

    test('a comment request that never completes ends in an error', () async {
      final bloc = VideoCommentBloc(
        repository: AppVideoCommentRepository(
          _HangingVideoCommentRemoteDataSource(),
        ),
        loadTimeout: const Duration(milliseconds: 20),
      );
      addTearDown(bloc.close);

      bloc.add(const LoadVideoComments('BV1hang'));

      final failed = await bloc.stream.firstWhere((s) => s.error != null);
      expect(failed.isLoading, isFalse);
      expect(failed.videoId, 'BV1hang');
    });

    blocTest<VideoCommentBloc, VideoCommentState>(
      'LoadVideoComments fetches first page of comments',
      build: () => VideoCommentBloc(repository: commentRepo),
      act: (bloc) => bloc.add(const LoadVideoComments('test_id')),
      expect: () => [
        predicate<VideoCommentState>(
          (s) => s.isLoading && s.videoId == 'test_id',
        ),
        predicate<VideoCommentState>(
          (s) =>
              !s.isLoading &&
              s.comments.isNotEmpty &&
              s.currentPage == 1 &&
              s.hasMore == true,
        ),
      ],
    );

    test('ignores a comment response from a previous video', () async {
      final repository = _SwitchingVideoCommentRepository();
      final bloc = VideoCommentBloc(repository: repository);
      addTearDown(bloc.close);

      bloc.add(const LoadVideoComments('old'));
      await bloc.stream.firstWhere(
        (state) => state.isLoading && state.videoId == 'old',
      );

      bloc.add(const LoadVideoComments('new'));
      await bloc.stream.firstWhere(
        (state) => !state.isLoading && state.videoId == 'new',
      );

      repository.staleResult.complete(
        Result.success(
          Page<VideoComment>(
            number: 1,
            totalPages: 1,
            data: [
              VideoComment(id: 'stale', authorName: 'Old', content: 'old'),
            ],
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(bloc.state.videoId, 'new');
      expect(bloc.state.comments.single.id, 'new-comment');
    });

    test(
      'expanding replies keeps the preview and loads the first page',
      () async {
        commentBloc.add(const LoadVideoComments('test_id'));
        await commentBloc.stream.firstWhere((s) => !s.isLoading);

        commentBloc.add(const ToggleCommentReplies('c1'));
        await commentBloc.stream.firstWhere(
          (s) => s.replyStates['c1']?.hasLoaded == true,
        );

        final replies = commentBloc.state.replyStates['c1']!;
        expect(replies.isExpanded, isTrue);
        expect(replies.replies.map((reply) => reply.id), ['r1', 'r2']);
        expect(repliesDataSource.calls, [('test_id', 'c1', 1, 20)]);
      },
    );

    test(
      'reply pagination is keyed by root comment and deduplicates previews',
      () async {
        commentBloc.add(const LoadVideoComments('test_id'));
        await commentBloc.stream.firstWhere((s) => !s.isLoading);
        commentBloc.add(const ToggleCommentReplies('c1'));
        await commentBloc.stream.firstWhere(
          (s) => s.replyStates['c1']?.hasLoaded == true,
        );

        commentBloc.add(const FetchNextCommentRepliesPage('c1'));
        await commentBloc.stream.firstWhere(
          (s) => s.replyStates['c1']?.currentPage == 2,
        );

        final replies = commentBloc.state.replyStates['c1']!;
        expect(replies.replies.map((reply) => reply.id), ['r1', 'r2', 'r3']);
        expect(repliesDataSource.calls, [
          ('test_id', 'c1', 1, 20),
          ('test_id', 'c1', 2, 20),
        ]);
      },
    );

    test(
      'collapsing replies keeps the loaded state for the next expansion',
      () async {
        commentBloc.add(const LoadVideoComments('test_id'));
        await commentBloc.stream.firstWhere((s) => !s.isLoading);
        commentBloc.add(const ToggleCommentReplies('c1'));
        await commentBloc.stream.firstWhere(
          (s) => s.replyStates['c1']?.hasLoaded == true,
        );

        commentBloc.add(const ToggleCommentReplies('c1'));
        await commentBloc.stream.firstWhere(
          (s) => s.replyStates['c1']?.isExpanded == false,
        );

        final replies = commentBloc.state.replyStates['c1']!;
        expect(replies.replies, hasLength(2));
        expect(replies.hasLoaded, isTrue);
        expect(repliesDataSource.calls, [('test_id', 'c1', 1, 20)]);
      },
    );

    test(
      'AppVideoCommentRepository returns error when no remote data source',
      () async {
        final repoWithoutSource = AppVideoCommentRepository();
        final result = await repoWithoutSource.getVideoComments('test_id');
        expect(result.isError(), isTrue);
      },
    );
  });
}
