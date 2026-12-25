import 'package:app/data/repository/danmaku_repository.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model/model.dart';

import '../../helpers/danmaku_fakes.dart';

class _RecordingDanmakuSource() extends DanmakuRemoteDataSource {
  String? videoId;
  int? pageIndex;

  @override
  String get sourceId => 'test';

  @override
  Future<Result<List<DanmakuComment>, Exception>> getDanmaku(
    String videoId, {
    int? pageIndex,
  }) async {
    this.videoId = videoId;
    this.pageIndex = pageIndex;
    return const Result.success(<DanmakuComment>[]);
  }
}

class _RecordingLiveDanmakuSource() extends LiveDanmakuRemoteDataSource {
  int? roomId;

  @override
  String get sourceId => 'test';

  @override
  Stream<DanmakuComment> liveDanmaku(int roomId) {
    this.roomId = roomId;
    return const Stream.empty();
  }
}

void main() {
  test(
    'a missing video source returns an error result, not empty data',
    () async {
      final repository = AppDanmakuRepository(
        null,
        const FakeLiveDanmakuRemoteDataSource(sourceId: 'test'),
      );

      expect(
        await repository.getDanmaku('v1'),
        isA<Error<List<DanmakuComment>, Exception>>(),
      );
    },
  );

  test(
    'a missing live source returns an error stream, not a silent end',
    () async {
      final repository = AppDanmakuRepository(
        const FakeDanmakuRemoteDataSource(sourceId: 'test'),
        null,
      );

      await expectLater(
        repository.liveDanmaku(1),
        emitsError(isA<UnsupportedError>()),
      );
    },
  );

  test('declared sources are delegated unchanged', () async {
    final repository = AppDanmakuRepository(
      const FakeDanmakuRemoteDataSource(sourceId: 'test'),
      const FakeLiveDanmakuRemoteDataSource(sourceId: 'test'),
    );

    expect(
      await repository.getDanmaku('v1'),
      isA<Success<List<DanmakuComment>, Exception>>(),
    );
    await expectLater(repository.liveDanmaku(1), emitsDone);
  });

  test('forwards the exact video, page and room ids', () async {
    final video = _RecordingDanmakuSource();
    final live = _RecordingLiveDanmakuSource();
    final repository = AppDanmakuRepository(video, live);

    await repository.getDanmaku('v1', pageIndex: 3);
    repository.liveDanmaku(42);

    expect(video.videoId, 'v1');
    expect(video.pageIndex, 3);
    expect(live.roomId, 42);
  });
}
