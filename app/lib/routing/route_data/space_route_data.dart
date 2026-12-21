part of '../router.dart';

extension BuildContextSpace on BuildContext {
  void navigateToSpace(String mid, {String? source}) =>
      SpaceRouteData(mid: mid, source: source).push(this);
}

@TypedGoRoute<SpaceRouteData>(path: '${Routes.space}/:mid')
@immutable
class const SpaceRouteData({required final String mid, final String? source})
    extends GoRouteData
    with $SpaceRouteData {
  @override
  Widget build(BuildContext context, GoRouterState state) {
    final effectiveSource = _resolveSource(context, explicitSource: source);
    if (effectiveSource == null) {
      return NoMediaSourceScreen(
        message: AppLocalizations.of(context)!.creatorSourceUnavailable,
        onGoHome: goHomeCallback(context),
      );
    }

    return ServiceSourceProviders(
      source: effectiveSource.id,
      child: Builder(
        builder: (context) => SpaceScreen(
          mid: mid,
          onBackClick: () => popOrGo(context, Routes.home),
          onVideo: context.defaultNavigateToVideo,
          onPlaylist: (playlistId) => context.navigateToPlaylist(
            playlistId,
            source: effectiveSource.id,
          ),
        ),
      ),
    );
  }
}
