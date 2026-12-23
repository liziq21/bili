// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'router.dart';

// **************************************************************************
// GoRouterGenerator
// **************************************************************************

List<RouteBase> get $appRoutes => [
  $feedEntryDetailRouteData,
  $liveRouteData,
  $notFoundRouteData,
  $playlistRouteData,
  $searchRouteData,
  $spaceRouteData,
  $videoRouteData,
];

RouteBase get $feedEntryDetailRouteData => GoRouteData.$route(
  path: '/feed/entry',
  hasOverriddenOnExit: false,
  factory: $FeedEntryDetailRouteData._fromState,
);

mixin $FeedEntryDetailRouteData on GoRouteData {
  static FeedEntryDetailRouteData _fromState(GoRouterState state) =>
      FeedEntryDetailRouteData(
        source: state.uri.queryParameters['source']!,
        channel: state.uri.queryParameters['channel']!,
        entry: state.uri.queryParameters['entry']!,
      );

  FeedEntryDetailRouteData get _self => this as FeedEntryDetailRouteData;

  @override
  String get location => GoRouteData.$location(
    '/feed/entry',
    queryParams: {
      'source': _self.source,
      'channel': _self.channel,
      'entry': _self.entry,
    },
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

RouteBase get $liveRouteData => GoRouteData.$route(
  path: '/live/:roomId',
  hasOverriddenOnExit: false,
  factory: $LiveRouteData._fromState,
);

mixin $LiveRouteData on GoRouteData {
  static LiveRouteData _fromState(GoRouterState state) => LiveRouteData(
    roomId: state.pathParameters['roomId']!,
    source: state.uri.queryParameters['source'],
  );

  LiveRouteData get _self => this as LiveRouteData;

  @override
  String get location => GoRouteData.$location(
    '/live/${Uri.encodeComponent(_self.roomId)}',
    queryParams: {if (_self.source != null) 'source': _self.source},
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

RouteBase get $notFoundRouteData => GoRouteData.$route(
  path: '/404',
  hasOverriddenOnExit: false,
  factory: $NotFoundRouteData._fromState,
);

mixin $NotFoundRouteData on GoRouteData {
  static NotFoundRouteData _fromState(GoRouterState state) =>
      const NotFoundRouteData();

  @override
  String get location => GoRouteData.$location('/404');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

RouteBase get $playlistRouteData => GoRouteData.$route(
  path: '/playlist/:playlistId',
  hasOverriddenOnExit: false,
  factory: $PlaylistRouteData._fromState,
);

mixin $PlaylistRouteData on GoRouteData {
  static PlaylistRouteData _fromState(GoRouterState state) => PlaylistRouteData(
    playlistId: state.pathParameters['playlistId']!,
    source: state.uri.queryParameters['source'],
  );

  PlaylistRouteData get _self => this as PlaylistRouteData;

  @override
  String get location => GoRouteData.$location(
    '/playlist/${Uri.encodeComponent(_self.playlistId)}',
    queryParams: {if (_self.source != null) 'source': _self.source},
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

RouteBase get $searchRouteData => GoRouteData.$route(
  path: '/search',
  hasOverriddenOnExit: false,
  factory: $SearchRouteData._fromState,
);

mixin $SearchRouteData on GoRouteData {
  static SearchRouteData _fromState(GoRouterState state) => SearchRouteData(
    keyword: state.uri.queryParameters['keyword']!,
    source: state.uri.queryParameters['source'],
  );

  SearchRouteData get _self => this as SearchRouteData;

  @override
  String get location => GoRouteData.$location(
    '/search',
    queryParams: {
      'keyword': _self.keyword,
      if (_self.source != null) 'source': _self.source,
    },
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

RouteBase get $spaceRouteData => GoRouteData.$route(
  path: '/space/:mid',
  hasOverriddenOnExit: false,
  factory: $SpaceRouteData._fromState,
);

mixin $SpaceRouteData on GoRouteData {
  static SpaceRouteData _fromState(GoRouterState state) => SpaceRouteData(
    mid: state.pathParameters['mid']!,
    source: state.uri.queryParameters['source'],
  );

  SpaceRouteData get _self => this as SpaceRouteData;

  @override
  String get location => GoRouteData.$location(
    '/space/${Uri.encodeComponent(_self.mid)}',
    queryParams: {if (_self.source != null) 'source': _self.source},
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

RouteBase get $videoRouteData => GoRouteData.$route(
  path: '/video/:id',
  hasOverriddenOnExit: false,
  factory: $VideoRouteData._fromState,
);

mixin $VideoRouteData on GoRouteData {
  static VideoRouteData _fromState(GoRouterState state) => VideoRouteData(
    id: state.pathParameters['id']!,
    source: state.uri.queryParameters['source'],
    cid: state.uri.queryParameters['cid'],
    commentRootId: state.uri.queryParameters['comment-root-id'],
    commentSecondaryId: state.uri.queryParameters['comment-secondary-id'],
    dmProgress: state.uri.queryParameters['dm-progress'],
    pageIndex: _$convertMapValue(
      'page-index',
      state.uri.queryParameters,
      int.tryParse,
    ),
    startAtSeconds: _$convertMapValue(
      'start-at-seconds',
      state.uri.queryParameters,
      int.tryParse,
    ),
    queueVideoIds: state.uri.queryParametersAll['queue-video-ids']
        ?.map((e) => e)
        .toList(),
    queueStartIndex: _$convertMapValue(
      'queue-start-index',
      state.uri.queryParameters,
      int.tryParse,
    ),
  );

  VideoRouteData get _self => this as VideoRouteData;

  @override
  String get location => GoRouteData.$location(
    '/video/${Uri.encodeComponent(_self.id)}',
    queryParams: {
      if (_self.source != null) 'source': _self.source,
      if (_self.cid != null) 'cid': _self.cid,
      if (_self.commentRootId != null) 'comment-root-id': _self.commentRootId,
      if (_self.commentSecondaryId != null)
        'comment-secondary-id': _self.commentSecondaryId,
      if (_self.dmProgress != null) 'dm-progress': _self.dmProgress,
      if (_self.pageIndex != null) 'page-index': _self.pageIndex!.toString(),
      if (_self.startAtSeconds != null)
        'start-at-seconds': _self.startAtSeconds!.toString(),
      if (_self.queueVideoIds != null)
        'queue-video-ids': _self.queueVideoIds?.map((e) => e).toList(),
      if (_self.queueStartIndex != null)
        'queue-start-index': _self.queueStartIndex!.toString(),
    },
  );

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) =>
      context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

T? _$convertMapValue<T>(
  String key,
  Map<String, String> map,
  T? Function(String) converter,
) {
  final value = map[key];
  return value == null ? null : converter(value);
}
