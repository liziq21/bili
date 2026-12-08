import 'dart:async';
import 'dart:math';

import 'package:bpi/src/chopper/risk_control_interceptor.dart';
import 'package:bpi/src/device/bili_device_fingerprint.dart';
import 'package:chopper/chopper.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

final Uri _baseUrl = Uri.parse('https://api.bilibili.com');

final class _CapturingChain<BodyType> implements Chain<BodyType> {
  _CapturingChain(this.request, this.response);

  @override
  final Request request;

  final Response<BodyType> response;

  Request? forwarded;

  @override
  FutureOr<Response<BodyType>> proceed(Request request) async {
    forwarded = request;
    return response;
  }
}

void main() {
  const spiBody = '{"code":0,"data":{"b_3":"B3","b_4":"B4"}}';
  late int spiCalls;

  setUp(() => spiCalls = 0);

  BiliRiskControlInterceptor buildInterceptor({
    String body = spiBody,
    int status = 200,
    bool throwError = false,
  }) {
    final client = MockClient((request) async {
      spiCalls++;
      expect(request.url.path, '/x/frontend/finger/spi');
      if (throwError) throw http.ClientException('offline');
      return http.Response(body, status);
    });
    return BiliRiskControlInterceptor(
      client: client,
      device: BiliDeviceFingerprint.forge(random: Random(1)),
    );
  }

  Request spaceRequest({int mid = 42}) => Request(
    'GET',
    Uri.parse('/x/space/wbi/arc/search'),
    _baseUrl,
    parameters: {'mid': mid, 'pn': 1},
    tag: 'WBI',
  );

  Request searchRequest({String path = '/x/web-interface/wbi/search/type'}) =>
      Request(
        'GET',
        Uri.parse(path),
        _baseUrl,
        parameters: {'keyword': 'fate'},
        tag: 'WBI',
      );

  final success = Response<Object?>(http.Response('{"code":0}', 200), 'ok');

  test(
    'adds buvid cookies, referer and dm_img parameters to space videos',
    () async {
      final interceptor = buildInterceptor();
      final chain = _CapturingChain<Object?>(spaceRequest(), success);

      await interceptor.intercept(chain);

      final forwarded = chain.forwarded!;
      expect(forwarded.headers['cookie'], 'buvid3=B3; buvid4=B4');
      expect(
        forwarded.headers['referer'],
        'https://space.bilibili.com/42/video',
      );
      expect(forwarded.headers['origin'], 'https://space.bilibili.com');
      expect(forwarded.parameters['dm_img_list'], '[]');
      expect(forwarded.parameters['dm_img_str'], isNotEmpty);
      expect(forwarded.parameters['dm_cover_img_str'], isNotEmpty);
      expect(forwarded.parameters['dm_img_inter'], contains('"wh"'));
      expect(spiCalls, 1);
    },
  );

  test(
    'shares one in-flight fingerprint fetch across concurrent requests',
    () async {
      final interceptor = buildInterceptor();
      final first = _CapturingChain<Object?>(spaceRequest(), success);
      final second = _CapturingChain<Object?>(spaceRequest(), success);

      await Future.wait([
        interceptor.intercept(first),
        interceptor.intercept(second),
      ]);

      expect(spiCalls, 1);
      expect(first.forwarded!.headers['cookie'], 'buvid3=B3; buvid4=B4');
      expect(second.forwarded!.headers['cookie'], 'buvid3=B3; buvid4=B4');
    },
  );

  test('leaves non-space requests untouched', () async {
    final interceptor = buildInterceptor();
    final request = Request(
      'GET',
      Uri.parse('/x/web-interface/popular'),
      _baseUrl,
    );
    final chain = _CapturingChain<Object?>(request, success);

    await interceptor.intercept(chain);

    expect(spiCalls, 0);
    expect(chain.forwarded!.headers.containsKey('cookie'), isFalse);
    expect(chain.forwarded!.parameters.containsKey('dm_img_str'), isFalse);
  });

  test(
    'adds buvid cookies to search requests without space-only headers',
    () async {
      final interceptor = buildInterceptor();
      final chain = _CapturingChain<Object?>(searchRequest(), success);

      await interceptor.intercept(chain);

      final forwarded = chain.forwarded!;
      expect(forwarded.headers['cookie'], 'buvid3=B3; buvid4=B4');
      expect(forwarded.headers.containsKey('referer'), isFalse);
      expect(forwarded.headers.containsKey('origin'), isFalse);
      expect(forwarded.parameters.containsKey('dm_img_str'), isFalse);
      expect(spiCalls, 1);
    },
  );

  test('adds buvid cookies to the aggregate search endpoint', () async {
    final interceptor = buildInterceptor();
    final chain = _CapturingChain<Object?>(
      searchRequest(path: '/x/web-interface/wbi/search/all/v2'),
      success,
    );

    await interceptor.intercept(chain);

    expect(chain.forwarded!.headers['cookie'], 'buvid3=B3; buvid4=B4');
    expect(spiCalls, 1);
  });

  test('adds buvid cookies to non-WBI search paths', () async {
    final interceptor = buildInterceptor();
    final chain = _CapturingChain<Object?>(
      searchRequest(path: '/x/web-interface/search/type'),
      success,
    );

    await interceptor.intercept(chain);

    expect(chain.forwarded!.headers['cookie'], 'buvid3=B3; buvid4=B4');
    expect(spiCalls, 1);
  });

  test(
    'caches fingerprint failures so consecutive searches do not re-wait',
    () async {
      final interceptor = buildInterceptor(throwError: true);
      final first = _CapturingChain<Object?>(searchRequest(), success);
      final second = _CapturingChain<Object?>(searchRequest(), success);

      await interceptor.intercept(first);
      await interceptor.intercept(second);

      expect(spiCalls, 1);
      expect(second.forwarded!.headers.containsKey('cookie'), isFalse);
    },
  );

  test(
    'reuses the fingerprint cookie across space and search requests',
    () async {
      final interceptor = buildInterceptor();
      final space = _CapturingChain<Object?>(spaceRequest(), success);
      final search = _CapturingChain<Object?>(searchRequest(), success);

      await interceptor.intercept(space);
      await interceptor.intercept(search);

      expect(spiCalls, 1);
      expect(space.forwarded!.headers['cookie'], 'buvid3=B3; buvid4=B4');
      expect(search.forwarded!.headers['cookie'], 'buvid3=B3; buvid4=B4');
    },
  );

  test(
    'search proceeds without cookies when the fingerprint endpoint fails',
    () async {
      final interceptor = buildInterceptor(throwError: true);
      final chain = _CapturingChain<Object?>(searchRequest(), success);

      await interceptor.intercept(chain);

      expect(chain.forwarded!.headers.containsKey('cookie'), isFalse);
    },
  );

  test(
    'proceeds without cookies when the fingerprint endpoint fails',
    () async {
      final interceptor = buildInterceptor(throwError: true);
      final chain = _CapturingChain<Object?>(spaceRequest(), success);

      await interceptor.intercept(chain);

      expect(chain.forwarded!.headers.containsKey('cookie'), isFalse);
      expect(chain.forwarded!.parameters['dm_img_str'], isNotEmpty);
    },
  );

  test('omits buvid4 when only buvid3 is returned', () async {
    final interceptor = buildInterceptor(
      body: '{"code":0,"data":{"b_3":"B3"}}',
    );
    final chain = _CapturingChain<Object?>(spaceRequest(), success);

    await interceptor.intercept(chain);

    expect(chain.forwarded!.headers['cookie'], 'buvid3=B3');
  });
}
