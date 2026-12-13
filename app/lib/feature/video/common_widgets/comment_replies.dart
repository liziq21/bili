import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../bloc/video_comment_bloc.dart';
import 'comment_content.dart';

/// The reply thread expanded under one root comment.
class const CommentRepliesPanel({
  super.key,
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
            ? const _RepliesLoading()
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
                itemBuilder: (context, index) => _ReplyEntry(
                  commentId: commentId,
                  state: state,
                  index: index,
                  l10n: l10n,
                ),
              ),
      ),
    );
  }
}

class const _ReplyEntry({
  required final String commentId,
  required final VideoCommentReplyState state,
  required final int index,
  required final AppLocalizations? l10n,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    if (state.error != null && index == 0) {
      // 评论区被永久关闭时不给重试：重试不可能成功。
      if (state.failure is CommentsClosedFailure) {
        return _ClosedNotice(l10n: l10n);
      }
      return _RepliesError(commentId: commentId, l10n: l10n);
    }

    final replyIndex = state.error != null ? index - 1 : index;
    if (replyIndex >= state.replies.length) {
      return const _RepliesFooterLoading();
    }

    final reply = state.replies[replyIndex];
    return CommentContent(
      content: reply.content,
      emotes: reply.emotes,
      style: $styles.text.bodyDense.copyWith(color: $styles.colors.onSurface),
      leading: TextSpan(
        text: '${reply.authorName}: ',
        style: $styles.text.labelDenseSmall.copyWith(
          color: $styles.colors.onSurfaceStrong,
        ),
      ),
    );
  }
}

class const _ClosedNotice({required final AppLocalizations? l10n})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.all($styles.insets.sm),
    child: Text(
      l10n?.commentsClosed ?? 'Comments are turned off',
      style: $styles.text.bodySmall.copyWith(
        color: $styles.colors.onSurfaceVariant,
      ),
    ),
  );
}

class const _RepliesError({
  required final String commentId,
  required final AppLocalizations? l10n,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Column(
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

class const _RepliesLoading() extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.all($styles.insets.sm),
    child: Center(
      child: CircularProgressIndicator(color: $styles.colors.accentFill),
    ),
  );
}

class const _RepliesFooterLoading() extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: $styles.insets.xs),
    child: Center(
      child: CircularProgressIndicator(color: $styles.colors.accentFill),
    ),
  );
}
