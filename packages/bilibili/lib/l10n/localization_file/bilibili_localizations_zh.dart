// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'bilibili_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class BilibiliLocalizationsZh extends BilibiliLocalizations {
  BilibiliLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get sourceName => '哔哩哔哩';

  @override
  String get feedTitlePopular => '热门视频';

  @override
  String get feedTitleRanking => '排行榜';

  @override
  String get feedTitleLive => '直播';

  @override
  String followersCount(String count) {
    return '$count 粉丝';
  }

  @override
  String get filterGroupDuration => '时长';

  @override
  String get videoDurationAll => '不限';

  @override
  String get videoDurationUnder10Min => '10分钟以下';

  @override
  String get videoDuration10To30Min => '10-30分钟';

  @override
  String get videoDuration30To60Min => '30-60分钟';

  @override
  String get videoDurationOver60Min => '60分钟以上';

  @override
  String get userTypeAll => '全部用户';

  @override
  String get userTypeUp => 'UP主';

  @override
  String get userTypeNormal => '普通用户';

  @override
  String get userTypeVerified => '认证用户';

  @override
  String get articleCategoryAll => '全部';

  @override
  String get articleCategoryAnimation => '动画';

  @override
  String get articleCategoryGames => '游戏';

  @override
  String get articleCategoryMovies => '影视';

  @override
  String get articleCategoryLife => '生活';

  @override
  String get articleCategoryInterests => '兴趣';

  @override
  String get articleCategoryLightNovels => '轻小说';

  @override
  String get articleCategoryTechnology => '科技';

  @override
  String get photoCategoryAll => '全部';

  @override
  String get photoCategoryArtists => '画师';

  @override
  String get photoCategoryPhotography => '摄影';

  @override
  String get sortTotalRank => '综合排序';

  @override
  String get sortAttention => '最多关注';

  @override
  String get sortClick => '最多点击';

  @override
  String get sortDm => '最多弹幕';

  @override
  String get sortPubDate => '最新发布';

  @override
  String get sortScores => '最多评论';

  @override
  String get sortStow => '最多收藏';

  @override
  String get sortOnline => '人气排序';

  @override
  String get sortLiveTime => '开播时间';

  @override
  String get sortDefault => '默认排序';

  @override
  String get sortFansDesc => '粉丝数从高到低';

  @override
  String get sortFansAsc => '粉丝数从低到高';

  @override
  String get sortLevelDesc => '等级从高到低';

  @override
  String get sortLevelAsc => '等级从低到高';
}
