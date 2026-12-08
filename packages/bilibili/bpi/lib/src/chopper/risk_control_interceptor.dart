import 'dart:async';
import 'dart:convert';

import 'package:chopper/chopper.dart';
import 'package:http/http.dart' as http;

import '../device/bili_device_fingerprint.dart';

/// Bilibili 的风控接口除了 WBI 签名，还要求浏览器会话指纹：
/// 缺少 `buvid3`/`buvid4` cookie 时，匿名请求会被风控拒绝（-352 / 799
/// 「操作过快」），签名正确也拿不到数据（#854、#930）。space 投稿接口额外
/// 要求 `dm_img_*` 参数与空间 referer。
final class BiliRiskControlInterceptor implements Interceptor {
  BiliRiskControlInterceptor({required this.client, required this.device});

  final http.Client client;
  final BiliDeviceFingerprint device;

  static final RegExp _spaceVideoPath = RegExp(r'/x/space/wbi/arc/search$');

  /// 搜索接口（聚合搜索与分类搜索）同样要求 buvid 指纹，但不需要 space 的
  /// `dm_img_*` 参数与 referer。
  static final RegExp _searchPath = RegExp(
    r'/x/web-interface/(?:wbi/)?search/(?:all/v2|type)$',
  );
  static final Uri _fingerUri = Uri.parse(
    'https://api.bilibili.com/x/frontend/finger/spi',
  );

  /// A stalled fingerprint endpoint must not hold every queued request hostage
  /// on the shared in-flight future; falling through without a cookie is better
  /// than hanging the caller.
  static const Duration _fingerTimeout = Duration(seconds: 5);

  /// After a failed lookup, skip the fingerprint request for a short while so a
  /// burst of searches does not each wait out [_fingerTimeout]. The window is
  /// short enough to recover from a transient blip.
  static const Duration _failureCooldown = Duration(seconds: 10);

  /// `Interceptor` 被标注为 `@immutable`，可变缓存放进独立对象。
  final _cache = _FingerprintCache();

  @override
  Future<Response<BodyType>> intercept<BodyType>(Chain<BodyType> chain) async {
    final request = chain.request;
    final path = request.uri.path;
    final isSpaceVideo = _spaceVideoPath.hasMatch(path);
    if (!isSpaceVideo && !_searchPath.hasMatch(path)) {
      return chain.proceed(request);
    }

    final cookie = await _cookieHeader();
    if (!isSpaceVideo) {
      return chain.proceed(
        request.copyWith(headers: {...request.headers, 'cookie': ?cookie}),
      );
    }

    final mid = request.parameters['mid'];
    return chain.proceed(
      request.copyWith(
        headers: {
          ...request.headers,
          'cookie': ?cookie,
          'referer': 'https://space.bilibili.com/$mid/video',
          'origin': 'https://space.bilibili.com',
        },
        parameters: {...request.parameters, ..._fingerprintParameters()},
      ),
    );
  }

  Future<String?> _cookieHeader() {
    final cached = _cache.cookie;
    if (cached != null) return Future.value(cached);
    final failedUntil = _cache.failedUntil;
    if (failedUntil != null && DateTime.now().isBefore(failedUntil)) {
      return Future.value(null);
    }
    return _cache.request ??= _fetchCookie().whenComplete(() {
      _cache.request = null;
    });
  }

  Future<String?> _fetchCookie() async {
    try {
      final response = await client
          .get(_fingerUri, headers: const {'User-Agent': 'Mozilla/5.0'})
          .timeout(_fingerTimeout);
      if (response.statusCode != 200) return _markFailed();
      final decoded = jsonDecode(response.body);
      final data = decoded is Map ? decoded['data'] : null;
      final buvid3 = data is Map ? data['b_3'] : null;
      final buvid4 = data is Map ? data['b_4'] : null;
      if (buvid3 is! String || buvid3.isEmpty) return _markFailed();
      final cookie = buvid4 is String && buvid4.isNotEmpty
          ? 'buvid3=$buvid3; buvid4=$buvid4'
          : 'buvid3=$buvid3';
      _cache
        ..cookie = cookie
        ..failedUntil = null;
      return cookie;
    } on Object {
      // 指纹接口失败不应让请求本身失败；冷却结束后会再试。
      return _markFailed();
    }
  }

  String? _markFailed() {
    _cache.failedUntil = DateTime.now().add(_failureCooldown);
    return null;
  }

  Map<String, dynamic> _fingerprintParameters() => {
    'dm_img_list': BiliDeviceFingerprint.dmImgList,
    'dm_img_str': device.dmImgStr,
    'dm_cover_img_str': device.dmCoverImgStr,
    'dm_img_inter': device.dmImgInter,
  };
}

final class _FingerprintCache {
  String? cookie;
  Future<String?>? request;
  DateTime? failedUntil;
}
