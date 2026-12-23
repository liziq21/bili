import 'dart:convert';
import 'dart:io';

import 'package:bilibili/bilibili.dart';
import 'package:bpi/bpi.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:model/model.dart';

class MockNetworkVideoDataSource({
  required final Map<String, dynamic> videoDetailJson,
  required final Map<String, dynamic> videoRelationJson,
  required final List<dynamic> relatedVideosJson,
  required final Map<String, dynamic> replyListJson,
  required final Map<String, dynamic> replyReplyListJson,

  /// 让 reply/list 抛错，用来验证风控拒绝的分类。
  final Exception? replyListError,

  /// 让 view 抛错，用来验证详情请求的风控拒绝分类。
  final Exception? detailError,

  /// 章节来源（player/v2）的响应；为 null 时按原始响应构造。
  var Map<String, dynamic>? playerInfoJson,

  /// 让 player/v2 抛错，用来验证降级路径。
  var Object? playerInfoError,
  final NetworkBiliDanmakuDocument? danmakuDocument,
}) implements NetworkVideoDataSource {
  @override
  Future<NetworkBangumiPlayUrlV2> getBangumiPlayUrlV2({
    int? epId,
    int? cid,
    int qn = 80,
    int fnval = 4048,
    int fourk = 1,
  }) => throw UnimplementedError();

  @override
  Future<NetworkBiliVideoParts> getVideoParts({required String bvid}) =>
      throw UnimplementedError();

  @override
  Future<NetworkBiliVideoSnapshot> getVideoSnapshot({
    required String bvid,
    int index = 1,
  }) => throw UnimplementedError();

  @override
  Future<NetworkBiliVideoTags> getVideoTags({required String bvid}) =>
      throw UnimplementedError();

  final replyReplyCalls = <(int, int, int, int)>[];

  final playerInfoCalls = <(String, int)>[];

  final danmakuCids = <int>[];

  @override
  Future<VideoDetailData> getVideoDetail({required String bvid}) async {
    final failure = detailError;
    if (failure != null) throw failure;
    return VideoDetailData.fromJson(
      videoDetailJson['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<NetworkVideoRelation> getVideoRelation({required String bvid}) async {
    return NetworkVideoRelation.fromJson(
      videoRelationJson['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<List<NetworkRelatedVideo>> getRelatedVideos({
    required String bvid,
  }) async {
    return (relatedVideosJson)
        .map((e) => NetworkRelatedVideo.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<NetworkReplyData> getReplyList({
    required int oid,
    required int type,
    int page = 1,
    int sort = 1,
    String? nextOffset,
  }) async {
    final failure = replyListError;
    if (failure != null) throw failure;
    return NetworkReplyData.fromJson(
      replyListJson['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<NetworkReplyReplyData> getReplyReplyList({
    required int oid,
    required int root,
    required int type,
    int page = 1,
  }) async {
    replyReplyCalls.add((oid, root, type, page));
    return NetworkReplyReplyData.fromJson(
      replyReplyListJson['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<NetworkPlayUrl> getPlayUrl({
    required String bvid,
    required int cid,
    int qn = 80,
    int fnval = 4048,
    int fourk = 1,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<NetworkBiliPlayerInfo> getPlayerInfo({
    required String bvid,
    required int cid,
  }) async {
    playerInfoCalls.add((bvid, cid));
    final error = playerInfoError;
    if (error != null) throw error;
    // Chopper 层已经把响应体的 data 拆出来，模型直接对应 data。
    return NetworkBiliPlayerInfo.fromJson(
      playerInfoJson ?? const <String, dynamic>{'aid': 0, 'bvid': '', 'cid': 0},
    );
  }

  @override
  Future<NetworkBiliDanmakuDocument> getDanmaku({required int cid}) async {
    danmakuCids.add(cid);
    final document = danmakuDocument;
    if (document == null) throw UnimplementedError();
    return document;
  }

  @override
  Future<NetworkBangumiSeasonData> getBangumiSeason({
    int? seasonId,
    int? epId,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<NetworkPlayUrl> getBangumiPlayUrl({
    int? epId,
    int? cid,
    int qn = 80,
    int fnval = 4048,
    int fourk = 1,
  }) async {
    throw UnimplementedError();
  }
}

void main() {
  File findFile(String fileName) {
    final candidatePaths = [
      'packages/bilibili/bpi/testing/$fileName',
      'bpi/testing/$fileName',
    ];
    for (final path in candidatePaths) {
      final file = File(path);
      if (file.existsSync()) return file;
    }
    return File(candidatePaths.first);
  }

  dynamic loadJson(String fileName) {
    final file = findFile(fileName);
    return jsonDecode(file.readAsStringSync());
  }

  /// 只替换详情响应，其余接口沿用录制 fixture。
  MockNetworkVideoDataSource networkWithDetail(Map<String, dynamic> data) =>
      MockNetworkVideoDataSource(
        videoDetailJson: {'data': data},
        videoRelationJson:
            loadJson('video_relation.json') as Map<String, dynamic>,
        relatedVideosJson:
            (loadJson('related_videos.json') as Map<String, dynamic>)['data']
                as List<dynamic>,
        replyListJson: {
          'data': {'replies': <dynamic>[]},
        },
        replyReplyListJson: {
          'data': {'replies': <dynamic>[]},
        },
      );

  /// 用录制 fixture 的其余字段拼一份 [count] 个分 P 的详情，cid 为 1001 起。
  Map<String, dynamic> dataWithParts(int count) {
    final detailJson = loadJson('video_detail.json') as Map<String, dynamic>;
    final data = Map<String, dynamic>.from(
      detailJson['data'] as Map<String, dynamic>,
    );
    data['pages'] = [
      for (var page = 1; page <= count; page++)
        {
          'cid': 1000 + page,
          'page': page,
          'from': 'vupload',
          'part': 'P$page',
          'duration': 60,
        },
    ];
    return data;
  }

  group('BiliVideoDetailRemoteDataSource & BiliVideoCommentRemoteDataSource', () {
    late MockNetworkVideoDataSource mockNetwork;
    late BiliVideoDetailRemoteDataSource detailDataSource;
    late BiliVideoCommentRemoteDataSource commentDataSource;
    late BiliDanmakuRemoteDataSource danmakuDataSource;

    setUp(() {
      final detailJson = loadJson('video_detail.json');
      final relationJson = loadJson('video_relation.json');
      final relatedJson = loadJson('related_videos.json');
      final replyJson = loadJson('reply_list.json');
      final replyReplyJson = loadJson('reply_reply_list.json');

      mockNetwork = MockNetworkVideoDataSource(
        videoDetailJson: detailJson as Map<String, dynamic>,
        videoRelationJson: relationJson as Map<String, dynamic>,
        relatedVideosJson:
            (relatedJson as Map<String, dynamic>)['data'] as List<dynamic>,
        replyListJson: replyJson as Map<String, dynamic>,
        replyReplyListJson: replyReplyJson as Map<String, dynamic>,
        danmakuDocument: const NetworkBiliDanmakuDocument(
          chatServer: 'chat.bilibili.com',
          chatId: 137646676,
          mission: 0,
          maxLimit: 500,
          state: 0,
          realName: 0,
          comments: [
            NetworkBiliDanmaku(
              startSeconds: 1.5,
              mode: 5,
              fontSize: 25,
              color: 0xFFFFFF,
              sentAt: 1,
              pool: 0,
              userHash: 'hash',
              rowId: 7,
              content: '顶部弹幕',
            ),
          ],
        ),
      );

      detailDataSource = BiliVideoDetailRemoteDataSource(network: mockNetwork);
      commentDataSource = BiliVideoCommentRemoteDataSource(
        network: mockNetwork,
      );
      danmakuDataSource = BiliDanmakuRemoteDataSource(network: mockNetwork);
    });

    MockNetworkVideoDataSource networkWithReplyError(Exception error) =>
        MockNetworkVideoDataSource(
          videoDetailJson:
              loadJson('video_detail.json') as Map<String, dynamic>,
          videoRelationJson:
              loadJson('video_relation.json') as Map<String, dynamic>,
          relatedVideosJson:
              (loadJson('related_videos.json') as Map<String, dynamic>)['data']
                  as List<dynamic>,
          replyListJson: loadJson('reply_list.json') as Map<String, dynamic>,
          replyReplyListJson:
              loadJson('reply_reply_list.json') as Map<String, dynamic>,
          replyListError: error,
        );

    test(
      'getVideoDetail maps detail, owner, relation, and related videos',
      () async {
        final result = await detailDataSource.getVideoDetail('BV1GJ411x7vy');
        expect(result.isSuccess(), isTrue);

        final detail = (result as dynamic).success;
        expect(detail.video.id, equals('BV1GJ411x7vy'));
        expect(detail.video.title, isNotEmpty);
        expect(detail.creator, isNotNull);
        expect(detail.creator?.name, isNotEmpty);
        expect(
          detail.creator?.profileUrl,
          'https://space.bilibili.com/${detail.creator?.id}',
        );
        expect(detail.relatedVideos, isNotEmpty);
      },
    );

    test('getVideoDetail maps danmaku count and copyright', () async {
      // 用非零的 stat.danmaku：fixture 原值是 0，恒返回 0 的映射器也能通过。
      final detailJson = loadJson('video_detail.json') as Map<String, dynamic>;
      final data =
          Map<String, dynamic>.from(detailJson['data'] as Map<String, dynamic>)
            ..['stat'] = {
              ...(detailJson['data'] as Map<String, dynamic>)['stat']
                  as Map<String, dynamic>,
              'danmaku': 4242,
              'view': 777,
              'reply': 4243,
            };

      final result = await BiliVideoDetailRemoteDataSource(
        network: networkWithDetail(data),
      ).getVideoDetail('BV1GJ411x7vy');

      expect(result.isSuccess(), isTrue);
      final detail = (result as dynamic).success;
      expect(detail.video.danmakuCount, 4242);
      expect(detail.video.viewCount, 777);
      expect(detail.commentCount, 4243);
      expect(detail.copyright, VideoCopyright.original);
    });

    test(
      'getVideoDetail keeps stats null when the response omits stat',
      () async {
        final detailJson =
            loadJson('video_detail.json') as Map<String, dynamic>;
        final data = Map<String, dynamic>.from(
          detailJson['data'] as Map<String, dynamic>,
        )..remove('stat');

        final result = await BiliVideoDetailRemoteDataSource(
          network: networkWithDetail(data),
        ).getVideoDetail('BV1GJ411x7vy');

        expect(result.isSuccess(), isTrue);
        final detail = (result as dynamic).success;
        // 「接口没给」不能折成 0，否则页头会显示编造的播放量。
        expect(detail.video.viewCount, isNull);
        expect(detail.video.danmakuCount, isNull);
        // 互动计数同理：stat 缺失时是未知（null），不是 0。
        expect(detail.likeCount, isNull);
        expect(detail.favoriteCount, isNull);
        expect(detail.shareCount, isNull);
        expect(detail.commentCount, isNull);
      },
    );

    test('getVideoDetail leaves copyright null for an unknown code', () async {
      final detailJson = loadJson('video_detail.json') as Map<String, dynamic>;
      final data = Map<String, dynamic>.from(
        detailJson['data'] as Map<String, dynamic>,
      )..['copyright'] = 3;
      final network = MockNetworkVideoDataSource(
        videoDetailJson: {'data': data},
        videoRelationJson:
            loadJson('video_relation.json') as Map<String, dynamic>,
        relatedVideosJson:
            (loadJson('related_videos.json') as Map<String, dynamic>)['data']
                as List<dynamic>,
        replyListJson: loadJson('reply_list.json') as Map<String, dynamic>,
        replyReplyListJson:
            loadJson('reply_reply_list.json') as Map<String, dynamic>,
      );

      final result = await BiliVideoDetailRemoteDataSource(network: network)
          .getVideoDetail('BV1GJ411x7vy');

      expect((result as dynamic).success.copyright, isNull);
    });

    test(
      'getVideoDetail maps player view_points into sorted chapters',
      () async {
        mockNetwork.playerInfoJson = {
          'aid': 1,
          'bvid': 'BV1GJ411x7vy',
          'cid': 1,
          'view_points': [
            {'from': 90, 'to': 120, 'content': '第三段'},
            {'from': 10, 'to': 40, 'content': '开场'},
            {'from': 50, 'to': 80, 'content': '   '},
            {'to': 80, 'content': '缺起点'},
            {'from': 30.6, 'to': 45, 'content': '中段'},
          ],
        };

        final result = await detailDataSource.getVideoDetail('BV1GJ411x7vy');
        expect(result.isSuccess(), isTrue);

        final chapters = (result as dynamic).success.chapters as List;
        // 空白标题与缺起点的看点被丢掉，其余按起点升序。
        expect(
          chapters
              .map((c) => (c.startSeconds as int, c.title as String))
              .toList(),
          [(10, '开场'), (31, '中段'), (90, '第三段')],
        );
        // 查询用的是第一个分 P 的 cid。
        final detailJson =
            loadJson('video_detail.json') as Map<String, dynamic>;
        final firstCid =
            (detailJson['data'] as Map<String, dynamic>)['pages'][0]['cid']
                as int;
        expect(mockNetwork.playerInfoCalls, [('BV1GJ411x7vy', firstCid)]);
      },
    );

    test(
      'getVideoDetail resolves chapters with the requested part cid',
      () async {
        final network = MockNetworkVideoDataSource(
          videoDetailJson: {'data': dataWithParts(3)},
          videoRelationJson:
              loadJson('video_relation.json') as Map<String, dynamic>,
          relatedVideosJson:
              (loadJson('related_videos.json') as Map<String, dynamic>)['data']
                  as List<dynamic>,
          replyListJson: {
            'data': {'replies': <dynamic>[]},
          },
          replyReplyListJson: {
            'data': {'replies': <dynamic>[]},
          },
        );

        final result = await BiliVideoDetailRemoteDataSource(network: network)
            .getVideoDetail('BV1GJ411x7vy', pageIndex: 2);

        expect(result.isSuccess(), isTrue);
        expect(network.playerInfoCalls, [('BV1GJ411x7vy', 1002)]);
      },
    );

    test(
      'getVideoDetail does not fall back to the first part chapters',
      () async {
        final network = MockNetworkVideoDataSource(
          videoDetailJson: {'data': dataWithParts(2)},
          videoRelationJson:
              loadJson('video_relation.json') as Map<String, dynamic>,
          relatedVideosJson:
              (loadJson('related_videos.json') as Map<String, dynamic>)['data']
                  as List<dynamic>,
          replyListJson: {
            'data': {'replies': <dynamic>[]},
          },
          replyReplyListJson: {
            'data': {'replies': <dynamic>[]},
          },
        );

        for (final pageIndex in [0, 3, -1]) {
          final result = await BiliVideoDetailRemoteDataSource(network: network)
              .getVideoDetail('BV1GJ411x7vy', pageIndex: pageIndex);

          expect(result.isSuccess(), isTrue, reason: '$pageIndex');
          expect((result as dynamic).success.chapters, isEmpty);
        }
        expect(network.playerInfoCalls, isEmpty);
      },
    );

    test(
      'getVideoDetail degrades to empty chapters when player/v2 fails',
      () async {
        mockNetwork.playerInfoError = Exception('player unavailable');

        final result = await detailDataSource.getVideoDetail('BV1GJ411x7vy');
        expect(result.isSuccess(), isTrue);
        expect((result as dynamic).success.chapters, isEmpty);
      },
    );

    test('getVideoDetail maps ugc_season into a playlist ref with <mid>:<seasonId> id', () async {
      final detailJson = loadJson('video_detail.json') as Map<String, dynamic>;
      final data = Map<String, dynamic>.from(
        detailJson['data'] as Map<String, dynamic>,
      );
      data['ugc_season'] = {
        'id': 777,
        'title': '合集标题',
        'cover': '//i0.hdslb.com/bfs/archive/cover.jpg',
        'mid': 42,
        'intro': 'intro',
        'sections': [
          {
            'title': '第一节',
            'id': 1,
            'episodes': [
              {'id': 1, 'aid': 11, 'cid': 21, 'title': 'e1', 'bvid': 'BV1a'},
              {'id': 2, 'aid': 12, 'cid': 22, 'title': 'e2', 'bvid': 'BV1b'},
            ],
          },
          {
            'title': '第二节',
            'id': 2,
            'episodes': [
              {'id': 3, 'aid': 13, 'cid': 23, 'title': 'e3', 'bvid': 'BV1c'},
            ],
          },
        ],
      };

      final ugcNetwork = MockNetworkVideoDataSource(
        videoDetailJson: {'data': data},
        videoRelationJson:
            loadJson('video_relation.json') as Map<String, dynamic>,
        relatedVideosJson:
            (loadJson('related_videos.json') as Map<String, dynamic>)['data']
                as List<dynamic>,
        replyListJson: loadJson('reply_list.json') as Map<String, dynamic>,
        replyReplyListJson:
            loadJson('reply_reply_list.json') as Map<String, dynamic>,
      );
      final ugcDataSource = BiliVideoDetailRemoteDataSource(
        network: ugcNetwork,
      );

      final result = await ugcDataSource.getVideoDetail('BV1GJ411x7vy');
      expect(result.isSuccess(), isTrue);

      final playlist =
          (result as dynamic).success.playlist as VideoPlaylistRef?;
      expect(playlist, isNotNull);
      expect(playlist!.id, '42:777');
      expect(playlist.title, '合集标题');
      expect(playlist.totalCount, 3);
      expect(playlist.coverUrl, startsWith('https://'));
    });

    test(
      'getVideoDetail ignores a ugc_season whose owner mid is non-positive',
      () async {
        final detailJson =
            loadJson('video_detail.json') as Map<String, dynamic>;
        final data = Map<String, dynamic>.from(
          detailJson['data'] as Map<String, dynamic>,
        );
        data['ugc_season'] = {
          'id': 777,
          'title': '合集标题',
          'cover': '//i0.hdslb.com/bfs/archive/cover.jpg',
          'mid': 0,
          'intro': 'intro',
          'sections': [
            {
              'title': '第一节',
              'id': 1,
              'episodes': [
                {'id': 1, 'aid': 11, 'cid': 21, 'title': 'e1', 'bvid': 'BV1a'},
              ],
            },
          ],
        };

        final ugcNetwork = MockNetworkVideoDataSource(
          videoDetailJson: {'data': data},
          videoRelationJson:
              loadJson('video_relation.json') as Map<String, dynamic>,
          relatedVideosJson:
              (loadJson('related_videos.json') as Map<String, dynamic>)['data']
                  as List<dynamic>,
          replyListJson: loadJson('reply_list.json') as Map<String, dynamic>,
          replyReplyListJson:
              loadJson('reply_reply_list.json') as Map<String, dynamic>,
        );
        final ugcDataSource = BiliVideoDetailRemoteDataSource(
          network: ugcNetwork,
        );

        final result = await ugcDataSource.getVideoDetail('BV1GJ411x7vy');
        expect(result.isSuccess(), isTrue);
        expect((result as dynamic).success.playlist, isNull);
      },
    );

    test(
      'getVideoDetail leaves playlist null when the video has no ugc_season',
      () async {
        final result = await detailDataSource.getVideoDetail('BV1GJ411x7vy');
        expect(result.isSuccess(), isTrue);
        expect((result as dynamic).success.playlist, isNull);
      },
    );

    test('getVideoDetail projects a risk-control rejection onto RateLimitedFailure', () async {
      final source = BiliVideoDetailRemoteDataSource(
        network: MockNetworkVideoDataSource(
          videoDetailJson:
              loadJson('video_detail.json') as Map<String, dynamic>,
          videoRelationJson:
              loadJson('video_relation.json') as Map<String, dynamic>,
          relatedVideosJson:
              (loadJson('related_videos.json') as Map<String, dynamic>)['data']
                  as List<dynamic>,
          replyListJson: loadJson('reply_list.json') as Map<String, dynamic>,
          replyReplyListJson:
              loadJson('reply_reply_list.json') as Map<String, dynamic>,
          detailError: const BiliRiskControlException('too many requests'),
        ),
      );

      final result = await source.getVideoDetail('BV1GJ411x7vy');

      expect(result.tryGetError(), isA<RateLimitedFailure>());
    });

    test('getVideoComments maps reply list to VideoComment page', () async {
      final result = await commentDataSource.getVideoComments(
        'BV1GJ411x7vy',
        page: 1,
      );
      expect(result.isSuccess(), isTrue);

      final page = (result as dynamic).success;
      expect(page.number, equals(1));
      expect(page.data, isNotEmpty);
      expect(page.data.first.authorName, isNotEmpty);
    });

    test(
      'getVideoComments maps the reply emote map to VideoCommentEmote',
      () async {
        final source = BiliVideoCommentRemoteDataSource(
          network: MockNetworkVideoDataSource(
            videoDetailJson:
                loadJson('video_detail.json') as Map<String, dynamic>,
            videoRelationJson:
                loadJson('video_relation.json') as Map<String, dynamic>,
            relatedVideosJson:
                (loadJson('related_videos.json')
                        as Map<String, dynamic>)['data']
                    as List<dynamic>,
            replyListJson: {
              'data': {
                'replies': [
                  {
                    'rpid': 1,
                    'oid': 2,
                    'type': 1,
                    'mid': 3,
                    'member': {
                      'mid': '3',
                      'uname': 'A',
                      'sex': '',
                      'sign': '',
                      'avatar': '//i1.hdslb.com/bfs/face/a.jpg',
                    },
                    'content': {
                      'message': 'hello [smile]',
                      'emote': {
                        '[smile]': {
                          'text': '[smile]',
                          'url': '//i0.hdslb.com/bfs/emote/smile.png',
                        },
                        '[evil]': {
                          'text': '[evil]',
                          'url': 'https://evil.example/tracker.png',
                        },
                      },
                    },
                    'replies': [
                      {
                        'rpid': 2,
                        'oid': 2,
                        'type': 1,
                        'mid': 4,
                        'root': 1,
                        'member': {
                          'mid': '4',
                          'uname': 'B',
                          'sex': '',
                          'sign': '',
                          'avatar': '//i1.hdslb.com/bfs/face/b.jpg',
                        },
                        'content': {
                          'message': 'reply [smile2]',
                          'emote': {
                            '[smile2]': {
                              'text': '[smile2]',
                              'url': '//i1.hdslb.com/bfs/emote/smile2.png',
                            },
                          },
                        },
                      },
                    ],
                  },
                ],
              },
            },
            replyReplyListJson: {
              'data': {'replies': <dynamic>[]},
            },
          ),
        );

        final result = await source.getVideoComments('2');

        expect(result.isSuccess(), isTrue);
        final page = (result as dynamic).success;
        final comment = page.data.single;
        expect(comment.content, 'hello [smile]');
        // The arbitrary host in the emote map is dropped; only the CDN stays.
        expect(comment.emotes, hasLength(1));
        expect(comment.emotes.single.token, '[smile]');
        expect(
          comment.emotes.single.url,
          'https://i0.hdslb.com/bfs/emote/smile.png',
        );
        final nested = comment.replies.single;
        expect(nested.emotes, hasLength(1));
        expect(nested.emotes.single.token, '[smile2]');
        expect(
          nested.emotes.single.url,
          'https://i1.hdslb.com/bfs/emote/smile2.png',
        );
      },
    );

    test('getVideoComments projects a risk-control rejection onto RateLimitedFailure', () async {
      final source = BiliVideoCommentRemoteDataSource(
        network: networkWithReplyError(
          const BiliRiskControlException('too many requests'),
        ),
      );

      final result = await source.getVideoComments('80431228');

      expect(result.tryGetError(), isA<RateLimitedFailure>());
    });

    test('getVideoComments projects a closed comment section onto CommentsClosedFailure', () async {
      final source = BiliVideoCommentRemoteDataSource(
        network: networkWithReplyError(
          const BiliApiException('UP主已关闭评论区', biliCode: 12061),
        ),
      );

      final result = await source.getVideoComments('80431228');

      final error = result.tryGetError();
      expect(error, isA<CommentsClosedFailure>());
      expect(error, isNot(isA<RateLimitedFailure>()));
    });

    test(
      'getVideoComments maps a 12061 response body onto CommentsClosedFailure',
      () async {
        // 走真实的 Chopper/converter 路径：响应体与线上一致，确保 12061 在
        // 解析层就被识别，而不是只测人工构造的异常。
        final client = MockClient(
          (request) async => http.Response(
            jsonEncode({'code': 12061, 'message': 'UP主已关闭评论区', 'ttl': 1}),
            200,
            headers: {'content-type': 'application/json'},
          ),
        );
        final network = BiliNetworkSearch(client: client);
        addTearDown(network.close);
        final source = BiliVideoCommentRemoteDataSource(network: network);

        final result = await source.getVideoComments('80431228');

        expect(result.tryGetError(), isA<CommentsClosedFailure>());
      },
    );

    test(
      'getVideoComments passes a non-risk failure through unchanged',
      () async {
        final failure = Exception('socket closed');
        final source = BiliVideoCommentRemoteDataSource(
          network: networkWithReplyError(failure),
        );

        final result = await source.getVideoComments('80431228');

        final error = result.tryGetError();
        expect(error, same(failure));
        expect(error, isNot(isA<RateLimitedFailure>()));
      },
    );

    test('getDanmaku maps the XML DTO to neutral timed comments', () async {
      final result = await danmakuDataSource.getDanmaku('BV1GJ411x7vy');

      expect(result.isSuccess(), isTrue);
      final comments =
          (result as Success<List<DanmakuComment>, Exception>).success;
      expect(comments, hasLength(1));
      expect(comments.single.startTime, const Duration(milliseconds: 1500));
      expect(comments.single.mode, DanmakuMode.top);
      expect(comments.single.colorArgb, 0xFFFFFFFF);
      expect(comments.single.content, '顶部弹幕');
    });

    test('getDanmaku loads the cid of the requested part', () async {
      final network = MockNetworkVideoDataSource(
        videoDetailJson: {'data': dataWithParts(3)},
        videoRelationJson:
            loadJson('video_relation.json') as Map<String, dynamic>,
        relatedVideosJson:
            (loadJson('related_videos.json') as Map<String, dynamic>)['data']
                as List<dynamic>,
        replyListJson: {
          'data': {'replies': <dynamic>[]},
        },
        replyReplyListJson: {
          'data': {'replies': <dynamic>[]},
        },
        danmakuDocument: mockNetwork.danmakuDocument,
      );
      final source = BiliDanmakuRemoteDataSource(network: network);

      final result = await source.getDanmaku('BV1GJ411x7vy', pageIndex: 3);

      expect(result.isSuccess(), isTrue);
      expect(network.danmakuCids, [1003]);
    });

    test(
      'getDanmaku rejects an out-of-range part without falling back',
      () async {
        final network = MockNetworkVideoDataSource(
          videoDetailJson: {'data': dataWithParts(2)},
          videoRelationJson:
              loadJson('video_relation.json') as Map<String, dynamic>,
          relatedVideosJson:
              (loadJson('related_videos.json') as Map<String, dynamic>)['data']
                  as List<dynamic>,
          replyListJson: {
            'data': {'replies': <dynamic>[]},
          },
          replyReplyListJson: {
            'data': {'replies': <dynamic>[]},
          },
          danmakuDocument: mockNetwork.danmakuDocument,
        );
        final source = BiliDanmakuRemoteDataSource(network: network);

        for (final pageIndex in [0, 3, -1]) {
          final result = await source.getDanmaku(
            'BV1GJ411x7vy',
            pageIndex: pageIndex,
          );

          expect(result.isError(), isTrue, reason: '$pageIndex');
        }
        expect(network.danmakuCids, isEmpty);
      },
    );

    test(
      'getDanmaku falls back to the first part only when no part is asked',
      () async {
        await danmakuDataSource.getDanmaku('BV1GJ411x7vy');

        expect(mockNetwork.danmakuCids, [137646676]);
      },
    );

    test('getDanmaku sanitizes control characters in comment content and filters out empty items', () async {
      final customNetwork = MockNetworkVideoDataSource(
        videoDetailJson: loadJson('video_detail.json') as Map<String, dynamic>,
        videoRelationJson:
            loadJson('video_relation.json') as Map<String, dynamic>,
        relatedVideosJson:
            (loadJson('related_videos.json') as Map<String, dynamic>)['data']
                as List<dynamic>,
        replyListJson: loadJson('reply_list.json') as Map<String, dynamic>,
        replyReplyListJson:
            loadJson('reply_reply_list.json') as Map<String, dynamic>,
        danmakuDocument: const NetworkBiliDanmakuDocument(
          chatServer: 'chat.bilibili.com',
          chatId: 137646676,
          mission: 0,
          maxLimit: 500,
          state: 0,
          realName: 0,
          comments: [
            NetworkBiliDanmaku(
              startSeconds: 1.0,
              mode: 1,
              fontSize: 25,
              color: 0xFFFFFF,
              sentAt: 1,
              pool: 0,
              userHash: 'hash1',
              rowId: 1,
              content: '  弹幕\r\n\x00内容  ',
            ),
            NetworkBiliDanmaku(
              startSeconds: 2.0,
              mode: 1,
              fontSize: 25,
              color: 0xFFFFFF,
              sentAt: 2,
              pool: 0,
              userHash: 'hash2',
              rowId: 2,
              content: '\r\n\x00\x1F  ',
            ),
          ],
        ),
      );
      final customDanmakuDataSource = BiliDanmakuRemoteDataSource(
        network: customNetwork,
      );

      final result = await customDanmakuDataSource.getDanmaku('BV1GJ411x7vy');
      expect(result.isSuccess(), isTrue);
      final comments =
          (result as Success<List<DanmakuComment>, Exception>).success;
      expect(comments, hasLength(1));
      expect(comments.single.content, '弹幕内容');
    });

    test('getVideoCommentReplies maps and paginates nested replies', () async {
      final result = await commentDataSource.getVideoCommentReplies(
        '80431228',
        '2202965009',
        page: 2,
      );
      expect(result.isSuccess(), isTrue);

      final page = (result as dynamic).success;
      expect(page.number, equals(2));
      expect(page.totalPages, equals(1));
      expect(page.data, isEmpty);
      expect(mockNetwork.replyReplyCalls, [(80431228, 2202965009, 1, 2)]);
    });

    test('getVideoDetail sanitizes control characters and returns Result.error for empty ID', () async {
      final sanitizedResult = await detailDataSource.getVideoDetail(
        'BV1GJ411x7vy\r\n\x00',
      );
      expect(sanitizedResult.isSuccess(), isTrue);

      final emptyResult = await detailDataSource.getVideoDetail('  \r\n\x00 ');
      expect(emptyResult.isError(), isTrue);
    });

    test('getVideoComments sanitizes control characters and returns Result.error for empty ID', () async {
      final sanitizedResult = await commentDataSource.getVideoComments(
        'BV1GJ411x7vy\r\n\x00',
      );
      expect(sanitizedResult.isSuccess(), isTrue);

      final emptyResult = await commentDataSource.getVideoComments(
        '  \r\n\x00 ',
      );
      expect(emptyResult.isError(), isTrue);
    });

    test(
      'normalizes http:// and // URLs in video detail and comments to https://',
      () async {
        final detailRes = await detailDataSource.getVideoDetail('BV1GJ411x7vy');
        expect(detailRes.isSuccess(), isTrue);
        final detail = (detailRes as dynamic).success;
        expect(detail.video.thumbnailUrl, startsWith('https://'));

        final commentRes = await commentDataSource.getVideoComments(
          'BV1GJ411x7vy',
        );
        expect(commentRes.isSuccess(), isTrue);
        final page = (commentRes as dynamic).success;
        expect(page.data.first.authorAvatar, startsWith('https://'));
      },
    );
  });
}
