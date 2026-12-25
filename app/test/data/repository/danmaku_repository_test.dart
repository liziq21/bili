import 'package:app/data/repository/danmaku_repository.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model/model.dart';

import '../../helpers/danmaku_fakes.dart';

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
}
