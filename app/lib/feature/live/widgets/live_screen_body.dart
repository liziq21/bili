import 'package:data/data.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../domain/effective_source_capabilities.dart';
import '../../../main.dart';
import '../../../player/media_playback_controller.dart';
import '../bloc/live_bloc.dart';
import 'live_player_area.dart';
import 'live_room_info_header.dart';
import 'live_status_views.dart';

/// 直播页正文：按详情/播放状态选择错误、加载或正常布局。
class const LiveScreenBody({
  super.key,
  required final LiveState state,
  required final int roomId,
  required final MediaPlaybackController controller,
  required final bool fullscreen,
  final Widget Function(
    BuildContext context,
    MediaPlaybackController controller,
  )?
  surfaceBuilder,
  required final VoidCallback onToggleFullscreen,
  required final VoidCallback onRetryRoom,
  required final VoidCallback onRetryStream,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // 详情加载失败 → 整页换错误态（无房间信息可显示）。
    if (state.roomError != null) {
      return LiveErrorView(onRetry: onRetryRoom);
    }

    // 详情加载中（尚未成功）。
    if (state.isLoading && state.roomDetail == null) {
      return const LiveLoadingView();
    }

    final player = LivePlayerArea(
      controller: controller,
      stream: state.mediaStream,
      streamError: state.streamError,
      streamAvailable:
          context.read<EffectiveSourceCapabilities?>()?.liveStreamAvailable ??
          true,
      roomId: roomId,
      fullscreen: fullscreen,
      surfaceBuilder: surfaceBuilder,
      onToggleFullscreen: onToggleFullscreen,
      onRetry: onRetryStream,
    );

    // 全屏：播放器独占整屏，房间信息留在内嵌布局里。
    if (fullscreen) {
      return ColoredBox(
        color: $styles.colors.scrim,
        child: Center(child: player),
      );
    }

    return _EmbeddedLiveContent(detail: state.roomDetail, player: player);
  }
}

/// 内嵌布局：高度受限的播放器 + 房间信息头。
class const _EmbeddedLiveContent({
  required final LiveRoomDetail? detail,
  required final Widget player,
}) extends StatelessWidget {
  /// 内嵌播放器最多占页面可用高度的比例，与视频页保持一致。
  static const double _maxPlayerHeightFactorPortrait = 0.6;
  static const double _maxPlayerHeightFactorLandscape = 0.68;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // 1280 宽下 16:9 画面高 720，会把房间标题/主播/在线人数
      // 全部推到折叠线以下。与视频页一致地限制播放器高度，
      // 让首屏同时看到画面和房间身份（#891）。
      final isLandscape = constraints.maxWidth > constraints.maxHeight;
      final maxPlayerHeight =
          constraints.maxHeight *
          (isLandscape
              ? _maxPlayerHeightFactorLandscape
              : _maxPlayerHeightFactorPortrait);
      return CustomScrollView(
        slivers: [
          // 播放器区域。流地址失败只影响播放器，房间信息仍显示。
          SliverToBoxAdapter(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxPlayerHeight),
              // 高度受限时给画面松宽度，让 16:9 通过缩小宽度保持
              // 比例并水平居中；直接塞进 sliver 的紧宽度会把画面
              // 压扁成视口宽 × 高度上限。
              child: Align(
                alignment: Alignment.center,
                heightFactor: 1,
                child: player,
              ),
            ),
          ),
          // 房间信息头。
          if (detail != null)
            SliverToBoxAdapter(child: LiveRoomInfoHeader(detail: detail!)),
        ],
      );
    },
  );
}
