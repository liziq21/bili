import '../exception/ypi_exception.dart';
import 'network_youtube_search.dart';

final class NetworkYouTubeVideoOwner {
  const NetworkYouTubeVideoOwner({
    required this.channelId,
    this.title,
    this.avatar,
    this.subscriberCountText,
  });

  factory NetworkYouTubeVideoOwner.fromJson(Map<String, dynamic> json) {
    final videoOwner = _map(json['videoOwnerRenderer']);
    if (videoOwner == null) {
      throw const FormatException('json has no videoOwnerRenderer');
    }

    final navigationEndpoint = _map(videoOwner['navigationEndpoint']);
    final browseEndpoint = _map(navigationEndpoint?['browseEndpoint']);
    final channelId = _string(browseEndpoint?['browseId']);
    if (channelId == null || channelId.isEmpty) {
      throw const FormatException('videoOwnerRenderer missing channelId');
    }

    final titleObj = _map(videoOwner['title']);
    final titleRuns = _list(titleObj?['runs']);
    final title = titleRuns.isNotEmpty
        ? _string(_map(titleRuns.first)?['text'])
        : null;

    final avatar = NetworkYouTubeThumbnail.fromJson(videoOwner['thumbnail']);
    final subCount = NetworkYouTubeText.fromJson(
      videoOwner['subscriberCountText'],
    );

    return NetworkYouTubeVideoOwner(
      channelId: channelId,
      title: title,
      avatar: avatar,
      subscriberCountText: subCount.value,
    );
  }

  final String channelId;
  final String? title;
  final NetworkYouTubeThumbnail? avatar;
  final String? subscriberCountText;
}

final class NetworkYouTubeWatchNextResponse {
  const NetworkYouTubeWatchNextResponse({
    required this.videoId,
    this.responseContext,
    this.title,
    this.viewCountText,
    this.publishedTimeText,
    this.owner,
    this.description,
    this.commentsContinuationToken,
  });

