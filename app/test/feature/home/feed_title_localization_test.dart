import 'dart:async';
import 'dart:convert';

import 'package:app/data/repository/user_data/user_data_repository.dart';
import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/feature/home/bloc/home_bloc.dart';
import 'package:app/feature/home/home_config_editor_screen.dart';
import 'package:app/feature/home/home_screen.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/feed_title_provider.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:data/data.dart' hide Page;
import 'package:data/data.dart' as data show Page;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youtube/youtube.dart';

// 数据层标题故意用中文：这正是 #778 的场景，英文界面下不能再渲染它们。
class _FakeVideoFeed({
  @override required final String id,
  @override required final String title,
}) implements VideoFeedRemoteDataSource {
  @override
  bool get isRanked => false;

  @override
  String get sourceId => 'bilibili';

  @override
  Future<Result<data.Page<VideoModel>, Exception>> fetchFeed({
    int? pageKey,
  }) async => Result.success(
    data.Page<VideoModel>(number: pageKey ?? 1, totalPages: 1, data: const []),
  );
}

class _FakeLiveFeed({
  @override required final String id,
  @override required final String title,
}) implements LiveRoomFeedRemoteDataSource {
  @override
  String get sourceId => 'bilibili';

  @override
  Future<Result<data.Page<LiveRoomModel>, Exception>> fetchFeed({
    int? pageKey,
  }) async => Result.success(
    data.Page<LiveRoomModel>(
      number: pageKey ?? 1,
      totalPages: 1,
      data: const [],
    ),
  );
}

class _FakeMediaSource({
  @override required final String id,
  @override required final String name,
  @override
  final List<VideoFeedRemoteDataSource> videoFeedDataSources = const [],
  @override
  final List<LiveRoomFeedRemoteDataSource> liveRoomFeedDataSources = const [],
}) implements MediaSource {
  @override
  LiveRoomSearchRemoteDataSource? get liveRoomSearchDataSource => null;
  @override
  MediaStreamRemoteDataSource? get mediaStreamDataSource => null;
  @override
  LiveRoomDetailRemoteDataSource? get liveRoomDetailDataSource => null;
  @override
  AggregateSearchRemoteDataSource? get aggregateSearchDataSource => null;
  @override
  CreatorProfileSearchRemoteDataSource? get creatorProfileSearchDataSource =>
      null;
  @override
  CreatorProfileRemoteDataSource? get creatorProfileDataSource => null;
  @override
  VideoSearchRemoteDataSource? get videoSearchDataSource => null;
  @override
  SearchSuggestRemoteDataSource? get searchSuggestDataSource => null;
  @override
  VideoDetailRemoteDataSource? get videoDetailDataSource => null;
  @override
  DanmakuRemoteDataSource? get danmakuDataSource => null;
  @override
  LiveDanmakuRemoteDataSource? get liveDanmakuDataSource => null;
  @override
  VideoCommentRemoteDataSource? get videoCommentDataSource => null;
  @override
  VideoCommentRepliesRemoteDataSource? get videoCommentRepliesDataSource =>
      null;
  @override
  UserVideosRemoteDataSource? get userVideosDataSource => null;
  @override
  UserArticlesRemoteDataSource? get userArticlesDataSource => null;
  @override
  PlaylistContentRemoteDataSource? get playlistContentDataSource => null;
  @override
  ChannelPlaylistsRemoteDataSource? get channelPlaylistsDataSource => null;

  @override
  Future<void> close() async {}
}

class _FakeUserDataRepository() implements UserDataRepository {
  final _controller = StreamController<UserData>.broadcast();
  UserData _currentData = const UserData();

  @override
  Stream<UserData> get data => _controller.stream;

  @override
  Future<Result<void, Exception>> setSourceId(String sourceId) async {
    _currentData = _currentData.copyWith(sourceId: sourceId);
    _controller.add(_currentData);
    return const Result.success(null);
  }

  @override
  Future<Result<void, Exception>> setDynamicColorPreference(
    bool useDynamicColor,
  ) async => const Result.success(null);

  @override
  Future<Result<void, Exception>> setThemeConfig(
    ThemeConfig themeConfig,
  ) async => const Result.success(null);

  @override
  Future<Result<void, Exception>> setFontScale(double fontScale) async =>
      const Result.success(null);

  void dispose() => _controller.close();
}

