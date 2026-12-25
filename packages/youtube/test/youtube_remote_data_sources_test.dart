import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:data/data.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:model/model.dart';
import 'package:test/test.dart';

import 'package:youtube/youtube.dart';

import 'support/test_helpers.dart';

/// Watch Next 响应，只为评论区段落带一个续页令牌。
String _watchNextWithCommentsToken(String token) => jsonEncode({
  'contents': {
    'twoColumnWatchNextResults': {
      'results': {
        'results': {
          'contents': [
            {
              'videoPrimaryInfoRenderer': {
                'title': {
                  'runs': [
                    {'text': 'Video'},
                  ],
                },
              },
            },
            {
              'itemSectionRenderer': {
                'targetId': 'comments-section',
                'contents': [
                  {
                    'continuationItemRenderer': {
                      'continuationEndpoint': {
                        'continuationCommand': {'token': token},
                      },
                    },
                  },
                ],
              },
            },
          ],
        },
      },
    },
  },
});

/// 评论续页响应：条目为空，只带下一个令牌（为 null 时结束链）。
String _commentsPageWithToken(String? nextToken) => jsonEncode({
  'onResponseReceivedEndpoints': [
    {
      'appendContinuationItemsAction': {
        'continuationItems': [
          if (nextToken != null)
            {
              'continuationItemRenderer': {
                'continuationEndpoint': {
                  'continuationCommand': {'token': nextToken},
                },
              },
            },
        ],
      },
    },
  ],
});

/// 与 fixture 同形，但去掉所有续页令牌，模拟「首屏没有下一页」。
String _withoutContinuation(String fixtureName) {
  final decoded = jsonDecode(loadYpiFixture(fixtureName));
  void strip(Object? node) {
    if (node is Map<String, dynamic>) {
      node
        ..remove('continuationCommand')
        ..remove('continuationItemRenderer');
      for (final value in [...node.values]) {
        strip(value);
      }
    } else if (node is List) {
      for (final value in node) {
        strip(value);
      }
    }
  }

  strip(decoded);
  return jsonEncode(decoded);
}

Exception _errorOf<T>(Result<Page<T>, Exception> result) =>
    (result as Error<Page<T>, Exception>).error;

/// 请求体里的 `continuation`；首屏请求为 null。
String? _continuationOf(http.Request request) =>
    (jsonDecode(request.body) as Map<String, dynamic>)['continuation']
        as String?;

