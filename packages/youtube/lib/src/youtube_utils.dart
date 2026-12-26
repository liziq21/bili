import 'package:data/data.dart';

final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');

/// Standardizes and secures YouTube media/asset URLs into valid HTTPS URLs.
///
/// Trims surrounding whitespace, matches the scheme case-insensitively, and
/// handles scheme-relative (`//`), unencrypted (`http://`), already secure
/// (`https://`), and empty/null values without producing corrupted scheme
/// prefixes (`https:https://`). Anything that is not an http(s) URL returns
/// null, so `ftp:`, `data:`, `javascript:`, and relative paths never reach an
/// image or player request.
String? normalizeYoutubeUrl(String? url) {
  final trimmed = url?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  if (trimmed.startsWith('//')) return 'https:$trimmed';
  final lower = trimmed.toLowerCase();
  if (lower.startsWith('https://')) return 'https://${trimmed.substring(8)}';
  if (lower.startsWith('http://')) return 'https://${trimmed.substring(7)}';
  return null;
}

/// Builds a sanitized YouTube video watch URL from a [videoId].
///
/// Strips ASCII control characters to prevent parameter or header injection.
/// Returns an empty string if [videoId] is null, empty, or consists only of control characters.
String buildYoutubeWatchUrl(String? videoId) {
  if (videoId == null || videoId.isEmpty) return '';
  final sanitized = videoId.replaceAll(_controlChars, '').trim();
  if (sanitized.isEmpty) return '';
  return 'https://www.youtube.com/watch?v=$sanitized';
}

/// Builds the public channel URL from a [channelId] (e.g. `UC...`).
///
/// Returns null when the id is missing or nothing survives sanitization, so a
/// caller can leave the profile link out instead of copying an empty channel.
String? buildYoutubeChannelUrl(String? channelId) {
  if (channelId == null) return null;
  final sanitized = channelId.replaceAll(_controlChars, '').trim();
  if (sanitized.isEmpty) return null;
  return 'https://www.youtube.com/channel/$sanitized';
}

final RegExp _videoIdPattern = RegExp(r'^[A-Za-z0-9_-]+$');

/// A comma followed by exactly three digits and no further digit, e.g. the
/// separators in `12,825,676`. Lookbehind keeps `1,2` out of this set.
final RegExp _digitGroupComma = RegExp(r'(?<=\d),(?=\d{3}(?!\d))');

/// Builds the public thumbnail URL for a [videoId].
///
/// The `i.ytimg.com/vi/<id>/hqdefault.jpg` shape is the one YouTube itself
/// returns in `player.videoDetails.thumbnail`, so it needs no extra request.
/// Returns null when the ID is empty or contains characters that do not belong
/// in a YouTube video ID, which keeps a malformed ID from becoming a URL path.
String? buildYoutubeThumbnailUrl(String? videoId) {
  if (videoId == null) return null;
  final sanitized = videoId.replaceAll(_controlChars, '').trim();
  if (sanitized.isEmpty || !_videoIdPattern.hasMatch(sanitized)) return null;
  return 'https://i.ytimg.com/vi/$sanitized/hqdefault.jpg';
}

/// Parses a YouTube display count such as `12,825,676`, `5.9万次观看`,
/// `1.2M views`, or `34K` into an integer.
///
/// Returns null when no number is present. The suffix set covers the compact
/// forms YouTube uses in Chinese (`万`, `亿`) and English (`K`, `M`, `B`).
/// Commas are read as digit-group separators when they split a run of three
/// digits, and as decimal separators otherwise, so a locale that renders
/// `1,2 Mio.` is not read as `12M`.
int? parseYoutubeCount(String? text) {
  if (text == null) return null;
  final normalized = text
      .toLowerCase()
      .replaceAll(_digitGroupComma, '')
      .replaceAll(',', '.')
      .replaceAll(RegExp(r'\s+'), '');
  if (normalized.isEmpty) return null;

  final match = RegExp(r'(\d+(?:\.\d+)?)(万|亿|k|m|b)?').firstMatch(normalized);
  if (match == null) return null;
  final value = double.tryParse(match.group(1)!);
  if (value == null) return null;

  final multiplier = switch (match.group(2)) {
    '万' => 1e4,
    '亿' => 1e8,
    'k' => 1e3,
    'm' => 1e6,
    'b' => 1e9,
    _ => 1.0,
  };
  return (value * multiplier).round();
}