/// Bilibili 形状的数据源：Feed 标题是数据层的中文快照，正是 #778 的场景。
final _bilibiliSource = _FakeMediaSource(
  id: 'bilibili',
  name: 'Bilibili',
  videoFeedDataSources: [
    _FakeVideoFeed(id: 'popular', title: '热门视频'),
    _FakeVideoFeed(id: 'ranking', title: '排行榜'),
  ],
  liveRoomFeedDataSources: [_FakeLiveFeed(id: 'live', title: '直播')],
);

final _persistedConfig = jsonEncode({
  'sources': {
    'bilibili': {
      'tabs': [
        {'id': 'popular', 'label': '热门视频', 'isVisible': true, 'sortOrder': 0},
        {'id': 'ranking', 'label': '排行榜', 'isVisible': true, 'sortOrder': 1},
        {'id': 'live', 'label': '直播', 'isVisible': true, 'sortOrder': 2},
      ],
      'mainTabId': 'popular',
    },
  },
  'gridColumnsPortrait': 2,
  'gridColumnsLandscape': 3,
});

Widget _app(
  Locale locale,
  Widget child, {
  HomeBloc? bloc,
  PreferencesDataSource? preferences,
  bool registerSourceDelegates = true,
}) {
  final home = bloc == null
      ? child
      : BlocProvider<HomeBloc>.value(value: bloc, child: child);
  final catalog = Provider<MediaSourceCatalog>.value(
    value: MediaSourceCatalog([
      MediaSourceDefinition(
        id: _bilibiliSource.id,
        name: _bilibiliSource.name,
        create: () => _bilibiliSource,
      ),
    ]),
    child: Provider<MediaSource>.value(
      value: _bilibiliSource,
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: [
          ...AppLocalizations.localizationsDelegates,
          if (registerSourceDelegates) ...sourceLocalizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    ),
  );
  if (preferences == null) return catalog;
  return Provider<PreferencesDataSource>.value(
    value: preferences,
    child: catalog,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PreferencesDataSource preferences;
  late _FakeUserDataRepository userDataRepository;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    preferences = PreferencesDataSource(
      sharedPreferences: SharedPreferencesAsync(),
    );
    userDataRepository = _FakeUserDataRepository();
  });

  tearDown(() {
    preferences.dispose();
    userDataRepository.dispose();
  });

  Future<void> pumpHomeScreen(WidgetTester tester, Locale locale) async {
    final bloc = HomeBloc(
      userDataRepository: userDataRepository,
      preferences: preferences,
      source: _bilibiliSource,
    );
    addTearDown(bloc.close);
    await tester.pumpWidget(
      _app(
        locale,
        HomeScreen(feedTitleResolver: feedTitleResolver),
        bloc: bloc,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  group('home feed tab labels follow the locale', () {
    testWidgets('English locale shows English labels, not the data titles', (
      tester,
    ) async {
      await pumpHomeScreen(tester, const Locale('en'));

      expect(find.text('Popular'), findsOneWidget);
      expect(find.text('Ranking'), findsOneWidget);
      expect(find.text('Live'), findsOneWidget);
      expect(find.text('热门视频'), findsNothing);
      expect(find.text('排行榜'), findsNothing);
      expect(find.text('直播'), findsNothing);
    });

    testWidgets('Chinese locale keeps the Chinese labels', (tester) async {
      await pumpHomeScreen(tester, const Locale('zh'));

      expect(find.text('热门视频'), findsOneWidget);
      expect(find.text('排行榜'), findsOneWidget);
      expect(find.text('直播'), findsOneWidget);
      expect(find.text('Popular'), findsNothing);
    });
  });

  group('home config editor tab labels follow the locale', () {
    Future<void> pumpEditor(WidgetTester tester, Locale locale) async {
      await preferences.set(PreferencesKey.homeConfig, _persistedConfig);
      await tester.pumpWidget(
        _app(
          locale,
          HomeConfigEditorScreen(feedTitleResolver: feedTitleResolver),
          preferences: preferences,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('English locale localizes persisted tab labels', (
      tester,
    ) async {
      await pumpEditor(tester, const Locale('en'));

      expect(find.text('Popular'), findsOneWidget);
      expect(find.text('Ranking'), findsOneWidget);
      expect(find.text('Live'), findsOneWidget);
      expect(find.text('热门视频'), findsNothing);
      expect(find.text('排行榜'), findsNothing);
      expect(find.text('直播'), findsNothing);
    });

    testWidgets('Chinese locale keeps the persisted Chinese labels', (
      tester,
    ) async {
      await pumpEditor(tester, const Locale('zh'));

      expect(find.text('热门视频'), findsOneWidget);
      expect(find.text('排行榜'), findsOneWidget);
      expect(find.text('直播'), findsOneWidget);
    });
  });

  group('MediaSourceFeedTitleResolver', () {
    testWidgets('localizes YouTube discovery feed titles by locale', (
      tester,
    ) async {
      final zhLocalizations = lookupYoutubeLocalizations(const Locale('zh'));
      final resolved = <String, String>{};
      for (final locale in [const Locale('en'), const Locale('zh')]) {
        await tester.pumpWidget(
          _app(
            locale,
            Builder(
              builder: (context) {
                for (final feedId in ['live', 'gaming', 'podcasts']) {
                  resolved['${locale.languageCode}:$feedId'] = feedTitleResolver
                      .resolve(
                        context,
                        sourceId: 'youtube',
                        feedId: feedId,
                        fallback: 'Fallback',
                      );
                }
                return const SizedBox.shrink();
              },
            ),
          ),
        );
      }

      expect(resolved['en:live'], 'Live');
      expect(resolved['en:gaming'], 'Gaming');
      expect(resolved['en:podcasts'], 'Podcasts');
      for (final feedId in ['live', 'gaming', 'podcasts']) {
        expect(resolved['zh:$feedId'], isNot('Fallback'));
        expect(resolved['zh:$feedId'], isNot(resolved['en:$feedId']));
        expect(resolved['zh:$feedId'], zhLocalizations.feedTitle(feedId));
      }
    });

    testWidgets('falls back to the data title for unknown feeds', (
      tester,
    ) async {
      late String resolved;
      await tester.pumpWidget(
        _app(
          const Locale('en'),
          Builder(
            builder: (context) {
              resolved = feedTitleResolver.resolve(
                context,
                sourceId: 'bilibili',
                feedId: 'unknown_feed',
                fallback: 'Fallback',
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(resolved, 'Fallback');
    });

    testWidgets('keeps the feed id stable while the copy follows the locale', (
      tester,
    ) async {
      final byLocale = <String, String>{};
      for (final locale in [const Locale('en'), const Locale('zh')]) {
        await tester.pumpWidget(
          _app(
            locale,
            Builder(
              builder: (context) {
                byLocale[locale.languageCode] = feedTitleResolver.resolve(
                  context,
                  sourceId: 'bilibili',
                  feedId: 'popular',
                  fallback: 'Fallback',
                );
                return const SizedBox.shrink();
              },
            ),
          ),
        );
      }

      expect(byLocale, {'en': 'Popular', 'zh': '热门视频'});
    });

    testWidgets('does not translate dynamic API titles', (tester) async {
      late List<String> resolved;
      await tester.pumpWidget(
        _app(
          const Locale('en'),
          Builder(
            builder: (context) {
              resolved = [
                // A dynamic title is not a feed id, even when it looks like an
                // ARB key, so it must pass through unchanged.
                feedTitleResolver.resolve(
                  context,
                  sourceId: 'bilibili',
                  feedId: 'feedTitlePopular',
                  fallback: 'Server-provided title',
                ),
                feedTitleResolver.resolve(
                  context,
                  sourceId: 'youtube',
                  feedId: 'dQw4w9WgXcQ',
                  fallback: 'Another server title',
                ),
                feedTitleResolver.resolve(
                  context,
                  sourceId: 'unknown_source',
                  feedId: 'popular',
                  fallback: 'Third server title',
                ),
              ];
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(resolved, [
        'Server-provided title',
        'Another server title',
        'Third server title',
      ]);
    });

    testWidgets('resolves the source fallback locale without its delegate', (
      tester,
    ) async {
      late String resolved;
      await tester.pumpWidget(
        _app(
          const Locale('en'),
          Builder(
            builder: (context) {
              resolved = feedTitleResolver.resolve(
                context,
                sourceId: 'bilibili',
                feedId: 'popular',
                fallback: 'Fallback',
              );
              return const SizedBox.shrink();
            },
          ),
          registerSourceDelegates: false,
        ),
      );

      // The active locale has no delegate, so the source's declared fallback
      // locale supplies the copy instead of the resolver crashing or losing it.
      expect(resolved, '热门视频');
    });
  });
}
