// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'bilibili_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class BilibiliLocalizationsEn extends BilibiliLocalizations {
  BilibiliLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get sourceName => 'Bilibili';

  @override
  String get feedTitlePopular => 'Popular';

  @override
  String get feedTitleRanking => 'Ranking';

  @override
  String get feedTitleLive => 'Live';

  @override
  String followersCount(String count) {
    return '$count followers';
  }

  @override
  String get filterGroupDuration => 'Duration';

  @override
  String get videoDurationAll => 'All';

  @override
  String get videoDurationUnder10Min => 'Under 10 minutes';

  @override
  String get videoDuration10To30Min => '10-30 minutes';

  @override
  String get videoDuration30To60Min => '30-60 minutes';

  @override
  String get videoDurationOver60Min => 'Over 60 minutes';

  @override
  String get userTypeAll => 'All Users';

  @override
  String get userTypeUp => 'UP Host';

  @override
  String get userTypeNormal => 'Regular Users';

  @override
  String get userTypeVerified => 'Verified Users';

  @override
  String get articleCategoryAll => 'All';

  @override
  String get articleCategoryAnimation => 'Animation';

  @override
  String get articleCategoryGames => 'Games';

  @override
  String get articleCategoryMovies => 'Movies & Shows';

  @override
  String get articleCategoryLife => 'Life';

  @override
  String get articleCategoryInterests => 'Interests';

  @override
  String get articleCategoryLightNovels => 'Light Novels';

  @override
  String get articleCategoryTechnology => 'Technology';

  @override
  String get photoCategoryAll => 'All';

  @override
  String get photoCategoryArtists => 'Artists';

  @override
  String get photoCategoryPhotography => 'Photography';

  @override
  String get sortTotalRank => 'Most Relevant';

  @override
  String get sortAttention => 'Most Followed';

  @override
  String get sortClick => 'Most Viewed';

  @override
  String get sortDm => 'Most Bullet Comments';

  @override
  String get sortPubDate => 'Latest Published';

  @override
  String get sortScores => 'Most Comments';

  @override
  String get sortStow => 'Most Saved';

  @override
  String get sortOnline => 'Popularity';

  @override
  String get sortLiveTime => 'Live Start Time';

  @override
  String get sortDefault => 'Default Sort';

  @override
  String get sortFansDesc => 'Followers (High to Low)';

  @override
  String get sortFansAsc => 'Followers (Low to High)';

  @override
  String get sortLevelDesc => 'Level (High to Low)';

  @override
  String get sortLevelAsc => 'Level (Low to High)';
}
