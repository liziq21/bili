import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:data/data.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:model/model.dart';
import 'package:test/test.dart';
import 'package:youtube/youtube.dart';

String _fixture(String name) {
  for (final candidate in [
    File('ypi/testing/$name'),
    File('packages/youtube/ypi/testing/$name'),
  ]) {
    if (candidate.existsSync()) return candidate.readAsStringSync();
  }
  fail('Fixture $name not found');
}

http.Response _jsonResponse(String body, {int statusCode = 200}) =>
    http.Response(
      body,
      statusCode,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Page<VideoModel> _pageOf(Result<Page<VideoModel>, Exception> result) =>
    (result as Success<Page<VideoModel>, Exception>).success;

Exception _errorOf(Result<Page<VideoModel>, Exception> result) =>
    (result as Error<Page<VideoModel>, Exception>).error;

PaginationChainBrokenFailure _chainOf(
  Result<Page<VideoModel>, Exception> result,
) => _errorOf(result) as PaginationChainBrokenFailure;

void main() {
  group('YouTubeLiveDirectoryVideoFeedRemoteDataSource', () {
    test('maps live directory entries into video feed models', () async {
      final requests = <Map<String, dynamic>>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          requests.add(jsonDecode(request.body) as Map<String, dynamic>);
          return _jsonResponse(_fixture('live_directory.json'));
        }),
      );

      final result = await youtube.capabilities.feeds.videos
          .singleWhere((feed) => feed.id == 'live')
          .fetchFeed(pageKey: 1);

      expect(result, isA<Success<Page<VideoModel>, Exception>>());
      final page = _pageOf(result);
      expect(page.number, 1);
      expect(page.totalPages, 1, reason: 'the captured page has no token');
      expect(page.data, isNotEmpty);

      final video = page.data.first;
      expect(video.id, isNotEmpty);
      expect(video.url, contains('/watch?v=${video.id}'));
      expect(video.title, isNotEmpty);
      expect(video.thumbnailUrl, contains('i.ytimg.com'));
      expect(
        video.viewCount,
        isNotNull,
        reason: 'live entries report concurrent viewers in viewCountText',
      );

      expect(requests.single['browseId'], 'UC4R8DWoMoI7CAwX8_LjQHig');
      await youtube.close();
    });
  });

  group('YouTubeTrendingGamingVideoFeedRemoteDataSource', () {
    test('maps gridVideoRenderer bylines from shortBylineText', () async {
      final youtube = YouTube(
        httpClient: MockClient((_) async {
          return _jsonResponse(_fixture('trending_gaming.json'));
        }),
      );

      final page = _pageOf(
        await youtube.capabilities.feeds.videos
            .singleWhere((feed) => feed.id == 'gaming')
            .fetchFeed(pageKey: 1),
      );

      expect(page.data, isNotEmpty);
      final video = page.data.first;
      expect(video.id, isNotEmpty);
      expect(video.title, isNotEmpty);
      expect(
        video.creatorProfileName,
        isNotNull,
        reason: 'gridVideoRenderer names the channel in shortBylineText',
      );
      await youtube.close();
    });
  });

  group('YouTubeTrendingPodcastEpisodesVideoFeedRemoteDataSource', () {
    test('parses lengthText into a duration in seconds', () async {
      final youtube = YouTube(
        httpClient: MockClient((_) async {
          return _jsonResponse(_fixture('trending_podcasts.json'));
        }),
      );

      final page = _pageOf(
        await youtube.capabilities.feeds.videos
            .singleWhere((feed) => feed.id == 'podcasts')
            .fetchFeed(pageKey: 1),
      );

      expect(page.data, isNotEmpty);
      final video = page.data.first;
      expect(video.duration, isNotNull);
      expect(video.duration, greaterThan(0));
      expect(video.viewCount, isNotNull);
      await youtube.close();
    });
  });

  group('discovery feed pagination', () {
    test('pages discovery feeds with the token of the previous page', () async {
      final requests = <String?>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final continuation = body['continuation'] as String?;
          requests.add(continuation);
          if (continuation == 'PAGE_2') {
            return _jsonResponse(
              jsonEncode({
                'contents': {
                  'gridRenderer': {
                    'items': [
                      {
                        'gridVideoRenderer': {
                          'videoId': 'secondVideo',
                          'title': {
                            'runs': [
                              {'text': 'Second page'},
                            ],
                          },
                        },
                      },
                    ],
                  },
                },
              }),
            );
          }
          return _jsonResponse(
            jsonEncode({
              'contents': {
                'videoRenderer': {
                  'videoId': 'firstVideo',
                  'title': {
                    'runs': [
                      {'text': 'First page'},
                    ],
                  },
                },
                'continuationItemRenderer': {
                  'continuationEndpoint': {
                    'continuationCommand': {'token': 'PAGE_2'},
                  },
                },
              },
            }),
          );
        }),
      );

      final feed = youtube.capabilities.feeds.videos.singleWhere(
        (feed) => feed.id == 'podcasts',
      );

      final first = _pageOf(await feed.fetchFeed(pageKey: 1));
      expect(first.data.single.id, 'firstVideo');
      expect(first.totalPages, 2);

      final second = _pageOf(await feed.fetchFeed(pageKey: 2));
      expect(second.data.single.id, 'secondVideo');
      expect(second.totalPages, 2);

      final exhausted = _chainOf(await feed.fetchFeed(pageKey: 3));
      expect(
        exhausted.resource,
        'youtube.discovery-feed',
        reason: 'page 2 brought no token, so page 3 has no reachable chain',
      );
      expect(exhausted.page, 3);
      expect(requests, [null, 'PAGE_2']);

      await youtube.close();
    });

    test('a page past the end of the chain is a broken chain', () async {
      final requests = <String?>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          requests.add(body['continuation'] as String?);
          return _jsonResponse(
            jsonEncode({
              'contents': {
                'videoRenderer': {
                  'videoId': 'onlyVideo',
                  'title': {
                    'runs': [
                      {'text': 'Only page'},
                    ],
                  },
                },
              },
            }),
          );
        }),
      );

      final feed = youtube.capabilities.feeds.videos.singleWhere(
        (feed) => feed.id == 'podcasts',
      );

      final first = _pageOf(await feed.fetchFeed(pageKey: 1));
      expect(first.data.single.id, 'onlyVideo');
      expect(first.totalPages, 1);

      // 第 1 页没有返回令牌，第 2 页就没有可达的链：必须报链断裂，不能悄悄
      // 再请求一次首屏把首页冒充成第 2 页。
      final beyond = _chainOf(await feed.fetchFeed(pageKey: 2));
      expect(beyond.resource, 'youtube.discovery-feed');
      expect(beyond.page, 2);
      expect(requests, [null]);

      await youtube.close();
    });

    test('a refresh drops the tokens of the pages it replaced', () async {
      var pageOneCalls = 0;
      final requests = <String?>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final continuation = body['continuation'] as String?;
          requests.add(continuation);
          if (continuation == null) {
            pageOneCalls++;
            return _jsonResponse(
              jsonEncode({
                'contents': {
                  'videoRenderer': {
                    'videoId': 'firstVideo',
                    'title': {
                      'runs': [
                        {'text': 'First page'},
                      ],
                    },
                  },
                  // Second load of page one has no next page.
                  if (pageOneCalls == 1)
                    'continuationItemRenderer': {
                      'continuationEndpoint': {
                        'continuationCommand': {'token': 'PAGE_2'},
                      },
                    },
                },
              }),
            );
          }
          return _jsonResponse(
            jsonEncode({
              'contents': {
                'videoRenderer': {
                  'videoId': 'staleVideo',
                  'title': {
                    'runs': [
                      {'text': 'Stale page'},
                    ],
                  },
                },
              },
            }),
          );
        }),
      );

      final feed = youtube.capabilities.feeds.videos.singleWhere(
        (feed) => feed.id == 'podcasts',
      );

      await feed.fetchFeed(pageKey: 1);
      final refreshed = _pageOf(await feed.fetchFeed(pageKey: 1));
      expect(refreshed.totalPages, 1);

      final afterRefresh = _chainOf(await feed.fetchFeed(pageKey: 2));
      expect(afterRefresh.resource, 'youtube.discovery-feed');
      expect(afterRefresh.page, 2);
      expect(requests, [
        null,
        null,
      ], reason: 'the token of the replaced page must not be requested');

      await youtube.close();
    });

    test(
      'a page in flight during a refresh does not restore its token',
      () async {
        final requests = <String?>[];
        final releasePageTwo = Completer<void>();
        final youtube = YouTube(
          httpClient: MockClient((request) async {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            final continuation = body['continuation'] as String?;
            requests.add(continuation);
            if (continuation == 'PAGE_2') {
              await releasePageTwo.future;
              return _jsonResponse(
                jsonEncode({
                  'contents': {
                    'videoRenderer': {
                      'videoId': 'secondVideo',
                      'title': {
                        'runs': [
                          {'text': 'Second page'},
                        ],
                      },
                    },
                    'continuationItemRenderer': {
                      'continuationEndpoint': {
                        'continuationCommand': {'token': 'STALE_3'},
                      },
                    },
                  },
                }),
              );
            }
            return _jsonResponse(
              jsonEncode({
                'contents': {
                  'videoRenderer': {
                    'videoId': 'firstVideo',
                    'title': {
                      'runs': [
                        {'text': 'First page'},
                      ],
                    },
                  },
                  if (requests.length == 1)
                    'continuationItemRenderer': {
                      'continuationEndpoint': {
                        'continuationCommand': {'token': 'PAGE_2'},
                      },
                    },
                },
              }),
            );
          }),
        );

        final feed = youtube.capabilities.feeds.videos.singleWhere(
          (feed) => feed.id == 'podcasts',
        );

        await feed.fetchFeed(pageKey: 1);
        final secondPage = feed.fetchFeed(pageKey: 2);
        await feed.fetchFeed(pageKey: 1);
        releasePageTwo.complete();
        // 过期响应不能伪装成「最后一页」：它已不属于刷新后的新链。
        final stale = _chainOf(await secondPage);
        expect(stale.resource, 'youtube.discovery-feed');
        expect(stale.page, 2);

        final third = _chainOf(await feed.fetchFeed(pageKey: 3));
        expect(third.page, 3);
        expect(requests, isNot(contains('STALE_3')));

        await youtube.close();
      },
    );

    test('returns an error instead of an empty page on failure', () async {
      final youtube = YouTube(
        httpClient: MockClient(
          (_) async => _jsonResponse('unavailable', statusCode: 503),
        ),
      );

      final result = await youtube.capabilities.feeds.videos
          .singleWhere((feed) => feed.id == 'live')
          .fetchFeed(pageKey: 1);

      expect(result, isA<Error<Page<VideoModel>, Exception>>());
      await youtube.close();
    });
  });
}
