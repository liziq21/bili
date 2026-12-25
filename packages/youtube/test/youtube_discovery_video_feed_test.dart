import 'dart:async';
import 'dart:convert';

import 'package:data/data.dart';
import 'package:http/testing.dart';
import 'package:model/model.dart';
import 'package:test/test.dart';
import 'package:youtube/youtube.dart';

import 'support/test_helpers.dart';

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
          return jsonResponse(loadYpiFixture('live_directory.json'));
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
          return jsonResponse(loadYpiFixture('trending_gaming.json'));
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
          return jsonResponse(loadYpiFixture('trending_podcasts.json'));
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
            return jsonResponse(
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
          return jsonResponse(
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
          return jsonResponse(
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
            return jsonResponse(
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
          return jsonResponse(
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
              return jsonResponse(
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
            return jsonResponse(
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
          (_) async => jsonResponse('unavailable', statusCode: 503),
        ),
      );

      final result = await youtube.capabilities.feeds.videos
          .singleWhere((feed) => feed.id == 'live')
          .fetchFeed(pageKey: 1);

      expect(result, isA<Error<Page<VideoModel>, Exception>>());
      await youtube.close();
    });

    test('keeps one token chain per discovery tab', () async {
      final requests = <({String? browseId, String? continuation})>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final browseId = body['browseId'] as String?;
          final continuation = body['continuation'] as String?;
          requests.add((browseId: browseId, continuation: continuation));
          if (continuation != null) {
            return jsonResponse(
              jsonEncode(_discoveryBody(videoId: 'next-$continuation')),
            );
          }
          final token = switch (browseId) {
            'UC4R8DWoMoI7CAwX8_LjQHig' => 'LIVE_2',
            'UCOpNcN46UbXVtpKMrmU4Abg' => 'GAMING_2',
            'FEpodcasts_destination' => 'PODCASTS_2',
            _ => throw StateError('unexpected browseId: $browseId'),
          };
          return jsonResponse(
            jsonEncode(_discoveryBody(videoId: 'first-$token', token: token)),
          );
        }),
      );

      final feeds = youtube.capabilities.feeds.videos;
      final live = feeds.singleWhere((feed) => feed.id == 'live');
      final gaming = feeds.singleWhere((feed) => feed.id == 'gaming');
      final podcasts = feeds.singleWhere((feed) => feed.id == 'podcasts');

      // 交错取首屏：三个 tab 各自记住自己那页的令牌。
      await live.fetchFeed(pageKey: 1);
      await gaming.fetchFeed(pageKey: 1);
      await podcasts.fetchFeed(pageKey: 1);
      requests.clear();

      // 交错续页：每个 tab 只能用自己上一页返回的令牌，切换 tab 不能清掉
      // 另一个 tab 还在用的链。
      expect(
        _pageOf(await live.fetchFeed(pageKey: 2)).data.single.id,
        'next-LIVE_2',
      );
      expect(
        _pageOf(await gaming.fetchFeed(pageKey: 2)).data.single.id,
        'next-GAMING_2',
      );
      expect(
        _pageOf(await podcasts.fetchFeed(pageKey: 2)).data.single.id,
        'next-PODCASTS_2',
      );
      expect(requests.map((request) => request.continuation), [
        'LIVE_2',
        'GAMING_2',
        'PODCASTS_2',
      ]);
      expect(
        requests.every((request) => request.browseId == null),
        isTrue,
        reason: 'a continuation request pages by token only',
      );

      // 第 2 页没有返回令牌：第 3 页必须断链，既不能退回首屏，也不能借用
      // 其他 tab 的令牌。
      final third = _chainOf(await live.fetchFeed(pageKey: 3));
      expect(third.resource, 'youtube.discovery-feed');
      expect(third.page, 3);
      expect(requests, hasLength(3));

      await youtube.close();
    });

    test('another source instance cannot continue a discovery chain', () async {
      var requests = 0;
      MockClient client() => MockClient((request) async {
        requests++;
        return jsonResponse(
          jsonEncode(_discoveryBody(videoId: 'first', token: 'PAGE_2')),
        );
      });

      final first = YouTube(httpClient: client());
      final second = YouTube(httpClient: client());
      addTearDown(first.close);
      addTearDown(second.close);

      await first.capabilities.feeds.videos
          .singleWhere((feed) => feed.id == 'live')
          .fetchFeed(pageKey: 1);
      expect(requests, 1);

      final foreign = _chainOf(
        await second.capabilities.feeds.videos
            .singleWhere((feed) => feed.id == 'live')
            .fetchFeed(pageKey: 2),
      );
      expect(foreign.resource, 'youtube.discovery-feed');
      expect(foreign.page, 2);
      expect(requests, 1, reason: 'no token, so no request');
    });

    test(
      'a search refresh does not invalidate a feed page in flight',
      () async {
        final releasePageTwo = Completer<void>();
        final searchContinuations = <String?>[];
        final youtube = YouTube(
          httpClient: MockClient((request) async {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            final continuation = body['continuation'] as String?;
            if (continuation == 'FEED_2') {
              await releasePageTwo.future;
              return jsonResponse(
                jsonEncode(_discoveryBody(videoId: 'feedSecond')),
              );
            }
            if (body['browseId'] != null) {
              return jsonResponse(
                jsonEncode(
                  _discoveryBody(videoId: 'feedFirst', token: 'FEED_2'),
                ),
              );
            }
            searchContinuations.add(continuation);
            return jsonResponse(
              jsonEncode(
                searchResultsEnvelope(
                  videoId: 'searchVideo',
                  nextToken: 'SEARCH_2',
                ),
              ),
            );
          }),
        );
        addTearDown(youtube.close);

        final live = youtube.capabilities.feeds.videos.singleWhere(
          (feed) => feed.id == 'live',
        );
        final search = youtube.capabilities.search.videos!;

        await live.fetchFeed(pageKey: 1);
        final feedPageTwo = live.fetchFeed(pageKey: 2);

        // 搜索侧刷新只推进自己的分页链，Feed 在途的这一页必须照常落地。
        await search.searchVideo(const SearchQuery(query: 'flutter'));
        releasePageTwo.complete();

        expect(_pageOf(await feedPageTwo).data.single.id, 'feedSecond');

        // 搜索自己那条链也必须还在：第 2 页仍用它自己的令牌。
        final searchPageTwo = _pageOf(
          await search.searchVideo(
            const SearchQuery(query: 'flutter', pageKey: 2),
          ),
        );
        expect(searchPageTwo.data.single.id, 'searchVideo');
        expect(searchContinuations, [null, 'SEARCH_2']);
      },
    );
  });
}

Map<String, dynamic> _discoveryBody({required String videoId, String? token}) =>
    {
      'contents': {
        'videoRenderer': {
          'videoId': videoId,
          'title': {
            'runs': [
              {'text': videoId},
            ],
          },
        },
        if (token != null)
          'continuationItemRenderer': {
            'continuationEndpoint': {
              'continuationCommand': {'token': token},
            },
          },
      },
    };
