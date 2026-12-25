import 'dart:async';

import 'package:app/app_bloc.dart';
import 'package:app/data/model/recent_search_query.dart';
import 'package:app/data/repository/channel_videos_repository.dart';
import 'package:app/data/repository/creator_profile_repository.dart';
import 'package:app/data/repository/recent_search_query/recent_search_query_repository.dart';
import 'package:app/data/repository/search_contents_repository.dart';
import 'package:app/data/repository/search_suggest_repository.dart';
import 'package:app/data/repository/user_data/user_data_repository.dart';
import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/datastore/preferences_key_set.dart';
import 'package:app/data/repository/app_search_suggest_repository.dart';
import 'package:app/design/app_icons.dart';
import 'package:app/domain/data_source_config.dart';
import 'package:app/domain/get_recent_search_queries_use_case.dart';
import 'package:app/domain/product_feature.dart';
import 'package:app/domain/search_query_identity.dart';
import 'package:app/feature/not_found/no_media_source_screen.dart';
import 'package:app/feature/search/bloc/search_bloc.dart';
import 'package:app/feature/search/bloc/search_result_bloc.dart';
import 'package:app/feature/search/app_search_anchor.dart';
import 'package:app/feature/search/search_result_screen.dart';
import 'package:app/feature/search/search_screen.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/providers/service_source_providers.dart';
import 'package:app/routing/router.dart';
import 'package:app/routing/routes.dart';
import 'package:app/ui/video_card.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart' hide Page;
import 'package:model/model.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

// ---------------------------------------------------------------------------
// Fakes
// ---------------------------------------------------------------------------

/// 单订阅的 UserData 流：被订阅时先发当前值，随后转发 [emit] 推送的值。
///
/// 用单订阅的 [StreamController] 而不是 `Stream.multi`，是因为后者的
/// `MultiStreamController.close()` 与订阅者的取消回调在 teardown 阶段会与
/// 事件派发交错，触发 `Bad state: Cannot add event while adding stream`。
class FakeUserDataRepository({UserData initial = const UserData()})
    implements UserDataRepository {
  this : _current = initial {
    // 挂上监听后立即补发当前值：单订阅流不会为新订阅者重放。
    _controller.onListen = () => _controller.add(_current);
  }

  final _controller = StreamController<UserData>(sync: true);
  UserData _current;

  @override
  Stream<UserData> get data => _controller.stream;

  void emit(UserData userData) {
    _current = userData;
    if (_controller.isClosed || !_controller.hasListener) return;
    _controller.add(userData);
  }

  @override
  Future<Result<void, Exception>> setSourceId(String sourceId) async {
    emit(_current.copyWith(sourceId: sourceId));
    return const Result.success(null);
  }

  @override
  Future<Result<void, Exception>> setDynamicColorPreference(bool value) async =>
      const Result.success(null);

  @override
  Future<Result<void, Exception>> setThemeConfig(
    ThemeConfig themeConfig,
  ) async => const Result.success(null);

  @override
  Future<Result<void, Exception>> setFontScale(double fontScale) async =>
      const Result.success(null);

  Future<void> dispose() => _controller.close();
}

/// 一次性返回 [UserData] 后保持打开的仓库，不给测试留下需关闭的 broadcast 流。
class _EmptyUserDataRepository() implements UserDataRepository {
  @override
  Stream<UserData> get data => Stream<UserData>.value(const UserData());

  @override
  Future<Result<void, Exception>> setSourceId(String sourceId) async =>
      const Result.success(null);

  @override
  Future<Result<void, Exception>> setDynamicColorPreference(bool value) async =>
      const Result.success(null);

  @override
  Future<Result<void, Exception>> setThemeConfig(
    ThemeConfig themeConfig,
  ) async => const Result.success(null);

  @override
  Future<Result<void, Exception>> setFontScale(double fontScale) async =>
      const Result.success(null);
}

/// 最小可用的 [PreferencesDataSource]：[SearchBloc] 构造器要求它，但本组测试
/// 不触碰偏好读写，全部返回默认值。
class _FakePreferencesDataSource() implements PreferencesDataSource {
  @override
  Future<Result<T, Exception>> get<T>(PreferencesKey<T> key) async =>
      Result.success(key.defaultValue);

  @override
  Future<Result<void, Exception>> set<T>(
    PreferencesKey<T> prefKey,
    T? value,
  ) async => const Result.success(null);

  @override
  Stream<UserData> get data => const Stream<UserData>.empty();

  @override
  void dispose() {}

  @override
  Stream<T> streamOf<T>(PreferencesKey<T> key) => Stream<T>.empty();

