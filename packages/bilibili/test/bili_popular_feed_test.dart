import 'package:bilibili/bilibili.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bpi/bpi.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model/model.dart';

import 'support/fixtures.dart';

final class const MockNetworkBiliFeedDataSource(
  final NetworkBiliPopularResponse response, {
  final NetworkBiliRankingResponse? rankingResponse,
}) implements NetworkBiliFeedDataSource {
  @override
  Future<NetworkBiliHomeFeed> getHomeFeed({int pageSize = 12}) =>
      throw UnimplementedError();

  @override
  Future<NetworkBiliPopularResponse> getPopular({
    int page = 1,
    int pageSize = 20,
  }) async => response;

  @override
  Future<NetworkBiliRankingResponse> getRanking({
    int rankingId = 0,
    String type = 'all',
  }) async => rankingResponse ?? (throw StateError('ranking not configured'));
}

final class const ThrowingNetworkBiliFeedDataSource()
    implements NetworkBiliFeedDataSource {
  @override
  Future<NetworkBiliHomeFeed> getHomeFeed({int pageSize = 12}) =>
      throw UnimplementedError();

  @override
  Future<NetworkBiliPopularResponse> getPopular({
    int page = 1,
    int pageSize = 20,
  }) {
    throw const BpiHttpException('popular unavailable', statusCode: 503);
  }

  @override
  Future<NetworkBiliRankingResponse> getRanking({
    int rankingId = 0,
    String type = 'all',
  }) {
    throw const BpiHttpException('ranking unavailable', statusCode: 503);
  }
}

