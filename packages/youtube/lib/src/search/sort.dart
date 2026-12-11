import 'package:data/data.dart';
import 'package:ypi/ypi.dart';

import 'search_filter.dart';

/// A YouTube search sort order.
///
/// [value] (the [apiValue]) is the stable identifier used by persistence and
/// the request. [label] is display-safe fallback copy only, never a stable
/// identifier or a translation key: the localized text lives in
/// `youtube_<locale>.arb` and is read through `labelWithL10n` / `localizedLabel`.
enum YoutubeSearchSort(
  @override final String label,
  final String apiValue,

  /// The protobuf varint written at search-params field 1. Relevance (0) is
  /// omitted by the encoder, which is why the default request has no sort.
  /// Values follow YouTube's own `SearchFilter.prioritize`: the live
  /// "Popularity" chip encodes 3; 1 and 2 are the legacy rating and
  /// upload-date orders.
  final int sortValue,
) implements SortOption {
  relevance('Relevance', 'relevance', 0),
  uploadDate('Upload date', 'uploadDate', 2),
  viewCount('View count', 'viewCount', 3),
  rating('Rating', 'rating', 1);

  @override
  String get value => apiValue;

  @override
  Map<String, String> toQueryParams() => {'sort': value};
}

/// The pure InnerTube request parameters for the YouTube video search tab.
///
/// Translating neutral `data` filters into these raw values is a data-layer
/// concern: `ypi` only receives an opaque, already-encoded params string.
typedef YoutubeVideoSearchParams = ({
  int? sort,
  int? uploadDate,
  int? duration,
  Set<int> features,
});

extension YoutubeVideoSearchParamsX on YoutubeVideoSearchParams {
  String encode() => YoutubeSearchParams.encode(
    sort: sort,
    contentType: YoutubeContentTypeFilterOption.video.contentType,
    uploadDate: uploadDate,
    duration: duration,
    features: features,
  );
}
