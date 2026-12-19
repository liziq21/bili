import 'dart:convert';
import 'dart:io';

/// Thrown when a zlib payload expands past the decoder's output cap.
///
/// It is a [FormatException], so a caller that only drops undecodable payloads
/// keeps working, while a caller that budgets decompression can tell a bomb
/// apart from corrupt data.
final class ZlibOutputTooLarge extends FormatException {
  const ZlibOutputTooLarge() : super('zlib payload exceeds the size limit');
}

/// Zlib decoding with a hard cap on the decompressed output.
abstract final class BoundedZlib {
  static const int defaultMaxBytes = 64 * 1024;

  /// Decompresses [body], aborting before the output exceeds [maxBytes].
  ///
  /// Throws [ZlibOutputTooLarge] when the output would exceed [maxBytes] and
  /// [FormatException] when the payload is corrupt, so a compression bomb is
  /// never materialised in memory. Pass [raw] to decode a headerless DEFLATE
  /// stream.
  static List<int> decode(
    List<int> body, {
    int maxBytes = defaultMaxBytes,
    bool raw = false,
  }) {
    return _decode(ZLibDecoder(raw: raw), body, maxBytes);
  }

  /// Decompresses a gzip [body], aborting before the output exceeds [maxBytes].
  ///
  /// Same failure contract as [decode].
  static List<int> decodeGzip(
    List<int> body, {
    int maxBytes = defaultMaxBytes,
  }) {
    return _decode(ZLibDecoder(gzip: true), body, maxBytes);
  }

  static List<int> _decode(
    Converter<List<int>, List<int>> decoder,
    List<int> body,
    int maxBytes,
  ) {
    final sink = _BoundedByteSink(maxBytes);
    try {
      final conversion = decoder.startChunkedConversion(sink);
      conversion.add(body);
      conversion.close();
    } on _ZlibOutputTooLarge {
      throw const ZlibOutputTooLarge();
    }
    return sink.bytes;
  }
}

class _BoundedByteSink(final int _maxBytes) implements Sink<List<int>> {
  final List<int> _bytes = [];

  List<int> get bytes => _bytes;

  @override
  void add(List<int> data) {
    if (_bytes.length + data.length > _maxBytes) {
      throw const _ZlibOutputTooLarge();
    }
    _bytes.addAll(data);
  }

  @override
  void close() {}
}

class const _ZlibOutputTooLarge() implements Exception;
