import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../api.dart';
import '../error/bpi_exception.dart';
import '../model/video/network_bili_danmaku.dart';
import '../utils/bounded_zlib.dart';

/// Fetches the public XML danmaku document for a video.
///
/// The endpoint answers with XML instead of the JSON envelope every other
/// endpoint returns, so it stays on the raw client and outside the Chopper
/// converter pipeline.
final class BiliDanmakuClient(
  final http.Client _client, {
  this.maxResponseBytes = defaultMaxResponseBytes,
}) {
  /// Cap on the bytes handed to the XML parser.
  ///
  /// A real document is well under one MiB; this leaves room for the largest
  /// hot videos while keeping a crafted response from expanding into the
  /// opening-a-video path.
  static const int defaultMaxResponseBytes = 16 * 1024 * 1024;

  /// See [defaultMaxResponseBytes].
  final int maxResponseBytes;

  Future<NetworkBiliDanmakuDocument> fetch({required int cid}) async {
    if (cid <= 0) {
      throw const BpiSerializationException('Danmaku cid must be positive');
    }

    final uri = Uri.parse(DanmakuApi.comment(cid));
    final request = http.Request('GET', uri)
      ..headers.addAll(const {
        'User-Agent': 'Mozilla/5.0',
        'Referer': 'https://www.bilibili.com/',
      });

    late final http.StreamedResponse response;
    try {
      response = await _client.send(request);
    } on Object catch (error) {
      throw BpiNetworkException(
        'Bilibili danmaku request failed.',
        uri: uri,
        cause: error,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      // Release the connection without buffering a body nobody will read.
      await response.stream.listen((_) {}, onError: (_) {}).cancel();
      throw BpiHttpException(
        'Bilibili danmaku request returned HTTP ${response.statusCode}.',
        statusCode: response.statusCode,
        uri: uri,
      );
    }

    // `package:http`'s IO client decompresses gzip before the stream reaches
    // here, so this cap bounds the decompressed size on that path. A client
    // that hands over compressed bytes is bounded again after inflating them.
    final Uint8List bodyBytes;
    try {
      bodyBytes = await _readBoundedBody(
        response.stream,
        uri,
        maxResponseBytes,
      );
    } on BpiException {
      rethrow;
    } on Object catch (error) {
      throw BpiNetworkException(
        'Bilibili danmaku response could not be read.',
        uri: uri,
        cause: error,
      );
    }

    final contentEncoding = response.headers['content-encoding']?.toLowerCase();
    // Decoding and parsing a real danmaku document builds a full element tree
    // for thousands of comments. Keep that work off the caller's isolate so
    // opening a video does not stall its frame pipeline; the DTOs are plain
    // data, so they cross the isolate boundary by copy.
    // Read the cap into a local before building the closure. Referencing the
    // instance field from the closure captures `this`, and sending the client
    // (with its sockets) to the parser isolate is rejected as unsendable.
    final maxBytes = maxResponseBytes;
    try {
      return await Isolate.run(
        () => _parseDanmakuDocument(bodyBytes, contentEncoding, maxBytes),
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

Future<Uint8List> _readBoundedBody(
  http.ByteStream stream,
  Uri uri,
  int maxBytes,
) async {
  final builder = BytesBuilder(copy: false);
  await for (final chunk in stream) {
    if (builder.length + chunk.length > maxBytes) {
      throw BpiSerializationException(
        'Bilibili danmaku response exceeds $maxBytes bytes.',
        uri: uri,
      );
    }
    builder.add(chunk);
  }
  return builder.takeBytes();
}

NetworkBiliDanmakuDocument _parseDanmakuDocument(
  List<int> bodyBytes,
  String? contentEncoding,
  int maxBytes,
) {
  final xml = utf8.decode(_decodeBody(bodyBytes, contentEncoding, maxBytes));
  return NetworkBiliDanmakuDocument.fromXml(xml);
}

List<int> _decodeBody(List<int> bytes, String? contentEncoding, int maxBytes) {
  return switch (contentEncoding) {
    // dart:io's HttpClient, which package:http's IO client wraps, inflates gzip
    // transparently but leaves the header in place. The decompressed XML then
    // no longer starts with the gzip magic, so it must not be inflated twice.
    'gzip' when _isGzip(bytes) => BoundedZlib.decodeGzip(
      bytes,
      maxBytes: maxBytes,
    ),
    'deflate' => _decodeDeflate(bytes, maxBytes),
    _ => bytes,
  };
}

bool _isGzip(List<int> bytes) =>
    bytes.length >= 2 && bytes[0] == 0x1f && bytes[1] == 0x8b;

List<int> _decodeDeflate(List<int> bytes, int maxBytes) {
  try {
    return BoundedZlib.decode(bytes, maxBytes: maxBytes);
  } on ZlibOutputTooLarge {
    rethrow;
  } on Object {
    // Some CDN edges label a raw DEFLATE stream as `deflate`.
    return BoundedZlib.decode(bytes, maxBytes: maxBytes, raw: true);
  }
}
