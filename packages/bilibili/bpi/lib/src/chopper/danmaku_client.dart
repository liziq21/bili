import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:http/http.dart' as http;

import '../api.dart';
import '../error/bpi_exception.dart';
import '../model/video/network_bili_danmaku.dart';

/// Fetches the public XML danmaku document for a video.
///
/// The endpoint answers with XML instead of the JSON envelope every other
/// endpoint returns, so it stays on the raw client and outside the Chopper
/// converter pipeline.
final class BiliDanmakuClient(final http.Client _client) {
  Future<NetworkBiliDanmakuDocument> fetch({required int cid}) async {
    if (cid <= 0) {
      throw const BpiSerializationException('Danmaku cid must be positive');
    }

    final uri = Uri.parse(DanmakuApi.comment(cid));
    late final http.Response response;
    try {
      response = await _client.get(
        uri,
        headers: const {
          'User-Agent': 'Mozilla/5.0',
          'Referer': 'https://www.bilibili.com/',
        },
      );
    } on Object catch (error) {
      throw BpiNetworkException(
        'Bilibili danmaku request failed.',
        uri: uri,
        cause: error,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw BpiHttpException(
        'Bilibili danmaku request returned HTTP ${response.statusCode}.',
        statusCode: response.statusCode,
        uri: uri,
      );
    }

    // Decoding and parsing a real danmaku document builds a full element tree
    // for thousands of comments. Keep that work off the caller's isolate so
    // opening a video does not stall its frame pipeline; the DTOs are plain
    // data, so they cross the isolate boundary by copy.
    final bodyBytes = response.bodyBytes;
    final contentEncoding = response.headers['content-encoding']?.toLowerCase();
    try {
      return await Isolate.run(
        () => _parseDanmakuDocument(bodyBytes, contentEncoding),
      );
    } on BpiException {
      rethrow;
    } on Object catch (error) {
      throw BpiSerializationException(
        'Bilibili danmaku response is not valid XML.',
        uri: uri,
        cause: error,
      );
    }
  }
}

NetworkBiliDanmakuDocument _parseDanmakuDocument(
  List<int> bodyBytes,
  String? contentEncoding,
) {
  final xml = utf8.decode(_decodeBody(bodyBytes, contentEncoding));
  return NetworkBiliDanmakuDocument.fromXml(xml);
}

List<int> _decodeBody(List<int> bytes, String? contentEncoding) {
  return switch (contentEncoding) {
    'deflate' => _decodeDeflate(bytes),
    'gzip' => GZipCodec().decode(bytes),
    _ => bytes,
  };
}

List<int> _decodeDeflate(List<int> bytes) {
  try {
    return ZLibCodec().decode(bytes);
  } on Object {
    // Some CDN edges label a raw DEFLATE stream as `deflate`.
    return ZLibCodec(raw: true).decode(bytes);
  }
}
