part of '../router.dart';

@TypedGoRoute<NotFoundRouteData>(path: Routes.notFound)
@immutable
class const NotFoundRouteData() extends GoRouteData with $NotFoundRouteData {
  @override
  Widget build(BuildContext context, GoRouterState state) =>
      notFoundScreenFor(context, state.extra as Uri?);
}