  factory NetworkYouTubeWatchNextResponse.fromJson(
    Map<String, dynamic> json, {
    String? requestedVideoId,
  }) {
    _throwInnerTubeError(json);
    _throwAlertError(json);

    // 首屏是 twoColumnWatchNextResults.results.results.contents；续页走
    // onResponseReceivedActions[].appendContinuationItemsAction.continuationItems，
    // 结构完全不同。只读首屏那条路径，续页响应会被当成「没有内容」——而续页
    // 请求本身不带 videoId，videoId 只能靠调用方兜底，于是内容为空却解析成功。
    final contentsMap = _map(json['contents']);
    final twoCol = _map(contentsMap?['twoColumnWatchNextResults']);
    final results = _map(twoCol?['results']);
    final innerResults = _map(results?['results']);
    final primaryContents = _list(innerResults?['contents']);
    final contentsList = primaryContents.isNotEmpty
        ? primaryContents
        : _continuationItems(json);

    // Resolve the video id before reading the description: the description
    // filter below needs it to tell this video's own links from link-preview
    // cards for other videos.
    final currentVideoEndpoint = _map(json['currentVideoEndpoint']);
    final watchEndpoint = _map(currentVideoEndpoint?['watchEndpoint']);
    final endpointVideoId = _string(watchEndpoint?['videoId']);
    final videoId = endpointVideoId ?? requestedVideoId;

    String? title;
    String? viewCountText;
    String? publishedTimeText;
    NetworkYouTubeVideoOwner? owner;
    String? description;
    String? commentsContinuationToken;

    for (final rawItem in contentsList.map(_map).nonNulls) {
      final primary = _map(rawItem['videoPrimaryInfoRenderer']);
      if (primary != null) {
        final titleText = NetworkYouTubeText.fromJson(primary['title']);
        title ??= titleText.value;

        final viewCountObj = _map(primary['viewCount']);
        final videoViewCount = _map(viewCountObj?['videoViewCountRenderer']);
        final simpleViewCount = NetworkYouTubeText.fromJson(
          videoViewCount?['viewCount'],
        );
        viewCountText ??= simpleViewCount.value;

        final relativeDate = NetworkYouTubeText.fromJson(
          primary['relativeDateText'],
        );
        publishedTimeText ??= relativeDate.value;
      }

      final secondary = _map(rawItem['videoSecondaryInfoRenderer']);
      if (secondary != null) {
        final ownerMap = _map(secondary['owner']);
        if (ownerMap != null) {
          try {
            owner ??= NetworkYouTubeVideoOwner.fromJson(ownerMap);
          } on FormatException {
            // Ignore unparseable owner
          }
        }

        // 简介有两个位置，且都不走 NetworkYouTubeText 的两种形态：
        // `description` 是 runs/simpleText，而 `attributedDescription` 是
        // `{commandRuns, content, styleRuns}`——文本在 `content` 键上，既不是
        // simpleText 也不是 runs。只喂给 NetworkYouTubeText 会解析出 null，
        // 于是 `from_json_test.dart` 对真实 fixture 断言 description 非空直接
        // 失败（这条断言最初就是这么红的）。
        final attributed = _map(secondary['attributedDescription']);
        final attributedContent = _string(attributed?['content']);
        // When an attributed body exists, its filtered result is authoritative
        // even if filtering removed everything: falling back to the plain
        // `description` could reintroduce the same preview-card text, and a
        // plain `description` carries no link runs to filter it against.
        final descText = attributedContent != null
            ? _descriptionBody(attributed, videoId)
            : NetworkYouTubeText.fromJson(secondary['description']).value ??
                  NetworkYouTubeText.fromJson(attributed).value;
        description ??= descText;
      }

      final itemSection = _map(rawItem['itemSectionRenderer']);
      if (itemSection != null) {
        final targetId =
            _string(itemSection['targetId']) ??
            _string(itemSection['sectionId']);
        // 只取评论区段落的令牌。`|| commentsContinuationToken == null` 会让排在
        // 评论区段之前、同样带 continuationItemRenderer 的区段抢先写入自己的
        // 令牌，而 `??=` 又使真正的评论区令牌无法覆盖它。
        if (targetId == 'comments-section') {
          for (final rawContent in _list(
            itemSection['contents'],
          ).map(_map).nonNulls) {
            final contItem = _map(rawContent['continuationItemRenderer']);
            if (contItem != null) {
              final endpoint = _map(contItem['continuationEndpoint']);
              final command = _map(endpoint?['continuationCommand']);
              final token = _string(command?['token']);
              if (token != null) {
                commentsContinuationToken = token;
                break;
              }
            }
          }
        }
      }
    }

    if (videoId == null || videoId.isEmpty) {
      throw const FormatException('WatchNext response is missing videoId');
    }
    // videoId 可以由调用方兜底，但内容字段不行。HTTP 200 + 非空 results 的
    // 无效响应（失效/受限视频）会让上面两个 renderer 循环全程空转，只靠
    // videoId 检查就放行，调用方拿到的是标题/作者/简介全 null 的「成功」
    // 响应，而不是一个错误。至少要有标题才说明确实解析到了主信息。
    if (title == null || title.isEmpty) {
      throw const FormatException(
        'WatchNext response has no videoPrimaryInfoRenderer title',
      );
    }

    return NetworkYouTubeWatchNextResponse(
      videoId: videoId,
      responseContext: _map(json['responseContext']) == null
          ? null
          : NetworkYouTubeResponseContext.fromJson(
              _map(json['responseContext'])!,
            ),
      title: title,
      viewCountText: viewCountText,
      publishedTimeText: publishedTimeText,
      owner: owner,
      description: description,
      commentsContinuationToken: commentsContinuationToken,
    );
  }

  final String videoId;
  final NetworkYouTubeResponseContext? responseContext;
  final String? title;
  final String? viewCountText;
  final String? publishedTimeText;
  final NetworkYouTubeVideoOwner? owner;
  final String? description;

  /// 评论区段落的 continuation token，抓取评论续页时使用。
  final String? commentsContinuationToken;
}

/// Pulls `continuationItems` out of a paginated `next` response.
///
/// YouTube 续页把追加条目放在 `onResponseReceivedActions[]` 里，每项形如
/// `{"appendContinuationItemsAction": {"continuationItems": [...]}}`；reload
/// 条目走 `reloadContinuationItemsCommand`，同样带 `continuationItems`。
List<dynamic> _continuationItems(Map<String, dynamic> json) {
  for (final rawAction in _list(
    json['onResponseReceivedActions'],
  ).map(_map).nonNulls) {
    for (final key in const [
      'appendContinuationItemsAction',
      'reloadContinuationItemsCommand',
    ]) {
      final items = _list(_map(rawAction[key])?['continuationItems']);
      if (items.isNotEmpty) return items;
    }
  }
  return const [];
}

