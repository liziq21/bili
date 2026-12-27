import 'package:data/data.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../l10n/localization_file/app_localizations.dart';
import '../app_bloc.dart';
import '../app_scaffold.dart';
import '../data/repository/app_live_room_repository.dart';
import '../data/repository/local_library_repository.dart';
import '../data/repository/search_contents_repository.dart';
import '../data/repository/search_suggest_repository.dart';
import '../data/repository/video_detail_repository.dart';
import '../datastore/preferences_data_source.dart';
import '../domain/content_filter_rules_repository.dart';
import '../domain/data_source_config.dart';
import '../domain/feed_load_manager.dart';
import '../domain/effective_source_capabilities.dart';
import '../domain/feed_update_notifier.dart';
import '../domain/search_query_identity.dart';
import '../feature/feed/feed_cubit.dart';
import '../feature/feed/feed_entry_detail_cubit.dart';
import '../feature/feed/feed_entry_detail_screen.dart';
import '../feature/feed/feed_screen.dart';
import '../feature/home/bloc/home_bloc.dart';
import '../feature/media_library/media_history_cubit.dart';
import '../feature/media_library/playlist_picker.dart';
import '../feature/media_library/local_library_screen.dart';
import '../feature/not_found/no_media_source_screen.dart';
import '../feature/notification/feed_notification_listener.dart';
import '../feature/search/bloc/search_bloc.dart';
import '../feature/search/bloc/search_result_bloc.dart';
import '../providers/configured_source_access.dart';
import '../providers/cross_source_feed_loader.dart';
import '../providers/feed_title_provider.dart';
import '../providers/service_source_providers.dart';
import '../providers/media_sources_provider.dart';
import 'app_deep_link.dart';
import 'app_nav_destinations.dart';
import 'app_navigation_shell.dart';
import 'routes.dart';
import 'search_focus_controller.dart';
import 'search_query_draft.dart';
import '../feature/home/home_config_editor_screen.dart';
import '../feature/home/home_screen.dart';
import '../feature/live/live_screen.dart';
import '../feature/media_library/media_library_screen.dart';
import '../feature/not_found/not_found_screen.dart';
import '../feature/playlist/playlist_screen.dart';
import '../feature/search/search_result_screen.dart';
import '../feature/search/search_screen.dart';
import '../feature/setting/advanced_settings_screen.dart';
import '../feature/setting/appearance_settings_screen.dart';
import '../feature/setting/channel_settings_screen.dart';
import '../feature/setting/history_settings_screen.dart';
import '../feature/setting/library_settings_screen.dart';
import '../feature/setting/notification_settings_screen.dart';
import '../feature/setting/player_settings_screen.dart';
import '../feature/setting/setting_screen.dart';
import '../feature/space/space_screen.dart';
import '../feature/video/video_screen.dart';
import '../feature/video/video_queue_request.dart';

part 'route_data/feed_entry_detail_route_data.dart';
part 'route_data/live_route_data.dart';
part 'route_data/not_found_route_data.dart';
part 'route_data/playlist_route_data.dart';
part 'route_data/search_result_route_data.dart';
part 'route_data/space_route_data.dart';
part 'route_data/video_route_data.dart';
part 'router.g.dart';

extension NavigationCallbacks on BuildContext {
  /// 默认视频导航：读取当前作用域的 MediaSource
  void defaultNavigateToVideo(String videoId) {
    final source = read<MediaSource>();
    navigateToVideo(videoId, source: source.id);
  }

  /// 默认直播导航
  void defaultNavigateToLive(String roomId) {
    final source = read<MediaSource>();
    navigateToLive(roomId, source: source.id);
  }

  /// 默认空间导航
  void defaultNavigateToSpace(String mid) {
    final source = read<MediaSource>();
    navigateToSpace(mid, source: source.id);
  }

