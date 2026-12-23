import 'package:data/data.dart';
import 'package:test/test.dart';

/// 一个最小的 resolver 实现，用来验证契约本身：识别 `example.test/v/<id>`
/// 形式的视频链接，其余输入返回 null。
final class _ExampleResolver() implements SourceLinkResolver {
  @override
  SourceLinkTarget? resolve(Uri uri) {
    if (uri.host != 'example.test') return null;
    final segments = uri.pathSegments;
    if (segments.length != 2 || segments.first != 'v') return null;
    final id = segments.last;
    return id.isEmpty ? null : VideoLinkTarget(id);
  }
}

void main() {
  group('SourceLinkTarget', () {
    test('keeps the id of each target type', () {
      expect(const VideoLinkTarget('BV1xx411c7mD').id, 'BV1xx411c7mD');
      expect(const CreatorLinkTarget('12345').id, '12345');
      expect(const LiveRoomLinkTarget('67890').id, '67890');
      expect(const PlaylistLinkTarget('12345:99').id, '12345:99');
    });

    test('compares equal ids of the same type as equal', () {
      expect(const VideoLinkTarget('a'), const VideoLinkTarget('a'));
      expect(
        const VideoLinkTarget('a').hashCode,
        const VideoLinkTarget('a').hashCode,
      );
      expect(const VideoLinkTarget('a'), isNot(const VideoLinkTarget('b')));
    });

    test('never equals a target of another content type', () {
      expect(const VideoLinkTarget('1'), isNot(const CreatorLinkTarget('1')));
      expect(
        const CreatorLinkTarget('1'),
        isNot(const LiveRoomLinkTarget('1')),
      );
      expect(
        const LiveRoomLinkTarget('1'),
        isNot(const PlaylistLinkTarget('1')),
      );
    });

    test('rejects an empty id', () {
      expect(() => VideoLinkTarget(''), throwsA(isA<AssertionError>()));
    });

    group('VideoLinkTarget positioning', () {
      test('defaults to no positioning intent', () {
        const target = VideoLinkTarget('BV1xx411c7mD');

        expect(target.pageIndex, isNull);
        expect(target.startAtSeconds, isNull);
      });

      test('keeps the page index and start position it was given', () {
        const target = VideoLinkTarget(
          'BV1xx411c7mD',
          pageIndex: 3,
          startAtSeconds: 90,
        );

        expect(target.id, 'BV1xx411c7mD');
        expect(target.pageIndex, 3);
        expect(target.startAtSeconds, 90);
      });

      test('treats a start at zero as an explicit position', () {
        const target = VideoLinkTarget('BV1xx411c7mD', startAtSeconds: 0);

        expect(target.startAtSeconds, 0);
        expect(target, isNot(const VideoLinkTarget('BV1xx411c7mD')));
      });

      test('compares positioning intent as part of equality', () {
        expect(
          const VideoLinkTarget('a', pageIndex: 2),
          const VideoLinkTarget('a', pageIndex: 2),
        );
        expect(
          const VideoLinkTarget('a', pageIndex: 2).hashCode,
          const VideoLinkTarget('a', pageIndex: 2).hashCode,
        );
        expect(
          const VideoLinkTarget('a', pageIndex: 2),
          isNot(const VideoLinkTarget('a', pageIndex: 3)),
        );
        expect(
          const VideoLinkTarget('a', startAtSeconds: 5),
          isNot(const VideoLinkTarget('a', startAtSeconds: 6)),
        );
        expect(
          const VideoLinkTarget('a', pageIndex: 2),
          isNot(const VideoLinkTarget('a')),
        );
      });

      test('rejects a page index below 1', () {
        expect(
          () => VideoLinkTarget('a', pageIndex: 0),
          throwsA(isA<AssertionError>()),
        );
        expect(
          () => VideoLinkTarget('a', pageIndex: -1),
          throwsA(isA<AssertionError>()),
        );
      });

      test('rejects a negative start position', () {
        expect(
          () => VideoLinkTarget('a', startAtSeconds: -1),
          throwsA(isA<AssertionError>()),
        );
      });
    });
  });

  group('SourceLinkResolver', () {
    final resolver = _ExampleResolver();

    test('returns a target for a supported url', () {
      final target = resolver.resolve(
        Uri.parse('https://example.test/v/BV1xx411c7mD'),
      );

      expect(target, const VideoLinkTarget('BV1xx411c7mD'));
    });

    test('returns null instead of throwing for an unsupported url', () {
      expect(resolver.resolve(Uri.parse('https://other.test/v/abc')), isNull);
      expect(resolver.resolve(Uri.parse('https://example.test/')), isNull);
      expect(resolver.resolve(Uri.parse('https://example.test/v/')), isNull);
    });

    test('is repeatable and keeps no state', () {
      final uri = Uri.parse('https://example.test/v/abc');
      expect(resolver.resolve(uri), resolver.resolve(uri));
    });
  });
}
