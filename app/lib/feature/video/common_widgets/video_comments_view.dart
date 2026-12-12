import 'dart:math' as math;

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gap/gap.dart';

import '../../../design/design.dart';
import '../../../l10n/compact_count.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../ui/common/rate_limit_retry.dart';
import '../../../ui/video_card.dart';
import '../bloc/video_comment_bloc.dart';
import 'video_failure_panel.dart';

class const VideoCommentsView({super.key}) extends StatelessWidget {
  static String _formatCount(int count, AppLocalizations? l10n) =>
      l10n == null ? '$count' : formatCompactCount(count, l10n);

  /// 评论重试的冷却分组。限流是按客户端计的，跨视频共用一个分组：既能跨视频
  /// 累积连击，也避免每个视频在进程级冷却表里各留一份记录。
  static const _rateLimitScope = 'video.comments';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (context.read<VideoCommentBloc?>() == null) {
      return _CommentEmptyState(
        message: l10n?.commentsUnsupportedSource ?? 'Comments not supported',
      );
    }

    // ⚡ Bolt Optimization: Use BlocSelector to isolate list container state
    // (loading, error, comment count, hasMore) from individual comment item updates.
    // Toggling likes or sub-reply states on a single comment will not force re-evaluating
    // or re-instantiating the whole comment list viewport layout.
    return BlocListener<VideoCommentBloc, VideoCommentState>(
      // 成功加载或换成普通失败时清零冷却连击；限流失败保留连击以逐次放大退避。
      // 重试时的 loading 态不算恢复（此时 comments 已清空、isLoading 为真），
      // 否则连击永远回到 1、退避失效。
      listenWhen: (_, next) {
        final recovered =
            next.error == null && !next.isLoading && next.comments.isNotEmpty;
        final ordinaryFailure =
            next.error != null && !isRateLimited(next.failure);
        return recovered || ordinaryFailure;
      },
      listener: (context, state) => resetRateLimitCooldown(_rateLimitScope),
      child:
          BlocSelector<
            VideoCommentBloc,
            VideoCommentState,
            ({
              bool isLoading,
              Object? error,
              Object? failure,
              int commentCount,
              bool hasMore,
              String videoId,
            })
          >(
            selector: (state) => (
              isLoading: state.isLoading,
              error: state.error,
              failure: state.failure,
              commentCount: state.comments.length,
              hasMore: state.hasMore,
              videoId: state.videoId,
            ),
            builder: (context, status) {
              if (status.isLoading) {
                return Center(
                  child: Padding(
                    padding: EdgeInsets.all($styles.insets.lg),
                    child: CircularProgressIndicator(
                      color: $styles.colors.accentFill,
                    ),
                  ),
                );
              }

              if (status.error != null) {
                final copy = AppLocalizations.of(context)!;
                // 平台明确关闭了评论区是永久状态，重试不可能成功，显示空态
                // 而不是「加载失败 + 重试」。
                if (status.failure is CommentsClosedFailure) {
                  return _CommentEmptyState(
                    icon: AppIcons.comment,
                    message: copy.commentsClosed,
                  );
                }
                // 风控/限流拒绝时换成「稍后再试」并进入冷却，避免立刻重打同一个被拒
                // 请求；普通失败仍是立即可点的重试。文案要求「稍后重试」，重试入口
                // 必须真的在页面上。
                final rateLimited = isRateLimited(status.failure);
                return VideoFailurePanel(
                  message: rateLimited
                      ? copy.rateLimitedRetryLater
                      : copy.commentsLoadFailed,
                  retryLabel: copy.retry,
                  rateLimited: rateLimited,
                  scope: _rateLimitScope,
                  failure: status.failure,
                  onRetry: status.videoId.isEmpty
                      ? null
                      : () {
                          // 限流分支的触觉反馈由 RetryCooldownBuilder 负责，这里只在
                          // 普通失败（面板直接调回调）时补一次，避免重复反馈。
                          if (!rateLimited) HapticFeedback.lightImpact();
                          context.read<VideoCommentBloc>().add(
                            LoadVideoComments(status.videoId),
                          );
                        },
                );
              }

              if (status.commentCount == 0) {
                return _CommentEmptyState(
                  message: l10n?.noComments ?? 'No comments yet',
                );
              }

              return NotificationListener<ScrollNotification>(
                onNotification: (ScrollNotification scrollInfo) {
                  if (scrollInfo.metrics.pixels >=
                      scrollInfo.metrics.maxScrollExtent - 200) {
                    if (scrollInfo.depth == 0) {
                      context.read<VideoCommentBloc>().add(
                        const FetchNextCommentPage(),
                      );
                    }
                  }
                  return false;
                },
                child: ListView.separated(
                  padding: EdgeInsets.all($styles.insets.sm),
                  itemCount: status.commentCount + (status.hasMore ? 1 : 0),
                  separatorBuilder: (_, _) => Divider(
                    height: 20,
                    color: $styles.colors.outline.withValues(alpha: 0.15),
                  ),
                  itemBuilder: (context, index) {
                    if (index >= status.commentCount) {
                      return Center(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: $styles.insets.xs,
                          ),
                          child: CircularProgressIndicator(
                            color: $styles.colors.accentFill,
                          ),
                        ),
                      );
                    }

                    return _CommentItem(index: index);
                  },
                ),
              );
            },
          ),
    );
  }
}