  /// 默认搜索导航
  void defaultNavigateToSearchResult(String query) {
    final source = read<MediaSource>();
    navigateToSearchResult(query, source: source.id);
  }

  /// 默认创作者导航（媒体库）
  void defaultNavigateToCreator(String sourceId, String creatorId) {
    navigateToSpace(creatorId, source: sourceId);
  }

  /// 默认视频导航（媒体库）
  void defaultNavigateToMediaLibraryVideo(String sourceId, String videoId) {
    navigateToVideo(videoId, source: sourceId);
  }
}

/// 搜索分支输入框的聚焦入口改为 [SearchFocusController]
///
/// 底栏重复点「搜索」时用它：已经在搜索页就把焦点交回输入框，让用户直接继续
/// 打字。控制器由 [StatefulShellRoute.indexedStack] 的 builder 以
/// [ChangeNotifierProvider] 注入，导航目的地（[appNavDestinations]）与搜索页因此
/// 共享同一实例——不再依赖顶层可变闭包，多实例与测试之间不会互相污染。

/// 解析当前路由作用域内生效的数据源定义
///
/// 显式 source 优先；其次读 [ServiceSourceProviders] 注入的
/// [MediaSourceDefinition]；最后回退到 [AppBloc] 里持久化的选择。供根级推入页面
/// （视频 / 直播 / 空间 / 搜索结果 / 播放列表）在组装自己的源作用域前调用。
MediaSourceDefinition? _resolveSource(
  BuildContext context, {
  String? explicitSource,
}) {
  final catalog = context.read<MediaSourceCatalog>();
  if (explicitSource != null) return catalog.find(explicitSource);

  try {
    final scopedSource = context.read<MediaSourceDefinition?>();
    if (scopedSource != null) return scopedSource;
  } on ProviderNotFoundException {
    // The route is not below a source scope yet.
  }

  final appBloc = context.read<AppBloc?>();
  final persistedSource = switch (appBloc?.state) {
    LoadSuccess(:final userData) => userData.sourceId,
    _ => null,
  };
  return catalog.resolvePersisted(persistedSource);
}

/// 返回上一页；当前没有可退的路由时改为跳转到 [fallbackLocation]。
///
/// 根级推入页（视频 / 直播 / 空间 / 播放列表 / 设置）在深链冷启动时就是导航
/// 栈底，直接 `context.pop()` 会抛 `GoError: There is nothing to pop`，返回键
/// 变成死键（#1211）。[GoRouter.canPop] 连同 ShellRoute 内层 navigator 一起
/// 检查，能区分「栈内推入」与「冷启动栈底」：栈内仍执行 pop，回到真实来源页；
/// 只有栈底才 go 到 [fallbackLocation]，避免把正常返回变成一律跳首页。
void popOrGo(BuildContext context, String fallbackLocation) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(fallbackLocation);
  }
}

final _log = Logger('Router');

/// 安全脱敏的纯函数：只保留 URI 的 path（剥离 query / fragment / user-info），
/// 并去掉控制字符。抽出为纯函数是为了让脱敏规则可被单测直接验证——
/// [logRoutingException] 的 logger 是模块级单例，测试无法只观测单次调用。
String sanitizedRoutingPath(GoRouterState state) =>
    NotFoundScreen.sanitizeUriString(state.uri.path);

/// Logs routing exceptions with path-only diagnostics.
///
/// The URI path is retained for debugging, while query parameters, fragments,
/// authority/user-info, and the exception payload are intentionally omitted.
void logRoutingException(GoRouterState state) {
  _log.severe('Routing exception for path: ${sanitizedRoutingPath(state)}');
}

/// 渲染「这个 location 没有可用页面」的兜底屏。
///
/// [NotFoundRouteData]（显式 `/404`）与 [RouteErrorScreen]（路由异常兜底）共用：
/// 两者展示的是同一件事，文案与脱敏规则不能分叉。
Widget notFoundScreenFor(BuildContext context, Uri? uri) {
  return NotFoundScreen(
    l10n: AppLocalizations.of(context)!,
    uri: uri.toString(),
    path: uri?.path ?? '',
    onGoHome: goHomeCallback(context),
  );
}

