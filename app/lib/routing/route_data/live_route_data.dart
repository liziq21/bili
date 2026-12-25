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
            roomId: roomId,
            onBackClick: () => popOrGo(context, Routes.home),
          );
        },
      ),
    );
  }
}