  @override
  Stream<T> streamOfSet<T>(PreferencesKeySet<T> keySet) => Stream<T>.empty();
}

/// 最小可用的 [MediaSource]：只声明 id/name，不提供任何可选能力。
class FakeMediaSource(final String _id) extends MediaSource {
  @override
  String get id => _id;

  @override
  SourceCapabilities get capabilities => const SourceCapabilities();
}

/// 提供 suggest 能力的 [MediaSource]。
class SuggestCapableMediaSource(final String _id) extends MediaSource {
  final _suggest = _RecordingSuggestDataSource(_id);

  @override
  String get id => _id;

  @override
  SourceCapabilities get capabilities =>
      SourceCapabilities(search: SearchCapabilities(suggest: _suggest));
}

class _StubLiveDetailSource()
    implements LiveRoomDetailRemoteDataSource, LiveRoomStreamRemoteDataSource {
  @override
  String get sourceId => 'live';

  @override
  Future<Result<LiveRoomDetail, Exception>> getLiveRoomDetail(int roomId) =>
      throw UnimplementedError();

  @override
  Future<Result<MediaStream, Exception>> getLiveRoomStream(
    int roomId, {
    int? preferQn,
  }) => throw UnimplementedError();
}

/// 提供直播能力的 [MediaSource]，用于直播路由的能力降级测试。
class LiveCapableMediaSource(final String _id) extends MediaSource {
  @override
  String get id => _id;

  @override
  SourceCapabilities get capabilities => SourceCapabilities(
    live: LiveCapabilities(
      detail: _StubLiveDetailSource(),
      stream: _StubLiveDetailSource(),
    ),
  );
}

/// 空结果仓库：让搜索结果页建出对应的结果 tab，而不触发网络。
class _EmptySearchRepository<T>() implements SearchContentsRepository<T> {
  @override
  List<FilterGroup> get filters => const [];

  @override
  List<SortOption> get sortOptions => const [];

  @override
  Future<PagedResult<T>> search(SearchQuery searchQuery) async =>
      Result.success(Page<T>(data: const [], number: 1, totalPages: 1));
}

class _RecordingSuggestDataSource(final String _sourceId)
    extends SearchSuggestRemoteDataSource {
  @override
  String get sourceId => _sourceId;

  @override
  Future<Result<List<String>, Exception>> getSuggests(String query) async =>
      Result.success(const <String>[]);
}

/// 记录 [getRecentSearchQueries] 被订阅的次数，用于验证 `MonitorRecentSearches`
/// 是否被下发。
///
/// 用 broadcast 模拟真实 DAO 的 watch：首页和搜索入口各有一个 [SearchBloc]，
/// 会同时订阅同一仓库。
class RecordingRecentSearchRepository() implements RecentSearchQueryRepository {
  this {
    _controller.onListen = () {
      if (!_controller.isClosed) _controller.add(const []);
    };
  }

  final _controller = StreamController<List<RecentSearchQuery>>.broadcast();
  int watchCount = 0;

  @override
  Future<void> insertOrReplaceRecentSearch(String searchQuery) async {}

  @override
  Future<void> clearRecentSearchQueries() async {}

  @override
  Stream<List<RecentSearchQuery>> getRecentSearchQueries(int limit) {
    watchCount++;
    return _controller.stream;
  }

  @override
  Future<void> deleteOldSearchQueries(int retentionDays) async {}

  @override
  Future<void> deleteRecentSearchQuery(String query) async {}

  Future<void> dispose() => _controller.close();
}

// ---------------------------------------------------------------------------
// Test doubles mirroring router.dart private assembly
// ---------------------------------------------------------------------------