void main() {
  NetworkBiliPopularResponse loadPopularResponse() =>
      NetworkBiliPopularResponse.fromJson(loadBpiFixture('popular.json'));

  NetworkBiliRankingResponse loadRankingResponse() =>
      NetworkBiliRankingResponse.fromJson(loadBpiFixture('ranking.json'));

  test('maps popular DTOs to video models and pages', () async {
    final response = loadPopularResponse();
    final source = BiliPopularVideoFeedRemoteDataSource(
      network: MockNetworkBiliFeedDataSource(response),
    );

    final result = await source.fetchFeed();

    expect(result.isSuccess(), isTrue);
    final page = switch (result) {
      Success(:final success) => success,
      Error() => fail('expected a successful page'),
    };
    expect(page.number, 1);
    expect(page.totalPages, 2);
    expect(page.data, hasLength(20));

    final video = page.data.first;
    expect(video.id, 'BV1Deht6rEpZ');
    expect(video.title, isNotEmpty);
    expect(video.url, 'https://www.bilibili.com/video/BV1Deht6rEpZ');
    expect(video.thumbnailUrl, startsWith('https://'));
    expect(video.viewCount, greaterThan(0));
    expect(video.uploadDate, isNotNull);
    expect(video.creatorProfileName, isNotEmpty);
    expect(video.creatorProfileId, isNotEmpty);
  });

  test('maps ranking DTOs to a single video page', () async {
    final source = BiliRankingVideoFeedRemoteDataSource(
      network: MockNetworkBiliFeedDataSource(
        loadPopularResponse(),
        rankingResponse: loadRankingResponse(),
      ),
    );

    final result = await source.fetchFeed();

    expect(result.isSuccess(), isTrue);
    final page = switch (result) {
      Success(:final success) => success,
      Error() => fail('expected a successful page'),
    };
    expect(page.number, 1);
    expect(page.totalPages, 1);
    expect(page.data, hasLength(100));

    final video = page.data.first;
    expect(video.id, 'BV1YDhJ6ZEL6');
    expect(video.title, isNotEmpty);
    expect(video.url, 'https://www.bilibili.com/video/BV1YDhJ6ZEL6');
    expect(video.thumbnailUrl, startsWith('https://'));
    expect(video.viewCount, greaterThan(0));
    expect(video.uploadDate, isNotNull);
    expect(video.creatorProfileName, isNotEmpty);
    expect(video.creatorProfileId, isNotEmpty);
  });

  test('only the ranking feed reports itself as ranked', () {
    final network = MockNetworkBiliFeedDataSource(
      loadPopularResponse(),
      rankingResponse: loadRankingResponse(),
    );
    expect(
      BiliRankingVideoFeedRemoteDataSource(network: network).isRanked,
      isTrue,
    );
    expect(
      BiliPopularVideoFeedRemoteDataSource(network: network).isRanked,
      isFalse,
    );
  });

  test(
    'marks the current page as the last page when no_more is true',
    () async {
      final response = NetworkBiliPopularResponse.fromJson({
        'code': 0,
        'message': 'OK',
        'ttl': 1,
        'data': {
          'no_more': true,
          'list': [
            {
              'aid': 1,
              'bvid': 'BVlast',
              'title': 'last',
              'pic': 'http://example.com/cover.jpg',
            },
          ],
        },
      });
      final source = BiliPopularVideoFeedRemoteDataSource(
        network: MockNetworkBiliFeedDataSource(response),
      );

      final result = await source.fetchFeed(pageKey: 3);

      expect(result.isSuccess(), isTrue);
      final page = switch (result) {
        Success(:final success) => success,
        Error() => fail('expected a successful page'),
      };
      expect(page.number, 3);
      expect(page.totalPages, 3);
    },
  );

  test('converts network failures to Result.error', () async {
    final source = BiliPopularVideoFeedRemoteDataSource(
      network: const ThrowingNetworkBiliFeedDataSource(),
    );

    final result = await source.fetchFeed();

    expect(result.isError(), isTrue);
  });

  test('pages popular by page number until no_more ends the chain', () async {
    final network = _RecordingNetworkBiliFeedDataSource({
      1: _popularPage(['BVone'], noMore: false),
      2: _popularPage(['BVtwo'], noMore: true),
    });
    final source = BiliPopularVideoFeedRemoteDataSource(network: network);

    final first = _pageOf(await source.fetchFeed(pageKey: 1));
    expect(first.number, 1);
    expect(first.data.single.id, 'BVone');
    expect(
      first.totalPages,
      2,
      reason: 'no_more=false means another page is reachable',
    );

    final second = _pageOf(await source.fetchFeed(pageKey: 2));
    expect(second.number, 2);
    expect(second.data.single.id, 'BVtwo');
    expect(
      second.totalPages,
      2,
      reason: 'no_more=true ends the chain at this page',
    );

    // 续页必须把页码交给远端，而不是重新请求首屏把第 1 页冒充成第 2 页。
    expect(network.requestedPages, [1, 2]);
  });

  test('the ranking feed is a single terminal page for any page key', () async {
    final source = BiliRankingVideoFeedRemoteDataSource(
      network: MockNetworkBiliFeedDataSource(
        loadPopularResponse(),
        rankingResponse: loadRankingResponse(),
      ),
    );

    final page = _pageOf(await source.fetchFeed(pageKey: 2));

    expect(page.number, 1);
    expect(
      page.totalPages,
      page.number,
      reason: 'a ranked list has no continuation, so consumers never page it',
    );
  });

  test('converts ranking network failures to Result.error', () async {
    final source = BiliRankingVideoFeedRemoteDataSource(
      network: const ThrowingNetworkBiliFeedDataSource(),
    );

    final result = await source.fetchFeed();

    expect(result.isError(), isTrue);
  });

  test('registers popular and ranking video feeds', () async {
    final bili = Bili(client: MockClient((_) async => http.Response('', 200)));
    addTearDown(bili.close);

    final feeds = bili.capabilities.feeds.videos;

    expect(feeds, hasLength(2));
    expect(feeds.map((feed) => feed.id), ['popular', 'ranking']);
    expect(feeds.map((feed) => feed.title), ['热门视频', '排行榜']);
    expect(feeds.every((feed) => feed.sourceId == 'bilibili'), isTrue);
  });
}

Page<VideoModel> _pageOf(Result<Page<VideoModel>, Exception> result) =>
    (result as Success<Page<VideoModel>, Exception>).success;

NetworkBiliPopularResponse _popularPage(
  List<String> ids, {
  required bool noMore,
}) => NetworkBiliPopularResponse.fromJson({
  'code': 0,
  'message': 'OK',
  'ttl': 1,
  'data': {
    'no_more': noMore,
    'list': [
      for (final id in ids)
        {
          'aid': 1,
          'bvid': id,
          'title': id,
          'pic': 'http://example.com/cover.jpg',
        },
    ],
  },
});

/// 按页码返回不同响应，并记录远端实际收到的页码。
final class _RecordingNetworkBiliFeedDataSource(
  final Map<int, NetworkBiliPopularResponse> _pages,
) implements NetworkBiliFeedDataSource {
  final List<int> requestedPages = [];

  @override
  Future<NetworkBiliHomeFeed> getHomeFeed({int pageSize = 12}) =>
      throw UnimplementedError();

  @override
  Future<NetworkBiliPopularResponse> getPopular({
    int page = 1,
    int pageSize = 20,
  }) async {
    requestedPages.add(page);
    return _pages[page] ?? (throw StateError('no page configured for $page'));
  }

  @override
  Future<NetworkBiliRankingResponse> getRanking({
    int rankingId = 0,
    String type = 'all',
  }) => throw StateError('ranking not configured');
}
