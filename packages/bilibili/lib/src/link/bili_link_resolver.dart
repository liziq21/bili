import 'package:data/data.dart';

/// Bilibili 站内链接解析器。
///
/// 契约见 [SourceLinkResolver]：同步、纯函数、不发网络请求。短链 `b23.tv`
/// 需要跟随 HTTP 重定向才知道目标，因此不在这里解析，保持外部打开。
///
/// host 用精确集合匹配，不做后缀匹配：`notbilibili.com` 与
/// `bilibili.com.evil.example` 都不在其中。
final class const BiliLinkResolver() implements SourceLinkResolver {
  /// 提供 `/video/<bvid>` 的 host。
  static const _videoHosts = {
    'www.bilibili.com',
    'm.bilibili.com',
    'bilibili.com',
  };

  static const _spaceHost = 'space.bilibili.com';

  static const _liveHost = 'live.bilibili.com';

  /// BV 号固定为 `BV` 加 10 位字母数字。
  static final _bvidPattern = RegExp(r'^BV[0-9A-Za-z]{10}$');

  /// 用户 mid、直播间号与合集号都是正整数，不接受前导零。
  static final _positiveIntPattern = RegExp(r'^[1-9][0-9]*$');

  @override
  SourceLinkTarget? resolve(Uri uri) {
    if (!_isPlainHttp(uri)) return null;
    final segments = _segmentsOf(uri);

    if (_videoHosts.contains(uri.host)) return _video(segments);
    if (uri.host == _spaceHost) return _space(segments);
    if (uri.host == _liveHost) return _live(segments);
    return null;
  }

  SourceLinkTarget? _video(List<String> segments) {
    if (segments.length != 2 || segments.first != 'video') return null;
    final bvid = segments[1];
    return _bvidPattern.hasMatch(bvid) ? VideoLinkTarget(bvid) : null;
  }

  /// `space.bilibili.com/<mid>` 是创作者主页；
  /// `space.bilibili.com/<mid>/lists/<seasonId>` 是合集，其站内 ID 与
  /// `NetworkBiliPlaylistRef.format` 一致（`<mid>:<seasonId>`）。
  SourceLinkTarget? _space(List<String> segments) {
    if (segments.isEmpty) return null;
    final mid = segments.first;
    if (!_positiveIntPattern.hasMatch(mid)) return null;

    if (segments.length == 1) return CreatorLinkTarget(mid);
    if (segments.length != 3 || segments[1] != 'lists') return null;

    final seasonId = segments[2];
    if (!_positiveIntPattern.hasMatch(seasonId)) return null;
    return PlaylistLinkTarget('$mid:$seasonId');
  }

  SourceLinkTarget? _live(List<String> segments) {
    if (segments.length != 1) return null;
    final roomId = segments.first;
    return _positiveIntPattern.hasMatch(roomId)
        ? LiveRoomLinkTarget(roomId)
        : null;
  }

  /// 只接受 http(s) 且不带 user-info：`https://user:pass@host/...` 里的 host
  /// 与浏览器实际访问的目标容易混淆，不进入站内导航。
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
