import 'package:data/data.dart';
import 'package:model/model.dart';

/// Video danmaku capability that returns an empty page.
class const FakeDanmakuRemoteDataSource({
  @override final String sourceId = 'bilibili',
}) extends DanmakuRemoteDataSource {
  @override
  Future<Result<List<DanmakuComment>, Exception>> getDanmaku(
    String videoId, {
    int? pageIndex,
  }) async => const Result.success(<DanmakuComment>[]);
}

/// Live danmaku capability with no events.
class const FakeLiveDanmakuRemoteDataSource({
  @override final String sourceId = 'bilibili',
}) extends LiveDanmakuRemoteDataSource {
  @override
  Stream<DanmakuComment> liveDanmaku(int roomId) => const Stream.empty();
}

/// A source whose only declared capability is video danmaku.
class const FakeDanmakuMediaSource() extends MediaSource {
  @override
  String get id => 'bilibili';

  @override
  SourceCapabilities get capabilities => const SourceCapabilities(
    video: VideoCapabilities(danmaku: FakeDanmakuRemoteDataSource()),
  );
}
