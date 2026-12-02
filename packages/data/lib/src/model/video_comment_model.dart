import 'package:meta/meta.dart';

/// A platform emote that replaces its `[token]` inside comment text.
@immutable
final class const VideoCommentEmote({
  required final String token,
  required final String url,
});

@immutable
final class const VideoComment({
  required final String id,
  required final String authorName,
  final String? authorAvatar,
  required final String content,
  final int likeCount = 0,
  final bool isLiked = false,
  final DateTime? createdAt,
  final List<VideoComment> replies = const [],
  final int replyCount = 0,
  final List<VideoCommentEmote> emotes = const [],
}) {
  VideoComment copyWith({
    String? id,
    String? authorName,
    String? authorAvatar,
    String? content,
    int? likeCount,
    bool? isLiked,
    DateTime? createdAt,
    List<VideoComment>? replies,
    int? replyCount,
    List<VideoCommentEmote>? emotes,
  }) {
    return VideoComment(
      id: id ?? this.id,
      authorName: authorName ?? this.authorName,
      authorAvatar: authorAvatar ?? this.authorAvatar,
      content: content ?? this.content,
      likeCount: likeCount ?? this.likeCount,
      isLiked: isLiked ?? this.isLiked,
      createdAt: createdAt ?? this.createdAt,
      replies: replies ?? this.replies,
      replyCount: replyCount ?? this.replyCount,
      emotes: emotes ?? this.emotes,
    );
  }
}
