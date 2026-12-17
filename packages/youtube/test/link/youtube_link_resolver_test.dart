import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youtube/src/youtube_utils.dart';
import 'package:youtube/youtube.dart';

void main() {
  final resolver = YoutubeLinkResolver();

  SourceLinkTarget? resolve(String url) => resolver.resolve(Uri.parse(url));

  group('video links', () {
    test('resolves the url produced by buildYoutubeWatchUrl', () {
      expect(
        resolve(buildYoutubeWatchUrl('dQw4w9WgXcQ')),
        const VideoLinkTarget('dQw4w9WgXcQ'),
      );
    });

    test('resolves youtu.be short links', () {
      expect(
        resolve('https://youtu.be/dQw4w9WgXcQ?t=42'),
        const VideoLinkTarget('dQw4w9WgXcQ'),
      );
    });

    test('resolves shorts links as videos', () {
      expect(
        resolve('https://www.youtube.com/shorts/dQw4w9WgXcQ'),
        const VideoLinkTarget('dQw4w9WgXcQ'),
      );
    });

    test('accepts http and upper-case hosts', () {
      expect(
        resolve('http://WWW.YouTube.COM/watch?v=dQw4w9WgXcQ&t=10'),
        const VideoLinkTarget('dQw4w9WgXcQ'),
      );
    });

    test('accepts a trailing slash', () {
      expect(
        resolve('https://youtu.be/dQw4w9WgXcQ/'),
        const VideoLinkTarget('dQw4w9WgXcQ'),
      );
      expect(
        resolve('https://www.youtube.com/watch/?v=dQw4w9WgXcQ'),
        const VideoLinkTarget('dQw4w9WgXcQ'),
      );
    });

    test('rejects missing, empty or malformed ids', () {
      expect(resolve('https://www.youtube.com/watch'), isNull);
      expect(resolve('https://www.youtube.com/watch?v='), isNull);
      expect(resolve('https://www.youtube.com/watch?v=short'), isNull);
      expect(resolve('https://youtu.be/'), isNull);
      expect(resolve('https://youtu.be/dQw4w9WgXcQ/extra'), isNull);
    });
  });

  group('creator links', () {
    test('resolves the url produced by buildYoutubeChannelUrl', () {
      final channelId = 'UC${'a' * 22}';

      expect(
        resolve(buildYoutubeChannelUrl(channelId)!),
        CreatorLinkTarget(channelId),
      );
    });

    test('rejects a channel id without the UC prefix or wrong length', () {
      expect(resolve('https://www.youtube.com/channel/${'a' * 24}'), isNull);
      expect(resolve('https://www.youtube.com/channel/UCabc'), isNull);
    });
  });

  group('playlist links', () {
    test('maps playlist?list= to a playlist target', () {
      expect(
        resolve('https://www.youtube.com/playlist?list=PL1234567890abcdef'),
        const PlaylistLinkTarget('PL1234567890abcdef'),
      );
    });

    test('rejects an empty or malformed playlist id', () {
      expect(resolve('https://www.youtube.com/playlist'), isNull);
      expect(resolve('https://www.youtube.com/playlist?list='), isNull);
      expect(resolve('https://www.youtube.com/playlist?list=short'), isNull);
    });
  });

  group('live links', () {
    test('never resolves a live url to an in-app live target', () {
      final target = resolve('https://www.youtube.com/live/dQw4w9WgXcQ');

      expect(target, isNull);
      expect(target, isNot(isA<LiveRoomLinkTarget>()));
    });
  });

  group('security boundaries', () {
    test('rejects look-alike hosts', () {
      expect(
        resolve('https://youtube.com.evil.example/watch?v=dQw4w9WgXcQ'),
        isNull,
      );
      expect(resolve('https://notyoutube.com/watch?v=dQw4w9WgXcQ'), isNull);
      expect(resolve('https://www.youtu.be/dQw4w9WgXcQ'), isNull);
    });

    test('rejects non-http schemes', () {
      expect(resolve('javascript:alert(1)'), isNull);
      expect(resolve('file:///etc/passwd'), isNull);
      expect(resolve('data:text/plain,hello'), isNull);
    });

    test('rejects user-info urls', () {
      expect(
        resolve('https://user:pass@www.youtube.com/watch?v=dQw4w9WgXcQ'),
        isNull,
      );
    });
  });
}
