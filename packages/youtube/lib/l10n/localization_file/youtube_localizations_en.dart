// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'youtube_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class YoutubeLocalizationsEn extends YoutubeLocalizations {
  YoutubeLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get sourceName => 'YouTube';

  @override
  String get filterGroupUploadDate => 'Upload date';

  @override
  String get filterGroupDuration => 'Duration';

  @override
  String get filterGroupFeature => 'Features';

  @override
  String get sortRelevance => 'Relevance';

  @override
  String get sortUploadDate => 'Upload date';

  @override
  String get sortViewCount => 'View count';

  @override
  String get sortRating => 'Rating';

  @override
  String get uploadDateLastHour => 'Last hour';

  @override
  String get uploadDateToday => 'Today';

  @override
  String get uploadDateThisWeek => 'This week';

  @override
  String get uploadDateThisMonth => 'This month';

  @override
  String get uploadDateThisYear => 'This year';

  @override
  String get durationUnder3Minutes => 'Under 3 minutes';

  @override
  String get duration3To20Minutes => '3 - 20 minutes';

  @override
  String get durationOver20Minutes => 'Over 20 minutes';

  @override
  String get featureLive => 'Live';

  @override
  String get feature4K => '4K';

  @override
  String get featureHD => 'HD';

  @override
  String get featureSubtitles => 'Subtitles/CC';

  @override
  String get featureCreativeCommons => 'Creative Commons';

  @override
  String get feature3D => '3D';

  @override
  String get feature360 => '360°';

  @override
  String get featureHDR => 'HDR';

  @override
  String get contentTypeVideo => 'Video';

  @override
  String get contentTypeChannel => 'Channel';

  @override
  String get contentTypePlaylist => 'Playlist';

  @override
  String get contentTypeMovie => 'Movie';

  @override
  String get feedTitleLive => 'Live';

  @override
  String get feedTitleGaming => 'Gaming';

  @override
  String get feedTitlePodcasts => 'Podcasts';

  @override
  String subscribersCount(String count) {
    return '$count subscribers';
  }
}
