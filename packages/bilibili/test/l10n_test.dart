import 'package:bilibili/bilibili.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BilibiliLocalizations tests', () {
    test('loads zh localizations correctly', () {
      final l10n = lookupBilibiliLocalizations(const Locale('zh'));
      expect(l10n.sourceName, '哔哩哔哩');
      expect(l10n.videoDurationAll, '不限');
      expect(l10n.videoDurationUnder10Min, '10分钟以下');
      expect(l10n.userTypeUp, 'UP主');
      expect(l10n.articleCategoryAnimation, '动画');
      expect(l10n.photoCategoryArtists, '画师');
      expect(l10n.sortTotalRank, '综合排序');
      expect(l10n.sortOnline, '人气排序');
      expect(l10n.sortFansDesc, '粉丝数从高到低');
    });

    test('loads en localizations correctly', () {
      final l10n = lookupBilibiliLocalizations(const Locale('en'));
      expect(l10n.sourceName, 'Bilibili');
      expect(l10n.videoDurationAll, 'All');
      expect(l10n.videoDurationUnder10Min, 'Under 10 minutes');
      expect(l10n.userTypeUp, 'UP Host');
      expect(l10n.articleCategoryAnimation, 'Animation');
      expect(l10n.photoCategoryArtists, 'Artists');
      expect(l10n.sortTotalRank, 'Most Relevant');
      expect(l10n.sortOnline, 'Popularity');
      expect(l10n.sortFansDesc, 'Followers (High to Low)');
    });

    test('labels the creator audience with the source term in en and zh', () {
      // B 站把关注者叫「粉丝」，不是 YouTube 的「订阅者」。
      expect(
        lookupBilibiliLocalizations(const Locale('zh')).followersCount('1.2万'),
        '1.2万 粉丝',
      );
      expect(
        lookupBilibiliLocalizations(const Locale('en')).followersCount('12K'),
        '12K followers',
      );
    });

    test('localizes every video search sort in en and zh', () {
      final zhL10n = lookupBilibiliLocalizations(const Locale('zh'));
      final enL10n = lookupBilibiliLocalizations(const Locale('en'));

      expect(
        PhotoOrVideoSearchSort.values.map((sort) => sort.labelWithL10n(enL10n)),
        equals(const [
          'Most Relevant',
          'Most Viewed',
          'Most Bullet Comments',
          'Latest Published',
          'Most Comments',
          'Most Saved',
        ]),
      );
      expect(
        PhotoOrVideoSearchSort.values.map((sort) => sort.labelWithL10n(zhL10n)),
        equals(const ['综合排序', '最多点击', '最多弹幕', '最新发布', '最多评论', '最多收藏']),
      );
    });

    test('localizes every video duration filter option in en and zh', () {
      final zhL10n = lookupBilibiliLocalizations(const Locale('zh'));
      final enL10n = lookupBilibiliLocalizations(const Locale('en'));

      expect(
        VideoDurationFilterOption.values.map((o) => o.labelWithL10n(enL10n)),
        equals(const [
          'All',
          'Under 10 minutes',
          '10-30 minutes',
          '30-60 minutes',
          'Over 60 minutes',
        ]),
      );
      expect(
        VideoDurationFilterOption.values.map((o) => o.labelWithL10n(zhL10n)),
        equals(const ['不限', '10分钟以下', '10-30分钟', '30-60分钟', '60分钟以上']),
      );
    });

    test('enum extensions return correct localized labels', () {
      final zhL10n = lookupBilibiliLocalizations(const Locale('zh'));
      final enL10n = lookupBilibiliLocalizations(const Locale('en'));

      expect(
        VideoDurationFilterOption.below10Minutes.labelWithL10n(zhL10n),
        '10分钟以下',
      );
      expect(
        VideoDurationFilterOption.below10Minutes.labelWithL10n(enL10n),
        'Under 10 minutes',
      );

      expect(UserType.upMain.labelWithL10n(zhL10n), 'UP主');
      expect(UserType.upMain.labelWithL10n(enL10n), 'UP Host');

      expect(ArticleCategory.games.labelWithL10n(zhL10n), '游戏');
      expect(ArticleCategory.games.labelWithL10n(enL10n), 'Games');

      expect(PhotoCategory.photography.labelWithL10n(zhL10n), '摄影');
      expect(PhotoCategory.photography.labelWithL10n(enL10n), 'Photography');

      expect(ArticleSearchSort.click.labelWithL10n(zhL10n), '最多点击');
      expect(ArticleSearchSort.click.labelWithL10n(enL10n), 'Most Viewed');

      expect(LiveRoomSearchSort.liveTime.labelWithL10n(zhL10n), '开播时间');
      expect(
        LiveRoomSearchSort.liveTime.labelWithL10n(enL10n),
        'Live Start Time',
      );

      expect(UserSearchSort.levelDescending.labelWithL10n(zhL10n), '等级从高到低');
      expect(
        UserSearchSort.levelDescending.labelWithL10n(enL10n),
        'Level (High to Low)',
      );
    });

    test('resolves option and sort values without a concrete type', () {
      final zhL10n = lookupBilibiliLocalizations(const Locale('zh'));
      final enL10n = lookupBilibiliLocalizations(const Locale('en'));

      expect(
        bilibiliOptionLabel(
          VideoDurationFilter.groupKey,
          'tenTo30Minutes',
          enL10n,
        ),
        '10-30 minutes',
      );
      expect(
        bilibiliOptionLabel(
          VideoDurationFilter.groupKey,
          'tenTo30Minutes',
          zhL10n,
        ),
        '10-30分钟',
      );
      expect(bilibiliOptionLabel('unknown', 'tenTo30Minutes', enL10n), isNull);
      expect(
        bilibiliOptionLabel(VideoDurationFilter.groupKey, 'unknown', enL10n),
        isNull,
      );

      expect(bilibiliSortLabel('pubdate', enL10n), 'Latest Published');
      expect(bilibiliSortLabel('online', zhL10n), '人气排序');
      expect(
        bilibiliSortLabel('fonsDescending', enL10n),
        'Followers (High to Low)',
      );
      expect(bilibiliSortLabel('unknown', enL10n), isNull);

      // Index-form UserType values must not resolve under the duration group,
      // and UserType has no group key of its own.
      expect(
        bilibiliOptionLabel(VideoDurationFilter.groupKey, '2', enL10n),
        isNull,
      );
      expect(bilibiliOptionLabel('userType', '1', enL10n), isNull);
    });

    test('every static feed id has the expected localized title', () {
      final zhL10n = lookupBilibiliLocalizations(const Locale('zh'));
      final enL10n = lookupBilibiliLocalizations(const Locale('en'));
      final bili = Bili(
        client: MockClient((_) async => http.Response('', 200)),
      );
      addTearDown(bili.close);
      final expected = <String, (String, String)>{
        'popular': ('热门视频', 'Popular'),
        'ranking': ('排行榜', 'Ranking'),
        'live': ('直播', 'Live'),
      };
      final feedIds = <String>{
        for (final feed in bili.capabilities.feeds.videos) feed.id,
        for (final feed in bili.capabilities.feeds.liveRooms) feed.id,
      };

      expect(feedIds, expected.keys.toSet());
      for (final MapEntry(key: feedId, value: (zh, en)) in expected.entries) {
        expect(zhL10n.feedTitle(feedId), zh, reason: feedId);
        expect(enL10n.feedTitle(feedId), en, reason: feedId);
      }
      // Dynamic or unknown feed ids stay untranslated for the caller to render.
      expect(zhL10n.feedTitle('dynamic-feed-id'), isNull);
    });
  });
}
