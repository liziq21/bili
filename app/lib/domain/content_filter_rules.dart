import 'dart:convert';

import 'package:meta/meta.dart';

/// Schema version of the persisted local content filter rules.
///
/// Unknown versions decode to [ContentFilterRules.empty] so a config written
/// by a newer build cannot be misread as a different rule set.
const int kContentFilterRulesVersion = 1;

/// Maximum number of consecutive empty visible pages a paginated list loads
/// automatically after the current rules hide every item.
///
/// When a list reaches this bound and the source still has more pages, the UI
/// offers an explicit continue-loading entry instead of declaring the end.
const int kMaxConsecutiveEmptyPages = 5;

/// Immutable, local-only display filter rules (#1268).
///
/// Rules only hide items on the client. They are never sent to a source, never
/// delete stored data, and never change source paging parameters. An empty
/// keyword list means no filtering (the default).
///
/// Matching is intentionally simple and deterministic: a title matches when,
/// after trimming surrounding whitespace and folding case, it contains any
/// normalized keyword. Keywords are literal substrings (not regular
/// expressions). Missing or blank titles are kept.
@immutable
final class const ContentFilterRules._({
  required final int version,
  required final List<String> keywords,
}) {
  /// Builds normalized rules from raw user input.
  ///
  /// Surrounding whitespace is trimmed, case is folded, empty keywords are
  /// dropped, and duplicates are merged while keeping first-seen order.
  static ContentFilterRules fromKeywords(Iterable<String> raw) {
    final seen = <String>{};
    final normalized = <String>[];
    for (final keyword in raw) {
      final value = normalizeKeyword(keyword);
      if (value == null) continue;
      if (seen.add(value)) normalized.add(value);
    }
    return ContentFilterRules._(
      version: kContentFilterRulesVersion,
      keywords: List.unmodifiable(normalized),
    );
  }

  /// Default state: no keywords, no filtering.
  static const empty = ContentFilterRules._(
    version: kContentFilterRulesVersion,
    keywords: [],
  );

  /// Whether the rule set contains no active keywords.
  bool get isEmpty => keywords.isEmpty;

  /// Whether at least one keyword can hide content.
  bool get isActive => keywords.isNotEmpty;

  /// Normalizes a single keyword, or returns null when it is empty.
  static String? normalizeKeyword(String raw) {
    final normalized = raw.trim().toLowerCase();
    return normalized.isEmpty ? null : normalized;
  }

  /// Returns whether [title] is hidden by these rules.
  ///
  /// A null or blank title is never hidden: the rules do not guess a title
  /// from another field, and creators' names are not matched implicitly.
  bool matchesTitle(String? title) {
    if (keywords.isEmpty) return false;
    final normalized = _normalizeTitle(title);
    if (normalized == null) return false;
    for (final keyword in keywords) {
      if (normalized.contains(keyword)) return true;
    }
    return false;
  }

  /// Projects [items] to the items whose title is not hidden.
  ///
  /// The input items are not mutated; the returned list follows source order.
  List<T> filter<T>(Iterable<T> items, String? Function(T) titleOf) => [
    for (final item in items)
      if (!matchesTitle(titleOf(item))) item,
  ];

  /// JSON map with schema version and normalized keywords.
  Map<String, Object?> toJson() => {'version': version, 'keywords': keywords};

  /// Persisted JSON string.
  String encode() => jsonEncode(toJson());

  /// Decodes persisted JSON, falling back to [empty] on malformed input.
  ///
  /// Corrupted JSON, non-map payloads, unsupported versions and non-list
  /// keyword fields all fall back to the safe default (no filtering).
  static ContentFilterRules decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return empty;
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return empty;
    }
    if (decoded is! Map) return empty;
    if (decoded['version'] != kContentFilterRulesVersion) return empty;
    final keywords = decoded['keywords'];
    if (keywords is! List) return empty;
    return ContentFilterRules.fromKeywords(keywords.whereType<String>());
  }

  static String? _normalizeTitle(String? title) {
    if (title == null) return null;
    final normalized = title.trim().toLowerCase();
    return normalized.isEmpty ? null : normalized;
  }

  @override
  bool operator ==(Object other) =>
      other is ContentFilterRules &&
      version == other.version &&
      _sameKeywords(keywords, other.keywords);

  @override
  int get hashCode => Object.hash(version, Object.hashAll(keywords));

  @override
  String toString() =>
      'ContentFilterRules(version: $version, keywords: $keywords)';
}

bool _sameKeywords(List<String> left, List<String> right) {
  if (left.length != right.length) return false;
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}

/// Whether a paginated list should request the next source page by itself.
///
/// Only empty visible pages continue this way, and only while the source has
/// more pages and the per-operation bound has not been reached. The bound is
/// counted in source pages, so the raw page/cursor position stays the only
/// progression source.
bool shouldAutoContinueEmptyVisiblePage({
  required bool hasVisibleItems,
  required bool hasNextPage,
  required int consecutiveEmptyVisiblePages,
}) =>
    !hasVisibleItems &&
    hasNextPage &&
    consecutiveEmptyVisiblePages < kMaxConsecutiveEmptyPages;

/// Whether an empty visible list still has unseen source pages to offer.
///
/// Used by the UI to show an explicit continue-loading entry when automatic
/// continuation stopped at the bound or after a rule change.
bool shouldOfferContinueWhenEmpty({
  required bool hasVisibleItems,
  required bool hasNextPage,
}) => !hasVisibleItems && hasNextPage;
