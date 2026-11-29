import 'dart:convert';

import 'package:test/test.dart';
import 'package:ypi/ypi.dart';

/// Every expected value below is a token the YouTube web client itself emits:
/// the filter chips of `https://www.youtube.com/results?search_query=nasa`
/// carry these exact `params` strings, and the sort chip for "Popularity"
/// carries `CAM=`. The params are a `SearchFilter` protobuf: varint field 1 is
/// the sort priority, length-delimited field 2 is the filter submessage.
void main() {
  group('YoutubeSearchParams', () {
    test('relevance with no filters produces empty params', () {
      expect(YoutubeSearchParams.encode(), isEmpty);
      expect(YoutubeSearchParams.encode(sort: 0), isEmpty);
    });

    test('content type alone matches the live filter chips', () {
      expect(YoutubeSearchParams.encode(contentType: 1), equals('EgIQAQ=='));
      expect(YoutubeSearchParams.encode(contentType: 2), equals('EgIQAg=='));
      expect(YoutubeSearchParams.encode(contentType: 3), equals('EgIQAw=='));
      expect(YoutubeSearchParams.encode(contentType: 4), equals('EgIQBA=='));
    });

    test('upload date alone matches the live "Today" chip', () {
      expect(YoutubeSearchParams.encode(uploadDate: 2), equals('EgIIAg=='));
    });

    test('every duration bucket matches its live chip', () {
      expect(YoutubeSearchParams.encode(duration: 4), equals('EgIYBA=='));
      expect(YoutubeSearchParams.encode(duration: 5), equals('EgIYBQ=='));
      expect(YoutubeSearchParams.encode(duration: 2), equals('EgIYAg=='));
    });

    test('sort alone matches the live "Popularity" chip', () {
      expect(YoutubeSearchParams.encode(sort: 3), equals('CAM='));
    });

    test('sort and filters combine into the live popularity+videos token', () {
      expect(
        YoutubeSearchParams.encode(sort: 3, contentType: 1),
        equals('CAMSAhAB'),
      );
      expect(
        YoutubeSearchParams.encode(sort: 3, contentType: 1, duration: 4),
        equals('CAMSBBABGAQ='),
      );
    });

    test(
      'sort is a varint at root field 1, filters a submessage at field 2',
      () {
        final bytes = base64.decode(
          YoutubeSearchParams.encode(sort: 3, contentType: 1),
        );

        // Field 1, wire type 0: (1 << 3) | 0 = 8.
        expect(bytes[0], equals(8));
        expect(bytes[1], equals(3));
        // Field 2, wire type 2: (2 << 3) | 2 = 18, length 2.
        expect(bytes[2], equals(18));
        expect(bytes[3], equals(2));
        // Inner field 2 (content type), wire type 0 = 16, value video = 1.
        expect(bytes[4], equals(16));
        expect(bytes[5], equals(1));
      },
    );

    test('an enabled feature writes its own boolean field', () {
      // HD is field 4: inner varint (4 << 3) | 0 = 32.
      expect(
        YoutubeSearchParams.encode(contentType: 1, features: {4}),
        equals('EgQQASAB'),
      );
    });
  });
}
