import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';

import 'published_at_precision.dart';

/// 频道专栏文章（与 `VideoModel` 平行的只读条目）。
///
/// 只保留订阅 Feed 需要的字段：文章在应用内没有阅读页，打开动作按 [url]
/// 处理，因此不携带正文，只保留平台给出的纯文本摘要。
@immutable
final class const ArticleModel({
  required final String id,
  required final String title,
  required final String url,

  /// 平台提供的纯文本摘要；为空表示平台没有给出摘要。
  final String? summary,
  final String? thumbnailUrl,
  final DateTime? publishedAt,

  /// How trustworthy [publishedAt] is for ordering and subscription
  /// boundaries; null when the source gives no usable publication time.
  final PublishedAtPrecision? publishedAtPrecision,
  final String? creatorProfileName,
  final String? creatorProfileId,
}) with Equatable {
  @override
  List<Object?> get props => [
    id,
    title,
    url,
    summary,
    thumbnailUrl,
    publishedAt,
    publishedAtPrecision,
    creatorProfileName,
    creatorProfileId,
  ];
}
