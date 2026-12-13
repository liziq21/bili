import 'dart:math' as math;

import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../ui/common/rate_limit_retry.dart';
import '../bloc/video_comment_bloc.dart';
import 'comment_list.dart';
import 'video_failure_panel.dart';

class const VideoCommentsView({super.key}) extends StatelessWidget {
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
                return const _CommentsLoading();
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
                return _CommentsFailure(
                  failure: status.failure,
                  videoId: status.videoId,
                  rateLimited: isRateLimited(status.failure),
                  copy: copy,
                );
              }

              if (status.commentCount == 0) {
                return _CommentEmptyState(
                  message: l10n?.noComments ?? 'No comments yet',
                );
              }

              return CommentList(
                commentCount: status.commentCount,
                hasMore: status.hasMore,
              );
            },
          ),
    );
  }
}

class const _CommentsLoading() extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: EdgeInsets.all($styles.insets.lg),
      child: CircularProgressIndicator(color: $styles.colors.accentFill),
    ),
  );
}

class const _CommentsFailure({
  required final Object? failure,
  required final String videoId,
  required final bool rateLimited,
  required final AppLocalizations copy,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => VideoFailurePanel(
    // 风控/限流拒绝时换成「稍后再试」并进入冷却，避免立刻重打同一个被拒
    // 请求；普通失败仍是立即可点的重试。文案要求「稍后重试」，重试入口
    // 必须真的在页面上。
    message: rateLimited ? copy.rateLimitedRetryLater : copy.commentsLoadFailed,
    retryLabel: copy.retry,
    rateLimited: rateLimited,
    scope: VideoCommentsView._rateLimitScope,
    failure: failure,
    onRetry: videoId.isEmpty
        ? null
        : () {
            // 限流分支的触觉反馈由 RetryCooldownBuilder 负责，这里只在
            // 普通失败（面板直接调回调）时补一次，避免重复反馈。
            if (!rateLimited) HapticFeedback.lightImpact();
            context.read<VideoCommentBloc>().add(LoadVideoComments(videoId));
          },
  );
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
