import 'package:bilibili/bilibili.dart';
import 'package:bilibili/src/bili_utils.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final resolver = BiliLinkResolver();

  SourceLinkTarget? resolve(String url) => resolver.resolve(Uri.parse(url));

  group('video links', () {
    test('resolves the url produced by buildBiliWatchUrl', () {
      expect(
        resolve(buildBiliWatchUrl('BV1Deht6rEpZ')),
        const VideoLinkTarget('BV1Deht6rEpZ'),
      );
    });

    test('accepts http, upper-case host, trailing slash and query', () {
      expect(
        resolve('http://WWW.Bilibili.COM/video/BV1Deht6rEpZ/?p=2&t=30'),
        const VideoLinkTarget('BV1Deht6rEpZ'),
      );
    });

    test('rejects a non-bv id and short bv ids', () {
      expect(resolve('https://www.bilibili.com/video/av12345'), isNull);
      expect(resolve('https://www.bilibili.com/video/BV1'), isNull);
      expect(resolve('https://www.bilibili.com/video/'), isNull);
    });

    test('rejects extra path segments and encoded separators', () {
      expect(
        resolve('https://www.bilibili.com/video/BV1Deht6rEpZ/extra'),
        isNull,
      );
      expect(
        resolve('https://www.bilibili.com/video/BV1Deht6rEpZ%2F..'),
        isNull,
      );
    });
  });

  group('creator links', () {
    test('resolves the url produced by buildBiliSpaceUrl', () {
      expect(
        resolve(buildBiliSpaceUrl('12345')),
        const CreatorLinkTarget('12345'),
      );
    });

    test('accepts a trailing slash and query', () {
      expect(
        resolve('https://space.bilibili.com/12345/?spm_id_from=333'),
        const CreatorLinkTarget('12345'),
      );
    });

    test('rejects a non-numeric or zero-prefixed mid', () {
      expect(resolve('https://space.bilibili.com/abc'), isNull);
      expect(resolve('https://space.bilibili.com/0123'), isNull);
      expect(resolve('https://space.bilibili.com/'), isNull);
    });

    test('rejects unknown sub paths', () {
      expect(resolve('https://space.bilibili.com/12345/video'), isNull);
    });
  });

  group('playlist links', () {
    test('maps the space collection url to the owner-scoped id', () {
      expect(
        resolve('https://space.bilibili.com/12345/lists/99'),
        const PlaylistLinkTarget('12345:99'),
      );
    });

    test('rejects a non-numeric season id or owner', () {
      expect(resolve('https://space.bilibili.com/12345/lists/abc'), isNull);
      expect(resolve('https://space.bilibili.com/abc/lists/99'), isNull);
      expect(resolve('https://space.bilibili.com/12345/lists'), isNull);
    });
  });

  group('live links', () {
    test('maps a live room url to the room id', () {
      expect(
        resolve('https://live.bilibili.com/67890'),
        const LiveRoomLinkTarget('67890'),
      );
    });

    test('rejects a non-numeric room or extra segments', () {
      expect(resolve('https://live.bilibili.com/abc'), isNull);
      expect(resolve('https://live.bilibili.com/67890/extra'), isNull);
    });
  });

  group('security boundaries', () {
    test('rejects look-alike hosts', () {
      expect(resolve('https://notbilibili.com/video/BV1Deht6rEpZ'), isNull);
      expect(
        resolve('https://bilibili.com.evil.example/video/BV1Deht6rEpZ'),
        isNull,
      );
      expect(
        resolve('https://evil.example/www.bilibili.com/video/BV1Deht6rEpZ'),
        isNull,
      );
    });

    test('rejects non-http schemes', () {
      expect(resolve('javascript:alert(1)'), isNull);
      expect(resolve('file:///etc/passwd'), isNull);
      expect(resolve('data:text/plain,hello'), isNull);
    });

    test('rejects user-info urls', () {
      expect(
        resolve('https://user:pass@www.bilibili.com/video/BV1Deht6rEpZ'),
        isNull,
      );
    });

    test('leaves redirecting short links to the browser', () {
      expect(resolve('https://b23.tv/abc123'), isNull);
    });
  });
}
