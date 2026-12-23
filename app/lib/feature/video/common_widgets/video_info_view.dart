import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../ui/common/rate_limit_retry.dart';
import '../bloc/video_bloc.dart';
import '../video_playlist_action.dart';
import 'info/action_buttons_section.dart';
import 'info/chapters_section.dart';
import 'info/creator_profile_section.dart';
import 'info/playlist_section.dart';
import 'info/recommendations_section.dart';
import 'info/synopsis_section.dart';
import 'info/video_header_section.dart';
import 'video_failure_panel.dart';

export 'info/queue_add_controller.dart';

class const VideoInfoView({
  super.key,

  /// 1 起算的分 P 序号；重试详情时原样带回，章节才不会再落到第一分 P。
  final int? pageIndex,

  /// 由路由层组装的「加入本地播放列表」入口，透传给操作按钮行。
  final AddVideoToPlaylistCallback? onAddToPlaylist,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // ⚡ Bolt Optimization: Use BlocSelector to check top-level loading/error/hasDetail state.
    // Isolates status view (loading / error) from frequent child state updates (e.g. like, favorite, subscribe).
    return BlocSelector<
      VideoBloc,
      VideoState,
      ({
        bool isLoading,
        Object? error,
        Exception? detailFailure,
        bool hasDetail,
        String videoId,
      })
    >(
      selector: (state) => (
        isLoading: state.isLoading,
        error: state.error,
        detailFailure: state.detailFailure,
        hasDetail: state.videoDetail != null,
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
          // 文案写着「请重试」，就必须给出重试入口；videoId 由
          // LoadVideoDetail 写入，缺失时不渲染一个点了也没用的按钮。
          // 风控/限流与普通失败要分开：前者换文案并先冷静一段时间，
          // 否则重试只是立刻再撞一次同一堵墙。
          final rateLimited = isRateLimited(status.detailFailure);
          return VideoFailurePanel(
            message: rateLimited
                ? l10n.rateLimitedRetryLater
                : l10n.videoLoadFailed,
            retryLabel: l10n.retry,
            rateLimited: rateLimited,
            failure: status.detailFailure,
            scope: 'video.detail',
            onRetry: status.videoId.isEmpty
                ? null
                : () {
                    HapticFeedback.lightImpact();
                    context.read<VideoBloc>().add(
                      LoadVideoDetail(status.videoId, pageIndex: pageIndex),
                    );
                  },
          );
        }

        if (!status.hasDetail) {
          return const SizedBox.shrink();
        }

        return ListView(
          padding: EdgeInsets.all($styles.insets.sm),
          children: [
            const VideoHeaderSection(),
            Gap($styles.insets.sm),
            const CreatorProfileSection(),
            Gap($styles.insets.sm),
            ActionButtonsSection(onAddToPlaylist: onAddToPlaylist),
            Divider(color: $styles.colors.outline.withValues(alpha: 0.2)),
            const SynopsisSection(),
            const ChaptersSection(),
            const PlaylistSection(),
            Gap($styles.insets.md),
            const RecommendationsHeader(),
            Gap($styles.insets.xs),
            const RecommendationsSection(),
          ],
        );
      },
    );
  }
}