/// Reads description text out of an `attributedDescription`, dropping the
/// link-preview cards YouTube injects for *other* videos.
///
/// The rendered body mixes the video's own text with preview cards for linked
/// videos. Reading `content` verbatim puts another video's title and snippet
/// into the description — the `jNQXAC9IVRw` ("Me at the zoo") page renders
/// microplastics videos' titles above its own chapters this way.
///
/// A preview card is a `commandRun` whose `watchEndpoint.videoId` is not this
/// video *and* whose range is highlighted (`highlightTextDecorator`). The
/// highlight is what separates an injected card from an ordinary authored
/// link, which carries no highlight and must survive.
///
/// A highlighted preview that starts its own line is a standalone card: its
/// line and the title line starting the same paragraph are dropped whole. A
/// preview appended to a line that already has text is an inline preview:
/// only the preview span is removed so the surrounding prose survives.
String? _descriptionBody(Map<String, dynamic>? attributed, String? videoId) {
  final content = _string(attributed?['content']);
  if (content == null) return null;
  if (videoId == null || videoId.isEmpty) return content;

  final highlighted = <({int start, int end})>[];
  for (final raw in _list(attributed?['decorationRuns']).map(_map).nonNulls) {
    final decorator = _map(
      _map(raw['textDecorator'])?['highlightTextDecorator'],
    );
    final start = decorator?['startIndex'];
    final length = decorator?['length'];
    if (start is! int || length is! int || length <= 0) continue;
    highlighted.add((start: start, end: start + length));
  }

  final foreign = <({int start, int end})>[];
  for (final raw in _list(attributed?['commandRuns']).map(_map).nonNulls) {
    final start = raw['startIndex'];
    final length = raw['length'];
    if (start is! int || length is! int || length <= 0) continue;
    final command = _map(_map(raw['onTap'])?['innertubeCommand']);
    final target = _string(_map(command?['watchEndpoint'])?['videoId']);
    if (target == null || target == videoId) continue;
    final end = start + length;
    if (!highlighted.any((run) => run.start < end && run.end > start)) {
      continue;
    }
    foreign.add((start: start, end: end));
  }
  if (foreign.isEmpty) return content;

  final lines = content.split('\n');
  final lineStarts = <int>[];
  var offset = 0;
  for (final line in lines) {
    lineStarts.add(offset);
    offset += line.length + 1;
  }

  final dropped = <int>{};
  for (var i = 0; i < lines.length; i++) {
    final lineStart = lineStarts[i];
    final lineEnd = lineStart + lines[i].length;
    final onLine = foreign
        .where((run) => run.start < lineEnd && run.end > lineStart)
        .toList();
    if (onLine.isEmpty) continue;

    final firstText =
        lineStart + (lines[i].length - lines[i].trimLeft().length);
    if (onLine.any((run) => run.start <= firstText)) {
      dropped.add(i);
      // The card title is the line starting the same paragraph. Only drop it
      // when it really is that line: prose that merely precedes the preview
      // (a line that is not the paragraph's first) must survive.
      final title = i - 1;
      if (title >= 0 && (title == 0 || lines[title - 1].trim().isEmpty)) {
        dropped.add(title);
      }
      continue;
    }
    var text = lines[i];
    for (final run in onLine.toList().reversed) {
      final from = (run.start - lineStart).clamp(0, text.length);
      final to = (run.end - lineStart).clamp(0, text.length);
      text = text.replaceRange(from, to, '');
    }
    lines[i] = text.trimRight();
  }

  final kept = <String>[
    for (var i = 0; i < lines.length; i++)
      if (!dropped.contains(i)) lines[i],
  ];
  final result = kept.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  return result.isEmpty ? null : result;
}

/// Turns an `alerts[]` ERROR block into a typed business error.
///
/// YouTube answers a removed or restricted video with HTTP 200, no top-level
/// `error`, and `alerts[].alertRenderer` of type `ERROR`. Without this the
/// response fails later with a `FormatException` about the missing title, and
/// the caller cannot tell an InnerTube refusal from a malformed response.
/// Same classification `network_youtube_browse.dart` applies to a missing
/// channel.
void _throwAlertError(Map<String, dynamic> json) {
  for (final rawAlert in _list(json['alerts']).map(_map).nonNulls) {
    final alert = _map(rawAlert['alertRenderer']);
    if (alert == null) continue;
    final type = _string(alert['type']);
    if (type == null || type == 'OK') continue;
    throw YpiInnerTubeException(
      code: null,
      continuation: null,
      // alert 的文本有两种形态：simpleText 与 runs。NetworkYouTubeText 两种都
      // 认，手工只读 simpleText 会在 runs 形态下退化成 'InnerTube alert: ERROR'，
      // 把具体原因丢掉。
      reason:
          NetworkYouTubeText.fromJson(alert['text']).value ??
          _string(alert['text']) ??
          'InnerTube alert: $type',
    );
  }
}

void _throwInnerTubeError(Map<String, dynamic> json) {
  final error = _map(json['error']);
  if (error == null) return;
  throw YpiInnerTubeException(
    code: error['code'] is int ? error['code'] as int : null,
    continuation: _string(error['continuation']),
    reason: _string(error['message']) ?? _string(error['status']),
  );
}

Map<String, dynamic>? _map(Object? value) {
  if (value is! Map) {
    return null;
  }
  return value.map((key, value) => MapEntry(key.toString(), value));
}

List<dynamic> _list(Object? value) => value is List ? value : const [];

String? _string(Object? value) =>
    value is String && value.isNotEmpty ? value : null;
