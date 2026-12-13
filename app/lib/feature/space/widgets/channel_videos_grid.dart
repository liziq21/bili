import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';

import '../../../main.dart';
import '../../../data/repository/local_library_repository.dart';
import '../../../routing/navigation_callbacks.dart';
import '../../../ui/common/rate_limit_retry.dart';
import '../../../ui/common/sliver_width_builder.dart';
import '../../../ui/video_actions_sheet.dart';
import '../../../ui/video_card.dart';
import '../bloc/channel_videos_cubit.dart';
import 'channel_states.dart';

/// 频道投稿分页网格。
class const ChannelVideosGrid({
  super.key,
  required final VideoNavCallback? onVideo,
  required final String mid,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // The whole grid shares one MediaSource; resolve it once instead of doing an
    // InheritedWidget lookup inside every itemBuilder call.
    final sourceId = context.read<MediaSource?>()?.id;
    return BlocListener<ChannelVideosCubit, PagingState<int, VideoModel>>(
      listenWhen: (previous, current) =>
          !current.isLoading &&
          current.error == null &&
          current.pages.isNotEmpty,
      // 请求成功后清零：一次成功之后的首次拒绝应从头开始，而不是沿用上一轮。
      listener: (context, state) {
        resetRateLimitCooldown('space.videos.$mid');
        resetRateLimitCooldown('space.videos.$mid.next');
      },
      child: BlocBuilder<ChannelVideosCubit, PagingState<int, VideoModel>>(
        builder: (context, state) => CustomScrollView(
          slivers: [
            // 卡片自己四周内缩一圈，网格只留一半的外边距，封面左缘就与
            // 资料卡、tab bar 及播放列表 tab 的 16 对齐。
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: $styles.insets.xs),
              sliver: SliverWidthBuilder(
                builder: (context, width) {
                  final cardWidth = videoGridMetrics(width).cardWidth;
                  return PagedSliverGrid<int, VideoModel>(
                    state: state,
                    fetchNextPage: () =>
                        context.read<ChannelVideosCubit>().fetchNextPage(),
                    builderDelegate: PagedChildBuilderDelegate<VideoModel>(
                      itemBuilder: (context, video, index) => VideoCard(
                        key: ValueKey(video.id),
                        compact: cardWidth < VideoCard.feedCompactWidth,
                        videoInfoBase: video,
                        onTap: onVideo == null
                            ? null
                            : () => onVideo?.call(video.id),
                        onMorePressed: switch (sourceId) {
                          final id? => () {
                            final repository = context
                                .read<LocalLibraryRepository>();
                            VideoActionsSheet.show(
                              context,
                              video: video,
                              watchSaved: () =>
                                  repository.watchInWatchLater(id, video.id),
                              onSetSaved: (saved) => repository.setWatchLater(
                                sourceId: id,
                                video: video,
                                saved: saved,
                              ),
                            );
                          },
                          null => null,
                        },
                      ),
                      firstPageProgressIndicatorBuilder: (context) => Center(
                        child: CircularProgressIndicator(
                          color: $styles.colors.accentFill,
                        ),
                      ),
                      firstPageErrorIndicatorBuilder: (context, error) =>
                          ChannelSectionError(
                            error: error,
                            // scope 按 mid 分开：换一个 UP 主就是另一份额度，不能沿用
                            // 上一个 UP 主的连击次数。
                            scope: 'space.videos.$mid',
                            onRetry: () => context
                                .read<ChannelVideosCubit>()
                                .fetchNextPage(),
                          ),
                      newPageErrorIndicatorBuilder: (context, error) =>
                          ChannelSectionPageError(
                            error: error,
                            scope: 'space.videos.$mid.next',
                            onRetry: () => context
                                .read<ChannelVideosCubit>()
                                .fetchNextPage(),
                          ),
                      noItemsFoundIndicatorBuilder: (context) =>
                          const ChannelVideosEmpty(),
                    ),
                    // 高度按卡片文字块的预算算，比例写死会随字号变化把标题挤掉。
                    gridDelegate: videoGridDelegate(context, width),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
