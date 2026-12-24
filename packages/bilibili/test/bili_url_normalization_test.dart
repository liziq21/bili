import 'dart:io';

import 'package:bilibili/src/bili_utils.dart';
import 'package:bilibili/src/data/model/creator_profile.dart';
import 'package:bilibili/src/data/model/video_model.dart';
import 'package:bpi/bpi.dart';

import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';

Map<String, dynamic> loadFake(String key) => loadBpiFixture('$key.json');

void main() {
  test(
    'BPI fixture resolver preserves workspace, package, and testing paths',
    () async {
      final originalDirectory = Directory.current.path;
      final temporaryDirectory = await Directory.systemTemp.createTemp();

      try {
        Directory.current = temporaryDirectory.path;
        await Directory('packages/bilibili/bpi/testing')
            .create(recursive: true);
        await Directory('bpi/testing').create(recursive: true);
        await Directory('testing').create(recursive: true);

        File('packages/bilibili/bpi/testing/path.json')
            .writeAsStringSync('{"source":"workspace"}');
        File('bpi/testing/path.json').writeAsStringSync('{"source":"package"}');
        File('testing/path.json').writeAsStringSync('{"source":"testing"}');

        expect(loadBpiFixture('path.json')['source'], 'workspace');

        File('packages/bilibili/bpi/testing/path.json').deleteSync();
        expect(loadBpiFixture('path.json')['source'], 'package');

        Directory('bpi').deleteSync(recursive: true);
        expect(loadBpiFixture('path.json')['source'], 'testing');

        expect(
          () => loadBpiFixture('__missing_fixture__.json'),
          throwsA(isA<StateError>()),
        );
      } finally {
        Directory.current = originalDirectory;
        await temporaryDirectory.delete(recursive: true);
      }
    },
  );

  group('normalizeBiliUrl tests', () {
    const secure = 'https://i0.hdslb.com/bfs/archive/pic.jpg';

    test('handles null, empty, and whitespace-only strings safely', () {
      expect(normalizeBiliUrl(null), isNull);
      expect(normalizeBiliUrl(''), isNull);
      expect(normalizeBiliUrl('   \r\n\t'), isNull);
    });

    test('prefixes scheme-relative URLs with https:', () {
      expect(
        normalizeBiliUrl('//i0.hdslb.com/bfs/archive/pic.jpg'),
        equals(secure),
      );
      expect(
        normalizeBiliUrl('  //i0.hdslb.com/bfs/archive/pic.jpg  '),
        equals(secure),
      );
    });

    test('converts http:// URLs to https://', () {
      expect(
        normalizeBiliUrl('http://i0.hdslb.com/bfs/archive/pic.jpg'),
        equals(secure),
      );
    });

    test('preserves already secure https:// URLs without duplication', () {
      expect(normalizeBiliUrl(secure), equals(secure));
    });

    test('matches the scheme case-insensitively and trims whitespace', () {
      expect(
        normalizeBiliUrl('HTTP://i0.hdslb.com/bfs/archive/pic.jpg'),
        secure,
      );
      expect(
        normalizeBiliUrl('HtTp://i0.hdslb.com/bfs/archive/pic.jpg'),
        secure,
      );
      expect(
        normalizeBiliUrl('  http://i0.hdslb.com/bfs/archive/pic.jpg '),
        secure,
      );
      expect(
        normalizeBiliUrl('HTTPS://i0.hdslb.com/bfs/archive/pic.jpg'),
        secure,
      );
    });

    test('rejects non-http(s) schemes instead of passing them through', () {
      for (final url in [
        'ftp://i0.hdslb.com/a.jpg',
        'data:image/png;base64,AAAA',
        'javascript:alert(1)',
        '/bfs/archive/pic.jpg',
        'i0.hdslb.com/a.jpg',
      ]) {
        expect(normalizeBiliUrl(url), isNull, reason: url);
      }
    });

    test('never produces a duplicated scheme prefix', () {
      expect(normalizeBiliUrl(secure), isNot(startsWith('https:https://')));
      expect(
        normalizeBiliUrl('http://i0.hdslb.com/a.jpg'),
        isNot(startsWith('https:https://')),
      );
    });
  });

  group('buildBiliWatchUrl tests', () {
    test('builds valid watch URL for clean bvid', () {
      expect(
        buildBiliWatchUrl('BV1Deht6rEpZ'),
        equals('https://www.bilibili.com/video/BV1Deht6rEpZ'),
      );
    });

    test('strips control characters and whitespace from bvid', () {
      expect(
        buildBiliWatchUrl('  BV1Deht6rEpZ\r\n\x00 '),
        equals('https://www.bilibili.com/video/BV1Deht6rEpZ'),
      );
    });

    test(
      'strips uri delimiters so the bvid cannot escape its path segment',
      () {
        expect(
          buildBiliWatchUrl('BV1Deht6rEpZ?evil=1'),
          equals('https://www.bilibili.com/video/BV1Deht6rEpZevil=1'),
        );
        expect(
          buildBiliWatchUrl('BV1Deht6rEpZ#/../../evil'),
          equals('https://www.bilibili.com/video/BV1Deht6rEpZ....evil'),
        );
      },
    );

    test(
      'a sanitized watch url parses to a single path segment on the host',
      () {
        final uri = Uri.parse(buildBiliWatchUrl('BV1a?b#c/d\\e\r\n'));
        expect(uri.host, 'www.bilibili.com');
        expect(uri.query, isEmpty);
        expect(uri.fragment, isEmpty);
        expect(uri.pathSegments, ['video', 'BV1abcde']);
      },
    );
  });

  group('BiliUtils.getRoutePath tests', () {
    test('extracts route path for bilibili scheme uri', () {
      final uri = Uri.parse('bilibili://search?q=flutter');
      expect(BiliUtils.getRoutePath(uri), equals('/search?q=flutter'));
    });

    test('preserves encoded delimiters without parameter pollution', () {
      final uri = Uri.parse('bilibili://search?q=a%26b%3Dc%23d');
      final routePath = BiliUtils.getRoutePath(uri);
      expect(routePath, equals('/search?q=a%26b%3Dc%23d'));

      final parsed = Uri.parse(routePath!);
      expect(parsed.path, equals('/search'));
      expect(parsed.queryParameters, equals({'q': 'a&b=c#d'}));
      expect(parsed.fragment, isEmpty);
    });

    test('strips non-printable ASCII control characters', () {
      final uri = Uri.parse(
        'bilibili://search\r\n?q=test\x00key\x1f=val\r\n#frag\x00ment',
      );
      final routePath = BiliUtils.getRoutePath(uri);
      expect(routePath, isNotNull);
      expect(routePath!.contains('\r'), isFalse);
      expect(routePath.contains('\n'), isFalse);
      expect(routePath.contains('\x00'), isFalse);
      expect(routePath.contains('\x1f'), isFalse);
    });

    test('returns null for empty host or unsupported bilibili:/// URI', () {
      expect(BiliUtils.getRoutePath(Uri.parse('bilibili:///')), isNull);
      expect(BiliUtils.getRoutePath(Uri.parse('custom://')), isNull);
    });
  });

  group('Model DTO URL normalization tests', () {
    test(
      'NetworkVideoSearchResultX.asModel normalizes thumbnailUrl from fixture',
      () {
        final json = loadFake('search_video');
        final data = json['data'] as Map<String, dynamic>;
        final result = NetworkSearchResult.fromJson(data);
        final video = result.result.video.first;

        final model = video.asModel();
        expect(model.thumbnailUrl, isNotNull);
        expect(model.thumbnailUrl, startsWith('https://'));
        expect(model.thumbnailUrl, isNot(startsWith('https:https://')));
      },
    );

    test('NetworkLiveUserSearchResultX.asModel normalizes thumbnailUrl from fixture', () {
      final json = loadFake('search_live');
      final data = json['data'] as Map<String, dynamic>;
      final result = NetworkSearchResult.fromJson(data);
      final liveUser = result.result.liveUser.first;

      final model = liveUser.asModel();
      expect(model.thumbnailUrl, isNotNull);
      expect(model.thumbnailUrl, startsWith('https://'));
      expect(model.thumbnailUrl, isNot(startsWith('https:https://')));
      expect(model.profileUrl, 'https://space.bilibili.com/${model.id}');
    });

    test('NetworkVideoSearchResultX.asModel normalizes video url to https', () {
      final json = loadFake('search_video');
      final data = json['data'] as Map<String, dynamic>;
      final result = NetworkSearchResult.fromJson(data);
      final video = result.result.video.first;

      final model = video.asModel();
      expect(model.url, startsWith('https://'));
      expect(model.url, isNot(startsWith('https:https://')));
    });

    test('NetworkVideoSearchResultX.asModel handles http and empty arcurl', () {
      final json = loadFake('search_video');
      final data = json['data'] as Map<String, dynamic>;
      final result = NetworkSearchResult.fromJson(data);
      final rawVideo = result.result.video.first;

      final httpVideo = NetworkVideoSearchResult(
        id: rawVideo.id,
        author: rawVideo.author,
        mid: rawVideo.mid,
        typeid: rawVideo.typeid,
        typename: rawVideo.typename,
        arcurl: 'http://www.bilibili.com/video/av12345678',
        aid: rawVideo.aid,
        bvid: rawVideo.bvid,
        title: rawVideo.title,
        description: rawVideo.description,
        pic: rawVideo.pic,
        play: rawVideo.play,
        favorites: rawVideo.favorites,
        tag: rawVideo.tag,
        review: rawVideo.review,
        pubdate: rawVideo.pubdate,
        senddate: rawVideo.senddate,
        duration: rawVideo.duration,
        badgepay: rawVideo.badgepay,
        isUnionVideo: rawVideo.isUnionVideo,
        like: rawVideo.like,
        upic: rawVideo.upic,
        corner: rawVideo.corner,
        cover: rawVideo.cover,
        desc: rawVideo.desc,
        url: rawVideo.url,
        danmaku: rawVideo.danmaku,
      );
      expect(
        httpVideo.asModel().url,
        equals('https://www.bilibili.com/video/av12345678'),
      );

      final emptyVideo = NetworkVideoSearchResult(
        id: rawVideo.id,
        author: rawVideo.author,
        mid: rawVideo.mid,
        typeid: rawVideo.typeid,
        typename: rawVideo.typename,
        arcurl: '',
        aid: rawVideo.aid,
        bvid: rawVideo.bvid,
        title: rawVideo.title,
        description: rawVideo.description,
        pic: rawVideo.pic,
        play: rawVideo.play,
        favorites: rawVideo.favorites,
        tag: rawVideo.tag,
        review: rawVideo.review,
        pubdate: rawVideo.pubdate,
        senddate: rawVideo.senddate,
        duration: rawVideo.duration,
        badgepay: rawVideo.badgepay,
        isUnionVideo: rawVideo.isUnionVideo,
        like: rawVideo.like,
        upic: rawVideo.upic,
        corner: rawVideo.corner,
        cover: rawVideo.cover,
        desc: rawVideo.desc,
        url: rawVideo.url,
        danmaku: rawVideo.danmaku,
      );
      expect(
        emptyVideo.asModel().url,
        equals('https://www.bilibili.com/video/${rawVideo.bvid}'),
      );
    });

    test('NetworkBiliUserResX.asModel normalizes video url to https', () {
      final json = loadFake('search_bili_user');
      final data = json['data'] as Map<String, dynamic>;
      final result = NetworkSearchResult.fromJson(data);
      final user = result.result.biliUser.first;
      final video = user.res.first;

      final model = video.asModel();
      expect(model.url, startsWith('https://'));
      expect(model.url, isNot(startsWith('https:https://')));
    });

    test('NetworkVideoSearchResultX.asModel parses mm:ss duration', () {
      final json = loadFake('search_video');
      final result = NetworkSearchResult.fromJson(
        json['data'] as Map<String, dynamic>,
      );
      final video = result.result.video.first;

      // 搜索接口给的是 `mm:ss`（fixture 里是 1489:57），直接 int.tryParse
      // 会得到 null，卡片上的时长角标因此从不显示。
      expect(video.duration, '1489:57');
      expect(video.asModel().duration, 1489 * 60 + 57);
    });

    test('NetworkBiliPopularVideoX sanitizes bvid control chars', () {
      final popularVideo = NetworkBiliPopularVideo(
        aid: 12345,
        bvid: '  BV1Deht6rEpZ\r\n\x00 ',
        title: 'Popular Test',
      );
      final model = popularVideo.asModel();
      final expected = 'https://www.bilibili.com/video/BV1Deht6rEpZ';
      expect(model.url, expected);
    });
  });
}