/// 与 router.dart 私有 `_ScopedSourceBuilder` 语义相同：从 [AppBloc] 取
/// `userData.sourceId`，经目录解析后注入 [ServiceSourceProviders]；无源时渲染
/// [NoMediaSourceScreen]。`keyPrefix` 决定 ValueKey，切换数据源时按分支重建。
class const TestScopedSource({
  super.key,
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

/// 与 router.dart 私有 `_withSearchBloc` 语义相同：联想可选，本地历史始终
/// 可用，因此即使没有 suggest 能力也建 [SearchBloc]。
Widget testWithSearchBloc(BuildContext context, Widget child) {
  return BlocProvider<SearchBloc>(
    create: (context) => SearchBloc(
      searchSuggestRepository: context.read<SearchSuggestRepository?>(),
      recentSearchQueryRepository: context.read(),
      getRentSearchQueriesUseCase: context.read(),
      preferences: context.read(),
    )..add(MonitorRecentSearches()),
    child: child,
  );
}

/// 探测子树里有没有 [SearchBloc]，并渲染一个 [SearchScreen]。
///
/// [SearchScreen] 自带 Scaffold，只能作为整页渲染；把它塞进 Column 会拿到
/// 无界高度约束并溢出。这里用 [Stack] 叠在探测文字之上取样，屏幕尺寸由
/// 最外层 Scaffold 提供。
class const SearchEntryProbe({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final hasBloc = _probeSearchBloc(context);
    return testWithSearchBloc(
      context,
      Builder(
        builder: (inner) => Scaffold(
          body: Stack(
            children: [
              const Positioned.fill(child: SearchScreen(onSearch: _noopSearch)),
              Positioned(
                top: 0,
                left: 0,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('hasSearchBloc=$hasBloc'),
                    Text(
                      'innerHasSearchBloc='
                      '${_probeSearchBloc(inner)}',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 安全探测 SearchBloc：使用 context.read 会抛异常，改为手动遍历 Elementary。
  static bool _probeSearchBloc(BuildContext context) {
    try {
      return context.read<SearchBloc?>() != null;
    } on ProviderNotFoundException {
      return false;
    }
  }
}

void _noopSearch(String _) {}

/// 自带清理的测试外壳：repository 与 bloc 随树销毁，避免手动 dispose 的 teardown 竞态。
class const _TestWrapper({
  required final FakeUserDataRepository repository,
  required final AppBloc appBloc,
  required final MediaSourceCatalog catalog,
  required final Widget child,
  final List<SingleChildWidget> extraProviders = const [],
}) extends StatefulWidget {
  @override
  State<_TestWrapper> createState() => _TestWrapperState();
}

class _TestWrapperState() extends State<_TestWrapper> {
  late final RecordingRecentSearchRepository _recent;
  late final _FakePreferencesDataSource _preferences;

  @override
  void initState() {
    super.initState();
    // 与组合根一致：搜索历史与偏好是全局 provider，搜索入口无论来源是否
    // 支持联想都要读它们。
    _recent = RecordingRecentSearchRepository();
    _preferences = _FakePreferencesDataSource();
  }

  @override
  void dispose() {
    // 按 LIFO：先关 bloc（内部 emit.forEach 订阅），再关 repository
    widget.appBloc.close();
    widget.repository.dispose();
    _recent.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [BlocProvider<AppBloc>.value(value: widget.appBloc)],
      child: MultiProvider(
        providers: [
          Provider<MediaSourceCatalog>.value(value: widget.catalog),
          RepositoryProvider<RecentSearchQueryRepository>.value(value: _recent),
          Provider<GetRecentSearchQueriesUseCase>.value(
            value: GetRecentSearchQueriesUseCase(
              recentSearchQueryRepository: _recent,
            ),
          ),
          Provider<PreferencesDataSource>.value(value: _preferences),
          ...widget.extraProviders,
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: widget.child,
        ),
      ),
    );
  }
}

/// Router 专用外壳：不需要 FakeUserDataRepository 时使用（如 _EmptyUserDataRepository）
class const _RouterTestWrapper({
  required final AppBloc appBloc,
  required final MediaSourceCatalog catalog,
  required final GoRouter router,
  final List<SingleChildWidget> extraProviders = const [],
  final Locale locale = const Locale('en'),
}) extends StatefulWidget {
  @override
  State<_RouterTestWrapper> createState() => _RouterTestWrapperState();
}

class _RouterTestWrapperState() extends State<_RouterTestWrapper> {
  late final RecordingRecentSearchRepository _recent;
  late final _FakePreferencesDataSource _preferences;

  @override
  void initState() {
    super.initState();
    // 与组合根一致：搜索历史与偏好是全局 provider，结果页即使没有联想能力
    // 也要能建 SearchBloc 读取本地历史。
    _recent = RecordingRecentSearchRepository();
    _preferences = _FakePreferencesDataSource();
  }

  @override
  void dispose() {
    widget.appBloc.close();
    widget.router.dispose();
    _recent.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [BlocProvider<AppBloc>.value(value: widget.appBloc)],
      child: MultiProvider(
        providers: [
          Provider<MediaSourceCatalog>.value(value: widget.catalog),
          RepositoryProvider<RecentSearchQueryRepository>.value(value: _recent),
          Provider<GetRecentSearchQueriesUseCase>.value(
            value: GetRecentSearchQueriesUseCase(
              recentSearchQueryRepository: _recent,
            ),
          ),
          Provider<PreferencesDataSource>.value(value: _preferences),
          ...widget.extraProviders,
        ],
        child: MaterialApp.router(
          routerConfig: widget.router,
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: widget.locale,
        ),
      ),
    );
  }
}

Key? _sourceProviderKey(WidgetTester tester) {
  final providers = tester
      .widgetList<ServiceSourceProviders>(find.byType(ServiceSourceProviders))
      .toList();
  return providers.firstOrNull?.key;
}

Widget _probeBuilder(BuildContext context) => const SearchEntryProbe();

/// 两条分支的最小测试路由：builder 复用 [TestScopedSource]。
GoRouter _twoBranchRouter({required WidgetBuilder branchBuilder}) {
  return GoRouter(
    initialLocation: '/home',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, _, navigationShell) => navigationShell,
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (_, _) =>
                    TestScopedSource(keyPrefix: 'home', builder: branchBuilder),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/search_entry',
                builder: (_, _) => TestScopedSource(
                  keyPrefix: 'search',
                  builder: branchBuilder,
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

/// 路由级空间页测试用的最小创作者资料仓库。
class _StubCreatorProfileRepository() implements CreatorProfileRepository {
  @override
  Future<Result<CreatorProfile, Exception>> getProfile(String id) async =>
      Result.success(CreatorProfile(id: id, name: 'Creator'));
}

/// 路由级空间页测试用的最小频道投稿仓库：固定返回一条视频。
class _StubChannelVideosRepository() implements ChannelVideosRepository {
  @override
  Future<Result<Page<VideoModel>, Exception>> fetchVideos({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  }) async => Result.success(
    Page<VideoModel>(
      number: page,
      totalPages: 1,
      data: [
        VideoModel(id: 'v1', title: 'Video v1', url: 'https://example.com/v1'),
      ],
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // -------------------------------------------------------------------------
  // logRoutingException 脱敏
  // -------------------------------------------------------------------------
  group('logRoutingException', () {
    GoRouterState stateFor(String location) {
      final uri = Uri.parse(location);
      return GoRouterState(
        router.configuration,
        uri: uri,
        matchedLocation: uri.path,
        fullPath: uri.path,
        pathParameters: const <String, String>{},
        pageKey: const ValueKey<String>('page'),
      );
    }

    test('keeps only the path, dropping sensitive query and fragment', () {
      final state = stateFor(
        '/unknown/video?token=secret&mid=123#fragment-secret',
      );

      final sanitized = sanitizedRoutingPath(state);

      expect(sanitized, '/unknown/video');
      for (final secret in <String>['secret', 'mid=123', 'fragment-secret']) {
        expect(sanitized, isNot(contains(secret)));
      }
    });

    test('omits the query string entirely for a root path', () {
      final sanitized = sanitizedRoutingPath(
        stateFor('/search?keyword=bob&token=secret'),
      );

      expect(sanitized, '/search');
      expect(sanitized, isNot(contains('bob')));
      expect(sanitized, isNot(contains('secret')));
    });

    test(
      'logRoutingException emits one SEVERE record on the Router logger',
      () {
        final records = <LogRecord>[];
        const expected = 'Routing exception for path: /unknown/video';
        final subscription = Logger('Router').onRecord
            .where((record) => record.message == expected)
            .listen(records.add);
        addTearDown(subscription.cancel);

        logRoutingException(
          stateFor('/unknown/video?token=secret&mid=123#fragment-secret'),
        );

        expect(records, hasLength(1));
        final record = records.single;
        expect(record.level, Level.SEVERE);
        expect(record.loggerName, 'Router');
        expect(record.error, isNull);
        expect(record.stackTrace, isNull);
        expect(record.object, isNull);
        expect(record.message, isNot(contains('secret')));
      },
    );
  });

  // -------------------------------------------------------------------------
  // 结果页内细化搜索
  // -------------------------------------------------------------------------
  group('search result navigation', () {
    testWidgets('back from results returns to the search entry', (
      tester,
    ) async {
      final appBloc = AppBloc(userDataRepository: FakeUserDataRepository());
      final catalog = MediaSourceCatalog([
        MediaSourceDefinition(
          id: 'source_a',
          fallbackName: 'A',
          create: () => FakeMediaSource('source_a'),
        ),
      ]);
      final testRouter = GoRouter(
        initialLocation: '/search_entry',
        routes: [
          GoRoute(
            path: '/search_entry',
            builder: (context, _) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => context.navigateToSearchResult(
                    'alpha',
                    source: 'source_a',
                  ),
                  child: const Text('open results'),
                ),
              ),
            ),
          ),
          $searchRouteData,
        ],
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<VideoSearchRepository>.value(
              value: _EmptySearchRepository<VideoModel>(),
            ),
          ],
          child: _RouterTestWrapper(
            appBloc: appBloc,
            catalog: catalog,
            router: testRouter,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('open results'));
      await tester.pumpAndSettle();
      expect(find.byType(SearchResultScreen), findsOneWidget);

      // 结果页的返回按钮必须真的退栈，而不是静默失败（#842）。
      await tester.tap(find.byIcon(AppIcons.back));
      await tester.pumpAndSettle();
      expect(find.byType(SearchResultScreen), findsNothing);
      expect(find.text('open results'), findsOneWidget);
    });

    testWidgets('cold start on results returns to the search entry', (
      tester,
    ) async {
      // 深链冷启动时结果页就是栈底：`pop` 无处可退，返回键会变成死键（#1196）。
      final appBloc = AppBloc(userDataRepository: FakeUserDataRepository());
      final catalog = MediaSourceCatalog([
        MediaSourceDefinition(
          id: 'source_a',
          fallbackName: 'A',
          create: () => FakeMediaSource('source_a'),
        ),
      ]);
      final testRouter = GoRouter(
        initialLocation: '/search?keyword=alpha&source=source_a',
        routes: [
          GoRoute(
            path: Routes.searchEntry,
            builder: (_, _) => const Scaffold(body: Text('search entry')),
          ),
          $searchRouteData,
        ],
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<VideoSearchRepository>.value(
              value: _EmptySearchRepository<VideoModel>(),
            ),
          ],
          child: _RouterTestWrapper(
            appBloc: appBloc,
            catalog: catalog,
            router: testRouter,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SearchResultScreen), findsOneWidget);

      await tester.tap(find.byIcon(AppIcons.back));
      await tester.pumpAndSettle();

      expect(find.byType(SearchResultScreen), findsNothing);
      expect(find.text('search entry'), findsOneWidget);
    });

    testWidgets('each result tab gets its own source and search kind', (
      tester,
    ) async {
      final appBloc = AppBloc(userDataRepository: FakeUserDataRepository());
      final catalog = MediaSourceCatalog([
        MediaSourceDefinition(
          id: 'source_a',
          fallbackName: 'A',
          create: () => FakeMediaSource('source_a'),
        ),
      ]);
      final testRouter = GoRouter(
        initialLocation: '/search_entry',
        routes: [
          GoRoute(
            path: '/search_entry',
            builder: (context, _) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () =>
                      SearchRouteData(keyword: 'alpha').push(context),
                  child: const Text('open results'),
                ),
              ),
            ),
          ),
          $searchRouteData,
        ],
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<VideoSearchRepository>.value(
              value: _EmptySearchRepository<VideoModel>(),
            ),
            Provider<CreatorProfileSearchRepository>.value(
              value: _EmptySearchRepository<CreatorProfile>(),
            ),
            Provider<LiveRoomSearchRepository>.value(
              value: _EmptySearchRepository<LiveRoomModel>(),
            ),
          ],
          child: _RouterTestWrapper(
            appBloc: appBloc,
            catalog: catalog,
            router: testRouter,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('open results'));
      await tester.pumpAndSettle();

      // 组合点显式给出类别与来源：泛型 bloc 不得靠 runtimeType 猜是哪一类结果。
      final context = tester.element(find.byType(SearchResultScreen));
      final identities = [
        (SearchKind.video, context.read<SearchResultBloc<VideoModel>>()),
        (SearchKind.channel, context.read<SearchResultBloc<CreatorProfile>>()),
        (SearchKind.live, context.read<SearchResultBloc<LiveRoomModel>>()),
      ];
      for (final (kind, bloc) in identities) {
        expect(bloc.state.searchKind, kind);
        expect(bloc.state.sourceId, 'source_a');
        expect(bloc.state.desiredQueryIdentity.searchKind, kind);
        expect(bloc.state.desiredQueryIdentity.sourceId, 'source_a');
      }
    });

    testWidgets('refining a search replaces the results page', (tester) async {
      final appBloc = AppBloc(userDataRepository: FakeUserDataRepository());
      final catalog = MediaSourceCatalog([
        MediaSourceDefinition(
          id: 'source_a',
          fallbackName: 'A',
          create: () => FakeMediaSource('source_a'),
        ),
      ]);
      final testRouter = GoRouter(
        initialLocation: '/search_entry',
        routes: [
          GoRoute(
            path: '/search_entry',
            builder: (context, _) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () =>
                      SearchRouteData(keyword: 'alpha').push(context),
                  child: const Text('open results'),
                ),
              ),
            ),
          ),
          $searchRouteData,
        ],
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<VideoSearchRepository>.value(
              value: _EmptySearchRepository<VideoModel>(),
            ),
          ],
          child: _RouterTestWrapper(
            appBloc: appBloc,
            catalog: catalog,
            router: testRouter,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('open results'));
      await tester.pumpAndSettle();
      expect(find.byType(SearchResultScreen), findsOneWidget);

      tester
          .widget<AppSearchAnchor>(find.byType(AppSearchAnchor))
          .onSearch('beta');
      await tester.pumpAndSettle();

      // 栈深不增长：细化搜索替换当前结果页，而不是再压一层。
      expect(
        testRouter.routerDelegate.currentConfiguration.matches,
        hasLength(2),
      );
      expect(
        tester
            .widget<AppSearchAnchor>(find.byType(AppSearchAnchor))
            .initialQuery,
        'beta',
      );

      // 一次返回即离开结果页，不会落到上一个查询词的结果页。
      testRouter.pop();
      await tester.pumpAndSettle();
      expect(find.byType(SearchResultScreen), findsNothing);
      expect(find.text('open results'), findsOneWidget);
    });

    testWidgets(
      'submitting a new query from the results bar replaces the page without crashing (#853)',
      (tester) async {
        final appBloc = AppBloc(userDataRepository: FakeUserDataRepository());
        final catalog = MediaSourceCatalog([
          MediaSourceDefinition(
            id: 'source_a',
            fallbackName: 'A',
            create: () => FakeMediaSource('source_a'),
          ),
        ]);
        final testRouter = GoRouter(
          initialLocation: '/search_entry',
          routes: [
            GoRoute(
              path: '/search_entry',
              builder: (context, _) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () =>
                        SearchRouteData(keyword: 'alpha').push(context),
                    child: const Text('open results'),
                  ),
                ),
              ),
            ),
            $searchRouteData,
          ],
        );

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              Provider<VideoSearchRepository>.value(
                value: _EmptySearchRepository<VideoModel>(),
              ),
            ],
            child: _RouterTestWrapper(
              appBloc: appBloc,
              catalog: catalog,
              router: testRouter,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('open results'));
        await tester.pumpAndSettle();
        expect(find.byType(SearchResultScreen), findsOneWidget);

        // 点结果页顶部搜索框打开建议浮层，再从浮层输入框提交新关键词。
        await tester.tap(find.byType(TextField).first);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'beta');
        await tester.pumpAndSettle();
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();

        // 若在浮层收起动画结束前就 dispose 掉 SearchController，浮层会拿已
        // 销毁的 controller 重建，抛 “SearchController was used after being
        // disposed”，并连带触发 `_dependents.isEmpty` 断言失败（#853）。
        expect(tester.takeException(), isNull);
        expect(find.byType(SearchResultScreen), findsOneWidget);
        expect(
          testRouter.routerDelegate.currentConfiguration.matches,
          hasLength(2),
        );
        expect(
          tester
              .widget<AppSearchAnchor>(find.byType(AppSearchAnchor))
              .initialQuery,
          'beta',
        );
      },
    );
  });

  testWidgets('results render when the source has no search capability', (
    tester,
  ) async {
    final appBloc = AppBloc(userDataRepository: FakeUserDataRepository());
    final catalog = MediaSourceCatalog([
      MediaSourceDefinition(
        id: 'plain',
        fallbackName: 'Plain',
        create: () => FakeMediaSource('plain'),
      ),
    ]);
    final router = GoRouter(
      initialLocation: '/search?keyword=alpha',
      routes: [$searchRouteData],
    );

    await tester.pumpWidget(
      _RouterTestWrapper(appBloc: appBloc, catalog: catalog, router: router),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SearchResultScreen), findsOneWidget);
    expect(
      find.byWidgetPredicate((widget) => widget is BlocProvider<SearchBloc>),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  // -------------------------------------------------------------------------
  // 无可用数据源 → NoMediaSourceScreen
  // -------------------------------------------------------------------------
  group('no available media source', () {
    testWidgets('home and search entries both degrade to NoMediaSourceScreen', (
      tester,
    ) async {
      final appBlc = AppBloc(userDataRepository: _EmptyUserDataRepository());
      final catalog = MediaSourceCatalog(const []);
      final testRouter = _twoBranchRouter(branchBuilder: _probeBuilder);

      await tester.pumpWidget(
        _RouterTestWrapper(
          appBloc: appBlc,
          catalog: catalog,
          router: testRouter,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NoMediaSourceScreen), findsOneWidget);
      expect(find.textContaining('hasSearchBloc='), findsNothing);

      testRouter.go('/search_entry');
      await tester.pumpAndSettle();

      expect(find.byType(NoMediaSourceScreen), findsOneWidget);
      expect(find.textContaining('hasSearchBloc='), findsNothing);
    });

    testWidgets('missing-source route branch renders the localized body', (
      tester,
    ) async {
      final appBloc = AppBloc(userDataRepository: _EmptyUserDataRepository());
      final catalog = MediaSourceCatalog(const []);
      final testRouter = _twoBranchRouter(branchBuilder: _probeBuilder);

      await tester.pumpWidget(
        _RouterTestWrapper(
          appBloc: appBloc,
          catalog: catalog,
          router: testRouter,
          locale: const Locale('zh'),
        ),
      );
      await tester.pumpAndSettle();

      // The route branch (no resolvable source) must render the translated
      // body, not the previous hardcoded English default.
      expect(find.byType(NoMediaSourceScreen), findsOneWidget);
      expect(
        find.text(
          lookupAppLocalizations(const Locale('zh')).sourceUnavailableBody,
        ),
        findsOneWidget,
      );
      expect(find.text('No media source available'), findsNothing);
    });
  });

  // -------------------------------------------------------------------------
  // 数据源切换 → 子树按 ValueKey 重建
  // -------------------------------------------------------------------------
  group('source switch rebuild', () {
    testWidgets('sourceId change swaps the ServiceSourceProviders key', (
      tester,
    ) async {
      final repository = FakeUserDataRepository();
      final appBloc = AppBloc(userDataRepository: repository);
      final catalog = MediaSourceCatalog([
        MediaSourceDefinition(
          id: 'source_a',
          fallbackName: 'A',
          create: () => FakeMediaSource('source_a'),
        ),
        MediaSourceDefinition(
          id: 'source_b',
          fallbackName: 'B',
          create: () => FakeMediaSource('source_b'),
        ),
      ]);

      await tester.pumpWidget(
        _TestWrapper(
          repository: repository,
          appBloc: appBloc,
          catalog: catalog,
          child: const TestScopedSource(
            keyPrefix: 'home',
            builder: _probeBuilder,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_sourceProviderKey(tester), const ValueKey('home:source_a'));

      repository.emit(const UserData(sourceId: 'source_b'));
      await tester.pumpAndSettle();

      expect(_sourceProviderKey(tester), const ValueKey('home:source_b'));
    });

    testWidgets('home and search branches carry distinct key prefixes', (
      tester,
    ) async {
      final repository = FakeUserDataRepository();
      final appBloc = AppBloc(userDataRepository: repository);
      final catalog = MediaSourceCatalog([
        MediaSourceDefinition(
          id: 'source_a',
          fallbackName: 'A',
          create: () => FakeMediaSource('source_a'),
        ),
      ]);
      final testRouter = _twoBranchRouter(branchBuilder: _probeBuilder);

      await tester.pumpWidget(
        _TestWrapper(
          repository: repository,
          appBloc: appBloc,
          catalog: catalog,
          child: Router.withConfig(config: testRouter),
        ),
      );
      await tester.pumpAndSettle();

      // IndexedStack 会把非活动分支移出命中测试与 find 的可见树，所以先在有
      // 效分支上取 key，再切到另一分支取一次：两个前缀都必须各自出现一次。
      Set<Key?> activeKeys() => tester
          .widgetList<ServiceSourceProviders>(
            find.byType(ServiceSourceProviders),
          )
          .map((provider) => provider.key)
          .toSet();

      expect(activeKeys(), contains(const ValueKey('home:source_a')));

      testRouter.go('/search_entry');
      await tester.pumpAndSettle();

      expect(activeKeys(), contains(const ValueKey('search:source_a')));
    });
  });

  // -------------------------------------------------------------------------
  // 搜索建议能力降级
  // -------------------------------------------------------------------------
  group('search suggest capability degradation', () {
    testWidgets('local history survives without suggest capability', (
      tester,
    ) async {
      final repository = FakeUserDataRepository();
      final appBloc = AppBloc(userDataRepository: repository);
      final catalog = MediaSourceCatalog([
        MediaSourceDefinition(
          id: 'no_suggest',
          fallbackName: 'No suggest',
          create: () => FakeMediaSource('no_suggest'),
        ),
      ]);
      final recent = RecordingRecentSearchRepository();
      addTearDown(recent.dispose);

      await tester.pumpWidget(
        _TestWrapper(
          repository: repository,
          appBloc: appBloc,
          catalog: catalog,
          extraProviders: [
            RepositoryProvider<RecentSearchQueryRepository>.value(
              value: recent,
            ),
            Provider<GetRecentSearchQueriesUseCase>.value(
              value: GetRecentSearchQueriesUseCase(
                recentSearchQueryRepository: recent,
              ),
            ),
            Provider<PreferencesDataSource>.value(
              value: _FakePreferencesDataSource(),
            ),
          ],
          child: const TestScopedSource(
            keyPrefix: 'search',
            builder: _probeBuilder,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('hasSearchBloc=false'), findsOneWidget);
      expect(find.text('innerHasSearchBloc=true'), findsOneWidget);
      expect(recent.watchCount, greaterThan(0));
      expect(find.byType(SearchScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SearchBloc is provided and monitors history with capability', (
      tester,
    ) async {
      final repository = FakeUserDataRepository();
      final appBloc = AppBloc(userDataRepository: repository);
      final source = SuggestCapableMediaSource('with_suggest');
      final catalog = MediaSourceCatalog([
        MediaSourceDefinition(
          id: 'with_suggest',
          fallbackName: 'With suggest',
          create: () => source,
        ),
      ]);
      final recent = RecordingRecentSearchRepository();
      addTearDown(recent.dispose);
      final preferences = _FakePreferencesDataSource();

      await tester.pumpWidget(
        _TestWrapper(
          repository: repository,
          appBloc: appBloc,
          catalog: catalog,
          extraProviders: [
            RepositoryProvider<RecentSearchQueryRepository>.value(
              value: recent,
            ),
            RepositoryProvider<SearchSuggestRepository>.value(
              value: AppSearchSuggestRepository(
                source.capabilities.search.suggest!,
              ),
            ),
            Provider<GetRecentSearchQueriesUseCase>.value(
              value: GetRecentSearchQueriesUseCase(
                recentSearchQueryRepository: recent,
              ),
            ),
            Provider<PreferencesDataSource>.value(value: preferences),
          ],
          child: const TestScopedSource(
            keyPrefix: 'search',
            builder: _probeBuilder,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('innerHasSearchBloc=true'), findsOneWidget);
      expect(recent.watchCount, greaterThan(0));
      expect(tester.takeException(), isNull);
    });
  });

  // -------------------------------------------------------------------------
  // 直播能力降级
  // -------------------------------------------------------------------------
  group('live capability degradation', () {
    testWidgets('live route degrades when live view is disabled', (
      tester,
    ) async {
      final appBloc = AppBloc(userDataRepository: FakeUserDataRepository());
      final catalog = MediaSourceCatalog([
        MediaSourceDefinition(
          id: 'live',
          fallbackName: 'Live',
          create: () => LiveCapableMediaSource('live'),
        ),
      ]);
      final router = GoRouter(
        initialLocation: '/live/1',
        routes: [$liveRouteData],
      );

      await tester.pumpWidget(
        _RouterTestWrapper(
          appBloc: appBloc,
          catalog: catalog,
          router: router,
          extraProviders: [
            Provider<DataSourceConfig>.value(
              value: DataSourceConfig().withFeatureEnabled(
                sourceId: 'live',
                feature: ProductFeature.liveView,
                enabled: false,
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NoMediaSourceScreen), findsOneWidget);
      expect(
        find.text('Live viewing is unavailable for this source'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  // -------------------------------------------------------------------------
  // 创作者页视频卡导航
  // -------------------------------------------------------------------------
  group('space route video navigation', () {
    testWidgets('tapping a creator video card navigates to the video route', (
      tester,
    ) async {
      final appBloc = AppBloc(userDataRepository: FakeUserDataRepository());
      final catalog = MediaSourceCatalog([
        MediaSourceDefinition(
          id: 'source_a',
          fallbackName: 'A',
          create: () => FakeMediaSource('source_a'),
        ),
      ]);
      final testRouter = GoRouter(
        initialLocation: '/space/creator-1',
        routes: [
          GoRoute(
            path: '/space/:mid',
            builder: (context, state) => SpaceRouteData(
              mid: state.pathParameters['mid']!,
              source: 'source_a',
            ).build(context, state),
          ),
          GoRoute(
            path: '/video/:id',
            builder: (_, state) =>
                Scaffold(body: Text('video ${state.pathParameters['id']}')),
          ),
        ],
      );

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<CreatorProfileRepository>.value(
              value: _StubCreatorProfileRepository(),
            ),
            RepositoryProvider<ChannelVideosRepository>.value(
              value: _StubChannelVideosRepository(),
            ),
          ],
          child: _RouterTestWrapper(
            appBloc: appBloc,
            catalog: catalog,
            router: testRouter,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(VideoCard), findsOneWidget);

      await tester.tap(find.byType(VideoCard));
      await tester.pumpAndSettle();

      expect(find.text('video v1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