/// 兜底屏（404 / 来源不可用）统一出口：回到首页分支。
///
/// 用 `go` 而不是 `pop`：这是一个明确的目的地，栈底与栈内都要成立；#1211 已
/// 确定「根级推入页没有可 pop 的页面时统一回 `Routes.home`」，两种兜底页沿用
/// 同一落点，避免两套栈底逻辑。
VoidCallback goHomeCallback(BuildContext context) =>
    () => context.go(Routes.home);

/// 路由异常（未知路径、路由构造异常）的用户可见兜底页。
///
/// 用 [GoRouter.errorBuilder] 而不是 `onException`：GoRouter 断言
/// `onException` / `errorBuilder` / `errorPageBuilder` 只能提供一个，而
/// `errorBuilder` 就地渲染、不再发起一次导航，因此不可能形成重定向循环。它也
/// 顶替掉 go_router 的默认错误屏——那一屏会把异常原文（含 query 与 fragment）
/// 直接显示给用户。
class const RouteErrorScreen({super.key, required final GoRouterState state})
    extends StatefulWidget {
  @override
  State<RouteErrorScreen> createState() => _RouteErrorScreenState();
}

class _RouteErrorScreenState() extends State<RouteErrorScreen> {
  @override
  void initState() {
    super.initState();
    // 只记一次：build 会随主题、locale 重建，写在 build 里会重复刷日志。
    logRoutingException(widget.state);
  }

  @override
  Widget build(BuildContext context) =>
      notFoundScreenFor(context, widget.state.uri);
}

/// 深链必填参数的兜底目标；`null` 表示放行。
///
/// GoRouter 的顶层 `redirect` 在路由匹配与 `fromState` 构造之前运行，因此这里
/// 是唯一能在生成代码强解包（`queryParameters['x']!`）之前拦住缺参链接的地方。
/// 保持纯函数：兜底目标自身必须能再次通过这里，这是「不会重定向循环」的可验证
/// 条件。
String? deepLinkFallbackLocation(Uri uri) {
  final path = _withoutTrailingSlash(uri.path);
  final query = uri.queryParameters;

  if (path == Routes.feedEntryDetail &&
      (_isBlank(query['source']) ||
          _isBlank(query['channel']) ||
          _isBlank(query['entry']))) {
    // 条目详情靠三段标识定位一条本地条目，缺任何一段都查不到东西：回到 Feed
    // 列表，而不是抛异常，也不是让详情页停在「条目不存在」的空态。
    return Routes.feed;
  }

  if (path == Routes.search && _isBlank(query['keyword'])) {
    // 没有关键词就没有可查的东西：回到搜索入口让用户重新输入。
    return Routes.searchEntry;
  }

  // 其余路由的 source 是可选参数。`?source=` 会解析成空串（纯空白同理），空值
  // 既不是有效来源也不该被当成「显式指定来源」：去掉它，让路由与「没有 source」
  // 走同一条回落路径，而不是把空串喂给目录查找后停在「无可用来源」。
  final source = query['source'];
  if (source != null && source.trim().isEmpty) {
    return _withoutQueryValue(uri, 'source');
  }

  return null;
}

String _withoutTrailingSlash(String path) =>
    path.length > 1 && path.endsWith('/')
    ? path.substring(0, path.length - 1)
    : path;

bool _isBlank(String? value) => value == null || value.trim().isEmpty;

/// 去掉一个 query 参数，保留其余参数的重复键（`queue-video-ids` 是多值）
/// 与 fragment。
String _withoutQueryValue(Uri uri, String key) {
  final remaining = Map<String, List<String>>.from(uri.queryParametersAll)
    ..remove(key);
  final query = Uri(queryParameters: remaining).query;
  return Uri(
    path: uri.path,
    query: query.isEmpty ? null : query,
    fragment: uri.fragment.isEmpty ? null : uri.fragment,
  ).toString();
}

