import 'dart:convert';
import 'dart:io';

import 'package:bpi/src/utils/bounded_zlib.dart';
import 'package:test/test.dart';

void main() {
  group('BoundedZlib.decode', () {
    test('round-trips a zlib payload exactly at the cap', () {
      final encoded = ZLibCodec().encode(utf8.encode('<i/>'));

      final decoded = BoundedZlib.decode(encoded, maxBytes: 4);

      expect(decoded, equals(utf8.encode('<i/>')));
    });

    test('rejects a zlib payload that expands past the cap', () {
      final encoded = ZLibCodec().encode(List<int>.filled(64 * 1024, 0x20));

      expect(
        () => BoundedZlib.decode(encoded, maxBytes: 1024),
        throwsA(isA<ZlibOutputTooLarge>()),
      );
    });

    test('decodes a headerless DEFLATE payload when raw is true', () {
      final encoded = ZLibEncoder(raw: true).convert(utf8.encode('<i/>'));

      final decoded = BoundedZlib.decode(encoded, maxBytes: 4, raw: true);

      expect(decoded, equals(utf8.encode('<i/>')));
    });

    test('rejects a raw DEFLATE payload that expands past the cap', () {
      final encoded = ZLibEncoder(raw: true)
          .convert(List<int>.filled(64 * 1024, 0x20));

      expect(
        () => BoundedZlib.decode(encoded, maxBytes: 1024, raw: true),
        throwsA(isA<ZlibOutputTooLarge>()),
      );
    });
  });

  group('BoundedZlib.decodeGzip', () {
    test('round-trips a gzip payload exactly at the cap', () {
      final encoded = gzip.encode(utf8.encode('<i/>'));

      final decoded = BoundedZlib.decodeGzip(encoded, maxBytes: 4);

      expect(decoded, equals(utf8.encode('<i/>')));
    });

    test('rejects a gzip payload that expands past the cap', () {
      final encoded = gzip.encode(List<int>.filled(64 * 1024, 0x20));

      expect(
        () => BoundedZlib.decodeGzip(encoded, maxBytes: 1024),
        throwsA(isA<ZlibOutputTooLarge>()),
      );
    });

    test('reports corrupt gzip as a format error, not a size error', () {
      expect(
        // Gzip magic followed by an invalid flags byte: the magic check passes,
        // so the failure has to come from the decoder, not the size guard.
        () => BoundedZlib.decodeGzip(const [
          0x1f,
          0x8b,
          0x08,
          0xff,
        ], maxBytes: 1024),
        throwsA(
          isA<FormatException>().having(
            (error) => error is ZlibOutputTooLarge,
            'isSizeError',
            isFalse,
          ),
        ),
      );
    });
  });
}
