import 'package:data/data.dart';

import 'uri_extensions.dart';

/// Non-printable ASCII control characters.
final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');

/// ASCII 控制字符，加上会把 BV id 从路径段里「放出去」的 URI 分隔符：
/// `?` 起查询串、`#` 起片段、`/` 与 `\` 能把剩余部分挪到别的路径段或主机。
final RegExp _unsafeBvidChars = RegExp(r'[\x00-\x1F\x7F?#/\\]');

/// Standardizes and secures Bilibili media/asset URLs into valid HTTPS URLs.
///
/// Trims surrounding whitespace, matches the scheme case-insensitively, and
/// handles scheme-relative (`//`), unencrypted (`http://`), already secure
/// (`https://`), and empty/null values without producing corrupted scheme
/// prefixes (`https:https://`). Anything that is not an http(s) URL returns
/// null, so `ftp:`, `data:`, `javascript:`, and relative paths never reach an
/// image or player request.
String? normalizeBiliUrl(String? url) {
  final trimmed = url?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  if (trimmed.startsWith('//')) return 'https:$trimmed';
  final lower = trimmed.toLowerCase();
  if (lower.startsWith('https://')) return 'https://${trimmed.substring(8)}';
  if (lower.startsWith('http://')) return 'https://${trimmed.substring(7)}';
  return null;
}

/// Converts a Bilibili second-precision upload timestamp into a [DateTime].
///
/// The API uses `null` for "unknown", but search and user-video endpoints also
/// return `0` (or negative values) for items without a publish time. Treating
/// `0` as an epoch would render 1970-01-01 as "56 years ago" on the card, so
/// every non-positive value maps to `null`.
DateTime? uploadDateFromEpochSeconds(int? seconds) =>
    seconds == null || seconds <= 0
    ? null
    : DateTime.fromMillisecondsSinceEpoch(seconds * 1000);

/// Bilibili 的秒级时间戳是绝对时间：有值即 `exact`。
///
/// 时间缺失（`0`/负值/字段为空）时不声明精度，避免把「不知道」说成可信。
PublishedAtPrecision? biliUploadPrecision(DateTime? date) =>
    date == null ? null : PublishedAtPrecision.exact;

/// Constructs a secure Bilibili video watch URL from a BV id.
///
/// Strips non-printable ASCII control characters and the URI delimiters
/// (`?`, `#`, `/`, `\\`) and trims whitespace, so the id stays one path segment
/// of `www.bilibili.com` whatever the upstream feed put in it.
/// A well-formed BV id contains none of these, so valid ids are unaffected.
String buildBiliWatchUrl(String bvid) {
  final sanitizedBvid = bvid.replaceAll(_unsafeBvidChars, '').trim();
  return 'https://www.bilibili.com/video/$sanitizedBvid';
}

/// Constructs the public creator space URL from a numeric [mid].
///
/// Strips non-printable ASCII control characters and whitespace so the id stays
/// one path segment of `space.bilibili.com`.
String buildBiliSpaceUrl(String mid) {
  final sanitized = mid.replaceAll(_controlChars, '').trim();
  return 'https://space.bilibili.com/$sanitized';
}

class BiliUtils() {
  /// 从 URI 中提取并构建路由路径
  ///
  /// 支持的 URI 格式：
  /// - HTTP/HTTPS: https://live.bilibili.com/xxx, https://search.bilibili.com/xxx
  /// - Bilibili Scheme: bilibili://live/xxx, bilibili://search/xxx
  ///
  /// 返回 null 如果 URI 格式不支持或无效
  static String? getRoutePath(Uri uri) {
    if (uri.host.isEmpty) return null;

    final path = _extractPath(uri);

    if (path == null) return null;

    return _buildRouteUri(path, uri);
  }

  static String? _extractPath(Uri uri) {
    if (uri.isHTTPScheme) {
      return _extractHttpPath(uri);
    } else if (uri.isBilibiiScheme) {
      return _extractBilibiliSchemePath(uri);
    }

    return null;
  }

  static String? _extractHttpPath(Uri uri) {
    final secondLevelDomain = uri.secondLevelDomain;
    if (secondLevelDomain != null && _isSupportedDomain(secondLevelDomain)) {
      return '/$secondLevelDomain${uri.path}';
    }
    return null;
  }

  static String? _extractBilibiliSchemePath(Uri uri) {
    final uriString = uri.toString();
    if (uriString.startsWith('bilibili:///')) {
      return null;
    }
    return '/${uri.host}${uri.path}';
  }

  static bool _isSupportedDomain(String domain) {
    return /*domain == Routes.liveRelative ||
           domain == Routes.searchRelative ||
           domain == Routes.spaceRelative*/ false;
  }

  static String _buildRouteUri(String path, Uri uri) {
    final sanitizedPath = path.replaceAll(_controlChars, '');
    final sanitizedQueryParams = uri.queryParametersAll.isEmpty
        ? null
        : uri.queryParametersAll.map(
            (key, values) => MapEntry(
              key.replaceAll(_controlChars, ''),
              values.map((v) => v.replaceAll(_controlChars, '')).toList(),
            ),
          );
    final sanitizedFragment = uri.fragment.isEmpty
        ? null
        : uri.fragment.replaceAll(_controlChars, '');

    return Uri(
      path: sanitizedPath,
      queryParameters: sanitizedQueryParams,
      fragment: sanitizedFragment,
    ).toString();
  }
}