final GoRouter router = GoRouter(
  // Security Hardening: Restrict diagnostic logging to non-release builds
  // to prevent leaking internal navigation traces, deep-link queries, and UI parameters.
  debugLogDiagnostics: !kReleaseMode,
  // 平台注册的 `bilibili://` 链接先翻译成已实现的类型化路由；其余 location
  // 继续走必填参数的兜底。两者都是纯函数，不会形成重定向循环（翻译结果不是
  // `bilibili` scheme，兜底目标本身也返回 null）。
  redirect: (_, GoRouterState state) =>
      deepLinkLocation(state.uri) ?? deepLinkFallbackLocation(state.uri),
  errorBuilder: (_, GoRouterState state) => RouteErrorScreen(state: state),
  routes: [
    // 底部导航的四个主分支。用 indexedStack 而非普通 ShellRoute：切分支时
    // 保留各分支的导航栈，从详情页返回时回到离开前的那一屏而不是分支根。
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SearchFocusController()),
          ChangeNotifierProvider(create: (_) => SearchQueryDraft()),
        ],
        child: FeedNotificationListener(
          child: Builder(
            builder: (context) => AppScaffold(
              child: AppNavigationShell(
                navigationShell: navigationShell,
                destinations: appNavDestinations(context),
              ),
            ),
          ),
        ),
      ),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.home,
              builder: (context, state) => _buildHome(context),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.feed,
              builder: (context, state) => _buildFeed(context),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.searchEntry,
              builder: (context, state) => _buildSearchEntry(context),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.library,
              builder: (context, state) => _buildLibrary(context),
            ),
          ],
        ),
      ],
    ),

    // 根级路由：从任意页面推入的次级页面（视频详情 / 直播 / 空间 / 搜索结果 /
    // 404），覆盖在导航骨架之上，不出现在底栏里。搜索结果页放在这里而不是挂成
    // 首页分支的子路由：它是推入的次级页面，从搜索分支提交时不应把底栏高亮带回
    // 首页分支，退栈后也应回到搜索入口而不是首页。
    ShellRoute(
      builder: (_, _, navigator) {
        return AppScaffold(child: navigator);
      },
      routes: [
        ...$appRoutes,
        GoRoute(
          path: Routes.settings,
          builder: (context, _) => SettingScreen(
            onBackClick: () => popOrGo(context, Routes.home),
            onSectionSelected: (section) =>
                context.push<void>(switch (section) {
                  SettingsSection.player => Routes.settingsPlayer,
                  SettingsSection.appearance => Routes.settingsAppearance,
                  SettingsSection.history => Routes.settingsHistory,
                  SettingsSection.library => Routes.settingsLibrary,
                  SettingsSection.notifications => Routes.settingsNotifications,
                  SettingsSection.advanced => Routes.settingsAdvanced,
                  SettingsSection.discovery => Routes.settingsDiscovery,
                  SettingsSection.channel => Routes.settingsChannel,
                }),
          ),
          routes: [
            GoRoute(
              path: Routes.settingsPlayerRelative,
              builder: (_, _) => const PlayerSettingsScreen(),
            ),
            GoRoute(
              path: Routes.settingsAppearanceRelative,
              builder: (_, _) => const AppearanceSettingsScreen(),
            ),
            GoRoute(
              path: Routes.settingsHistoryRelative,
              builder: (_, _) => const HistorySettingsScreen(),
            ),
            GoRoute(
              path: Routes.settingsLibraryRelative,
              builder: (_, _) => const LibrarySettingsScreen(),
            ),
            GoRoute(
              path: Routes.settingsNotificationsRelative,
              builder: (_, _) => const NotificationSettingsScreen(),
            ),
            GoRoute(
              path: Routes.settingsAdvancedRelative,
              builder: (_, _) => const AdvancedSettingsScreen(),
            ),
            GoRoute(
              path: Routes.settingsDiscoveryRelative,
              builder: (_, _) =>
                  HomeConfigEditorScreen(feedTitleResolver: feedTitleResolver),
            ),
            GoRoute(
              path: Routes.settingsChannelRelative,
              builder: (_, _) => const ChannelSettingsScreen(),
            ),
          ],
        ),
      ],
    ),
  ],
  initialLocation: Routes.home,
);

