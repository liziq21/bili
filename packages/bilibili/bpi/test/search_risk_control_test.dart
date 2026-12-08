import 'dart:io';

import 'package:bpi/bpi.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const String _navBody =
    '{"code":0,"data":{"wbi_img":{'
    '"img_url":"https://i0.hdslb.com/bfs/wbi/7cd084941338484aae1ad9425b84077c.png",'
    '"sub_url":"https://i0.hdslb.com/bfs/wbi/4932caff0ff746eab6f01bf08b70ac45.png"}}}';

const String _spiBody = '{"code":0,"data":{"b_3":"B3","b_4":"B4"}}';

void main() {
  test('search requests carry the buvid cookies', () async {
    final fixture = File('testing/search_all.json').readAsStringSync();
    http.Request? searchRequest;
    var spiCalls = 0;

    final client = BiliNetworkSearch(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/x/frontend/finger/spi':
            spiCalls++;
            return http.Response(_spiBody, 200);
          case '/x/web-interface/nav':
            return http.Response(_navBody, 200);
          case '/x/web-interface/wbi/search/all/v2':
            searchRequest = request;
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

    final result = await client.searchAll('fate');

    expect(result.numResults, greaterThan(0));
    expect(spiCalls, 1);
    expect(searchRequest!.headers['cookie'], 'buvid3=B3; buvid4=B4');
    expect(searchRequest!.headers.containsKey('referer'), isFalse);
  });
}
