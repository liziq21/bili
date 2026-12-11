import 'package:data/data.dart';
import 'package:flutter/widgets.dart';

import '../../l10n/localization_file/youtube_localizations.dart';
import '../data/source/youtube_remote_data_source.dart';
import '../search/search_filter.dart';
import '../search/sort.dart';
import '../youtube.dart';

extension YoutubeBuildContextX on BuildContext {
  YoutubeLocalizations get youtubeL10n {
    final l10n = YoutubeLocalizations.of(this);
    assert(
      l10n != null,
      'No YoutubeLocalizations found in context. Make sure YoutubeLocalizations.delegate is included in localizationsDelegates.',
    );
    return l10n!;
  }
}

extension YoutubeFeedTitleX on YoutubeLocalizations {
  /// 首页 Feed 的本地化标题；未知 Feed id 返回 null，由调用方回退。
  ///
  /// 标题不放在数据源里：`FeedRemoteDataSource.title` 是中性回退文案，显示
  /// 给用户的版本必须跟随当前 locale（见 #778）。
  String? feedTitle(String feedId) => switch (feedId) {
    'live' => feedTitleLive,
    'gaming' => feedTitleGaming,
    'podcasts' => feedTitlePodcasts,
    _ => null,
  };
}

extension YouTubeSourceX on YouTube {
  /// The source's display name in the active locale.
  String localizedSourceName(BuildContext context) =>
      localizedName(context.youtubeL10n);

  /// The source's display name in [l10n].
  String localizedName(YoutubeLocalizations l10n) => l10n.sourceName;
}

extension YouTubeRemoteDataSourceX on YouTubeRemoteDataSource {
  /// The source's display name in the active locale.
  String localizedSourceName(BuildContext context) =>
      localizedName(context.youtubeL10n);

  /// The source's display name in [l10n].
  String localizedName(YoutubeLocalizations l10n) => l10n.sourceName;
}

extension YoutubeSearchSortX on YoutubeSearchSort {
  /// The localized label in the active locale.
  String localizedLabel(BuildContext context) =>
      labelWithL10n(context.youtubeL10n);

  /// The localized label in [l10n].
  String labelWithL10n(YoutubeLocalizations l10n) => switch (this) {
    YoutubeSearchSort.relevance => l10n.sortRelevance,
    YoutubeSearchSort.uploadDate => l10n.sortUploadDate,
    YoutubeSearchSort.viewCount => l10n.sortViewCount,
    YoutubeSearchSort.rating => l10n.sortRating,
  };
}

extension YoutubeUploadDateFilterOptionX on YoutubeUploadDateFilterOption {
  /// The localized label in the active locale.
  String localizedLabel(BuildContext context) =>
      labelWithL10n(context.youtubeL10n);

  /// The localized label in [l10n].
  String labelWithL10n(YoutubeLocalizations l10n) => switch (this) {
    YoutubeUploadDateFilterOption.lastHour => l10n.uploadDateLastHour,
    YoutubeUploadDateFilterOption.today => l10n.uploadDateToday,
    YoutubeUploadDateFilterOption.thisWeek => l10n.uploadDateThisWeek,
    YoutubeUploadDateFilterOption.thisMonth => l10n.uploadDateThisMonth,
    YoutubeUploadDateFilterOption.thisYear => l10n.uploadDateThisYear,
  };
}

extension YoutubeContentTypeFilterOptionX on YoutubeContentTypeFilterOption {
  /// The localized label in the active locale.
  String localizedLabel(BuildContext context) =>
      labelWithL10n(context.youtubeL10n);

  /// The localized label in [l10n].
  String labelWithL10n(YoutubeLocalizations l10n) => switch (this) {
    YoutubeContentTypeFilterOption.video => l10n.contentTypeVideo,
    YoutubeContentTypeFilterOption.channel => l10n.contentTypeChannel,
    YoutubeContentTypeFilterOption.playlist => l10n.contentTypePlaylist,
    YoutubeContentTypeFilterOption.movie => l10n.contentTypeMovie,
  };
}

extension YoutubeDurationFilterOptionX on YoutubeDurationFilterOption {
  /// The localized label in the active locale.
  String localizedLabel(BuildContext context) =>
      labelWithL10n(context.youtubeL10n);

  /// The localized label in [l10n].
  String labelWithL10n(YoutubeLocalizations l10n) => switch (this) {
    YoutubeDurationFilterOption.under3Minutes => l10n.durationUnder3Minutes,
    YoutubeDurationFilterOption.threeTo20Minutes => l10n.duration3To20Minutes,
    YoutubeDurationFilterOption.over20Minutes => l10n.durationOver20Minutes,
  };
}