/// 首页分支
///
/// 原 `HomeRouteData.build` 的内容搬到这里：它把 HomeBloc 的 sourceId 解析、
/// `ServiceSourceProviders` 注入与搜索 bloc 注入串在一起，属于「组装」而不是
/// 「路由声明」，放在路由数据类里会让人误以为换个路由就得复制这段。
Widget _buildHome(BuildContext context) {
  return _ScopedSourceBuilder(
    keyPrefix: 'home',
    builder: (context) => BlocProvider<HomeBloc>(
      create: (context) => HomeBloc(
        userDataRepository: context.read(),
        preferences: context.read<PreferencesDataSource?>(),
        source: context.read<MediaSource>(),
        effective: context.read<EffectiveSourceCapabilities>(),
        // 数据源不支持频道投稿时不注入，HomeBloc 跳过订阅增量加载。
        feedLoadManager: context.read<FeedLoadManager?>(),
      ),
      child: Builder(
        builder: (context) => _withSearchBloc(
          context,
          HomeScreen(
            feedTitleResolver: feedTitleResolver,
            onSettings: () => context.push<void>(Routes.settings),
            onDiscoverySettings: () {
              context
                ..push<void>(Routes.settings)
                ..push<void>(Routes.settingsDiscovery);
            },
            onLive: context.defaultNavigateToLive,
            onVideo: context.defaultNavigateToVideo,
          ),
        ),
      ),
    ),
  );
}

/// 订阅动态分支
///
/// 统一 Feed 不依赖当前选中的来源：`FeedCubit` 读取全部来源的本地条目，
/// 刷新时由 [CrossSourceFeedLoader] 逐来源拉取增量，条目跳转按条目自带的
/// `sourceId` 打开。因此这里不套 [_ScopedSourceBuilder]：切换全局来源不会
/// 重建页面、丢掉页内筛选和折叠状态，也不会触发多余的刷新。
Widget _buildFeed(BuildContext context) {
  final catalog = context.read<MediaSourceCatalog>();
  return BlocProvider<FeedCubit>(
    create: (context) => FeedCubit(
      feedDao: context.read(),
      subscriptionsDao: context.read(),
      // 刷新入口返回逐来源结果：页面据此区分有更新 / 无更新 / 部分失败，
      // 并单独重试失败的来源。
      refresher: CrossSourceFeedLoader(
        sourceAccess: ConfiguredSourceAccess(
          catalog: catalog,
          config: context.read<DataSourceConfig?>() ?? DataSourceConfig(),
        ),
        feedDao: context.read(),
        subscriptionsDao: context.read(),
        notifier: context.read<FeedUpdateNotifier>(),
        preferences: context.read<PreferencesDataSource>(),
        coordinator: context.read<FeedLoadCoordinator?>(),
      ),
    ),
    child: FeedScreen(
      onVideo: (sourceId, videoId) =>
          context.navigateToVideo(videoId, source: sourceId),
      // 文章、图文与未知类型进入详情页：三段标识都写进路由，详情页自己订阅
      // 条目，深链与前进后退也能还原。
      onOpenEntry: (entry) => FeedEntryDetailRouteData(
        source: entry.sourceId,
        channel: entry.channelId,
        entry: entry.entryId,
      ).push(context),
    ),
  );
}

