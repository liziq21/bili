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
      return Center(
        child: Text(
          l10n?.commentsUnsupportedSource ?? 'Comments not supported',
        ),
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
                return Center(
                  child: Padding(
                    padding: EdgeInsets.all($styles.insets.lg),
                    child: Text(
                      l10n?.noComments ?? 'No comments yet',
                      style: $styles.text.body.copyWith(
                        color: $styles.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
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
    // `excludeSemantics: true` drops the InkWell's tap action, so the same
    // callback has to be declared on the Semantics node as well.
    void toggleLike() {
      HapticFeedback.lightImpact();
      context.read<VideoCommentBloc>().add(ToggleCommentLike(comment.id));
    }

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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    comment.authorName,
                    style: $styles.text.bodyBold.copyWith(
                      color: $styles.colors.onSurfaceStrong,
                      fontSize: 13,
                    ),
                  ),
                  if (comment.createdAt != null)
                    Text(
                      '${comment.createdAt!.hour.toString().padLeft(2, '0')}:${comment.createdAt!.minute.toString().padLeft(2, '0')}',
                      style: $styles.text.bodySmall.copyWith(
                        color: $styles.colors.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                ],
              ),
              const Gap(4),
              Text(
                comment.content,
                style: $styles.text.body.copyWith(
                  color: $styles.colors.onSurface,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
              const Gap(6),
              Row(
                children: [
                  Semantics(
                    button: true,
                    enabled: true,
                    selected: comment.isLiked,
                    excludeSemantics: true,
                    label: l10n?.likeCommentCount(
                      VideoCommentsView._formatCount(comment.likeCount, l10n),
                    ),
                    tooltip: comment.isLiked
                        ? (l10n?.unlikeComment ?? 'Unlike')
                        : (l10n?.likeComment ?? 'Like'),
                    onTap: toggleLike,
                    child: InkWell(
                      onTap: toggleLike,
                      borderRadius: BorderRadius.circular($styles.corners.sm),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              comment.isLiked
                                  ? AppIcons.likeSelected
                                  : AppIcons.like,
                              size: 14,
                              color: comment.isLiked
                                  ? $styles.colors.accentFill
                                  : $styles.colors.onSurfaceVariant,
                            ),
                            const Gap(4),
                            Text(
                              VideoCommentsView._formatCount(
                                comment.likeCount,
                                l10n,
                              ),
                              style: $styles.text.bodySmall.copyWith(
                                fontSize: 11,
                                color: comment.isLiked
                                    ? $styles.colors.accentText
                                    : $styles.colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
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
                shrinkWrap: true,
                itemCount:
                    state.replies.length +
                    (state.isLoading ? 1 : 0) +
                    (state.error != null ? 1 : 0),
                separatorBuilder: (_, _) => const Divider(height: 8),
                itemBuilder: (context, index) {
                  if (state.error != null && index == 0) {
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
                  return Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${reply.authorName}: ',
                          style: $styles.text.bodyBold.copyWith(
                            color: $styles.colors.onSurfaceStrong,
                            fontSize: 12,
                          ),
                        ),
                        TextSpan(
                          text: reply.content,
                          style: $styles.text.bodySmall.copyWith(
                            color: $styles.colors.onSurface,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}
