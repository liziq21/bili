import 'package:data/data.dart';
import 'package:flutter/widgets.dart';

import '../../l10n/localization_file/bilibili_localizations.dart';
import '../category.dart';
import '../data/source/bili_remote_data_source.dart';
import '../search/search_filter.dart';
import '../search/sort.dart';

extension BilibiliBuildContextX on BuildContext {
  BilibiliLocalizations get biliL10n {
    final l10n = BilibiliLocalizations.of(this);
    assert(
      l10n != null,
      'No BilibiliLocalizations found in context. Make sure BilibiliLocalizations.delegate is included in localizationsDelegates.',
    );
    return l10n!;
  }
}

extension BilibiliSourceX on BiliRemoteDataSource {
  String localizedSourceName(BuildContext context) =>
      context.biliL10n.sourceName;
}

extension BilibiliFilterGroupTitleX on BilibiliLocalizations {
  /// 搜索过滤组的本地化标题；未知 [groupKey] 返回 null，由调用方回退。
  ///
  /// 组在选中后会变成中立 `SingleFilterGroup` 副本，只有 `key` 保留，所以
  /// 标题按稳定 key 解析，不依赖具体 Dart 类型（ADR-0001 §4.6）。
  String? filterGroupTitle(String groupKey) => switch (groupKey) {
    VideoDurationFilter.groupKey => filterGroupDuration,
    _ => null,
  };
}

/// [value] 在 [groupKey] 下属于 Bilibili 时返回其本地化文案，否则返回 null。
///
/// 选项按稳定 [FilterOption.value] 在组内解析，不依赖调用方对象的运行时
/// 类型：过滤器被重建为中立副本后仍然能解析。返回 null 而不是中立 `label`，
/// 让 App 的组合根区分「本来源没有这个选项」与「本来源的译文缺失」，避免把
/// Bilibili 选项交给别的来源翻译。
String? bilibiliOptionLabel(
  String groupKey,
  String value,
  BilibiliLocalizations l10n,
) => switch (groupKey) {
  VideoDurationFilter.groupKey => _videoDurationLabel(value, l10n),
  // UserType has no FilterGroup, so it has no group key to resolve under. Its
  // labelWithL10n extension remains for direct enum use.
  _ => null,
};

String? _videoDurationLabel(String value, BilibiliLocalizations l10n) {
  for (final option in VideoDurationFilterOption.values) {
    if (option.value == value) return option.labelWithL10n(l10n);
  }
  return null;
}

/// [value] 属于 Bilibili 的搜索排序时返回其本地化文案，否则返回 null。
///
/// 排序按稳定 [SortOption.value] 解析，不依赖调用方对象的运行时类型。
String? bilibiliSortLabel(String value, BilibiliLocalizations l10n) {
  for (final option in _bilibiliSortOptions) {
    if (option.value == value) return _localizedSort(option, l10n);
  }
  return null;
}

final List<SortOption> _bilibiliSortOptions = [
  ...PhotoOrVideoSearchSort.values,
  ...ArticleSearchSort.values,
  ...LiveRoomSearchSort.values,
  ...UserSearchSort.values,
];

// The match already happened by value; the type switch only selects the
// source-owned copy and is never used as identity.
String? _localizedSort(SortOption option, BilibiliLocalizations l10n) =>
    switch (option) {
      final PhotoOrVideoSearchSort o => o.labelWithL10n(l10n),
      final ArticleSearchSort o => o.labelWithL10n(l10n),
      final LiveRoomSearchSort o => o.labelWithL10n(l10n),
      final UserSearchSort o => o.labelWithL10n(l10n),
      _ => null,
    };

extension BilibiliFeedTitleX on BilibiliLocalizations {
  /// 首页 Feed 的本地化标题；未知 Feed id 返回 null，由调用方回退。
  ///
  /// 标题不放在数据源里：`FeedRemoteDataSource.title` 是中性回退文案，显示
  /// 给用户的版本必须跟随当前 locale（见 #778）。
  String? feedTitle(String feedId) => switch (feedId) {
    'popular' => feedTitlePopular,
    'ranking' => feedTitleRanking,
    'live' => feedTitleLive,
    _ => null,
  };
}

extension VideoDurationFilterOptionX on VideoDurationFilterOption {
  String localizedLabel(BuildContext context) =>
      labelWithL10n(context.biliL10n);

