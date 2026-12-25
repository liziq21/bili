import 'package:app/data/repository/danmaku_repository.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model/model.dart';

class _VideoSource() extends DanmakuRemoteDataSource {
  @override
  String get sourceId => 'test';

  @override
  Future<Result<List<DanmakuComment>, Exception>> getDanmaku(
    String videoId, {
    int? pageIndex,
  }) async => const Result.success(<DanmakuComment>[]);
}

class _LiveSource() extends LiveDanmakuRemoteDataSource {
  @override
  String get sourceId => 'test';

  @override
  Stream<DanmakuComment> liveDanmaku(int roomId) => const Stream.empty();
}

void main() {
  test(
    'a missing video source returns an error result, not empty data',
    () async {
      final repository = AppDanmakuRepository(null, _LiveSource());

      expect(
        await repository.getDanmaku('v1'),
        isA<Error<List<DanmakuComment>, Exception>>(),
      );
    },
  );

  test(
    'a missing live source returns an error stream, not a silent end',
    () async {
      final repository = AppDanmakuRepository(_VideoSource(), null);

      await expectLater(
        repository.liveDanmaku(1),
        emitsError(isA<UnsupportedError>()),
      );
    },
  );

  test('declared sources are delegated unchanged', () async {
    final repository = AppDanmakuRepository(_VideoSource(), _LiveSource());

    expect(
      await repository.getDanmaku('v1'),
      isA<Success<List<DanmakuComment>, Exception>>(),
    );
    await expectLater(repository.liveDanmaku(1), emitsDone);
  });
}
