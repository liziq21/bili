import 'package:data/data.dart';

/// YouTube 站内链接解析器。
///
/// 契约见 [SourceLinkResolver]：同步、纯函数、不发网络请求。
///
/// YouTube 没有 Live capability，`/live/<id>` 因此不解析成站内直播目标，
/// 也不猜测它能否按普通视频播放，保持外部打开。
final class const YoutubeLinkResolver() implements SourceLinkResolver {
  /// 提供 `watch` / `shorts` / `channel` / `playlist` 路径的 host。
  static const _hosts = {'www.youtube.com', 'youtube.com', 'm.youtube.com'};

  /// 短链 host，路径就是视频 ID。
  static const _shortHost = 'youtu.be';

  /// 视频 ID 固定 11 位。
  static final _videoIdPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');

  /// 频道 ID 以 `UC` 开头，共 24 位。
  static final _channelIdPattern = RegExp(r'^UC[A-Za-z0-9_-]{22}$');

  /// 播放列表 ID（`PL`、`UU`、`OL`、`RD` 等前缀）是同一字符集的长 ID。
  static final _playlistIdPattern = RegExp(r'^[A-Za-z0-9_-]{10,64}$');

  @override
  SourceLinkTarget? resolve(Uri uri) {
    if (!_isPlainHttp(uri)) return null;
    final segments = _segmentsOf(uri);

    if (uri.host == _shortHost) {
      if (segments.length != 1) return null;
      final id = segments.first;
      return _videoIdPattern.hasMatch(id) ? VideoLinkTarget(id) : null;
    }

    if (!_hosts.contains(uri.host)) return null;

    if (segments.length == 1) {
      return switch (segments.first) {
        'watch' => _video(uri.queryParameters['v']),
        'playlist' => _playlist(uri.queryParameters['list']),
        _ => null,
      };
    }

    if (segments.length != 2) return null;
    return switch (segments.first) {
      'shorts' => _video(segments[1]),
      'channel' => _channel(segments[1]),
      _ => null,
    };
  }

  SourceLinkTarget? _video(String? id) =>
      id != null && _videoIdPattern.hasMatch(id) ? VideoLinkTarget(id) : null;

  SourceLinkTarget? _channel(String id) =>
      _channelIdPattern.hasMatch(id) ? CreatorLinkTarget(id) : null;

  SourceLinkTarget? _playlist(String? id) =>
      id != null && _playlistIdPattern.hasMatch(id)
      ? PlaylistLinkTarget(id)
      : null;

  static bool _isPlainHttp(Uri uri) =>
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;

  /// [Uri.pathSegments] 会为结尾的 `/` 保留一个空段；去掉它才能让
  /// `.../video/BV.../` 与 `.../video/BV...` 等价。中间的空段不折叠，
  /// 因为 `/video//BV...` 不是合法路径。
  static List<String> _segmentsOf(Uri uri) {
    final segments = uri.pathSegments;
    if (segments.isNotEmpty && segments.last.isEmpty) {
      return segments.sublist(0, segments.length - 1);
    }
    return segments;
  }
}