/// 评论区的居中空态，带可滚动外壳。
///
/// 矮横屏（例如 800×360 两栏布局）里评论区可能只剩一百多 dp，居中且不可滚动
/// 的 `Column` 会 `RenderFlex` 溢出。外壳与 [VideoFailurePanel] 一致：空间不够
/// 时可滚动，够时仍居中。
class const _CommentEmptyState({
  required final String message,
  final IconData? icon,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final padding = $styles.insets.lg;
    final iconData = icon;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (iconData != null) ...[
          Icon(iconData, size: padding, color: $styles.colors.onSurfaceVariant),
          Gap($styles.insets.xs),
        ],
        Text(
          message,
          textAlign: TextAlign.center,
          style: $styles.text.body.copyWith(
            color: $styles.colors.onSurfaceVariant,
          ),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: EdgeInsets.all(padding),
        child: constraints.hasBoundedHeight
            ? ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: math.max(0, constraints.maxHeight - padding * 2),
                ),
                child: Center(child: content),
              )
            : Center(child: content),
      ),
    );
  }
}

class const _CommentItem({required final int index}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final selection = context
        .select<
          VideoCommentBloc,
          ({VideoComment? comment, VideoCommentReplyState? replyState})
        >((bloc) {
          if (index >= bloc.state.comments.length) {
            return (comment: null, replyState: null);
          }
          final comment = bloc.state.comments[index];
          return (
            comment: comment,
            replyState: bloc.state.replyStates[comment.id],
          );
        });

    final comment = selection.comment;
    final replyState = selection.replyState;

    if (comment == null) {
      return const SizedBox.shrink();
    }

    final hasReplies = comment.replyCount > 0 || comment.replies.isNotEmpty;
    // 来源没有二级回复能力、评论本身也没带回复时，展开入口点了只会命中
    // 「不支持」分支，所以不渲染它。
    final canOpenReplies =
        comment.replies.isNotEmpty ||
        context.read<VideoCommentBloc>().supportsReplies;
    final effectiveReplyState =
        replyState ?? VideoCommentReplyState(replies: comment.replies);
    final replyCount = comment.replyCount > 0
        ? comment.replyCount
        : effectiveReplyState.replies.length;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: $styles.colors.surfaceContainerHighest,
          backgroundImage:
              comment.authorAvatar != null && comment.authorAvatar!.isNotEmpty
              ? ResizeImage.resizeIfNeeded(
                  128,
                  128,
                  CachedNetworkImageProvider(comment.authorAvatar!),
                )
              : null,
          child: comment.authorAvatar == null || comment.authorAvatar!.isEmpty
              ? Icon(
                  AppIcons.avatarFallback,
                  color: $styles.colors.onScrim,
                  size: 20,
                )
              : null,
        ),
        Gap($styles.insets.xs),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: [
                    Expanded(
                      child: Text(
                        comment.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: $styles.text.bodyBold.copyWith(
                          color: $styles.colors.onSurfaceStrong,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    if (comment.createdAt != null) ...[
                      Gap($styles.insets.xs),
                      ConstrainedBox(
                        // 日期按固有宽度排版，但最多占半行：超大字号或长本地化
                        // 日期不能把作者名挤到零宽，也不能把整行推出边界。
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth * 0.5,
                        ),
                        child: Text(
                          VideoCard.formatRelativeDate(comment.createdAt, l10n),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: $styles.text.bodySmall.copyWith(
                            color: $styles.colors.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Gap(4),
              _CommentContent(
                content: comment.content,
                emotes: comment.emotes,
                style: $styles.text.body.copyWith(
                  color: $styles.colors.onSurface,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
              if (hasReplies && canOpenReplies) ...[
                const Gap(2),
                () {
                  final toggleLabel = effectiveReplyState.isExpanded
                      ? (l10n?.collapseReplies ?? 'Collapse replies')
                      : (l10n?.viewReplyCount(
                              VideoCommentsView._formatCount(replyCount, l10n),
                            ) ??
                            '$replyCount');
                  return Tooltip(
                    message: toggleLabel,
                    child: Semantics(
                      button: true,
                      enabled: true,
                      expanded: effectiveReplyState.isExpanded,
                      label: toggleLabel,
                      child: TextButton(
                        key: ValueKey('comment-replies-${comment.id}'),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          context.read<VideoCommentBloc>().add(
                            ToggleCommentReplies(comment.id),
                          );
                        },
                        child: Text(toggleLabel),
                      ),
                    ),
                  );
                }(),
              ],
              if (effectiveReplyState.isExpanded)
                _CommentReplies(
                  commentId: comment.id,
                  state: effectiveReplyState,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class const _CommentReplies({
  required final String commentId,
  required final VideoCommentReplyState state,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.axis == Axis.vertical &&
            notification.metrics.extentAfter <= 160 &&
            state.hasMore &&
            !state.isLoading) {
          context.read<VideoCommentBloc>().add(
            FetchNextCommentRepliesPage(commentId),
          );
        }
        return false;
      },
      child: Container(
        constraints: const BoxConstraints(maxHeight: 240),
        padding: EdgeInsets.all($styles.insets.xs),
        decoration: BoxDecoration(
          color: $styles.colors.surface,
          borderRadius: BorderRadius.circular($styles.corners.sm),
          border: Border.all(
            color: $styles.colors.outline.withValues(alpha: 0.15),
          ),
        ),
        child: state.replies.isEmpty && state.isLoading
            ? Padding(
                padding: EdgeInsets.all($styles.insets.sm),
                child: Center(
                  child: CircularProgressIndicator(
                    color: $styles.colors.accentFill,
                  ),
                ),
              )
            : ListView.separated(
                // 父级是滚动列表里高度无界的 Column，Container 只给了
                // maxHeight：shrinkWrap 让短列表按内容收缩，长列表仍在此
                // 高度内滚动，不能去掉。
                shrinkWrap: true,
                itemCount:
                    state.replies.length +
                    (state.isLoading ? 1 : 0) +
                    (state.error != null ? 1 : 0),
                separatorBuilder: (_, _) => const Divider(height: 8),
                itemBuilder: (context, index) {
                  if (state.error != null && index == 0) {
                    // 评论区被永久关闭时不给重试：重试不可能成功。
                    if (state.failure is CommentsClosedFailure) {
                      return Padding(
                        padding: EdgeInsets.all($styles.insets.sm),
                        child: Text(
                          l10n?.commentsClosed ?? 'Comments are turned off',
                          style: $styles.text.bodySmall.copyWith(
                            color: $styles.colors.onSurfaceVariant,
                          ),
                        ),
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n?.repliesUnavailable ?? 'Replies unavailable',
                          style: $styles.text.bodySmall.copyWith(
                            color: $styles.colors.onSurfaceVariant,
                          ),
                        ),
                        Tooltip(
                          message: l10n?.retry ?? 'Retry',
                          child: TextButton(
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              context.read<VideoCommentBloc>().add(
                                FetchNextCommentRepliesPage(commentId),
                              );
                            },
                            child: Text(l10n?.retry ?? 'Retry'),
                          ),
                        ),
                      ],
                    );
                  }

                  final replyIndex = state.error != null ? index - 1 : index;
                  if (replyIndex >= state.replies.length) {
                    return Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: $styles.insets.xs,
                      ),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: $styles.colors.accentFill,
                        ),
                      ),
                    );
                  }

                  final reply = state.replies[replyIndex];
                  return _CommentContent(
                    content: reply.content,
                    emotes: reply.emotes,
                    style: $styles.text.bodySmall.copyWith(
                      color: $styles.colors.onSurface,
                      fontSize: 12,
                    ),
                    leading: TextSpan(
                      text: '${reply.authorName}: ',
                      style: $styles.text.bodyBold.copyWith(
                        color: $styles.colors.onSurfaceStrong,
                        fontSize: 12,
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class const _CommentContent({
  required final String content,
  required final List<VideoCommentEmote> emotes,
  required final TextStyle style,
  final InlineSpan? leading,
}) extends StatefulWidget {
  @override
  State<_CommentContent> createState() => _CommentContentState();
}

class _CommentContentState() extends State<_CommentContent> {
  late _EmoteMatcher _matcher;

  @override
  void initState() {
    super.initState();
    _matcher = _EmoteMatcher.from(widget.emotes);
  }

  @override
  void didUpdateWidget(covariant _CommentContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.emotes, widget.emotes)) {
      _matcher = _EmoteMatcher.from(widget.emotes);
    }
  }

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        if (widget.leading != null) widget.leading!,
        ..._matcher.spans(widget.content, widget.style),
      ],
    ),
  );
}

/// Compiled token matcher for one comment's emote map.
///
/// The token map and pattern are built once per comment instead of on every
/// rebuild: a scrolling list rebuilds its visible items each frame.
class const _EmoteMatcher(
  final Map<String, String> _urlByToken,
  final RegExp? _pattern,
) {
  factory from(List<VideoCommentEmote> emotes) {
    final urlByToken = <String, String>{
      for (final emote in emotes)
        if (emote.token.isNotEmpty && emote.url.isNotEmpty)
          emote.token: emote.url,
    };
    if (urlByToken.isEmpty) {
      return const _EmoteMatcher(<String, String>{}, null);
    }
    final tokens = urlByToken.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return _EmoteMatcher(
      urlByToken,
      RegExp(tokens.map(RegExp.escape).join('|')),
    );
  }

  /// Splits [content] into plain spans and inline emote images.
  ///
  /// Only tokens the platform listed are replaced, so a bracketed word that is
  /// not an emote keeps its text.
  List<InlineSpan> spans(String content, TextStyle style) {
    final pattern = _pattern;
    if (pattern == null || content.isEmpty) {
      return [TextSpan(text: content, style: style)];
    }

    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in pattern.allMatches(content)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(text: content.substring(cursor, match.start), style: style),
        );
      }
      final token = match.group(0)!;
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: _InlineCommentEmote(
            token: token,
            url: _urlByToken[token]!,
            style: style,
          ),
        ),
      );
      cursor = match.end;
    }
    if (cursor < content.length) {
      spans.add(TextSpan(text: content.substring(cursor), style: style));
    }
    return spans;
  }
}

class const _InlineCommentEmote({
  required final String token,
  required final String url,
  required final TextStyle style,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final size =
        MediaQuery.textScalerOf(context).scale(style.fontSize ?? 13) * 1.5;
    return Image(
      image: CachedNetworkImageProvider(url),
      width: size,
      height: size,
      fit: BoxFit.contain,
      // The token itself leaves the text flow, so read it out here.
      semanticLabel: _emoteLabel(token),
      // A failed image keeps a readable name instead of the raw `[token]`.
      errorBuilder: (context, error, stackTrace) =>
          Text(_emoteLabel(token), style: style),
    );
  }
}

String _emoteLabel(String token) =>
    token.length > 2 && token.startsWith('[') && token.endsWith(']')
    ? token.substring(1, token.length - 1)
    : token;
