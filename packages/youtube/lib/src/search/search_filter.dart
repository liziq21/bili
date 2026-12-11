import 'package:data/data.dart';

/// The neutral [FilterGroup.key] values YouTube search filters carry.
abstract final class YoutubeFilterKey() {
  static const uploadDate = 'upload_date';
  static const duration = 'duration';
  static const feature = 'feature';
}

/// {@template youtube_filter_option}
/// A selectable YouTube search filter option.
///
/// [FilterOption.value] is the stable identifier used by persistence and the
/// request encoder. [FilterOption.label] is display-safe fallback copy only,
/// never a stable identifier or a translation key: the localized text lives in
/// `youtube_<locale>.arb` and is read through `labelWithL10n` / `localizedLabel`.
/// {@endtemplate}

/// {@macro youtube_filter_option}
///
/// [paramValue] is the raw value the option writes into the InnerTube search
/// params.
abstract interface class YoutubeFilterOption() implements FilterOption {
  /// The raw value the option writes into the InnerTube search params.
  int get paramValue;
}

/// YouTube upload-date filter values: the protobuf varint at filter field 1.
enum YoutubeUploadDateFilterOption(
  @override final String label,
  @override final int paramValue,
) implements YoutubeFilterOption {
  lastHour('Last hour', 1),
  today('Today', 2),
  thisWeek('This week', 3),
  thisMonth('This month', 4),
  thisYear('This year', 5);

  @override
  String get value => name;
}

/// YouTube result-type filter values: the protobuf varint at filter field 2.
enum YoutubeContentTypeFilterOption(
  @override final String label,
  @override final int paramValue,
) implements YoutubeFilterOption {
  video('Video', 1),
  channel('Channel', 2),
  playlist('Playlist', 3),
  movie('Movie', 4);

  /// The `contentType` value of the video search tab.
  int get contentType => paramValue;

  @override
  String get value => name;
}

/// YouTube duration filter values: the protobuf varint at filter field 3.
///
/// The buckets are YouTube's own: 4 is its short bucket ("Under 3 minutes"),
/// 5 the 3-20 minute bucket and 2 the long bucket.
enum YoutubeDurationFilterOption(
  @override final String label,
  @override final int paramValue,

  /// The serialized identifier. It stays the pre-rename value so a duration
  /// filter saved by an older build still resolves instead of falling back to
  /// "any"; it is deliberately independent of [label].
  @override final String value,
) implements YoutubeFilterOption {
  under3Minutes('Under 3 minutes', 4, 'under4Minutes'),
  threeTo20Minutes('3-20 minutes', 5, 'fourTo20Minutes'),
  over20Minutes('Over 20 minutes', 2, 'over20Minutes');

  /// Pre-rename name of [under3Minutes].
  @Deprecated('Use under3Minutes; the bucket is unchanged.')
  static const under4Minutes = under3Minutes;

  /// Pre-rename name of [threeTo20Minutes].
  @Deprecated('Use threeTo20Minutes; the bucket is unchanged.')
  static const fourTo20Minutes = threeTo20Minutes;
}

/// YouTube feature filters, one protobuf field per enabled feature.
enum YoutubeFeatureFilterOption(
  @override final String label,
  @override final int paramValue,
) implements YoutubeFilterOption {
  live('Live', 8),
  fourK('4K', 14),
  hd('HD', 4),
  subtitles('Subtitles', 5),
  creativeCommons('Creative Commons', 6),
  threeD('3D', 7),
  threeSixty('360°', 15),
  hdr('HDR', 25);

  @override
  String get value => name;
}

/// Maps a neutral [FilterOption] back onto [T] by its stable [FilterOption.value],
/// so a filter rebuilt elsewhere still resolves to a request value.
T? youtubeFilterOptionFrom<T extends YoutubeFilterOption>(
  FilterOption? option,
  List<T> candidates,
) {
  if (option == null) {
    return null;
  }
  for (final candidate in candidates) {
    if (candidate.value == option.value) {
      return candidate;
    }
  }
  return null;
}

class const YoutubeUploadDateFilterGroup({
  super.selection,
  super.label = 'Upload date',
}) extends SingleFilterGroup {
  this
    : super(
        key: YoutubeFilterKey.uploadDate,
        options: YoutubeUploadDateFilterOption.values,
      );
}

class const YoutubeDurationFilterGroup({
  super.selection,
  super.label = 'Duration',
}) extends SingleFilterGroup {
  this
    : super(
        key: YoutubeFilterKey.duration,
        options: YoutubeDurationFilterOption.values,
      );
}

class const YoutubeFeatureFilterGroup({
  super.selections = const {},
  super.label = 'Features',
}) extends MultiFilterGroup {
  this
    : super(
        key: YoutubeFilterKey.feature,
        options: YoutubeFeatureFilterOption.values,
      );
}
