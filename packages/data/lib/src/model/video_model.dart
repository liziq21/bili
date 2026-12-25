import 'published_at_precision.dart';

final class const VideoModel({
  required final String id,
  required final String title,
  required final String url,
  final String? thumbnailUrl,
  final int? viewCount,
  final int? danmakuCount,
  final DateTime? uploadDate,

  /// How trustworthy [uploadDate] is for ordering and subscription boundaries;
  /// null when the source gives no usable publication time.
  final PublishedAtPrecision? publishedAtPrecision,
  final int? duration,
  final String? desc,
  final String? creatorProfileName,
  final String? creatorProfileId,
});
