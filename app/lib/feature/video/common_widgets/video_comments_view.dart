import 'dart:math' as math;

import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../ui/common/empty_state.dart';
import '../../../ui/common/rate_limit_retry.dart';
import '../bloc/video_bloc.dart';
import '../bloc/video_comment_bloc.dart';
import 'comment_list.dart';
import 'info/video_info_formatters.dart';
import 'video_failure_panel.dart';

/// 区块头底部分隔线的宽度：`reservedHeight` 与真实头部共用同一个值。
const double _headerDividerWidth = 1;

typedef _CommentsStatus = ({
  bool isLoading,
  Object? error,
  Object? failure,
  int commentCount,
  bool hasMore,
  String videoId,
});

class const VideoCommentsView({
  super.key,

  /// 双栏模式下在列表上方显示「评论 + 总数」区块头。
  ///
  /// 窄屏由外层 [TabBar] 的标签承担区块标题，再画一个头会重复。
  final bool showHeader = false,
}) extends StatelessWidget {
  /// 评论重试的冷却分组。限流是按客户端计的，跨视频共用一个分组：既能跨视频
  /// 累积连击，也避免每个视频在进程级冷却表里各留一份记录。
  static const _rateLimitScope = 'video.comments';

  @override
  Widget build(BuildContext context) {
    final body = _buildBody(context);
    if (!showHeader) return body;
    final headerText = _headerText(context);
    // 量高与渲染共用同一份样式，两者不可能漂移。
    final headerStyle = _CommentsSectionHeader.effectiveStyle(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // 面板矮到连一行区块头都放不下时（桌面窗口被压到几十 dp、超大字号），
        // 固定的头部会把 Column 撑出 RenderFlex 溢出。头部这时也没有信息价值：
        // 让它退位（占 0 高度、不参与语义）而不是从树里移除，列表因此不会在
        // 跨阈值时重建、丢滚动位置。
        final fits =
            !constraints.hasBoundedHeight ||
            constraints.maxHeight >=
                _CommentsSectionHeader.reservedHeight(
                  context,
                  headerText,
                  headerStyle,
                );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Offstage(
              offstage: !fits,
              child: _CommentsSectionHeader(
                text: headerText,
                style: headerStyle,
              ),
            ),
            Expanded(child: body),
          ],
        );
      },
    );
  }

  /// 区块头文案：标题 + 平台上报的评论总数（`stat.reply`）。
  String _headerText(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final count = context.select<VideoBloc, int?>(
      (bloc) => bloc.state.videoDetail?.commentCount,
    );
    final formatted = formatVideoInfoCount(count, l10n);
    return formatted.isEmpty
        ? l10n.commentsTab
        : l10n.commentsWithCount(formatted);
  }

  Widget _buildBody(BuildContext context) {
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
      child: BlocSelector<VideoCommentBloc, VideoCommentState, _CommentsStatus>(
        selector: (state) => (
          isLoading: state.isLoading,
          error: state.error,
          failure: state.failure,
          commentCount: state.comments.length,
          hasMore: state.hasMore,
          videoId: state.videoId,
        ),
        builder: (context, status) => _CommentsBody(status: status),
      ),
    );
  }
}

/// What the comment panel shows for the current bloc state.
class const _CommentsBody({required final _CommentsStatus status})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (status.isLoading) {
      return const _CommentsLoading();
    }

    if (status.error != null) {
      final copy = l10n!;
      // 平台明确关闭了评论区是永久状态，重试不可能成功，显示空态而不是
      // 「加载失败 + 重试」。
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
      return _CommentEmptyState(message: l10n?.noComments ?? 'No comments yet');
    }

    return CommentList(
      commentCount: status.commentCount,
      hasMore: status.hasMore,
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

/// 双栏模式下的评论区区块头：标题 + 平台评论总数。
///
/// 总数取自 [VideoBloc] 的详情（`stat.reply`），不是已加载的根评论条数：
/// 列表是分页的，`VideoCommentState.comments.length` 只是当前页。
class const _CommentsSectionHeader({
  required final String text,
  required final TextStyle style,
}) extends StatelessWidget {
  /// 头部实际生效的文字样式。
  ///
  /// [Text] 会把自身的 `style` 合并到环境的 `DefaultTextStyle` 上，而环境
  /// 那一层带着 [Material] 主题声明的字体族等继承项。量高必须用同一份样式，
  /// 否则测得比渲染矮，边界处仍会溢出。
  static TextStyle effectiveStyle(BuildContext context) =>
      DefaultTextStyle.of(context).style.merge($styles.text.bodySmallBold);

  /// 区块头占用的自然高度：一行文字 + 上下内边距 + 底部分隔线。
  ///
  /// 按**真实文案**量高：CJK 与拉丁字形可能来自不同回退字体，行高不一致，
  /// 拿一个字符代替会让边界附近仍然溢出。
  static double reservedHeight(
    BuildContext context,
    String text,
    TextStyle style,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final height = painter.height + $styles.insets.xs * 2 + _headerDividerWidth;
    painter.dispose();
    return height;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('commentsSectionHeader'),
      padding: EdgeInsets.symmetric(
        horizontal: $styles.insets.sm,
        vertical: $styles.insets.xs,
      ),
      decoration: BoxDecoration(
        color: $styles.colors.surface,
        border: Border(
          bottom: BorderSide(
            color: $styles.colors.outline.withValues(alpha: 0.2),
            width: _headerDividerWidth,
          ),
        ),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style.copyWith(color: $styles.colors.onSurfaceStrong),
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
    final content = EmptyState(
      icon: icon,
      iconSize: padding,
      iconGap: $styles.insets.xs,
      message: message,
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