  String labelWithL10n(BilibiliLocalizations l10n) => switch (this) {
    VideoDurationFilterOption.allDuration => l10n.videoDurationAll,
    VideoDurationFilterOption.below10Minutes => l10n.videoDurationUnder10Min,
    VideoDurationFilterOption.tenTo30Minutes => l10n.videoDuration10To30Min,
    VideoDurationFilterOption.thirtyTo60Minutes => l10n.videoDuration30To60Min,
    VideoDurationFilterOption.above60Minutes => l10n.videoDurationOver60Min,
  };
}

extension UserTypeX on UserType {
  String localizedLabel(BuildContext context) =>
      labelWithL10n(context.biliL10n);

  String labelWithL10n(BilibiliLocalizations l10n) => switch (this) {
    UserType.allUsers => l10n.userTypeAll,
    UserType.upMain => l10n.userTypeUp,
    UserType.normalUser => l10n.userTypeNormal,
    UserType.verifiedUser => l10n.userTypeVerified,
  };
}

extension ArticleCategoryX on ArticleCategory {
  String localizedLabel(BuildContext context) =>
      labelWithL10n(context.biliL10n);

  String labelWithL10n(BilibiliLocalizations l10n) => switch (this) {
    ArticleCategory.all => l10n.articleCategoryAll,
    ArticleCategory.animation => l10n.articleCategoryAnimation,
    ArticleCategory.games => l10n.articleCategoryGames,
    ArticleCategory.movies => l10n.articleCategoryMovies,
    ArticleCategory.life => l10n.articleCategoryLife,
    ArticleCategory.interests => l10n.articleCategoryInterests,
    ArticleCategory.lightNovels => l10n.articleCategoryLightNovels,
    ArticleCategory.technology => l10n.articleCategoryTechnology,
  };
}

extension PhotoCategoryX on PhotoCategory {
  String localizedLabel(BuildContext context) =>
      labelWithL10n(context.biliL10n);

  String labelWithL10n(BilibiliLocalizations l10n) => switch (this) {
    PhotoCategory.all => l10n.photoCategoryAll,
    PhotoCategory.artists => l10n.photoCategoryArtists,
    PhotoCategory.photography => l10n.photoCategoryPhotography,
  };
}

extension ArticleSearchSortX on ArticleSearchSort {
  String localizedLabel(BuildContext context) =>
      labelWithL10n(context.biliL10n);

  String labelWithL10n(BilibiliLocalizations l10n) => switch (this) {
    ArticleSearchSort.totalrank => l10n.sortTotalRank,
    ArticleSearchSort.attention => l10n.sortAttention,
    ArticleSearchSort.click => l10n.sortClick,
    ArticleSearchSort.dm => l10n.sortDm,
    ArticleSearchSort.pubdate => l10n.sortPubDate,
    ArticleSearchSort.scores => l10n.sortScores,
    ArticleSearchSort.stow => l10n.sortStow,
  };
}

extension PhotoOrVideoSearchSortX on PhotoOrVideoSearchSort {
  String localizedLabel(BuildContext context) =>
      labelWithL10n(context.biliL10n);

  String labelWithL10n(BilibiliLocalizations l10n) => switch (this) {
    PhotoOrVideoSearchSort.totalrank => l10n.sortTotalRank,
    PhotoOrVideoSearchSort.click => l10n.sortClick,
    PhotoOrVideoSearchSort.dm => l10n.sortDm,
    PhotoOrVideoSearchSort.pubdate => l10n.sortPubDate,
    PhotoOrVideoSearchSort.scores => l10n.sortScores,
    PhotoOrVideoSearchSort.stow => l10n.sortStow,
  };
}

extension LiveRoomSearchSortX on LiveRoomSearchSort {
  String localizedLabel(BuildContext context) =>
      labelWithL10n(context.biliL10n);

  String labelWithL10n(BilibiliLocalizations l10n) => switch (this) {
    LiveRoomSearchSort.online => l10n.sortOnline,
    LiveRoomSearchSort.liveTime => l10n.sortLiveTime,
  };
}

extension UserSearchSortX on UserSearchSort {
  String localizedLabel(BuildContext context) =>
      labelWithL10n(context.biliL10n);

  String labelWithL10n(BilibiliLocalizations l10n) => switch (this) {
    UserSearchSort.defaultSort => l10n.sortDefault,
    UserSearchSort.fonsDescending => l10n.sortFansDesc,
    UserSearchSort.fonsAscending => l10n.sortFansAsc,
    UserSearchSort.levelDescending => l10n.sortLevelDesc,
    UserSearchSort.levelAscending => l10n.sortLevelAsc,
  };
}