/// 首页与搜索入口共用 [SearchBloc]。
///
/// 联想是可选能力，本地搜索历史不是：即使数据源没有 `search_suggest`，也要
/// 建 bloc 让历史列表与删除操作照常工作。必须在 [ServiceSourceProviders] 之下
/// 调用，否则读不到它注入的可选 [SearchSuggestRepository]。
Widget _withSearchBloc(BuildContext context, Widget child) {
  return BlocProvider<SearchBloc>(
    create: (context) =>
        SearchBloc(
            searchSuggestRepository: context.read<SearchSuggestRepository?>(),
            recentSearchQueryRepository: context.read(),
            getRentSearchQueriesUseCase: context.read(),
            preferences: context.read<PreferencesDataSource>(),
          )
          // 建 bloc 后立刻订阅最近搜索，否则历史列表不会自己更新。
          ..add(MonitorRecentSearches()),
    child: child,
  );
}

/// 搜索分支
///
/// 数据源跟随 app 全局选择：用户的选择持久化在 [UserData]，搜索分支从同一份
/// 状态解析源目录。源实例仍由本分支的 [ServiceSourceProviders] 创建并拥有。
Widget _buildSearchEntry(BuildContext context) {
  return _ScopedSourceBuilder(
    keyPrefix: 'search',
    builder: (context) {
      // 建议能力依赖可选的 SearchSuggestRepository；SearchBloc 自己处理缺失，
      // 本地历史仍然可用。
      return _withSearchBloc(
        context,
        SearchScreen(
          onFocusInputReady: context.read<SearchFocusController?>()?.register,
          onSearchWithSource: (query, sourceId) =>
              context.navigateToSearchResult(query, source: sourceId),
        ),
      );
    },
  );
}

/// 解析当前持久化的数据源并把 [ServiceSourceProviders] 注入子树。
///
/// 首页与搜索分支共用：两者都从 [AppBloc] 的 `userData.sourceId` 解析源目录，
/// 无可用源时渲染 [NoMediaSourceScreen]。`keyPrefix` 让两个分支各自的
/// [ServiceSourceProviders] 拿到不同的 [ValueKey]，切换数据源时子树按分支重建。
class const _ScopedSourceBuilder({
  required final String keyPrefix,
  required final WidgetBuilder builder,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocSelector<AppBloc, AppState, String?>(
      selector: (state) => switch (state) {
        LoadSuccess(:final userData) => userData.sourceId,
        _ => null,
      },
      builder: (context, persistedSourceId) {
        final definition = context.read<MediaSourceCatalog>().resolvePersisted(
          persistedSourceId,
        );
        if (definition == null) {
          return NoMediaSourceScreen(onGoHome: goHomeCallback(context));
        }

        return ServiceSourceProviders(
          key: ValueKey('$keyPrefix:${definition.id}'),
          source: definition.id,
          child: Builder(builder: builder),
        );
      },
    );
  }
}

/// 媒体资产分支
Widget _buildLibrary(BuildContext context) {
  return LocalLibraryScreen(
    history: BlocProvider<MediaHistoryCubit>(
      create: (context) => MediaHistoryCubit(mediaHistoryDao: context.read()),
      // 回调必须在 provider 之下创建：它读的是承载列表与分页的那个 cubit，用 provider
      // 之上的 context 去 read 会抛 ProviderNotFoundException。
      child: Builder(
        builder: (context) => MediaLibraryScreen(
          onVideoTap: context.defaultNavigateToMediaLibraryVideo,
        ),
      ),
    ),
    onVideoTap: context.defaultNavigateToMediaLibraryVideo,
    onCreatorTap: context.defaultNavigateToCreator,
    onPlayPlaylist: (sourceId, videoIds, {required startIndex}) =>
        context.navigateToPlaylistQueue(
          source: sourceId,
          videoIds: videoIds,
          startIndex: startIndex,
        ),
  );
}
