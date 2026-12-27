part of '../router.dart';

extension BuildContextLive on BuildContext {
  void navigateToLive(String roomId, {String? source}) =>
      LiveRouteData(roomId: roomId, source: source).push(this);
}

@TypedGoRoute<LiveRouteData>(path: '${Routes.live}/:roomId')
@immutable
class const LiveRouteData({required final String roomId, final String? source})
    extends GoRouteData
    with $LiveRouteData {
  @override
  Widget build(BuildContext context, GoRouterState state) {
    final effectiveSource = _resolveSource(context, explicitSource: source);
    if (effectiveSource == null) {
      return NoMediaSourceScreen(
        message: AppLocalizations.of(context)!.liveSourceUnavailable,
        onGoHome: goHomeCallback(context),
      );
    }

    return ServiceSourceProviders(
      source: effectiveSource.id,
      child: Builder(
        builder: (context) {
          // live_view 关闭时组合根不注册 AppLiveRoomRepository；LiveScreen
          // 仍会构建需要 LiveBloc 的子树，必须在这里先给出不可用状态。
          if (context.read<AppLiveRoomRepository?>() == null) {
            return NoMediaSourceScreen(
              message: AppLocalizations.of(context)!.liveViewUnavailable,
              onGoHome: goHomeCallback(context),
            );
          }
          return LiveScreen(
            // 同一路径只换房间号时 go_router 复用同一个 page，LiveBloc 只在
            // create 里拉取房间，key 让新的房间重建 bloc 与播放会话；同一房间
            // 重建时 key 不变，播放状态保留。视频路由用同一做法。
            key: ValueKey('live:$roomId'),
            roomId: roomId,
            onBackClick: () => popOrGo(context, Routes.home),
          );
        },
      ),
    );
  }
}
