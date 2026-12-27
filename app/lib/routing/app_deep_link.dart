import 'routes.dart';

/// The custom-scheme hosts this app registers and implements.
///
/// The platform declarations must list exactly these hosts: the Android
/// manifest `bilibili` intent-filter and the iOS `CFBundleURLSchemes` entry.
/// `tool/test_platform_link_contracts.py` keeps the two sides in sync.
const supportedDeepLinkHosts = <String>{'video', 'space', 'live'};

/// Translates a platform deep link into a go_router location.
///
/// Only the app's own `bilibili` scheme is handled; every other URI returns
/// `null` so the caller keeps treating it as a normal route. A `bilibili`
/// link always has a destination: an unknown host or an invalid id goes to
/// the home branch. The raw link is never forwarded to the router, so query
/// parameters the app does not define cannot enter route state.
String? deepLinkLocation(Uri uri) {
  if (uri.scheme != 'bilibili') return null;
  if (uri.userInfo.isNotEmpty) return Routes.home;

  final segments = _segmentsOf(uri);
  final location = switch (uri.host) {
    'video' => _videoLocation(uri, segments),
    'space' => _idLocation(Routes.space, segments),
    'live' => _idLocation(Routes.live, segments),
    _ => null,
  };
  return location ?? Routes.home;
}

/// `bilibili://video/<bvid>` with the optional `?p=<n>` part number.
///
/// Validation mirrors `BiliLinkResolver` so a deep link and the equivalent
/// web URL accept the same identifiers.
String? _videoLocation(Uri uri, List<String> segments) {
  if (segments.length != 1) return null;
  final bvid = segments.single;
  if (!_bvidPattern.hasMatch(bvid)) return null;

  final query = <String, String>{'source': _bilibiliSourceId};
  final pageValues = uri.queryParametersAll[_pageQueryKey];
  if (pageValues != null) {
    if (pageValues.length != 1) return null;
    // Reject a part number the router cannot hold as an `int`: `int.tryParse`
    // would drop it and silently open the first part instead.
    final page = _positiveInt(pageValues.single);
    if (page == null) return null;
    query['page-index'] = '$page';
  }
  return Uri(path: Routes.videoWithId(bvid), queryParameters: query).toString();
}

/// `bilibili://space/<mid>` and `bilibili://live/<roomId>`.
String? _idLocation(String base, List<String> segments) {
  if (segments.length != 1) return null;
  final id = segments.single;
  if (_positiveInt(id) == null) return null;
  return Uri(
    path: '$base/$id',
    queryParameters: {'source': _bilibiliSourceId},
  ).toString();
}

/// BV id: `BV` plus 10 alphanumerics.
final _bvidPattern = RegExp(r'^BV[0-9A-Za-z]{10}$');

/// Positive integer, no leading zero.
final _positiveIntPattern = RegExp(r'^[1-9][0-9]*$');

/// Parses a positive id, or returns `null` when the text is not one or does not
/// fit in an `int`.
int? _positiveInt(String value) =>
    _positiveIntPattern.hasMatch(value) ? int.tryParse(value) : null;

const _pageQueryKey = 'p';

const _bilibiliSourceId = 'bilibili';

/// Drop the empty segment `Uri.pathSegments` keeps for a trailing slash.
List<String> _segmentsOf(Uri uri) {
  final segments = uri.pathSegments;
  if (segments.isNotEmpty && segments.last.isEmpty) {
    return segments.sublist(0, segments.length - 1);
  }
  return segments;
}
