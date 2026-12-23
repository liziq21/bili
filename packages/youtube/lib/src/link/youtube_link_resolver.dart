import 'package:data/data.dart';

/// YouTube 站内链接解析器。
///
/// 契约见 [SourceLinkResolver]：同步、纯函数、不发网络请求。
///
/// 视频链接的 `t` / `start` 起播位置翻译成 [VideoLinkTarget.startAtSeconds]；
/// `t` 优先。其余查询参数（`list`、`index`、`si` 等）不改变打开的目标。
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

  /// 起播位置参数：`t` 是官方链接的写法，`start` 是嵌入/分享链接的写法。
  /// `t` 优先。
  static const _timeQueryKey = 't';
  static const _startQueryKey = 'start';

  /// 纯秒数，与 `1h2m3s` / `2m30s` 这类时长表达式。
  static final _plainSecondsPattern = RegExp(r'^[0-9]{1,9}$');
  static final _clockPattern = RegExp(
    r'^(?:([0-9]{1,9})h)?(?:([0-9]{1,9})m)?(?:([0-9]{1,9})s)?$',
  );

  /// 起播秒数的上界（约 68 年）：再大的值已无「起播位置」可言，按溢出拒绝，
  /// 不截断成某个看似合理的秒数。
  static const _maxStartSeconds = 1 << 31;

  @override
  SourceLinkTarget? resolve(Uri uri) {
    if (!_isPlainHttp(uri)) return null;
    final segments = _segmentsOf(uri);

    if (uri.host == _shortHost) {
      if (segments.length != 1) return null;
      return _video(uri, segments.first);
    }

    if (!_hosts.contains(uri.host)) return null;

    if (segments.length == 1) {
      return switch (segments.first) {
        'watch' => _video(uri, uri.queryParameters['v']),
        'playlist' => _playlist(uri.queryParameters['list']),
        _ => null,
      };
    }

    if (segments.length != 2) return null;
    return switch (segments.first) {
      'shorts' => _video(uri, segments[1]),
      'channel' => _channel(segments[1]),
      _ => null,
    };
  }

  /// 视频目标，附带链接声明的起播位置。
  ///
  /// 起播参数存在却无法解释成非负秒数时返回 null：静默从 0 秒开始会丢掉
  /// 用户明确指定的位置，与解析器「不支持就交给浏览器」的契约相反。
  SourceLinkTarget? _video(Uri uri, String? id) {
    if (id == null || !_videoIdPattern.hasMatch(id)) return null;
    final start = _startAtOf(uri);
    if (!start.ok) return null;
    final startAtSeconds = start.startAtSeconds;
    return startAtSeconds == null
        ? VideoLinkTarget(id)
        : VideoLinkTarget(id, startAtSeconds: startAtSeconds);
  }

  /// 从查询参数读出起播位置（秒）。
  ///
  /// `t` 优先于 `start`；两者都缺失时 [startAtSeconds] 为 null（链接没有
  /// 指定位置）。[ok] 为 false 表示链接带了受支持的起播参数却无法解释，
  /// 调用方必须拒绝整个链接，而不是当作「没有位置」。
  ///
  /// 每个出现的受支持参数都要能解释：`?t=90&start=abc` 里那半个 `start` 不是
  /// 「无关参数」，整条链接带着无法解释的定位意图，交浏览器更安全。
  static ({int? startAtSeconds, bool ok}) _startAtOf(Uri uri) {
    int? startAtSeconds;
    for (final key in const [_timeQueryKey, _startQueryKey]) {
      final values = uri.queryParametersAll[key];
      if (values == null) continue;
      // 重复参数没有唯一解释，不按出现顺序猜一个。
      if (values.length != 1) return (startAtSeconds: null, ok: false);
      final seconds = _secondsOf(values.single);
      if (seconds == null) return (startAtSeconds: null, ok: false);
      startAtSeconds ??= seconds;
    }
    return (startAtSeconds: startAtSeconds, ok: true);
  }

  /// 纯秒数（`90`）或时长表达式（`1h2m3s`、`2m30s`）→ 非负整数秒。
  static int? _secondsOf(String raw) {
    final value = raw.trim();
    if (_plainSecondsPattern.hasMatch(value)) return int.tryParse(value);
    final match = _clockPattern.firstMatch(value);
    if (match == null) return null;
    final hours = _componentOf(match.group(1));
    final minutes = _componentOf(match.group(2));
    final seconds = _componentOf(match.group(3));
    final parts = [hours, minutes, seconds];
    // 三个分量都缺时表达式是空串，不构成时长。
    if (parts.every((part) => part == null)) return null;
    final h = hours ?? 0;
    final m = minutes ?? 0;
    final s = seconds ?? 0;
    // 分量已限制在 9 位数字内，这里的和不会在原地溢出，只需再判一次总量。
    final total = h * 3600 + m * 60 + s;
    return total > _maxStartSeconds ? null : total;
  }

  static int? _componentOf(String? value) =>
      value == null ? null : int.tryParse(value);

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
