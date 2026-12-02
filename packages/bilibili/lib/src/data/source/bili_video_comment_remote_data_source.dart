import 'dart:async';
import 'dart:math' as math;

import 'package:bpi/bpi.dart';
import 'package:data/data.dart';
import 'package:model/model.dart';

import '../../bili_utils.dart';
import 'bili_remote_data_source.dart';
import 'bili_result.dart';

final class BiliVideoCommentRemoteDataSource({
  required final NetworkVideoDataSource network,
}) extends VideoCommentRemoteDataSource
    with BiliRemoteDataSource
    implements VideoCommentRepliesRemoteDataSource {
  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) {
    final sanitizedVideoId = videoId.replaceAll(_controlChars, '').trim();
    if (sanitizedVideoId.isEmpty) {
      return Future.value(Result.error(Exception('Video ID cannot be empty')));
    }

    // toBiliResult() 把风控拒绝（-352 / HTTP 412 家族）适配成中立契约
    // RateLimitedFailure，界面据此显示冷静期而不是立刻重打同一个被拒请求。
    return Future.sync(() async {
      final oid = await _resolveObjectId(sanitizedVideoId);

      final replyData = await network.getReplyList(
        oid: oid,
        type: 1,
        page: page,
      );

      final replies = (replyData.replies ?? []).map(_mapReplyItem).toList();

      final totalCount = replyData.cursor?.allCount ?? replies.length;
      final totalPages = totalCount > 0 ? (totalCount / pageSize).ceil() : 1;

      return Page<VideoComment>(
        number: page,
        totalPages: totalPages > 0 ? totalPages : 1,
        data: replies,
      );
    }).toBiliResult();
  }

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) {
    final sanitizedVideoId = videoId.replaceAll(_controlChars, '').trim();
    if (sanitizedVideoId.isEmpty) {
      return Future.value(Result.error(Exception('Video ID cannot be empty')));
    }

    final sanitizedRootId = rootCommentId.replaceAll(_controlChars, '').trim();
    final root = int.tryParse(sanitizedRootId);
    if (root == null || root <= 0) {
      return Future.value(
        Result.error(Exception('Root comment ID must be numeric')),
      );
    }

    return Future.sync(() async {
      final replyData = await network.getReplyReplyList(
        oid: await _resolveObjectId(sanitizedVideoId),
        root: root,
        type: 1,
        page: page,
      );
      final replies = (replyData.replies ?? []).map(_mapReplyItem).toList();
      final responsePageSize = replyData.page?.size ?? pageSize;
      final safePageSize = responsePageSize > 0 ? responsePageSize : 20;
      final totalCount = replyData.page?.count ?? replies.length;
      final totalPages = totalCount > 0
          ? (totalCount / safePageSize).ceil()
          : 1;

      return Page<VideoComment>(
        number: page,
        totalPages: totalPages > 0 ? totalPages : 1,
        data: replies,
      );
    }).toBiliResult();
  }

  Future<int> _resolveObjectId(String videoId) async {
    final numericAid = int.tryParse(videoId);
    if (numericAid != null) return numericAid;

    final detail = await network.getVideoDetail(bvid: videoId);
    return detail.aid;
  }

  static VideoComment _mapReplyItem(NetworkReplyItem item) {
    final replies = (item.replies ?? []).map(_mapReplyItem).toList();
    final replyCount = math.max(
      replies.length,
      math.max(item.count ?? 0, item.rcount ?? 0),
    );

    return VideoComment(
      id: item.rpid.toString(),
      authorName: item.member?.uname ?? '',
      authorAvatar: normalizeBiliUrl(item.member?.avatar),
      content: item.content?.message ?? '',
      likeCount: item.like ?? 0,
      isLiked: item.action == 1,
      createdAt: item.ctime != null
          ? DateTime.fromMillisecondsSinceEpoch(item.ctime! * 1000)
          : null,
      replies: replies,
      replyCount: replyCount,
      emotes: _mapEmotes(item.content?.emote),
    );
  }

  /// `content.emote` maps the bracketed token to its image metadata, e.g.
  /// `{"[笑]": {"text": "[笑]", "url": "//i0.hdslb.com/..."}}`. The token is
  /// taken from `text` so the rendered key matches the message exactly, and
  /// the URL goes through [normalizeBiliUrl] because the CDN fields are
  /// protocol-relative.
  ///
  /// Only platform CDN hosts are accepted: the URL ends up in an image
  /// request, so an arbitrary host in the payload would make every viewer
  /// contact it.
  static List<VideoCommentEmote> _mapEmotes(Map<String, dynamic>? raw) {
    if (raw == null || raw.isEmpty) return const [];

    final emotes = <VideoCommentEmote>[];
    for (final entry in raw.entries) {
      final data = entry.value;
      if (data is! Map) continue;
      final rawUrl = data['url'];
      final url = normalizeBiliUrl(rawUrl is String ? rawUrl : null);
      if (url == null || !_isTrustedEmoteUrl(url)) continue;
      final rawText = data['text'];
      final token = rawText is String && rawText.trim().isNotEmpty
          ? rawText.trim()
          : entry.key.trim();
      if (token.isEmpty) continue;
      emotes.add(VideoCommentEmote(token: token, url: url));
    }
    return emotes;
  }

  static const _trustedEmoteHosts = ['hdslb.com', 'bilibili.com'];

  static bool _isTrustedEmoteUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    return _trustedEmoteHosts.any(
      (allowed) => host == allowed || host.endsWith('.$allowed'),
    );
  }
}