/// Parses a YouTube `lengthText` such as `3:21` or `2:44:25` into seconds.
///
/// Returns null for an empty value, a shape other than two or three
/// colon-separated parts, or any part that is not a number, which the model
/// treats as "unknown duration" rather than a partial or zero duration.
int? parseYoutubeDuration(String? lengthText) {
  if (lengthText == null || lengthText.isEmpty) return null;
  final parts = lengthText.split(':');
  if (parts.length < 2 || parts.length > 3) return null;
  final seconds = [for (final part in parts) int.tryParse(part.trim())];
  if (seconds.any((value) => value == null)) return null;
  return seconds.length == 2
      ? seconds[0]! * 60 + seconds[1]!
      : seconds[0]! * 3600 + seconds[1]! * 60 + seconds[2]!;
}

/// A publication time parsed from a YouTube display string.
///
/// [date] is null when nothing parseable was found. [precision] distinguishes an
/// absolute ISO date from relative display text: a relative instant is an
/// estimate around "now", so subscription feeds must not treat it as proof that
/// the content is newer than a subscription.
typedef YoutubePublicationTime = ({
  DateTime? date,
  PublishedAtPrecision? precision,
});

/// Parses a publication time and declares how trustworthy the result is.
YoutubePublicationTime parseYoutubePublicationTime(String? text) {
  final trimmed = text?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return (date: null, precision: null);
  }
  final direct = DateTime.tryParse(trimmed);
  if (direct != null) {
    return (date: direct, precision: PublishedAtPrecision.exact);
  }
  final relative = parseYoutubeRelativeDate(trimmed);
  if (relative == null) return (date: null, precision: null);
  return (date: relative, precision: PublishedAtPrecision.relative);
}

/// Finds the publication time among free-form metadata rows.
///
/// Channel lockups and playlist items mix view counts, durations and date text
/// in one list, so every row is tried until one parses. Rows that only carry a
/// number (view counts, durations) intentionally parse to null.
YoutubePublicationTime parseYoutubePublicationTimeFromRows(
  Iterable<String> rows,
) {
  for (final row in rows) {
    final parsed = parseYoutubePublicationTime(row);
    if (parsed.date != null) return parsed;
  }
  return (date: null, precision: null);
}

/// Parses YouTube's relative timestamp text into an absolute [DateTime].
///
/// Handles the English (`3 months ago`) and Chinese (`3个月前`) forms plus the
/// ISO date some responses carry. Returns null when the text carries no
/// recognisable unit; callers treat that as "unknown" rather than guessing.
DateTime? parseYoutubeRelativeDate(String? text) {
  if (text == null) return null;
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;

  final direct = DateTime.tryParse(trimmed);
  if (direct != null) return direct;

  final lower = trimmed.toLowerCase();
  if (lower.contains('just now') || trimmed.contains('刚刚')) {
    return DateTime.now();
  }

  final match = RegExp(r'(\d+)').firstMatch(lower);
  if (match == null) return null;
  final amount = int.tryParse(match.group(1)!);
  if (amount == null) return null;

  final now = DateTime.now();
  if (lower.contains('second') || trimmed.contains('秒')) {
    return now.subtract(Duration(seconds: amount));
  }
  if (lower.contains('minute') || trimmed.contains('分钟')) {
    return now.subtract(Duration(minutes: amount));
  }
  if (lower.contains('hour') || trimmed.contains('小时')) {
    return now.subtract(Duration(hours: amount));
  }
  if (lower.contains('day') || trimmed.contains('天')) {
    return now.subtract(Duration(days: amount));
  }
  if (lower.contains('week') ||
      trimmed.contains('周') ||
      trimmed.contains('星期')) {
    return now.subtract(Duration(days: amount * 7));
  }
  if (lower.contains('month') ||
      trimmed.contains('个月') ||
      trimmed.contains('月')) {
    return now.subtract(Duration(days: amount * 30));
  }
  if (lower.contains('year') || trimmed.contains('年')) {
    return now.subtract(Duration(days: amount * 365));
  }
  return null;
}