extension YoutubeFeatureFilterOptionX on YoutubeFeatureFilterOption {
  /// The localized label in the active locale.
  String localizedLabel(BuildContext context) =>
      labelWithL10n(context.youtubeL10n);

  /// The localized label in [l10n].
  String labelWithL10n(YoutubeLocalizations l10n) => switch (this) {
    YoutubeFeatureFilterOption.live => l10n.featureLive,
    YoutubeFeatureFilterOption.fourK => l10n.feature4K,
    YoutubeFeatureFilterOption.hd => l10n.featureHD,
    YoutubeFeatureFilterOption.subtitles => l10n.featureSubtitles,
    YoutubeFeatureFilterOption.creativeCommons => l10n.featureCreativeCommons,
    YoutubeFeatureFilterOption.threeD => l10n.feature3D,
    YoutubeFeatureFilterOption.threeSixty => l10n.feature360,
    YoutubeFeatureFilterOption.hdr => l10n.featureHDR,
  };
}

extension YoutubeUploadDateFilterGroupX on YoutubeUploadDateFilterGroup {
  /// The localized group title in the active locale.
  String localizedLabel(BuildContext context) =>
      labelWithL10n(context.youtubeL10n);

  /// The localized group title in [l10n].
  String labelWithL10n(YoutubeLocalizations l10n) => l10n.filterGroupUploadDate;
}

extension YoutubeDurationFilterGroupX on YoutubeDurationFilterGroup {
  /// The localized group title in the active locale.
  String localizedLabel(BuildContext context) =>
      labelWithL10n(context.youtubeL10n);

  /// The localized group title in [l10n].
  String labelWithL10n(YoutubeLocalizations l10n) => l10n.filterGroupDuration;
}

extension YoutubeFeatureFilterGroupX on YoutubeFeatureFilterGroup {
  /// The localized group title in the active locale.
  String localizedLabel(BuildContext context) =>
      labelWithL10n(context.youtubeL10n);

  /// The localized group title in [l10n].
  String labelWithL10n(YoutubeLocalizations l10n) => l10n.filterGroupFeature;
}

extension YoutubeFilterGroupTitleX on YoutubeLocalizations {
  /// The localized title of a search filter group, or null for an unknown
  /// [groupKey]. Groups are resolved by their stable key because a picked group
  /// is rebuilt as a neutral `SingleFilterGroup` copy (ADR-0001 §4.6).
  String? filterGroupTitle(String groupKey) => switch (groupKey) {
    YoutubeFilterKey.uploadDate => filterGroupUploadDate,
    YoutubeFilterKey.duration => filterGroupDuration,
    YoutubeFilterKey.feature => filterGroupFeature,
    _ => null,
  };
}

/// The localized label of [value] under [groupKey] when it belongs to YouTube,
/// else null.
///
/// Options resolve by their stable [FilterOption.value] inside the group, never
/// by the caller's concrete type, so a neutral option carrying a known value
/// still finds its source translation. Returning null (instead of the neutral
/// label) lets the app tell "this source has no such option" apart from "this
/// source is missing a translation", so a Bilibili option is never handed to
/// the YouTube translator.
String? youtubeOptionLabel(
  String groupKey,
  String value,
  YoutubeLocalizations l10n,
) => switch (groupKey) {
  YoutubeFilterKey.uploadDate => _youtubeUploadDateLabel(value, l10n),
  YoutubeFilterKey.duration => _youtubeDurationLabel(value, l10n),
  YoutubeFilterKey.feature => _youtubeFeatureLabel(value, l10n),
  // Content type is a search tab, not a FilterGroup, so it has no group key.
  _ => null,
};

String? _youtubeUploadDateLabel(String value, YoutubeLocalizations l10n) {
  for (final option in YoutubeUploadDateFilterOption.values) {
    if (option.value == value) return option.labelWithL10n(l10n);
  }
  return null;
}

String? _youtubeDurationLabel(String value, YoutubeLocalizations l10n) {
  for (final option in YoutubeDurationFilterOption.values) {
    if (option.value == value) return option.labelWithL10n(l10n);
  }
  return null;
}

String? _youtubeFeatureLabel(String value, YoutubeLocalizations l10n) {
  for (final option in YoutubeFeatureFilterOption.values) {
    if (option.value == value) return option.labelWithL10n(l10n);
  }
  return null;
}

/// The localized label of [value] when it is a YouTube search sort, else null.
///
/// Sorts resolve by their stable [SortOption.value], never by the caller's
/// concrete type.
String? youtubeSortLabel(String value, YoutubeLocalizations l10n) {
  for (final option in YoutubeSearchSort.values) {
    if (option.value == value) return option.labelWithL10n(l10n);
  }
  return null;
}
