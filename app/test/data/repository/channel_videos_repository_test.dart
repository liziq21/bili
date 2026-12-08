import 'package:app/data/repository/channel_videos_repository.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model/model.dart';

/// 每次调用按顺序返回预先排好的结果，并记录收到的页码。
class _SequencedUserVideosRemoteDataSource(
  final List<Result<Page<VideoModel>, Exception>> results,
) extends UserVideosRemoteDataSource {
  final List<(String, int, int)> calls = [];

  @override
  String get sourceId => 'sequenced';

  @override
  Future<Result<Page<VideoModel>, Exception>> fetchUserVideos({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  }) async {
    calls.add((channelId, page, pageSize));
    return results.removeAt(0);
  }
}

class const _RateLimited() implements RateLimitedFailure;

VideoModel _video(String id) =>
    VideoModel(id: id, title: 'Video $id', url: 'https://example.com/$id');

Result<Page<VideoModel>, Exception> _page(int page, List<String> ids) =>
    Result.success(
      Page(
        number: page,
        totalPages: 1,
        data: [for (final id in ids) _video(id)],
      ),
    );

void main() {
  group('AppChannelVideosRepository rate-limit retry', () {
    test(
      'retries once after a rate-limit rejection and returns the retry',
      () async {
        final remote = _SequencedUserVideosRemoteDataSource([
          Result.error(const _RateLimited()),
          _page(1, ['v1']),
        ]);
        final repository = AppChannelVideosRepository(
          remote,
          rateLimitRetryDelay: Duration.zero,
        );

        final result = await repository.fetchVideos(channelId: '42');

        expect(remote.calls, [('42', 1, 30), ('42', 1, 30)]);
        expect(result.tryGetSuccess()?.data.single.id, 'v1');
      },
    );

    test(
      'surfaces the rejection when the retry is also rate-limited',
      () async {
        final remote = _SequencedUserVideosRemoteDataSource([
          Result.error(const _RateLimited()),
          Result.error(const _RateLimited()),
        ]);
        final repository = AppChannelVideosRepository(
          remote,
          rateLimitRetryDelay: Duration.zero,
        );

        final result = await repository.fetchVideos(channelId: '42', page: 2);

        expect(remote.calls, [('42', 2, 30), ('42', 2, 30)]);
        expect(result.tryGetError(), isA<RateLimitedFailure>());
      },
    );

    test('does not retry a non-rate-limit failure', () async {
      final remote = _SequencedUserVideosRemoteDataSource([
        Result.error(Exception('network down')),
      ]);
      final repository = AppChannelVideosRepository(
        remote,
        rateLimitRetryDelay: Duration.zero,
      );

      final result = await repository.fetchVideos(channelId: '42');

      expect(remote.calls, [('42', 1, 30)]);
      expect(result.tryGetError(), isA<Exception>());
    });

    test('returns a successful first response without retrying', () async {
      final remote = _SequencedUserVideosRemoteDataSource([
        _page(1, ['v1', 'v2']),
      ]);
      final repository = AppChannelVideosRepository(
        remote,
        rateLimitRetryDelay: Duration.zero,
      );

      final result = await repository.fetchVideos(channelId: '42');

      expect(remote.calls, [('42', 1, 30)]);
      expect(result.tryGetSuccess()?.data, hasLength(2));
    });
  });
}
