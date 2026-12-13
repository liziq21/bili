import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../l10n/compact_count.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../ui/video_card.dart';
import '../bloc/video_comment_bloc.dart';
import 'comment_content.dart';
import 'comment_replies.dart';

/// One root comment row: author header, content, and its reply thread.
class const CommentItem({super.key, required final int index})
    extends StatelessWidget {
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
        _CommentAvatar(authorAvatar: comment.authorAvatar),
        Gap($styles.insets.xs),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CommentHeader(comment: comment, l10n: l10n),
              const Gap(4),
              CommentContent(
                content: comment.content,
                emotes: comment.emotes,
                style: $styles.text.bodyDense.copyWith(
                  color: $styles.colors.onSurface,
                  height: 1.35,
                ),
              ),
              if (hasReplies && canOpenReplies) ...[
                const Gap(2),
                _RepliesToggle(
                  commentId: comment.id,
                  state: effectiveReplyState,
                  replyCount: replyCount,
                  l10n: l10n,
                ),
              ],
              if (effectiveReplyState.isExpanded)
                CommentRepliesPanel(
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

class const _CommentAvatar({required final String? authorAvatar})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final avatar = authorAvatar;
    final hasAvatar = avatar != null && avatar.isNotEmpty;
    return CircleAvatar(
      radius: 18,
      backgroundColor: $styles.colors.surfaceContainerHighest,
      backgroundImage: hasAvatar
          ? ResizeImage.resizeIfNeeded(
              128,
              128,
              CachedNetworkImageProvider(avatar),
            )
          : null,
      child: hasAvatar
          ? null
          : Icon(
              AppIcons.avatarFallback,
              color: $styles.colors.onScrim,
              size: 20,
            ),
    );
  }
}

class const _CommentHeader({
  required final VideoComment comment,
  required final AppLocalizations? l10n,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Row(
      children: [
        Expanded(
          child: Text(
            comment.authorName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: $styles.text.labelDense.copyWith(
              color: $styles.colors.onSurfaceStrong,
            ),
          ),
        ),
        if (comment.createdAt != null) ...[
          Gap($styles.insets.xs),
          ConstrainedBox(
            // 日期按固有宽度排版，但最多占半行：超大字号或长本地化日期不能把
            // 作者名挤到零宽，也不能把整行推出边界。
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.5),
            child: Text(
              VideoCard.formatRelativeDate(comment.createdAt, l10n),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: $styles.text.metaDense.copyWith(
                color: $styles.colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

class const _RepliesToggle({
  required final String commentId,
  required final VideoCommentReplyState state,
  required final int replyCount,
  required final AppLocalizations? l10n,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final toggleLabel = state.isExpanded
        ? (l10n?.collapseReplies ?? 'Collapse replies')
        : (l10n?.viewReplyCount(_formatCount(replyCount, l10n)) ??
              '$replyCount');
    return Tooltip(
      message: toggleLabel,
      child: Semantics(
        button: true,
        enabled: true,
        expanded: state.isExpanded,
        label: toggleLabel,
        child: TextButton(
          key: ValueKey('comment-replies-$commentId'),
          onPressed: () {
            HapticFeedback.lightImpact();
            context.read<VideoCommentBloc>().add(
              ToggleCommentReplies(commentId),
            );
          },
          child: Text(toggleLabel),
        ),
      ),
    );
  }
}

String _formatCount(int count, AppLocalizations? l10n) =>
    l10n == null ? '$count' : formatCompactCount(count, l10n);
