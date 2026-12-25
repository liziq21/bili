import 'package:data/data.dart';
import 'package:model/model.dart';
import 'package:test/test.dart';

class const _FakeVideoFeed(@override final String id)
    extends VideoFeedRemoteDataSource {
  @override
  String get sourceId => 'test';

  @override
  String get title => id;

  @override
  Future<Result<Page<VideoModel>, Exception>> fetchFeed({int? pageKey}) async =>
      Result.success(Page(number: 1, totalPages: 1, data: const []));
}

class const _FakeLiveFeed(@override final String id)
    extends LiveRoomFeedRemoteDataSource {
  @override
  String get sourceId => 'test';

  @override
  String get title => id;

  @override
  Future<Result<Page<LiveRoomModel>, Exception>> fetchFeed({
    int? pageKey,
  }) async => Result.success(Page(number: 1, totalPages: 1, data: const []));
}

void main() {
  group('SourceCapabilities', () {
    test('defaults declare every domain bundle and no capability', () {
      const capabilities = SourceCapabilities();

      expect(capabilities.search.aggregate, isNull);
      expect(capabilities.search.videos, isNull);
      expect(capabilities.creator.profile, isNull);
      expect(capabilities.video.detail, isNull);
      expect(capabilities.live.detail, isNull);
      expect(capabilities.live.stream, isNull);
      expect(capabilities.channel.videos, isNull);
      expect(capabilities.playlist.content, isNull);
      expect(capabilities.feeds.videos, isEmpty);
      expect(capabilities.feeds.liveRooms, isEmpty);
    });
  });

  group('FeedCapabilities', () {
    test('empty has no feeds', () {
      expect(FeedCapabilities.empty.videos, isEmpty);
      expect(FeedCapabilities.empty.liveRooms, isEmpty);
    });

    test('copies the input lists so later mutations do not leak in', () {
      final videos = <VideoFeedRemoteDataSource>[_FakeVideoFeed('popular')];
      final liveRooms = <LiveRoomFeedRemoteDataSource>[_FakeLiveFeed('live')];

      final capabilities = FeedCapabilities(
        videos: videos,
        liveRooms: liveRooms,
      );
      videos.add(_FakeVideoFeed('ranking'));
      liveRooms.clear();

      expect(capabilities.videos.map((feed) => feed.id), ['popular']);
      expect(capabilities.liveRooms.map((feed) => feed.id), ['live']);
    });

    test('exposes unmodifiable lists', () {
      final capabilities = FeedCapabilities(
        videos: [_FakeVideoFeed('popular')],
      );

      expect(
        () => capabilities.videos.add(_FakeVideoFeed('ranking')),
        throwsUnsupportedError,
      );
      expect(capabilities.videos.clear, throwsUnsupportedError);
    });

    test('keeps the same feed instances it was given', () {
      final feed = _FakeVideoFeed('popular');

      final capabilities = FeedCapabilities(videos: [feed]);

      expect(capabilities.videos.single, same(feed));
    });
  });
}
