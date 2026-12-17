import 'package:app/app_scaffold.dart';
import 'package:app/data/repository/channel_playlists_repository.dart';
import 'package:app/data/repository/channel_videos_repository.dart';
import 'package:app/data/repository/creator_profile_repository.dart';
import 'package:app/data/repository/local_library_repository.dart';
import 'package:app/database/app_database.dart';
import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/feature/space/space_screen.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/l10n/localization_file/app_localizations_zh.dart';
import 'package:app/ui/common/rate_limit_retry.dart';
import 'package:app/ui/video_card.dart';
import 'package:bilibili/bilibili.dart';
import 'package:data/data.dart';
import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Page;
import 'package:model/model.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:app/design/design.dart';

import '../../helpers/source_localization.dart';

class const _TestMediaSource([@override final String id = 'test'])
    extends MediaSource {
  @override
  SourceCapabilities get capabilities => const SourceCapabilities();
}

/// 订阅写入失败时抛出带内部细节的异常，用来验证 UI 只显示通用原因。
class _FailingSubscriptionRepository({
  required super.bookmarksDao,
  required super.watchLaterDao,
  required super.subscriptionsDao,
  required super.playlistsDao,
}) extends LocalLibraryRepository {
  @override
  Future<void> setSubscription({
    required String sourceId,
    required CreatorProfile creator,
    required bool subscribed,
  }) async {
    throw Exception(
      'SqliteException(1): no such table: local_subscription, '
      'database is at /data/user/0/com.example.bili/app.sqlite',
    );
  }
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var attempt = 0; attempt < 200; attempt++) {
    if (condition()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  fail('condition not satisfied after 2 seconds');
}

Future<void> _waitForSubscription(
  WidgetTester tester,
  LocalLibraryRepository library, {
  required bool subscribed,
}) async {
  for (var attempt = 0; attempt < 200; attempt++) {
    final actual = await tester.runAsync(
      () => library.isSubscribed('test', 'creator-1'),
    );
    if (actual == subscribed) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  fail('subscription did not become $subscribed');
}

class const _RateLimited() implements RateLimitedFailure;

class _FakeCreatorProfileRepository(
  var Result<CreatorProfile, Exception> result,
) implements CreatorProfileRepository {
  String? requestedId;

  @override
  Future<Result<CreatorProfile, Exception>> getProfile(String id) async {
    requestedId = id;
    return result;
  }
}

class _FakeChannelVideosRepository(
  final Map<int, Result<Page<VideoModel>, Exception>> responses,
) implements ChannelVideosRepository {
  final List<String> requestedChannels = [];
  final List<int> requestedPages = [];

  @override
  Future<Result<Page<VideoModel>, Exception>> fetchVideos({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  }) async {
    requestedChannels.add(channelId);
    requestedPages.add(page);
    return responses[page] ??
        Result.success(
          Page<VideoModel>(number: page, totalPages: page, data: const []),
        );
  }
}

VideoModel _video(String id) =>
    VideoModel(id: id, title: 'Video $id', url: 'https://example.com/$id');

/// 每次调用都返回一个新的限流失败对象，模拟平台适配层每次拒绝都构造新实例。
class _AlwaysRateLimitedVideosRepository() implements ChannelVideosRepository {
  final List<int> requestedPages = [];

  @override
  Future<Result<Page<VideoModel>, Exception>> fetchVideos({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  }) async {
    requestedPages.add(page);
    return Result.error(_RateLimited());
  }
}

class _FakeChannelPlaylistsRepository(
  final Map<int, Result<Page<PlaylistDetail>, Exception>> responses,
) implements ChannelPlaylistsRepository {
  final List<String> requestedChannels = [];
  final List<int> requestedPages = [];

  @override
  Future<Result<Page<PlaylistDetail>, Exception>> fetchPlaylists({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  }) async {
    requestedChannels.add(channelId);
    requestedPages.add(page);
    return responses[page] ??
        Result.success(
          Page<PlaylistDetail>(number: page, totalPages: page, data: const []),
        );
  }
}

PlaylistDetail _playlist(String id, {int? total}) =>
    PlaylistDetail(id: id, title: 'Playlist $id', totalCount: total);

void main() {
  setUp(() {
    // 冷却连击表是进程级状态，不隔离会让上一个用例的拒绝抬高下一个用例的时长。
    resetAllRateLimitCooldowns();
  });

  testWidgets('renders the creator profile header from repository data', (
    tester,
  ) async {
    const profile = CreatorProfile(
      id: 'creator-1',
      name: 'CodeCraft',
      description: 'Builds useful videos',
      subscribers: 12000,
      videos: 42,
      handle: '@codecraft',
    );
    final repository = _FakeCreatorProfileRepository(Result.success(profile));
    final l10n = AppLocalizationsZh();
    final bilibiliL10n = lookupBilibiliLocalizations(const Locale('zh'));

    await tester.pumpWidget(
      withSourceLocalizationResolvers(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<CreatorProfileRepository>.value(
              value: repository,
            ),
            RepositoryProvider<MediaSource>.value(
              value: const _TestMediaSource('bilibili'),
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('zh'),
            home: SpaceScreen(mid: 'creator-1'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.requestedId, 'creator-1');
    expect(find.byType(CircleAvatar), findsOneWidget);
    expect(find.byTooltip('CodeCraft'), findsOneWidget);
    expect(find.text('CodeCraft'), findsOneWidget);
    expect(find.text('Builds useful videos'), findsOneWidget);
    expect(find.text(l10n.creatorLabel('@codecraft')), findsOneWidget);
    expect(
      find.text(bilibiliL10n.followersCount(l10n.countCompactKilo('1.2'))),
      findsOneWidget,
    );
    expect(find.text(l10n.videosCount('42')), findsOneWidget);

    final expectedLabel = [
      'CodeCraft',
      l10n.creatorLabel('@codecraft'),
      'Builds useful videos',
      bilibiliL10n.followersCount(l10n.countCompactKilo('1.2')),
      l10n.videosCount('42'),
    ].join(l10n.commaSeparator);

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.container == true &&
            widget.excludeSemantics == true &&
            widget.properties.label == expectedLabel,
      ),
      findsOneWidget,
    );
  });

  testWidgets('omits the creator line when the source has no handle', (
    tester,
  ) async {
    // B 站只有内部 mid，没有对外账号名：不能拿 mid 加 `@` 冒充账号。
    const profile = CreatorProfile(id: '125526', name: 'CodeCraft');
    final repository = _FakeCreatorProfileRepository(Result.success(profile));
    final l10n = AppLocalizationsZh();

    await tester.pumpWidget(
      RepositoryProvider<CreatorProfileRepository>.value(
        value: repository,
        child: const MaterialApp(
          localizationsDelegates: [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('zh'),
          home: SpaceScreen(mid: '125526'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('CodeCraft'), findsOneWidget);
    expect(find.text(l10n.creatorLabel('@125526')), findsNothing);
    expect(find.textContaining('@125526'), findsNothing);
  });

  testWidgets('triggers back callback when back button pressed', (
    tester,
  ) async {
    const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
    final repository = _FakeCreatorProfileRepository(Result.success(profile));
    var backPressed = false;

    await tester.pumpWidget(
      RepositoryProvider<CreatorProfileRepository>.value(
        value: repository,
        child: MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: SpaceScreen(
            mid: 'creator-1',
            onBackClick: () => backPressed = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final backButton = find.byIcon(AppIcons.back);
    expect(backButton, findsOneWidget);

    await tester.tap(backButton);
    await tester.pumpAndSettle();

    expect(backPressed, isTrue);
  });

  testWidgets('renders error view and triggers retry when pressed', (
    tester,
  ) async {
    final repository = _FakeCreatorProfileRepository(
      Result.error(Exception('Failed to load')),
    );
    final l10n = AppLocalizationsZh();

    await tester.pumpWidget(
      RepositoryProvider<CreatorProfileRepository>.value(
        value: repository,
        child: const MaterialApp(
          localizationsDelegates: [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('zh'),
          home: SpaceScreen(mid: 'creator-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.loadFailedRetryLater), findsOneWidget);
    final retryButton = find.text(l10n.retry);
    expect(retryButton, findsOneWidget);

    repository.result = Result.success(
      const CreatorProfile(id: 'creator-1', name: 'CodeCraft'),
    );

    await tester.tap(retryButton);
    await tester.pumpAndSettle();

    expect(find.text('CodeCraft'), findsOneWidget);
  });

  testWidgets('names rate limiting when the profile load is throttled', (
    tester,
  ) async {
    final repository = _FakeCreatorProfileRepository(
      Result.error(const _RateLimited()),
    );
    final l10n = AppLocalizationsZh();

    await tester.pumpWidget(
      RepositoryProvider<CreatorProfileRepository>.value(
        value: repository,
        child: const MaterialApp(
          localizationsDelegates: [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('zh'),
          home: SpaceScreen(mid: 'creator-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.rateLimitedRetryLater), findsOneWidget);
    expect(find.text(l10n.loadFailedRetryLater), findsNothing);
  });

  testWidgets('renders the video tab and opens a video on tap', (tester) async {
    const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
    final profileRepository = _FakeCreatorProfileRepository(
      Result.success(profile),
    );
    final videosRepository = _FakeChannelVideosRepository({
      1: Result.success(
        Page(number: 1, totalPages: 1, data: [_video('v1'), _video('v2')]),
      ),
    });
    final opened = <String>[];
    final l10n = AppLocalizationsZh();

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<CreatorProfileRepository>.value(
            value: profileRepository,
          ),
          RepositoryProvider<ChannelVideosRepository>.value(
            value: videosRepository,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: SpaceScreen(mid: 'creator-1', onVideo: opened.add),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.videoTab), findsOneWidget);
    expect(find.byType(VideoCard), findsNWidgets(2));
    expect(videosRepository.requestedChannels, ['creator-1']);
    expect(videosRepository.requestedPages, [1]);

    await tester.tap(find.byType(VideoCard).first);
    await tester.pump();

    expect(opened, ['v1']);
  });

  testWidgets('exposes the per-card actions menu when a source is resolved', (
    tester,
  ) async {
    const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
    final profileRepository = _FakeCreatorProfileRepository(
      Result.success(profile),
    );
    final videosRepository = _FakeChannelVideosRepository({
      1: Result.success(
        Page(number: 1, totalPages: 1, data: [_video('v1'), _video('v2')]),
      ),
    });
    final l10n = AppLocalizationsZh();

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<CreatorProfileRepository>.value(
            value: profileRepository,
          ),
          RepositoryProvider<ChannelVideosRepository>.value(
            value: videosRepository,
          ),
          RepositoryProvider<MediaSource>.value(
            value: const _TestMediaSource(),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: const SpaceScreen(mid: 'creator-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The grid resolves the source once at build time; a non-null source makes
    // `onMorePressed` non-null, so each card gets its actions button.
    expect(find.byTooltip(l10n.moreOptions), findsNWidgets(2));
  });

  testWidgets('insets the video grid to line up with the header and tab bar', (
    tester,
  ) async {
    const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
    final profileRepository = _FakeCreatorProfileRepository(
      Result.success(profile),
    );
    final videosRepository = _FakeChannelVideosRepository({
      1: Result.success(
        Page(
          number: 1,
          totalPages: 1,
          data: [for (var i = 0; i < 6; i++) _video('v$i')],
        ),
      ),
    });

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<CreatorProfileRepository>.value(
            value: profileRepository,
          ),
          RepositoryProvider<ChannelVideosRepository>.value(
            value: videosRepository,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: const SpaceScreen(mid: 'creator-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cards = find.byType(VideoCard);
    expect(cards, findsNWidgets(6));

    // The cover — not the card's outer box — must line up with the profile card
    // and tab bar above it. The card reserves half the inset for its own padding
    // and the grid supplies the other half.
    final inset = $styles.insets.sm;
    final viewportWidth =
        tester.view.physicalSize.width / tester.view.devicePixelRatio;
    final covers = [
      for (var i = 0; i < 6; i++)
        tester.getRect(
          find
              .descendant(of: cards.at(i), matching: find.byType(AspectRatio))
              .first,
        ),
    ];
    final leftmost = covers
        .map((rect) => rect.left)
        .reduce((a, b) => a < b ? a : b);
    final rightmost = covers
        .map((rect) => rect.right)
        .reduce((a, b) => a > b ? a : b);
    expect(leftmost, closeTo(inset, 0.5));
    expect(rightmost, closeTo(viewportWidth - inset, 0.5));
  });

  testWidgets('names rate limiting and blocks retry while it cools down', (
    tester,
  ) async {
    const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
    final profileRepository = _FakeCreatorProfileRepository(
      Result.success(profile),
    );
    final videosRepository = _FakeChannelVideosRepository({
      1: Result.error(const _RateLimited()),
    });
    final l10n = AppLocalizationsZh();

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<CreatorProfileRepository>.value(
            value: profileRepository,
          ),
          RepositoryProvider<ChannelVideosRepository>.value(
            value: videosRepository,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: const SpaceScreen(mid: 'creator-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.rateLimitedRetryLater), findsOneWidget);
    expect(find.text(l10n.loadFailedRetryLater), findsNothing);

    final button = find.byType(FilledButton);
    expect(tester.widget<FilledButton>(button).onPressed, null);
    await tester.tap(button);
    await tester.pump();

    expect(videosRepository.requestedPages, [1]);
  });

  testWidgets('loads the next page when the grid reaches the end', (
    tester,
  ) async {
    const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
    final profileRepository = _FakeCreatorProfileRepository(
      Result.success(profile),
    );
    final videosRepository = _FakeChannelVideosRepository({
      1: Result.success(Page(number: 1, totalPages: 2, data: [_video('v1')])),
      2: Result.success(Page(number: 2, totalPages: 2, data: [_video('v2')])),
    });

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<CreatorProfileRepository>.value(
            value: profileRepository,
          ),
          RepositoryProvider<ChannelVideosRepository>.value(
            value: videosRepository,
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('zh'),
          home: SpaceScreen(mid: 'creator-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(videosRepository.requestedPages, [1, 2]);
    expect(find.text('Video v1'), findsOneWidget);
    expect(find.text('Video v2'), findsOneWidget);
  });

  testWidgets('keeps the pagination retry behind the rate-limit cooldown', (
    tester,
  ) async {
    const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
    final profileRepository = _FakeCreatorProfileRepository(
      Result.success(profile),
    );
    final videosRepository = _FakeChannelVideosRepository({
      1: Result.success(Page(number: 1, totalPages: 2, data: [_video('v1')])),
      2: Result.error(const _RateLimited()),
    });
    final l10n = AppLocalizationsZh();

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<CreatorProfileRepository>.value(
            value: profileRepository,
          ),
          RepositoryProvider<ChannelVideosRepository>.value(
            value: videosRepository,
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('zh'),
          home: SpaceScreen(mid: 'creator-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Given the second page was rejected by rate limiting.
    expect(videosRepository.requestedPages, [1, 2]);
    // Then the entry is there but counting down, and tapping it changes nothing.
    final countdown = find.text(l10n.retryInSeconds(15));
    expect(countdown, findsOneWidget);
    final button = tester.widget<TextButton>(
      find.ancestor(of: countdown, matching: find.byType(TextButton)),
    );
    expect(button.onPressed, null);
    await tester.tap(countdown, warnIfMissed: false);
    await tester.pump();

    expect(videosRepository.requestedPages, [1, 2]);
  });

  testWidgets('counts the cooldown per creator instead of across creators', (
    tester,
  ) async {
    const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
    final profileRepository = _FakeCreatorProfileRepository(
      Result.success(profile),
    );
    final videosRepository = _FakeChannelVideosRepository({
      1: Result.error(const _RateLimited()),
    });
    final l10n = AppLocalizationsZh();

    Widget build(String mid) => MultiRepositoryProvider(
      providers: [
        RepositoryProvider<CreatorProfileRepository>.value(
          value: profileRepository,
        ),
        RepositoryProvider<ChannelVideosRepository>.value(
          value: videosRepository,
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: SpaceScreen(mid: mid),
      ),
    );

    await tester.pumpWidget(build('creator-1'));
    await tester.pumpAndSettle();
    expect(find.text(l10n.retryInSeconds(15)), findsOneWidget);

    // 另一个 UP 主有自己的额度：冷却从基础时长重新开始，不接着上一个 UP
    // 主的连击往上翻。
    await tester.pumpWidget(build('creator-2'));
    await tester.pumpAndSettle();
    expect(find.text(l10n.retryInSeconds(15)), findsOneWidget);
    expect(find.text(l10n.retryInSeconds(30)), findsNothing);
  });

  testWidgets('escalates the channel-videos cooldown after a rejected retry', (
    tester,
  ) async {
    // 频道页的错误视图在重试时被 loading 态替换后重新挂载。平台每次拒绝都
    // 构造新的异常实例，所以第二次挂载应把冷却翻倍，而不是重置成 15 秒。
    const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
    final profileRepository = _FakeCreatorProfileRepository(
      Result.success(profile),
    );
    final videosRepository = _AlwaysRateLimitedVideosRepository();
    final l10n = AppLocalizationsZh();

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<CreatorProfileRepository>.value(
            value: profileRepository,
          ),
          RepositoryProvider<ChannelVideosRepository>.value(
            value: videosRepository,
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('zh'),
          home: SpaceScreen(mid: 'creator-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.retryInSeconds(15)), findsOneWidget);

    // 冷却结束后重试，又一次被拒。
    await tester.pump(const Duration(seconds: 15));
    final button = find.byType(FilledButton);
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    await tester.tap(button);
    await tester.pump();
    await tester.pump();

    expect(videosRepository.requestedPages, [1, 1]);
    expect(find.text(l10n.retryInSeconds(30)), findsOneWidget);
    expect(find.text(l10n.retryInSeconds(15)), findsNothing);
  });

  testWidgets('shows an unsupported message without a videos capability', (
    tester,
  ) async {
    const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
    final profileRepository = _FakeCreatorProfileRepository(
      Result.success(profile),
    );
    final l10n = AppLocalizationsZh();

    await tester.pumpWidget(
      RepositoryProvider<CreatorProfileRepository>.value(
        value: profileRepository,
        child: const MaterialApp(
          localizationsDelegates: [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('zh'),
          home: SpaceScreen(mid: 'creator-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.videoTab), findsOneWidget);
    expect(find.text(l10n.channelVideosUnsupported), findsOneWidget);
    expect(find.byType(VideoCard), findsNothing);
  });

  testWidgets('hides the videos tab without fetching when disabled', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final preferences = PreferencesDataSource(
      sharedPreferences: SharedPreferencesAsync(),
    );
    addTearDown(preferences.dispose);
    await preferences.set(
      PreferencesKey.channelTabVisibility,
      '{"videos":false}',
    );

    const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
    final profileRepository = _FakeCreatorProfileRepository(
      Result.success(profile),
    );
    final videosRepository = _FakeChannelVideosRepository({
      1: Result.success(Page(number: 1, totalPages: 1, data: [_video('v1')])),
    });
    final l10n = AppLocalizationsZh();

    await tester.pumpWidget(
      Provider<PreferencesDataSource>.value(
        value: preferences,
        child: MultiRepositoryProvider(
          providers: [
            RepositoryProvider<CreatorProfileRepository>.value(
              value: profileRepository,
            ),
            RepositoryProvider<ChannelVideosRepository>.value(
              value: videosRepository,
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('zh'),
            home: SpaceScreen(mid: 'creator-1'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('CodeCraft'), findsOneWidget);
    expect(find.text(l10n.videoTab), findsNothing);
    expect(find.byType(TabBar), findsNothing);
    expect(find.byType(VideoCard), findsNothing);
    expect(videosRepository.requestedPages, isEmpty);
  });

  testWidgets('renders the playlists tab and opens a playlist on tap', (
    tester,
  ) async {
    const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
    final profileRepository = _FakeCreatorProfileRepository(
      Result.success(profile),
    );
    final playlistsRepository = _FakeChannelPlaylistsRepository({
      1: Result.success(
        Page(
          number: 1,
          totalPages: 1,
          data: [
            _playlist('creator-1:p1', total: 12),
            _playlist('creator-1:p2', total: 3),
          ],
        ),
      ),
    });
    final opened = <String>[];
    final l10n = AppLocalizationsZh();

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<CreatorProfileRepository>.value(
            value: profileRepository,
          ),
          RepositoryProvider<ChannelPlaylistsRepository>.value(
            value: playlistsRepository,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: SpaceScreen(mid: 'creator-1', onPlaylist: opened.add),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.channelTabPlaylists), findsOneWidget);

    await tester.tap(find.text(l10n.channelTabPlaylists));
    await tester.pumpAndSettle();

    expect(playlistsRepository.requestedChannels, ['creator-1']);
    expect(playlistsRepository.requestedPages, [1]);
    expect(find.text('Playlist creator-1:p1'), findsOneWidget);
    expect(find.text(l10n.playlistItemCount('12')), findsOneWidget);

    await tester.tap(find.text('Playlist creator-1:p1'));
    await tester.pump();

    expect(opened, ['creator-1:p1']);
  });

  testWidgets(
    'shows the playlists empty state when the creator has no seasons',
    (tester) async {
      const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
      final profileRepository = _FakeCreatorProfileRepository(
        Result.success(profile),
      );
      final playlistsRepository = _FakeChannelPlaylistsRepository({
        1: Result.success(Page(number: 1, totalPages: 1, data: const [])),
      });
      final l10n = AppLocalizationsZh();

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<CreatorProfileRepository>.value(
              value: profileRepository,
            ),
            RepositoryProvider<ChannelPlaylistsRepository>.value(
              value: playlistsRepository,
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: const SpaceScreen(mid: 'creator-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(l10n.channelTabPlaylists));
      await tester.pumpAndSettle();

      expect(find.text(l10n.channelPlaylistsEmpty), findsOneWidget);
      expect(find.text(l10n.loadFailedRetryLater), findsNothing);
      expect(find.text(l10n.rateLimitedRetryLater), findsNothing);
      expect(find.byType(RetryCooldownButton), findsNothing);
    },
  );

  testWidgets('names rate limiting for the playlists tab and blocks retry', (
    tester,
  ) async {
    const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
    final profileRepository = _FakeCreatorProfileRepository(
      Result.success(profile),
    );
    final playlistsRepository = _FakeChannelPlaylistsRepository({
      1: Result.error(const _RateLimited()),
    });
    final l10n = AppLocalizationsZh();

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<CreatorProfileRepository>.value(
            value: profileRepository,
          ),
          RepositoryProvider<ChannelPlaylistsRepository>.value(
            value: playlistsRepository,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: const SpaceScreen(mid: 'creator-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(l10n.channelTabPlaylists));
    await tester.pumpAndSettle();

    expect(find.text(l10n.rateLimitedRetryLater), findsOneWidget);
    expect(find.text(l10n.loadFailedRetryLater), findsNothing);

    final button = find.byType(FilledButton);
    expect(tester.widget<FilledButton>(button).onPressed, null);
    await tester.tap(button);
    await tester.pump();

    expect(playlistsRepository.requestedPages, [1]);
  });

  testWidgets('does not show the playlists tab without a capability', (
    tester,
  ) async {
    const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
    final profileRepository = _FakeCreatorProfileRepository(
      Result.success(profile),
    );
    final l10n = AppLocalizationsZh();

    await tester.pumpWidget(
      RepositoryProvider<CreatorProfileRepository>.value(
        value: profileRepository,
        child: const MaterialApp(
          localizationsDelegates: [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('zh'),
          home: SpaceScreen(mid: 'creator-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.channelTabPlaylists), findsNothing);
  });

  testWidgets('hides the playlists tab without fetching when disabled', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final preferences = PreferencesDataSource(
      sharedPreferences: SharedPreferencesAsync(),
    );
    addTearDown(preferences.dispose);
    await preferences.set(
      PreferencesKey.channelTabVisibility,
      '{"playlists":false}',
    );

    const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
    final profileRepository = _FakeCreatorProfileRepository(
      Result.success(profile),
    );
    final playlistsRepository = _FakeChannelPlaylistsRepository({
      1: Result.success(
        Page(
          number: 1,
          totalPages: 1,
          data: [_playlist('creator-1:p1', total: 12)],
        ),
      ),
    });
    final l10n = AppLocalizationsZh();

    await tester.pumpWidget(
      Provider<PreferencesDataSource>.value(
        value: preferences,
        child: MultiRepositoryProvider(
          providers: [
            RepositoryProvider<CreatorProfileRepository>.value(
              value: profileRepository,
            ),
            RepositoryProvider<ChannelPlaylistsRepository>.value(
              value: playlistsRepository,
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('zh'),
            home: SpaceScreen(mid: 'creator-1'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('CodeCraft'), findsOneWidget);
    expect(find.text(l10n.channelTabPlaylists), findsNothing);
    expect(playlistsRepository.requestedPages, isEmpty);
  });

  testWidgets('recreates the playlists cubit when the channel changes', (
    tester,
  ) async {
    final profileRepository = _FakeCreatorProfileRepository(
      Result.success(const CreatorProfile(id: 'creator-1', name: 'CodeCraft')),
    );
    final playlistsRepository = _FakeChannelPlaylistsRepository({
      1: Result.success(
        Page(number: 1, totalPages: 1, data: [_playlist('p1')]),
      ),
    });
    final l10n = AppLocalizationsZh();
    var mid = 'creator-1';
    late StateSetter rebuild;

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<CreatorProfileRepository>.value(
            value: profileRepository,
          ),
          RepositoryProvider<ChannelPlaylistsRepository>.value(
            value: playlistsRepository,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return SpaceScreen(mid: mid);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(l10n.channelTabPlaylists));
    await tester.pumpAndSettle();
    expect(playlistsRepository.requestedChannels, ['creator-1']);

    mid = 'creator-2';
    rebuild(() {});
    await tester.pumpAndSettle();

    await tester.tap(find.text(l10n.channelTabPlaylists));
    await tester.pumpAndSettle();

    expect(playlistsRepository.requestedChannels, ['creator-1', 'creator-2']);
  });

  testWidgets('subscribes and unsubscribes the creator locally', (
    tester,
  ) async {
    const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
    final profileRepository = _FakeCreatorProfileRepository(
      Result.success(profile),
    );
    final database = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(database.close);
    final library = LocalLibraryRepository(
      bookmarksDao: database.bookmarksDao,
      watchLaterDao: database.watchLaterDao,
      subscriptionsDao: database.subscriptionsDao,
      playlistsDao: database.playlistsDao,
    );

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<CreatorProfileRepository>.value(
            value: profileRepository,
          ),
          RepositoryProvider<LocalLibraryRepository>.value(value: library),
          RepositoryProvider<MediaSource>.value(
            value: const _TestMediaSource(),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('zh'),
          home: SpaceScreen(mid: 'creator-1'),
        ),
      ),
    );
    await tester.pump();
    await _pumpUntil(tester, () => find.text('关注').evaluate().isNotEmpty);

    await tester.tap(find.text('关注'));
    await _waitForSubscription(tester, library, subscribed: true);
    await _pumpUntil(tester, () => find.text('已关注').evaluate().isNotEmpty);
    expect(find.text('已关注'), findsOneWidget);

    await tester.tap(find.text('已关注'));
    await _waitForSubscription(tester, library, subscribed: false);
    await _pumpUntil(tester, () => find.text('关注').evaluate().isNotEmpty);
    expect(find.text('关注'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('reports a subscription failure without the raw exception', (
    tester,
  ) async {
    const profile = CreatorProfile(id: 'creator-1', name: 'CodeCraft');
    final database = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(database.close);
    final library = _FailingSubscriptionRepository(
      bookmarksDao: database.bookmarksDao,
      watchLaterDao: database.watchLaterDao,
      subscriptionsDao: database.subscriptionsDao,
      playlistsDao: database.playlistsDao,
    );

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<CreatorProfileRepository>.value(
            value: _FakeCreatorProfileRepository(Result.success(profile)),
          ),
          RepositoryProvider<LocalLibraryRepository>.value(value: library),
          RepositoryProvider<MediaSource>.value(
            value: const _TestMediaSource(),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('zh'),
          home: SpaceScreen(mid: 'creator-1'),
        ),
      ),
    );
    await tester.pump();
    await _pumpUntil(tester, () => find.text('关注').evaluate().isNotEmpty);

    final l10n = AppLocalizations.of(tester.element(find.byType(SpaceScreen)))!;
    await tester.tap(find.text('关注'));
    await _pumpUntil(
      tester,
      () => find.text(l10n.operationFailedRetry).evaluate().isNotEmpty,
    );

    expect(find.text(l10n.operationFailedRetry), findsOneWidget);
    expect(find.textContaining('SqliteException'), findsNothing);
    expect(find.textContaining('no such table'), findsNothing);
    expect(find.textContaining('app.sqlite'), findsNothing);
    // 失败后按钮回到未订阅状态，用户可以重试。
    expect(find.text('关注'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('scrolls the profile error into view in a short window', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(480, 200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = _FakeCreatorProfileRepository(
      Result.error(Exception('Failed to load')),
    );

    await tester.pumpWidget(
      RepositoryProvider<CreatorProfileRepository>.value(
        value: repository,
        child: MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const SpaceScreen(mid: 'creator-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizationsZh();

    // 资料页错误态挂在 Scaffold body 下，高度有界且不滚动；矮横屏 + 2x 字号
    // 必须能滚到「重试」，而不是把按钮挤出屏幕。
    expect(tester.takeException(), null);
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scrollable.position.maxScrollExtent, greaterThan(0));

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getRect(find.text(l10n.retry)).bottom,
      lessThanOrEqualTo(200),
    );
    expect(tester.takeException(), null);
  });
}
