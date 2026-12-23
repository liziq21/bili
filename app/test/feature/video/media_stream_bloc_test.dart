import 'package:app/data/repository/video_detail_repository.dart';
import 'package:app/feature/video/bloc/video_bloc.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model/model.dart';

/// 只实现播放地址能力、其余返回错误的假数据源。
///
/// 播放地址与详情是两条独立能力，测试要分别覆盖「有详情无地址」「有地址
/// 无详情」两种组合，故本类刻意不实现详情接口。
class FakeMediaStreamRemoteDataSource() extends MediaStreamRemoteDataSource {
  @override
  String get sourceId => 'fake';

  /// 记录收到的 videoId、preferHeight 与分 P 序号，验证透传。
  final List<(String, int?, int?)> requests = [];

  /// 是否对下一次请求返回失败。
  bool failNext = false;

  /// 指定下一次请求返回的失败对象；为 null 时按 [failNext] 决定。
  Exception? nextFailure;

  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String videoId, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) async {
    requests.add((videoId, preferHeight, pageIndex));
    final failure = nextFailure;
    if (failure != null) {
      return Result.error(failure);
    }
    if (failNext) {
      return Result.error(Exception('签名过期'));
    }
    return Result.success(
      MediaStream(
        videoUrl: 'https://cdn.example.com/$videoId.m4s',
        headers: const {'Referer': 'https://www.bilibili.com'},
      ),
    );
  }
}

/// 风控/限流的测试替身。
class const _RateLimited() implements RateLimitedFailure;

void main() {
  group('VideoBloc LoadMediaStream', () {
    late FakeMediaStreamRemoteDataSource fakeStreamSource;
    late AppVideoDetailRepository detailRepo;
    late VideoBloc videoBloc;

    setUp(() {
      fakeStreamSource = FakeMediaStreamRemoteDataSource();
      detailRepo = AppVideoDetailRepository(null, fakeStreamSource);
      videoBloc = VideoBloc(repository: detailRepo);
    });

    tearDown(() {
      videoBloc.close();
    });

    test(
      'emits the resolved MediaStream and keeps the detail untouched',
      () async {
        videoBloc.add(const LoadMediaStream('BV123'));

        await expectLater(
          videoBloc.stream,
          emitsInOrder([
            predicate<VideoState>(
              (state) => state.mediaStream == null && state.streamError == null,
              '先清空上次的地址错误',
            ),
            predicate<VideoState>(
              (state) =>
                  state.mediaStream != null &&
                  state.mediaStream!.videoUrl ==
                      'https://cdn.example.com/BV123.m4s',
            ),
          ]),
        );

        // 地址失败不该影响详情与错误通道：简介与评论仍可看。
        expect(videoBloc.state.error, isNull);
        expect(videoBloc.state.videoDetail, isNull);
        expect(fakeStreamSource.requests.single, ('BV123', null, null));
      },
    );

    test('forwards preferHeight to the data source', () async {
      fakeStreamSource.failNext = false;
      videoBloc.add(const LoadMediaStream('BV123'));

      await expectLater(
        videoBloc.stream,
        emitsInOrder([
          predicate<VideoState>((state) => state.streamError == null),
          predicate<VideoState>((state) => state.mediaStream != null),
        ]),
      );

      expect(fakeStreamSource.requests.single, ('BV123', null, null));
    });

    test('forwards the part number to the data source', () async {
      videoBloc.add(const LoadMediaStream('BV123', pageIndex: 3));

      await expectLater(
        videoBloc.stream,
        emitsInOrder([
          predicate<VideoState>((state) => state.streamError == null),
          predicate<VideoState>((state) => state.mediaStream != null),
        ]),
      );

      expect(fakeStreamSource.requests.single, ('BV123', null, 3));
    });

    test(
      'reports the failure without touching the detail error channel',
      () async {
        fakeStreamSource.failNext = true;
        videoBloc.add(const LoadMediaStream('BV123'));

        await expectLater(
          videoBloc.stream,
          emitsInOrder([
            predicate<VideoState>((state) => state.streamError == null),
            predicate<VideoState>(
              (state) =>
                  state.mediaStream == null &&
                  state.streamError != null &&
                  state.streamError!.contains('签名过期'),
            ),
          ]),
        );

        // 关键判据：地址失败没有污染整页错误通道。
        expect(videoBloc.state.error, isNull);
        expect(videoBloc.state.isLoading, isFalse);
      },
    );

    test(
      'preserves the stream failure object for rate-limit detection',
      () async {
        final failure = _RateLimited();
        fakeStreamSource.nextFailure = failure;
        videoBloc.add(const LoadMediaStream('BV123'));

        final failed = await videoBloc.stream.firstWhere(
          (state) => state.streamError != null,
        );

        expect(failed.streamFailure, same(failure));
      },
    );

    test('mediaStream and streamError participate in equality', () {
      // 与既有 actionFailure 同一形态：字段不在 props 里时，两次相同失败
      // 会被判同一个状态，BlocListener 收不到第二次变化。
      const base = VideoState();

      expect(base, isNot(const VideoState(streamError: '签名过期')));
      expect(base.copyWith(mediaStream: null).mediaStream, isNull);
      // copyWith 对 streamError 是不传即保留、传 null 才清空：详情重试
      // 不该顺手清掉地址失败的原因。
      expect(base.copyWith(streamError: '签名过期').streamError, '签名过期');
      expect(base.copyWith(streamError: '签名过期').copyWith().streamError, '签名过期');
      expect(
        base
            .copyWith(streamError: '签名过期')
            .copyWith(streamError: null)
            .streamError,
        isNull,
      );
    });
  });

  group('AppVideoDetailRepository getMediaStream', () {
    test('returns error when the source has no stream capability', () async {
      final repo = AppVideoDetailRepository(null, null);

      final result = await repo.getMediaStream('BV123');

      expect(result.isError(), isTrue);
    });

    test('delegates to the stream data source', () async {
      final source = FakeMediaStreamRemoteDataSource();
      final repo = AppVideoDetailRepository(null, source);

      final result = await repo.getMediaStream('BV123', preferHeight: 720);

      expect(result.isSuccess(), isTrue);
      expect(source.requests.single, ('BV123', 720, null));
    });
  });
}
