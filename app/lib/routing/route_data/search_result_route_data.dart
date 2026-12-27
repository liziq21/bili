part of '../router.dart';

extension BuildContextSearch on BuildContext {
  /// 从搜索入口压入结果页。
  ///
  /// 用 `push` 而不是 `pushReplacement`：结果页的返回按钮走 `context.pop()`，
  /// 入口被替换掉后栈里没有可退的路由，返回就成了死键（#842）。结果页本身是
  /// 根级路由，压在搜索分支之上，退栈后回到搜索入口。
  void navigateToSearchResult(String keyword, {String? source}) {
    SearchRouteData(keyword: keyword, source: source).push(this);
  }

  /// 在结果页里再次提交搜索：替换当前结果页，不再压一层。
  ///
  /// 细化搜索后按一次返回应回到上一层（Search tab 或更早的入口）。压栈会让
  /// 返回先落到上一个查询词的结果页，两页都像「当前结果」，用户要点两次才
  /// 离开（#806）。
  void replaceSearchResult(String keyword, {String? source}) {
    SearchRouteData(keyword: keyword, source: source).pushReplacement(this);
  }
}

@TypedGoRoute<SearchRouteData>(path: Routes.search)
@immutable
class const SearchRouteData({
  required final String keyword,
  final String? source,
}) extends GoRouteData with $SearchRouteData {
  @override
  Widget build(BuildContext context, GoRouterState state) {
    final effectiveSource = _resolveSource(context, explicitSource: source);
    if (effectiveSource == null) {
      return NoMediaSourceScreen(onGoHome: goHomeCallback(context));
    }

    return ServiceSourceProviders(
      key: ValueKey('search-result:${effectiveSource.id}'),
      source: effectiveSource.id,
      child: Builder(
        builder: (context) {
          final screen = SearchResultScreen(
            query: keyword,
            // 深链冷启动时结果页就是栈底，`pop` 无处可退（#1196）。回到搜索
            // 入口分支，与 [FeedEntryDetailRouteData] 的栈底处理一致。
            onBackClick: () => popOrGo(context, Routes.searchEntry),
            source: effectiveSource.id,
            onVideo: context.defaultNavigateToVideo,
            onSpace: context.defaultNavigateToSpace,
            onLive: context.defaultNavigateToLive,
            onReplaceSearch: (query, {source}) =>
                context.replaceSearchResult(query, source: source),
          );
          final providers = <SingleChildWidget>[
            // 联想是可选能力，本地搜索历史不是：没有 SearchSuggestRepository
            // 时仍建 bloc，结果页的输入浮层照常显示历史与删除操作。
            BlocProvider<SearchBloc>(
              lazy: false,
              create: (context) => SearchBloc(
                searchSuggestRepository: context
                    .read<SearchSuggestRepository?>(),
                recentSearchQueryRepository: context.read(),
                getRentSearchQueriesUseCase: context.read(),
                preferences: context.read<PreferencesDataSource>(),
                initQuery: keyword,
              )..add(MonitorRecentSearches()),
            ),
            if (context.read<VideoSearchRepository?>()
                case final searchContentsRepo?)
              BlocProvider<SearchResultBloc<VideoModel>>(
                create: (context) => SearchResultBloc<VideoModel>(
                  searchContentsRepository: searchContentsRepo,
                  query: keyword,
                  sourceId: effectiveSource.id,
                  searchKind: SearchKind.video,
                  contentFilterRulesRepository: context
                      .read<ContentFilterRulesRepository?>(),
                ),
              ),
            if (context.read<CreatorProfileSearchRepository?>()
                case final searchContentsRepo?)
              BlocProvider<SearchResultBloc<CreatorProfile>>(
                create: (context) => SearchResultBloc<CreatorProfile>(
                  searchContentsRepository: searchContentsRepo,
                  query: keyword,
                  sourceId: effectiveSource.id,
                  searchKind: SearchKind.channel,
                  contentFilterRulesRepository: context
                      .read<ContentFilterRulesRepository?>(),
                ),
              ),
            if (context.read<LiveRoomSearchRepository?>()
                case final searchContentsRepo?)
              BlocProvider<SearchResultBloc<LiveRoomModel>>(
                create: (context) => SearchResultBloc<LiveRoomModel>(
                  searchContentsRepository: searchContentsRepo,
                  query: keyword,
                  sourceId: effectiveSource.id,
                  searchKind: SearchKind.live,
                  contentFilterRulesRepository: context
                      .read<ContentFilterRulesRepository?>(),
                ),
              ),
          ];
          return MultiBlocProvider(providers: providers, child: screen);
        },
      ),
    );
  }
}
