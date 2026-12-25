import 'package:bilibili/src/bili_utils.dart';
import 'package:bilibili/src/data/model/video_model.dart';
import 'package:bilibili/src/data/source/bili_ranking_video_feed_remote_data_source.dart';
import 'package:bpi/bpi.dart';
import 'package:data/data.dart' show PublishedAtPrecision;
import 'package:flutter_test/flutter_test.dart';

NetworkVideoSearchResult _searchResult(int pubdate) => NetworkVideoSearchResult(
  id: 1,
  author: 'author',
  mid: 1,
  typeid: '1',
  typename: 'video',
  arcurl: 'https://www.bilibili.com/video/BV1',
  aid: 1,
  bvid: 'BV1',
  title: const HtmlTitle('title'),
  description: 'desc',
  pic: 'https://example.com/pic.jpg',
  play: 1,
  favorites: 0,
  tag: '',
  review: 0,
  pubdate: pubdate,
  senddate: pubdate,
  duration: '01:00',
  badgepay: false,
  isUnionVideo: 0,
  like: 0,
  upic: '',
  corner: '',
  cover: '',
  desc: 'desc',
  url: '',
  danmaku: 0,
);

void main() {
  group('uploadDateFromEpochSeconds', () {
    test('treats null, zero and negative timestamps as unknown', () {
      expect(uploadDateFromEpochSeconds(null), isNull);
      expect(uploadDateFromEpochSeconds(0), isNull);
      expect(uploadDateFromEpochSeconds(-1), isNull);
    });

    test('converts a positive timestamp', () {
      expect(
        uploadDateFromEpochSeconds(1700000000),
        DateTime.fromMillisecondsSinceEpoch(1700000000 * 1000),
      );
    });
  });

  group('NetworkVideoSearchResultX.asModel', () {
    test('treats pubdate 0 as an unknown upload date', () {
      final video = _searchResult(0).asModel();
      expect(video.uploadDate, isNull);
      // 没有时间就不声明精度：缺失由 null 表达，不能把「不知道」说成 exact。
      expect(video.publishedAtPrecision, isNull);
    });

    test('keeps a real pubdate', () {
      final video = _searchResult(1700000000).asModel();
      expect(
        video.uploadDate,
        DateTime.fromMillisecondsSinceEpoch(1700000000 * 1000),
      );
      // 服务器给的秒级时间戳是绝对时间，可以和订阅时刻直接比较。
      expect(video.publishedAtPrecision, PublishedAtPrecision.exact);
    });
  });

  group('NetworkBiliPopularVideoX.asModel', () {
    test('treats pubdate 0 as an unknown upload date', () {
      const video = NetworkBiliPopularVideo(aid: 1, bvid: 'BV1', pubdate: 0);
      expect(video.asModel().uploadDate, isNull);
      expect(video.asModel().publishedAtPrecision, isNull);
    });
  });

  group('NetworkBiliRankingVideoX.asModel', () {
    test('treats pubdate 0 as an unknown upload date', () {
      const video = NetworkBiliRankingVideo(aid: 1, bvid: 'BV1', pubdate: 0);
      expect(video.asModel().uploadDate, isNull);
    });
  });
}
