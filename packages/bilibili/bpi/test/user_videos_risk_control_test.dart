import 'dart:io';

import 'package:bpi/bpi.dart';
import 'package:bpi/src/utils/wbi_utils.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const String _navBody =
    '{"code":0,"data":{"wbi_img":{'
    '"img_url":"https://i0.hdslb.com/bfs/wbi/7cd084941338484aae1ad9425b84077c.png",'
    '"sub_url":"https://i0.hdslb.com/bfs/wbi/4932caff0ff746eab6f01bf08b70ac45.png"}}}';

const String _spiBody = '{"code":0,"data":{"b_3":"B3","b_4":"B4"}}';

void main() {
  test(
    'space videos requests carry the buvid cookies and dm_img fingerprint',
    () async {
      final fixture = File('testing/space_videos.json').readAsStringSync();
      http.Request? spaceRequest;
      var spiCalls = 0;

      final client = BiliNetworkSearch(
        client: MockClient((request) async {
          switch (request.url.path) {
            case '/x/frontend/finger/spi':
              spiCalls++;
              return http.Response(_spiBody, 200);
            case '/x/web-interface/nav':
              return http.Response(_navBody, 200);
            case '/x/space/wbi/arc/search':
              spaceRequest = request;
              return http.Response(
                fixture,
                200,
                headers: {'content-type': 'application/json'},
              );
            default:
              fail('unexpected request: ${request.url}');
          }
        }),
      );
      addTearDown(client.close);

      final videos = await client.getUserVideos(
        mid: 2,
        page: 1,
        pageSize: 30,
        order: 'pubdate',
      );

      expect(videos.list?.vlist, isNotEmpty);
      expect(spiCalls, 1);

      final captured = spaceRequest!;
      final query = captured.url.queryParameters;
      expect(captured.headers['cookie'], 'buvid3=B3; buvid4=B4');
      expect(captured.headers['referer'], 'https://space.bilibili.com/2/video');
      expect(query['dm_img_list'], '[]');
      expect(query['dm_img_str'], isNotEmpty);
      expect(query['dm_cover_img_str'], isNotEmpty);
      expect(query['dm_img_inter'], contains('"wh"'));
      // dm_img_* 必须参与 WBI 签名，否则服务端仍会按缺参数处理。重算一遍
      // 签名：只要漏签任一 dm_img_* 或拦截器顺序被调换，w_rid 就对不上。
      final mixinKey = await WbiUtils.fetchMixinKey(
        MockClient((_) async => http.Response(_navBody, 200)),
      );
      final signed = WbiUtils.encWbi(
        Map<String, dynamic>.from(query)..remove('w_rid'),
        mixinKey,
        timestamp: int.parse(query['wts']!),
      );
      expect(query['w_rid'], signed['w_rid']);
    },
  );

  test(
    'the fingerprint cookie is reused across space video requests',
    () async {
      final fixture = File('testing/space_videos.json').readAsStringSync();
      var spiCalls = 0;
      final spaceRequests = <http.Request>[];

      final client = BiliNetworkSearch(
        client: MockClient((request) async {
          switch (request.url.path) {
            case '/x/frontend/finger/spi':
              spiCalls++;
              return http.Response(_spiBody, 200);
            case '/x/web-interface/nav':
              return http.Response(_navBody, 200);
            case '/x/space/wbi/arc/search':
              spaceRequests.add(request);
              return http.Response(
                fixture,
                200,
                headers: {'content-type': 'application/json'},
              );
            default:
              fail('unexpected request: ${request.url}');
          }
        }),
      );
      addTearDown(client.close);

      await client.getUserVideos(mid: 2);
      await client.getUserVideos(mid: 2, page: 2);

      expect(spiCalls, 1);
      expect(spaceRequests, hasLength(2));
      for (final request in spaceRequests) {
        expect(request.headers['cookie'], 'buvid3=B3; buvid4=B4');
      }
    },
  );
}