void main() {
  test('jsonResponse builds the expected JSON HTTP response', () {
    final response = jsonResponse('{}');

    expect(response.statusCode, 200);
    expect(response.body, '{}');
    expect(response.headers['content-type'], 'application/json; charset=utf-8');
  });

  test(
    'YPI fixture loader supports package and workspace working directories',
    () async {
      final originalDirectory = Directory.current.path;
      final temporaryDirectory = await Directory.systemTemp.createTemp();

      try {
        Directory.current = temporaryDirectory.path;
        await Directory('ypi/testing').create(recursive: true);
        File('ypi/testing/fixture.json')
            .writeAsStringSync('{"source":"package"}');
        expect(loadYpiFixture('fixture.json'), '{"source":"package"}');

        Directory('ypi').deleteSync(recursive: true);
        await Directory('packages/youtube/ypi/testing').create(recursive: true);
        File('packages/youtube/ypi/testing/fixture.json')
            .writeAsStringSync('{"source":"workspace"}');
        expect(loadYpiFixture('fixture.json'), '{"source":"workspace"}');

        expect(
          () => loadYpiFixture('__missing_fixture__.json'),
          throwsA(isA<StateError>()),
        );
        expect(
          jsonResponseFromObject({'source': 'test'}).body,
          '{"source":"test"}',
        );
      } finally {
        Directory.current = originalDirectory;
        await temporaryDirectory.delete(recursive: true);
      }
    },
  );

  group('YouTubeVideoDetailRemoteDataSource', () {
    test('maps watch next into a VideoDetail', () async {
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          expect(request.url.path, '/youtubei/v1/next');
          return jsonResponse(loadYpiFixture('watch_next.json'));
        }),
      );

      final result = await youtube.capabilities.video.detail!.getVideoDetail(
        'dQw4w9WgXcQ',
      );

      expect(result, isA<Success<VideoDetail, Exception>>());
      final detail = (result as Success<VideoDetail, Exception>).success;
      expect(detail.video.id, 'dQw4w9WgXcQ');
      expect(detail.video.title, contains('Never Gonna Give You Up'));
      expect(detail.video.url, contains('watch?v=dQw4w9WgXcQ'));
      expect(detail.video.thumbnailUrl, contains('i.ytimg.com/vi/dQw4w9WgXcQ'));
      expect(detail.video.viewCount, 1822486005);
      expect(detail.video.uploadDate, isNotNull);
      expect(detail.video.desc, isNotEmpty);
      expect(detail.creator?.id, 'UCuAXFkgsw1L7xaCfnd5JJOw');
      expect(detail.creator?.subscribers, 4550000);
      expect(
        detail.creator?.profileUrl,
        'https://www.youtube.com/channel/UCuAXFkgsw1L7xaCfnd5JJOw',
      );

      await youtube.close();
    });

    test('rejects a part index instead of ignoring it', () async {
      var requests = 0;
      final youtube = YouTube(
        httpClient: MockClient((_) async {
          requests++;
          return jsonResponse(loadYpiFixture('watch_next.json'));
        }),
      );

      final result = await youtube.capabilities.video.detail!.getVideoDetail(
        'dQw4w9WgXcQ',
        pageIndex: 2,
      );

      expect(result, isA<Error<VideoDetail, Exception>>());
      expect(requests, 0);
      await youtube.close();
    });

    test('returns an error when the endpoint rejects the request', () async {
      final youtube = YouTube(
        httpClient: MockClient(
          (_) async => jsonResponse('unavailable', statusCode: 503),
        ),
      );

      final result = await youtube.capabilities.video.detail!.getVideoDetail(
        'dQw4w9WgXcQ',
      );

      expect(result, isA<Error<VideoDetail, Exception>>());
      await youtube.close();
    });
  });

  group('YouTubeCreatorProfileSearchRemoteDataSource', () {
    test('resolves a channel ID through the channel browse endpoint', () async {
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          expect(request.url.path, '/youtubei/v1/browse');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['browseId'], 'UCuAXFkgsw1L7xaCfnd5JJOw');
          return jsonResponse(loadYpiFixture('browse.json'));
        }),
      );

      final result = await youtube.capabilities.search.creatorProfiles!
          .searchCreatorProfile('UCuAXFkgsw1L7xaCfnd5JJOw');

      expect(result, isA<Success<Page<CreatorProfile>, Exception>>());
      final profile = (result as Success<Page<CreatorProfile>, Exception>)
          .success
          .data
          .single;
      expect(profile.id, 'UCuAXFkgsw1L7xaCfnd5JJOw');
      expect(profile.name, 'Rick Astley');
      expect(profile.description, isNotEmpty);
      expect(profile.thumbnailUrl, isNotNull);
      // The handle comes from `vanityChannelUrl`; the channel ID is not a name
      // users can search for.
      expect(profile.handle, '@RickAstleyYT');
      expect(
        profile.profileUrl,
        'https://www.youtube.com/channel/UCuAXFkgsw1L7xaCfnd5JJOw',
      );

      await youtube.close();
    });

    test(
      'reads a search channel card as subscribers, not video count',
      () async {
        final youtube = YouTube(
          httpClient: MockClient((request) async {
            expect(request.url.path, '/youtubei/v1/search');
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body['query'], 'Flutter Club');
            return jsonResponse(loadYpiFixture('search_channel.json'));
          }),
        );

        final result = await youtube.capabilities.search.creatorProfiles!
            .searchCreatorProfile('Flutter Club');

        expect(result, isA<Success<Page<CreatorProfile>, Exception>>());
        final profile = (result as Success<Page<CreatorProfile>, Exception>)
            .success
            .data
            .first;
        expect(profile.name, 'Flutter Club');
        // The fixture's `videoCountText` is "8.56万位订阅者" and its
        // `subscriberCountText` is the handle "@FlutterClubw".
        expect(profile.subscribers, 85600);
        expect(profile.videos, isNull);
        expect(profile.handle, '@FlutterClubw');
        expect(
          profile.profileUrl,
          startsWith('https://www.youtube.com/channel/UC'),
        );

        await youtube.close();
      },
    );
  });

  group('YouTubeVideoCommentRemoteDataSource', () {
    test('loads comments with the watch next continuation token', () async {
      var nextRequestCount = 0;
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          expect(request.url.path, '/youtubei/v1/next');
          nextRequestCount++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (body.containsKey('videoId')) {
            expect(body['videoId'], 'dQw4w9WgXcQ');
            return jsonResponse(loadYpiFixture('watch_next.json'));
          }
          expect(body['continuation'], isNotEmpty);
          return jsonResponse(loadYpiFixture('comments.json'));
        }),
      );

      final result = await youtube.capabilities.video.comments!
          .getVideoComments('dQw4w9WgXcQ');

      expect(result, isA<Success<Page<VideoComment>, Exception>>());
      final page = (result as Success<Page<VideoComment>, Exception>).success;
      expect(nextRequestCount, 2);
      expect(page.number, 1);
      expect(page.data, isNotEmpty);
      expect(page.data.first.id, isNotEmpty);
      expect(page.data.first.authorName, isNotEmpty);
      expect(page.data.first.content, isNotEmpty);
      expect(page.data.where((comment) => comment.replyCount > 0), isNotEmpty);
      expect(page.totalPages, greaterThanOrEqualTo(1));

      await youtube.close();
    });

    test('returns an empty first page when comments are disabled', () async {
      final youtube = YouTube(
        httpClient: MockClient(
          (_) async => jsonResponse('''
{
  "contents": {
    "twoColumnWatchNextResults": {
      "results": {
        "results": {
          "contents": [
            {
              "videoPrimaryInfoRenderer": {
                "title": {"runs": [{"text": "No comments here"}]}
              }
            }
          ]
        }
      }
    }
  }
}
'''),
        ),
      );

      final result = await youtube.capabilities.video.comments!
          .getVideoComments('dQw4w9WgXcQ');

      expect(result, isA<Success<Page<VideoComment>, Exception>>());
      final page = (result as Success<Page<VideoComment>, Exception>).success;
      expect(page.data, isEmpty);
      expect(page.totalPages, 1);

      await youtube.close();
    });

    test('returns an error when the endpoint rejects the request', () async {
      final youtube = YouTube(
        httpClient: MockClient(
          (_) async => jsonResponse('unavailable', statusCode: 503),
        ),
      );

      final result = await youtube.capabilities.video.comments!
          .getVideoComments('dQw4w9WgXcQ');

      expect(result, isA<Error<Page<VideoComment>, Exception>>());
      await youtube.close();
    });

    test('pages with the token the previous page returned', () async {
      final requests = <String?>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final continuation = _continuationOf(request);
          requests.add(continuation);
          if (continuation == null) {
            return jsonResponse(_watchNextWithCommentsToken('COMMENTS_1'));
          }
          return jsonResponse(_commentsPageWithToken('COMMENTS_2'));
        }),
      );

      final comments = youtube.capabilities.video.comments!;
      final first = await comments.getVideoComments('dQw4w9WgXcQ');
      expect(
        (first as Success<Page<VideoComment>, Exception>).success.totalPages,
        2,
      );

      final second = await comments.getVideoComments('dQw4w9WgXcQ', page: 2);
      expect(
        (second as Success<Page<VideoComment>, Exception>).success.totalPages,
        3,
      );
      expect(requests, [null, 'COMMENTS_1', 'COMMENTS_2']);

      await youtube.close();
    });

    test('a next page without its token is a broken chain', () async {
      final requests = <http.Request>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          requests.add(request);
          return jsonResponse(_watchNextWithCommentsToken('COMMENTS_1'));
        }),
      );

      final result = await youtube.capabilities.video.comments!
          .getVideoComments('dQw4w9WgXcQ', page: 2);

      expect(
        _errorOf(result),
        isA<PaginationChainBrokenFailure>()
            .having(
              (error) => error.resource,
              'resource',
              'youtube.video-comments',
            )
            .having((error) => error.page, 'page', 2),
      );
      expect(requests, isEmpty, reason: 'no request may fall back to page one');

      await youtube.close();
    });

    test('another video cannot supply the token', () async {
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          return jsonResponse(
            _continuationOf(request) == null
                ? _watchNextWithCommentsToken('COMMENTS_1')
                : _commentsPageWithToken('COMMENTS_2'),
          );
        }),
      );

      final comments = youtube.capabilities.video.comments!;
      final first = await comments.getVideoComments('firstVideo');
      expect(
        (first as Success<Page<VideoComment>, Exception>).success.totalPages,
        2,
        reason: 'the first video must own a usable chain for this test',
      );

      final result = await comments.getVideoComments('secondVideo', page: 2);
      expect(
        _errorOf(result),
        isA<PaginationChainBrokenFailure>()
            .having(
              (error) => error.resource,
              'resource',
              'youtube.video-comments',
            )
            .having((error) => error.page, 'page', 2),
      );

      await youtube.close();
    });

    test('a stale first page without comments is a broken chain', () async {
      final releaseFirstPage = Completer<void>();
      var watchNextCalls = 0;
      final youtube = YouTube(
        httpClient: MockClient((_) async {
          watchNextCalls++;
          // 第一次首屏挂起到刷新之后才返回；两次都没有评论 continuation。
          if (watchNextCalls == 1) await releaseFirstPage.future;
          return jsonResponse(_withoutContinuation('watch_next.json'));
        }),
      );

      final comments = youtube.capabilities.video.comments!;
      final stale = comments.getVideoComments('video-1');
      final refreshed = await comments.getVideoComments('video-1');
      releaseFirstPage.complete();

      final refreshedPage =
          (refreshed as Success<Page<VideoComment>, Exception>).success;
      expect(refreshedPage.data, isEmpty);
      expect(
        _errorOf(await stale),
        isA<PaginationChainBrokenFailure>()
            .having(
              (error) => error.resource,
              'resource',
              'youtube.video-comments',
            )
            .having((error) => error.page, 'page', 1),
      );

      await youtube.close();
    });

    test('a page in flight during a refresh is a broken chain', () async {
      final releaseSecondPage = Completer<void>();
      var secondPageFetches = 0;
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final continuation = _continuationOf(request);
          if (continuation == null) {
            return jsonResponse(_watchNextWithCommentsToken('COMMENTS_1'));
          }
          // 首屏拿到的令牌是 COMMENTS_1，它请求回来的才是第 2 页专用的
          // COMMENTS_2；挂起的正是第 1 次 COMMENTS_2 请求。
          if (continuation == 'COMMENTS_2') {
            secondPageFetches++;
            if (secondPageFetches == 1) {
              await releaseSecondPage.future;
              return jsonResponse(_commentsPageWithToken('STALE_3'));
            }
          }
          return jsonResponse(_commentsPageWithToken('COMMENTS_2'));
        }),
      );

      final comments = youtube.capabilities.video.comments!;
      await comments.getVideoComments('video-1');
      final stale = comments.getVideoComments('video-1', page: 2);
      await comments.getVideoComments('video-1');
      releaseSecondPage.complete();

      expect(
        _errorOf(await stale),
        isA<PaginationChainBrokenFailure>()
            .having(
              (error) => error.resource,
              'resource',
              'youtube.video-comments',
            )
            .having((error) => error.page, 'page', 2),
      );

      await youtube.close();
    });

    test('a non-positive page is an input error, not a chain reset', () async {
      final requests = <String?>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final continuation = body['continuation'] as String?;
          requests.add(continuation);
          return jsonResponse(
            continuation == null
                ? _watchNextWithCommentsToken('COMMENTS_1')
                : _commentsPageWithToken('COMMENTS_2'),
          );
        }),
      );

      final comments = youtube.capabilities.video.comments!;
      await comments.getVideoComments('video-1');
      final invalid = await comments.getVideoComments('video-1', page: 0);

      expect(_errorOf(invalid), isNot(isA<PaginationChainBrokenFailure>()));
      expect(_errorOf(invalid), isA<Exception>());

      // 有效的分页链仍然可用：非法请求没有把它清掉。
      final second = await comments.getVideoComments('video-1', page: 2);
      expect(
        (second as Success<Page<VideoComment>, Exception>).success.totalPages,
        3,
      );
      expect(requests, [null, 'COMMENTS_1', 'COMMENTS_2']);

      await youtube.close();
    });

    test('another source instance cannot supply the token', () async {
      MockClient chainClient() => MockClient((request) async {
        return jsonResponse(
          _continuationOf(request) == null
              ? _watchNextWithCommentsToken('COMMENTS_1')
              : _commentsPageWithToken('COMMENTS_2'),
        );
      });
      final youtube = YouTube(httpClient: chainClient());
      final other = YouTube(httpClient: chainClient());
      addTearDown(other.close);

      final first = await youtube.capabilities.video.comments!.getVideoComments(
        'video-1',
      );
      expect(
        (first as Success<Page<VideoComment>, Exception>).success.totalPages,
        2,
        reason: 'the first instance must own a usable chain for this test',
      );

      final result = await other.capabilities.video.comments!.getVideoComments(
        'video-1',
        page: 2,
      );
      expect(
        _errorOf(result),
        isA<PaginationChainBrokenFailure>()
            .having(
              (error) => error.resource,
              'resource',
              'youtube.video-comments',
            )
            .having((error) => error.page, 'page', 2),
      );

      await youtube.close();
    });

    test('a refresh drops the tokens of the pages it replaced', () async {
      final requests = <String?>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final continuation = _continuationOf(request);
          requests.add(continuation);
          if (continuation == null) {
            return jsonResponse(_watchNextWithCommentsToken('COMMENTS_1'));
          }
          return jsonResponse(_commentsPageWithToken('COMMENTS_2'));
        }),
      );

      final comments = youtube.capabilities.video.comments!;
      await comments.getVideoComments('dQw4w9WgXcQ');
      await comments.getVideoComments('dQw4w9WgXcQ', page: 2);
      await comments.getVideoComments('dQw4w9WgXcQ');

      final result = await comments.getVideoComments('dQw4w9WgXcQ', page: 3);
      expect(_errorOf(result), isA<PaginationChainBrokenFailure>());
      expect(
        requests,
        [null, 'COMMENTS_1', 'COMMENTS_2', null, 'COMMENTS_1'],
        reason:
            'the refreshed page one replaced the old chain, so page three '
            'has no token to request',
      );

      await youtube.close();
    });

    test(
      'a first page in flight during a refresh keeps its token out',
      () async {
        final requests = <String?>[];
        final releaseFirst = Completer<void>();
        var watchNextCalls = 0;
        final youtube = YouTube(
          httpClient: MockClient((request) async {
            final continuation = _continuationOf(request);
            requests.add(continuation);
            if (continuation == null) {
              watchNextCalls++;
              if (watchNextCalls == 1) {
                await releaseFirst.future;
                return jsonResponse(_watchNextWithCommentsToken('STALE'));
              }
              return jsonResponse(_watchNextWithCommentsToken('FRESH'));
            }
            return continuation == 'STALE'
                ? jsonResponse(_commentsPageWithToken('STALE_2'))
                : jsonResponse(_commentsPageWithToken('COMMENTS_2'));
          }),
        );

        final comments = youtube.capabilities.video.comments!;
        final stale = comments.getVideoComments('dQw4w9WgXcQ');
        await comments.getVideoComments('dQw4w9WgXcQ');
        releaseFirst.complete();
        await stale;

        final second = await comments.getVideoComments('dQw4w9WgXcQ', page: 2);
        expect(second, isA<Success<Page<VideoComment>, Exception>>());
        expect(
          requests.last,
          'COMMENTS_2',
          reason:
              'the token stored by the refreshed chain wins over the stale '
              'response that arrived later',
        );
        expect(requests, isNot(contains('STALE_2')));

        await youtube.close();
      },
    );
  });

  group('YouTubeMediaStreamRemoteDataSource', () {
    test('resolves adaptive video and audio formats from the player', () async {
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          expect(request.url.path, '/youtubei/v1/player');
          return jsonResponse(loadYpiFixture('player.json'));
        }),
      );

      final result = await youtube.capabilities.video.stream!.getMediaStream(
        'dQw4w9WgXcQ',
      );

      expect(result, isA<Success<MediaStream, Exception>>());
      final stream = (result as Success<MediaStream, Exception>).success;
      expect(stream.videoUrl, startsWith('https://'));
      expect(stream.audioUrl, startsWith('https://'));
      expect(stream.headers['User-Agent'], isNotEmpty);
      expect(stream.height, 1080);
      expect(stream.qualityLabel, '1080p');
      expect(stream.streamId, isNotNull);
      expect(stream.codecs, isNotEmpty);
      expect(stream.alternatives, isNotEmpty);
      expect(
        stream.alternatives.map((option) => option.height),
        containsAll([2160, 1440, 720]),
      );

      await youtube.close();
    });

    test('honours the preferred height and stream id', () async {
      final youtube = YouTube(
        httpClient: MockClient(
          (_) async => jsonResponse(loadYpiFixture('player.json')),
        ),
      );

      final byHeight = await youtube.capabilities.video.stream!.getMediaStream(
        'dQw4w9WgXcQ',
        preferHeight: 720,
      );
      expect(byHeight, isA<Success<MediaStream, Exception>>());
      expect((byHeight as Success<MediaStream, Exception>).success.height, 720);

      final byStreamId = await youtube.capabilities.video.stream!
          .getMediaStream('dQw4w9WgXcQ', preferStreamId: 137);
      expect(byStreamId, isA<Success<MediaStream, Exception>>());
      final selected = (byStreamId as Success<MediaStream, Exception>).success;
      expect(selected.streamId, 137);
      expect(selected.height, 1080);

      await youtube.close();
    });

    test('returns an error when the player request fails', () async {
      final youtube = YouTube(
        httpClient: MockClient(
          (_) async => jsonResponse('unavailable', statusCode: 503),
        ),
      );

      final result = await youtube.capabilities.video.stream!.getMediaStream(
        'dQw4w9WgXcQ',
      );

      expect(result, isA<Error<MediaStream, Exception>>());
      await youtube.close();
    });

    test('rejects a page index: YouTube videos have no parts', () async {
      var requested = false;
      final youtube = YouTube(
        httpClient: MockClient((_) async {
          requested = true;
          return jsonResponse(loadYpiFixture('player.json'));
        }),
      );

      final result = await youtube.capabilities.video.stream!.getMediaStream(
        'dQw4w9WgXcQ',
        pageIndex: 2,
      );

      expect(result, isA<Error<MediaStream, Exception>>());
      expect(requested, isFalse, reason: '没有分 P 概念时不应发出请求，更不应静默播放第一条');
      await youtube.close();
    });
  });

  group('YouTubeUserVideosRemoteDataSource', () {
    test('maps the channel video tab into playable videos', () async {
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          expect(request.url.path, '/youtubei/v1/browse');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['browseId'], 'UCuAXFkgsw1L7xaCfnd5JJOw');
          expect(body['params'], isNotEmpty);
          return jsonResponse(loadYpiFixture('browse.json'));
        }),
      );

      final result = await youtube.capabilities.channel.videos!.fetchUserVideos(
        channelId: 'UCuAXFkgsw1L7xaCfnd5JJOw',
      );

      expect(result, isA<Success<Page<VideoModel>, Exception>>());
      final page = (result as Success<Page<VideoModel>, Exception>).success;
      expect(page.data, isNotEmpty);
      expect(page.data.every((video) => !video.id.startsWith('PXC_')), isTrue);
      expect(page.data.every((video) => video.title.isNotEmpty), isTrue);
      expect(page.data.first.url, contains('watch?v='));
      expect(page.data.first.viewCount, isNotNull);
      expect(page.data.first.uploadDate, isNotNull);
      // 频道页只给中文相对时间（如「3个月前」），解析出的只是估算值。
      expect(
        page.data.first.publishedAtPrecision,
        PublishedAtPrecision.relative,
      );
      // 精度只在有时间时声明：缺失由 null 表达。
      expect(
        page.data.every(
          (video) =>
              (video.uploadDate == null) ==
              (video.publishedAtPrecision == null),
        ),
        isTrue,
      );

      await youtube.close();
    });

    test('returns an error when the channel request fails', () async {
      final youtube = YouTube(
        httpClient: MockClient(
          (_) async => jsonResponse('unavailable', statusCode: 503),
        ),
      );

      final result = await youtube.capabilities.channel.videos!.fetchUserVideos(
        channelId: 'UCuAXFkgsw1L7xaCfnd5JJOw',
      );

      expect(result, isA<Error<Page<VideoModel>, Exception>>());
      await youtube.close();
    });

    test('pages with the token the previous page returned', () async {
      final bodies = <Map<String, dynamic>>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          bodies.add(body);
          return jsonResponse(
            loadYpiFixture(
              body['continuation'] == null
                  ? 'browse.json'
                  : 'browse_continuation.json',
            ),
          );
        }),
      );

      final videos = youtube.capabilities.channel.videos!;
      final first = await videos.fetchUserVideos(
        channelId: 'UCuAXFkgsw1L7xaCfnd5JJOw',
      );
      expect(
        (first as Success<Page<VideoModel>, Exception>).success.totalPages,
        2,
      );

      final second = await videos.fetchUserVideos(
        channelId: 'UCuAXFkgsw1L7xaCfnd5JJOw',
        page: 2,
      );
      expect(second, isA<Success<Page<VideoModel>, Exception>>());
      expect(bodies.first['browseId'], 'UCuAXFkgsw1L7xaCfnd5JJOw');
      expect(bodies[1]['continuation'], isNotNull);
      expect(
        bodies[1]['browseId'],
        isNull,
        reason: 'a next page must carry its token, never re-request page one',
      );

      await youtube.close();
    });

    test('a first page without a token just ends the list', () async {
      final youtube = YouTube(
        httpClient: MockClient(
          (_) async => jsonResponse(_withoutContinuation('browse.json')),
        ),
      );

      final page = await youtube.capabilities.channel.videos!.fetchUserVideos(
        channelId: 'UCuAXFkgsw1L7xaCfnd5JJOw',
      );

      final success = (page as Success<Page<VideoModel>, Exception>).success;
      expect(success.data, isNotEmpty);
      expect(success.totalPages, 1);

      await youtube.close();
    });

    test('a next page without its token is a broken chain', () async {
      final requests = <http.Request>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          requests.add(request);
          return jsonResponse(loadYpiFixture('browse.json'));
        }),
      );

      final result = await youtube.capabilities.channel.videos!.fetchUserVideos(
        channelId: 'UCuAXFkgsw1L7xaCfnd5JJOw',
        page: 2,
      );

      expect(
        _errorOf(result),
        isA<PaginationChainBrokenFailure>()
            .having(
              (error) => error.resource,
              'resource',
              'youtube.channel-videos',
            )
            .having((error) => error.page, 'page', 2),
      );
      expect(requests, isEmpty, reason: 'no request may fall back to page one');

      await youtube.close();
    });

    test('another channel cannot supply the token', () async {
      final youtube = YouTube(
        httpClient: MockClient(
          (_) async => jsonResponse(loadYpiFixture('browse.json')),
        ),
      );

      final videos = youtube.capabilities.channel.videos!;
      await videos.fetchUserVideos(channelId: 'firstChannel');

      final result = await videos.fetchUserVideos(
        channelId: 'secondChannel',
        page: 2,
      );
      expect(_errorOf(result), isA<PaginationChainBrokenFailure>());

      await youtube.close();
    });

    test('a page in flight during a refresh is a broken chain', () async {
      final releasePageTwo = Completer<void>();
      var pageOneCalls = 0;
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final continuation = _continuationOf(request);
          if (continuation != null) {
            await releasePageTwo.future;
            return jsonResponse(loadYpiFixture('browse_continuation.json'));
          }
          pageOneCalls++;
          return jsonResponse(loadYpiFixture('browse.json'));
        }),
      );

      final videos = youtube.capabilities.channel.videos!;
      await videos.fetchUserVideos(channelId: 'UCuAXFkgsw1L7xaCfnd5JJOw');
      final stale = videos.fetchUserVideos(
        channelId: 'UCuAXFkgsw1L7xaCfnd5JJOw',
        page: 2,
      );
      await videos.fetchUserVideos(channelId: 'UCuAXFkgsw1L7xaCfnd5JJOw');
      releasePageTwo.complete();

      // 过期响应不能伪装成「最后一页」：它已不属于刷新后的新链。
      expect(
        _errorOf(await stale),
        isA<PaginationChainBrokenFailure>()
            .having(
              (error) => error.resource,
              'resource',
              'youtube.channel-videos',
            )
            .having((error) => error.page, 'page', 2),
      );
      expect(pageOneCalls, 2);

      await youtube.close();
    });

    test('a refresh drops the tokens of the pages it replaced', () async {
      final requests = <String?>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final continuation = body['continuation'] as String?;
          requests.add(continuation);
          return jsonResponse(
            loadYpiFixture(
              continuation == null ? 'browse.json' : 'browse_continuation.json',
            ),
          );
        }),
      );

      final videos = youtube.capabilities.channel.videos!;
      await videos.fetchUserVideos(channelId: 'UCuAXFkgsw1L7xaCfnd5JJOw');
      await videos.fetchUserVideos(
        channelId: 'UCuAXFkgsw1L7xaCfnd5JJOw',
        page: 2,
      );
      await videos.fetchUserVideos(channelId: 'UCuAXFkgsw1L7xaCfnd5JJOw');

      final result = await videos.fetchUserVideos(
        channelId: 'UCuAXFkgsw1L7xaCfnd5JJOw',
        page: 3,
      );

      expect(_errorOf(result), isA<PaginationChainBrokenFailure>());
      expect(
        requests,
        hasLength(3),
        reason:
            'page three has no token after the refresh, so it must not '
            'reach the network',
      );

      await youtube.close();
    });
  });

  group('YouTubePlaylistContentRemoteDataSource', () {
    test('maps a playlist page into a PlaylistDetail', () async {
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          expect(request.url.path, '/youtubei/v1/browse');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['browseId'], 'VLPL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ');
          return jsonResponse(loadYpiFixture('browse_playlist.json'));
        }),
      );

      final result = await youtube.capabilities.playlist.content!
          .fetchPlaylistContent(
            playlistId: 'PL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ',
          );

      expect(result, isA<Success<Page<PlaylistDetail>, Exception>>());
      final page = (result as Success<Page<PlaylistDetail>, Exception>).success;
      expect(page.data, hasLength(1));
      final detail = page.data.first;
      expect(detail.title, 'Flutter Tutorial for Beginners');
      expect(detail.totalCount, 36);
      expect(detail.creatorName, 'Net Ninja');
      expect(detail.items, isNotEmpty);
      expect(detail.items.first.id, isNotEmpty);
      expect(detail.items.first.duration, isNotNull);

      await youtube.close();
    });

    test('returns an error when the playlist request fails', () async {
      final youtube = YouTube(
        httpClient: MockClient(
          (_) async => jsonResponse('unavailable', statusCode: 503),
        ),
      );

      final result = await youtube.capabilities.playlist.content!
          .fetchPlaylistContent(
            playlistId: 'PL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ',
          );

      expect(result, isA<Error<Page<PlaylistDetail>, Exception>>());
      await youtube.close();
    });

    test('pages with the token the previous page returned', () async {
      final bodies = <Map<String, dynamic>>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          bodies.add(body);
          return jsonResponse(loadYpiFixture('browse_playlist.json'));
        }),
      );

      final content = youtube.capabilities.playlist.content!;
      final first = await content.fetchPlaylistContent(
        playlistId: 'PL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ',
      );
      expect(
        (first as Success<Page<PlaylistDetail>, Exception>).success.totalPages,
        2,
      );

      final second = await content.fetchPlaylistContent(
        playlistId: 'PL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ',
        page: 2,
      );
      expect(second, isA<Success<Page<PlaylistDetail>, Exception>>());
      expect(bodies.first['browseId'], 'VLPL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ');
      expect(bodies[1]['continuation'], isNotNull);
      expect(
        bodies[1]['browseId'],
        isNull,
        reason: 'a next page must carry its token, never re-request page one',
      );

      await youtube.close();
    });

    test('a first page without a token just ends the list', () async {
      final youtube = YouTube(
        httpClient: MockClient(
          (_) async =>
              jsonResponse(_withoutContinuation('browse_playlist.json')),
        ),
      );

      final page = await youtube.capabilities.playlist.content!
          .fetchPlaylistContent(
            playlistId: 'PL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ',
          );

      final success =
          (page as Success<Page<PlaylistDetail>, Exception>).success;
      expect(success.data, isNotEmpty);
      expect(success.totalPages, 1);

      await youtube.close();
    });

    test('a next page without its token is a broken chain', () async {
      final requests = <http.Request>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          requests.add(request);
          return jsonResponse(loadYpiFixture('browse_playlist.json'));
        }),
      );

      final result = await youtube.capabilities.playlist.content!
          .fetchPlaylistContent(
            playlistId: 'PL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ',
            page: 2,
          );

      expect(
        _errorOf(result),
        isA<PaginationChainBrokenFailure>()
            .having(
              (error) => error.resource,
              'resource',
              'youtube.playlist-content',
            )
            .having((error) => error.page, 'page', 2),
      );
      expect(requests, isEmpty, reason: 'no request may fall back to page one');

      await youtube.close();
    });

    test('a refresh drops the tokens of the pages it replaced', () async {
      final requests = <String?>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final continuation = _continuationOf(request);
          requests.add(continuation);
          return jsonResponse(
            loadYpiFixture(
              continuation == null
                  ? 'browse_playlist.json'
                  : 'browse_continuation.json',
            ),
          );
        }),
      );

      final content = youtube.capabilities.playlist.content!;
      await content.fetchPlaylistContent(
        playlistId: 'PL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ',
      );
      await content.fetchPlaylistContent(
        playlistId: 'PL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ',
        page: 2,
      );
      await content.fetchPlaylistContent(
        playlistId: 'PL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ',
      );

      final result = await content.fetchPlaylistContent(
        playlistId: 'PL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ',
        page: 3,
      );

      expect(_errorOf(result), isA<PaginationChainBrokenFailure>());
      expect(
        requests,
        hasLength(3),
        reason:
            'page three has no token after the refresh, so it must not '
            'reach the network',
      );

      await youtube.close();
    });

    test('a page in flight during a refresh is a broken chain', () async {
      final releasePageTwo = Completer<void>();
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          if (_continuationOf(request) != null) {
            await releasePageTwo.future;
            return jsonResponse(loadYpiFixture('browse_continuation.json'));
          }
          return jsonResponse(loadYpiFixture('browse_playlist.json'));
        }),
      );

      final content = youtube.capabilities.playlist.content!;
      await content.fetchPlaylistContent(
        playlistId: 'PL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ',
      );
      final stale = content.fetchPlaylistContent(
        playlistId: 'PL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ',
        page: 2,
      );
      await content.fetchPlaylistContent(
        playlistId: 'PL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ',
      );
      releasePageTwo.complete();

      expect(
        _errorOf(await stale),
        isA<PaginationChainBrokenFailure>()
            .having(
              (error) => error.resource,
              'resource',
              'youtube.playlist-content',
            )
            .having((error) => error.page, 'page', 2),
      );

      await youtube.close();
    });

    test('another playlist cannot supply the token', () async {
      final youtube = YouTube(
        httpClient: MockClient(
          (_) async => jsonResponse(loadYpiFixture('browse_playlist.json')),
        ),
      );

      final content = youtube.capabilities.playlist.content!;
      await content.fetchPlaylistContent(playlistId: 'firstPlaylist');

      final result = await content.fetchPlaylistContent(
        playlistId: 'secondPlaylist',
        page: 2,
      );
      expect(_errorOf(result), isA<PaginationChainBrokenFailure>());

      await youtube.close();
    });
  });

  group('YouTube facade', () {
    test(
      'exposes every implemented capability with the youtube source id',
      () async {
        final youtube = YouTube(
          httpClient: MockClient((_) async => http.Response('', 200)),
        );

        expect(youtube.capabilities.video.detail!.sourceId, 'youtube');
        expect(youtube.capabilities.video.comments!.sourceId, 'youtube');
        expect(youtube.capabilities.video.stream!.sourceId, 'youtube');
        expect(youtube.capabilities.channel.videos!.sourceId, 'youtube');
        expect(youtube.capabilities.playlist.content!.sourceId, 'youtube');
        expect(youtube.capabilities.video.replies, isNull);
        expect(
          youtube.capabilities.feeds.videos.map((feed) => feed.id),
          equals(['live', 'gaming', 'podcasts']),
        );
        expect(
          youtube.capabilities.feeds.videos.map((feed) => feed.sourceId),
          everyElement('youtube'),
        );

        await youtube.close();
      },
    );
  });
}
