// ignore_for_file: annotate_overrides

import 'package:app/data/repository/local_library_repository.dart';
import 'package:app/database/app_database.dart';
import 'package:app/domain/content_filter_rules.dart';
import 'package:app/domain/content_filter_rules_repository.dart';
import 'package:app/design/design.dart';
import 'package:app/feature/media_library/local_library_screen.dart';
import 'package:app/feature/media_library/media_history_cubit.dart';
import 'package:app/feature/media_library/media_library_screen.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/routing/navigation_callbacks.dart';
import 'package:data/data.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';

import 'dart:ui' show Tristate;

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../helpers/preferences_fakes.dart';

class const _FakeSource({required final String id}) extends MediaSource {
  @override
  SourceCapabilities get capabilities => const SourceCapabilities();
}

/// 写入失败时抛出带内部细节的异常，用来验证 UI 只显示通用原因。
class _FailingMoveRepository({
  required super.bookmarksDao,
  required super.watchLaterDao,
  required super.subscriptionsDao,
  required super.playlistsDao,
}) extends LocalLibraryRepository {
  @override
  Future<void> movePlaylistItem({
    required int playlistId,
    required int fromIndex,
    required int toIndex,
  }) async {
    throw Exception(
      'SqliteException(1): no such table: local_playlist_item, '
      'database is at /data/user/0/com.example.bili/app.sqlite',
    );
  }
}

class _FailOnceBookmarkRepository({
  required super.bookmarksDao,
  required super.watchLaterDao,
  required super.subscriptionsDao,
  required super.playlistsDao,
}) extends LocalLibraryRepository {
  var failFirstWatch = true;

  @override
  Stream<List<LocalBookmarkEntity>> watchBookmarks() {
    if (failFirstWatch) {
      failFirstWatch = false;
      return Stream<List<LocalBookmarkEntity>>.error(
        StateError('first bookmark watch failed'),
      );
    }
    return super.watchBookmarks();
  }
}

class _FailingWatchLaterRepository({
  required super.bookmarksDao,
  required super.watchLaterDao,
  required super.subscriptionsDao,
  required super.playlistsDao,
}) extends LocalLibraryRepository {
  @override
  Stream<List<LocalWatchLaterEntity>> watchWatchLater() =>
      Stream<List<LocalWatchLaterEntity>>.error(
        StateError('watch later watch failed'),
      );
}

void main() {
  late AppDatabase database;
  late LocalLibraryRepository repository;

  final catalog = MediaSourceCatalog([
    const MediaSourceDefinition(
      id: 'bilibili',
      fallbackName: 'Bilibili',
      create: _bilibili,
    ),
    const MediaSourceDefinition(
      id: 'youtube',
      fallbackName: 'YouTube',
      create: _youtube,
    ),
  ]);

  setUp(() {
    database = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    repository = LocalLibraryRepository(
      bookmarksDao: database.bookmarksDao,
      watchLaterDao: database.watchLaterDao,
      subscriptionsDao: database.subscriptionsDao,
      playlistsDao: database.playlistsDao,
    );
  });

  tearDown(() => database.close());

  void testLibraryWidgets(
    String description,
    Future<void> Function(WidgetTester tester) body,
  ) {
    testWidgets(description, (tester) async {
      try {
        await body(tester);
      } finally {
        // Drift defers removal of an unused query stream with Timer.run().
        // Unmount while the test's fake-async zone is still active, then pump
        // that timer before tearDown closes the database.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });
  }

  Widget app(Widget child, {LocalLibraryRepository? value}) => MaterialApp(
    localizationsDelegates: const [
      ...AppLocalizations.localizationsDelegates,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('zh'),
    // Keep both providers below Navigator. The source picker must capture its
    // catalog before showDialog creates a route above this subtree.
    home: RepositoryProvider<LocalLibraryRepository>.value(
      value: value ?? repository,
      child: Provider<MediaSourceCatalog>.value(value: catalog, child: child),
    ),
  );

  /// 矮横屏 + 大字号：状态区最容易放不下的组合。
  Widget sizedApp(
    Widget child, {
    required Size size,
    required double textScale,
    LocalLibraryRepository? value,
  }) => app(
    MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
      ),
      child: child,
    ),
    value: value,
  );

  LocalLibraryScreen screen({
    void Function(String sourceId, String videoId)? onVideoTap,
    void Function(String sourceId, String creatorId)? onCreatorTap,
    PlayPlaylistCallback? onPlayPlaylist,
  }) => LocalLibraryScreen(
    history: const SizedBox.shrink(),
    onVideoTap: onVideoTap ?? (_, _) {},
    onCreatorTap: onCreatorTap ?? (_, _) {},
    onPlayPlaylist: onPlayPlaylist,
  );

  Future<void> pumpLibrary(WidgetTester tester) async {
    for (var index = 0; index < 8; index++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> pumpRoute(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await pumpLibrary(tester);
  }

  Future<void> openPlaylistMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('播放列表操作'));
    await pumpRoute(tester);
  }

  Future<void> openPlaylistItemMenu(WidgetTester tester, int index) async {
    await tester.tap(find.byTooltip('条目操作').at(index));
    await pumpRoute(tester);
  }

  testLibraryWidgets(
    'renders a single page title instead of the old 本地库 + 活动记录 pair',
    (tester) async {
      final cubit = MediaHistoryCubit(
        mediaHistoryDao: database.mediaHistoryDao,
      );
      addTearDown(() async {
        if (!cubit.isClosed) await cubit.close();
      });

      await tester.pumpWidget(
        app(
          LocalLibraryScreen(
            history: BlocProvider<MediaHistoryCubit>.value(
              value: cubit,
              child: MediaLibraryScreen(onVideoTap: (_, _) {}),
            ),
          ),
        ),
      );
      await pumpLibrary(tester);

      // #666：AppBar 的页名与底栏「活动记录」一致，历史 Tab 内不再多出第二个
      // 一级标题「活动记录」，旧的「本地库」页名也不再出现。
      expect(find.text('活动记录'), findsOneWidget);
      expect(find.text('本地库'), findsNothing);
    },
  );

  testLibraryWidgets(
    'lists watch later entries and removes them from the tab',
    (tester) async {
      await repository.setWatchLater(
        sourceId: 'source-a',
        video: const VideoModel(
          id: 'later-1',
          title: 'Saved for later',
          url: 'https://example.com/later-1',
          creatorProfileName: 'Creator',
        ),
        saved: true,
      );

      String? openedVideoId;
      await tester.pumpWidget(
        app(screen(onVideoTap: (_, videoId) => openedVideoId = videoId)),
      );
      await pumpLibrary(tester);
      await openTab(tester, '稍后观看');

      expect(find.text('Saved for later'), findsOneWidget);

      await tester.tap(find.text('Saved for later'));
      await pumpRoute(tester);
      expect(openedVideoId, 'later-1');

      await tester.tap(find.byTooltip('从稍后观看移除'));
      await pumpLibrary(tester);

      expect(find.text('Saved for later'), findsNothing);
      expect(find.text('还没有稍后观看的视频'), findsOneWidget);
      expect(await database.watchLaterDao.getWatchLater(), isEmpty);
    },
  );

  testLibraryWidgets(
    'creates and deletes a playlist through the real database',
    (tester) async {
      await tester.pumpWidget(app(screen()));
      await pumpLibrary(tester);
      await openTab(tester, '播放列表');

      await tester.tap(find.text('新建播放列表'));
      await pumpRoute(tester);
      await tester.enterText(find.byType(TextField), 'Watch later');
      // The Create action enables on the frame after the name becomes valid.
      await tester.pump();
      await tester.tap(find.text('创建'));
      await pumpLibrary(tester);

      expect(find.text('Watch later'), findsOneWidget);
      expect(await repository.getPlaylists(), hasLength(1));

      await openPlaylistMenu(tester);
      await tester.tap(find.text('删除播放列表'));
      await pumpRoute(tester);
      await tester.tap(find.text('删除').last);
      await pumpLibrary(tester);

      expect(find.text('Watch later'), findsNothing);
      expect(await repository.getPlaylists(), isEmpty);
    },
  );

  testLibraryWidgets(
    'keeps the create action disabled until the playlist name is filled',
    (tester) async {
      await tester.pumpWidget(app(screen()));
      await pumpLibrary(tester);
      await openTab(tester, '播放列表');

      await tester.tap(find.text('新建播放列表'));
      await pumpRoute(tester);

      FilledButton createButton() =>
          tester.widget<FilledButton>(find.widgetWithText(FilledButton, '创建'));

      // 空名称时按钮禁用，不再出现「点下去静默无反应」。
      expect(createButton().onPressed, isNull);

      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(createButton().onPressed, isNull);

      await tester.enterText(find.byType(TextField), '  Watch later  ');
      await tester.pump();
      expect(createButton().onPressed, isNotNull);

      await tester.tap(find.text('创建'));
      await pumpLibrary(tester);

      final playlists = await repository.getPlaylists();
      expect(playlists, hasLength(1));
      expect(playlists.single.name, 'Watch later');
    },
  );

  testLibraryWidgets(
    'the playlists tab uses the local-library icon, not the playback queue one',
    (tester) async {
      await tester.pumpWidget(app(screen()));
      await pumpLibrary(tester);
      await openTab(tester, '播放列表');

      expect(find.byIcon(AppIcons.videoLibrary), findsOneWidget);
      expect(find.byIcon(AppIcons.queue), findsNothing);

      await repository.createPlaylist('bilibili', 'Queue');
      await pumpLibrary(tester);

      expect(find.text('Queue'), findsOneWidget);
      expect(find.byIcon(AppIcons.videoLibrary), findsWidgets);
      expect(find.byIcon(AppIcons.queue), findsNothing);
    },
  );

  testLibraryWidgets(
    'explains the required name when the keyboard submits an empty one',
    (tester) async {
      await tester.pumpWidget(app(screen()));
      await pumpLibrary(tester);
      await openTab(tester, '播放列表');

      await tester.tap(find.text('新建播放列表'));
      await pumpRoute(tester);

      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      // 键盘提交绕得过禁用按钮，必须给出校验文案，且对话框不能被关掉。
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.decoration?.errorText, '请输入播放列表名称');
      expect(find.byType(TextField), findsOneWidget);
      expect(await repository.getPlaylists(), isEmpty);
    },
  );

  testLibraryWidgets(
    'the playlist menu adds favorites to the playlist rather than the reverse',
    (tester) async {
      await repository.createPlaylist('bilibili', 'Queue');

      await tester.pumpWidget(app(screen()));
      await pumpLibrary(tester);
      await openTab(tester, '播放列表');
      await openPlaylistMenu(tester);

      // 菜单动作实际是「从收藏挑几条加入本歌单」，文案必须同向。
      expect(find.text('从收藏添加'), findsOneWidget);
      expect(find.text('添加收藏'), findsNothing);
    },
  );

  testLibraryWidgets('removes only one duplicate playlist occurrence', (
    tester,
  ) async {
    final playlistId = await repository.createPlaylist('bilibili', 'Queue');
    const video = VideoModel(
      id: 'same',
      title: 'Repeated video',
      url: 'https://example.com/same',
    );
    await repository.addToPlaylist(
      playlistId: playlistId,
      sourceId: 'bilibili',
      video: video,
    );
    await repository.addToPlaylist(
      playlistId: playlistId,
      sourceId: 'bilibili',
      video: video,
    );

    await tester.pumpWidget(app(screen()));
    await pumpLibrary(tester);
    await openTab(tester, '播放列表');
    expect(find.text('Repeated video'), findsNWidgets(2));

    await openPlaylistItemMenu(tester, 0);
    await tester.tap(find.text('移除这一次'));
    await pumpLibrary(tester);

    expect(find.text('Repeated video'), findsOneWidget);
    expect(await repository.getPlaylistItems(playlistId), hasLength(1));
  });

  testLibraryWidgets('reorders playlist items from the item menu', (
    tester,
  ) async {
    final playlistId = await repository.createPlaylist('bilibili', 'Queue');
    for (final video in const [
      VideoModel(id: 'a', title: 'First', url: 'https://example.com/a'),
      VideoModel(id: 'b', title: 'Second', url: 'https://example.com/b'),
    ]) {
      await repository.addToPlaylist(
        playlistId: playlistId,
        sourceId: 'bilibili',
        video: video,
      );
    }

    await tester.pumpWidget(app(screen()));
    await pumpLibrary(tester);
    await openTab(tester, '播放列表');
    expect(
      tester.getTopLeft(find.text('First')).dy,
      lessThan(tester.getTopLeft(find.text('Second')).dy),
    );

    await openPlaylistItemMenu(tester, 1);
    await tester.tap(find.text('上移'));
    await pumpLibrary(tester);

    expect(
      tester.getTopLeft(find.text('Second')).dy,
      lessThan(tester.getTopLeft(find.text('First')).dy),
    );
    final items = await repository.getPlaylistItems(playlistId);
    expect(items.map((item) => item.originalId), ['b', 'a']);
  });

  testLibraryWidgets(
    'moves a filtered playlist item by its index in the full list',
    (tester) async {
      final playlistId = await repository.createPlaylist('bilibili', 'Queue');
      for (final video in const [
        VideoModel(id: 'a', title: 'Alpha apple', url: 'https://example.com/a'),
        VideoModel(id: 'b', title: 'Beta banana', url: 'https://example.com/b'),
        VideoModel(id: 'c', title: 'Gamma apple', url: 'https://example.com/c'),
        VideoModel(
          id: 'd',
          title: 'Delta banana',
          url: 'https://example.com/d',
        ),
      ]) {
        await repository.addToPlaylist(
          playlistId: playlistId,
          sourceId: 'bilibili',
          video: video,
        );
      }

      await tester.pumpWidget(app(screen()));
      await pumpLibrary(tester);
      await openTab(tester, '播放列表');

      await tester.enterText(find.byType(TextField), 'apple');
      await pumpLibrary(tester);
      expect(find.text('Alpha apple'), findsOneWidget);
      expect(find.text('Gamma apple'), findsOneWidget);
      expect(find.text('Beta banana'), findsNothing);

      // 过滤后 Gamma 是第 2 行（行号 1），但在完整列表里下标是 2。上移必须
      // 按完整列表下标把它插到 Beta 之前，而不是按行号与 Alpha 交换。
      await openPlaylistItemMenu(tester, 1);
      await tester.tap(find.text('上移'));
      await pumpLibrary(tester);

      final items = await repository.getPlaylistItems(playlistId);
      expect(items.map((item) => item.originalId), ['a', 'c', 'b', 'd']);
    },
  );

  testLibraryWidgets('batch-adds only same-source bookmarks to a playlist', (
    tester,
  ) async {
    final playlistId = await repository.createPlaylist('bilibili', 'Queue');
    for (final video in const [
      VideoModel(id: 'a', title: 'Saved A', url: 'https://example.com/a'),
      VideoModel(id: 'b', title: 'Saved B', url: 'https://example.com/b'),
    ]) {
      await repository.setBookmark(
        sourceId: 'bilibili',
        video: video,
        bookmarked: true,
      );
    }
    await repository.setBookmark(
      sourceId: 'youtube',
      video: const VideoModel(
        id: 'y',
        title: 'Other source',
        url: 'https://example.com/y',
      ),
      bookmarked: true,
    );

    await tester.pumpWidget(app(screen()));
    await pumpLibrary(tester);
    await openTab(tester, '播放列表');
    await openPlaylistMenu(tester);
    await tester.tap(find.text('从收藏添加'));
    await pumpRoute(tester);

    expect(find.text('Saved A'), findsOneWidget);
    expect(find.text('Saved B'), findsOneWidget);
    expect(find.text('Other source'), findsNothing);
    final choices = find.byType(CheckboxListTile);
    expect(choices, findsNWidgets(2));
    await tester.tap(choices.at(0));
    await tester.tap(choices.at(1));
    await tester.tap(find.text('添加'));
    await pumpLibrary(tester);

    final items = await repository.getPlaylistItems(playlistId);
    expect(
      items.map((item) => item.originalId),
      containsAll(<String>['a', 'b']),
    );
    expect(items.every((item) => item.sourceId == 'bilibili'), isTrue);
  });

  testLibraryWidgets(
    'groups subscriptions, filters source, unsubscribes, and calls back',
    (tester) async {
      await repository.setSubscription(
        sourceId: 'bilibili',
        creator: const CreatorProfile(id: 'b1', name: 'Bili creator'),
        subscribed: true,
      );
      await repository.setSubscriptionGroup('bilibili', 'b1', '');
      await repository.setSubscription(
        sourceId: 'youtube',
        creator: const CreatorProfile(id: 'y1', name: 'YouTube creator'),
        subscribed: true,
      );
      await repository.setSubscriptionGroup('youtube', 'y1', '未分组');
      final creatorTaps = <(String sourceId, String creatorId)>[];

      await tester.pumpWidget(
        app(
          screen(
            onCreatorTap: (sourceId, creatorId) =>
                creatorTaps.add((sourceId, creatorId)),
          ),
        ),
      );
      await pumpLibrary(tester);
      await openTab(tester, '关注');
      expect(find.text('未分组'), findsNWidgets(2));

      await tester.tap(find.text('筛选'));
      await pumpRoute(tester);
      await tester.tap(find.text('Bilibili').last);
      await pumpLibrary(tester);
      expect(find.text('Bili creator'), findsOneWidget);
      expect(find.text('YouTube creator'), findsNothing);

      await tester.tap(find.text('Bili creator'));
      expect(creatorTaps, [('bilibili', 'b1')]);

      await tester.tap(find.byTooltip('关注操作'));
      await pumpRoute(tester);
      await tester.tap(find.text('设置分组'));
      await pumpRoute(tester);
      await tester.enterText(find.byType(TextField), 'Favorites');
      await tester.tap(find.text('保存'));
      await pumpLibrary(tester);
      expect(find.text('Favorites'), findsOneWidget);

      await tester.tap(find.byTooltip('关注操作'));
      await pumpRoute(tester);
      await tester.tap(find.text('取消关注'));
      await pumpLibrary(tester);
      expect(find.text('Bili creator'), findsNothing);
      expect(await repository.getSubscriptions(), hasLength(1));
    },
  );

  testLibraryWidgets(
    'does not show the source filter for parent-owned history',
    (tester) async {
      await tester.pumpWidget(app(screen()));
      await pumpLibrary(tester);
      expect(find.text('筛选'), findsNothing);
      await openTab(tester, '收藏');
      expect(find.text('筛选'), findsOneWidget);
    },
  );

  testLibraryWidgets(
    'keeps the tab bar in place when a tab shows the source filter',
    (tester) async {
      await tester.pumpWidget(app(screen()));
      await pumpLibrary(tester);
      final tabBarTop = tester.getTopLeft(find.byType(TabBar)).dy;

      await openTab(tester, '收藏');

      // 来源筛选属于 tab 内容：它在 TabBar 之下，TabBar 不随切换上下跳动。
      expect(find.text('筛选'), findsOneWidget);
      expect(tester.getTopLeft(find.byType(TabBar)).dy, tabBarTop);
      expect(
        tester.getTopLeft(find.text('筛选')).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.byType(TabBar)).dy),
      );
    },
  );

  testLibraryWidgets('recreates a failed local stream when retrying', (
    tester,
  ) async {
    final failingRepository = _FailOnceBookmarkRepository(
      bookmarksDao: database.bookmarksDao,
      watchLaterDao: database.watchLaterDao,
      subscriptionsDao: database.subscriptionsDao,
      playlistsDao: database.playlistsDao,
    );
    await tester.pumpWidget(app(screen(), value: failingRepository));
    await pumpLibrary(tester);
    await openTab(tester, '收藏');
    expect(find.text('收藏加载失败'), findsOneWidget);

    await tester.tap(find.text('重试'));
    await pumpLibrary(tester);
    expect(find.text('还没有收藏'), findsOneWidget);
  });

  testLibraryWidgets('filters bookmarks by title and creator', (tester) async {
    for (final video in const [
      VideoModel(
        id: 'a',
        title: 'Alpha video',
        url: 'https://example.com/a',
        creatorProfileName: 'First creator',
      ),
      VideoModel(
        id: 'b',
        title: 'Beta video',
        url: 'https://example.com/b',
        creatorProfileName: 'Second creator',
      ),
    ]) {
      await repository.setBookmark(
        sourceId: 'bilibili',
        video: video,
        bookmarked: true,
      );
    }

    await tester.pumpWidget(app(screen()));
    await pumpLibrary(tester);
    await openTab(tester, '收藏');
    expect(find.text('Alpha video'), findsOneWidget);
    expect(find.text('Beta video'), findsOneWidget);

    await tester.tap(find.byIcon(AppIcons.search));
    await pumpLibrary(tester);
    await tester.enterText(find.byType(TextField), 'second creator');
    await pumpLibrary(tester);

    expect(find.text('Alpha video'), findsNothing);
    expect(find.text('Beta video'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'alpha');
    await pumpLibrary(tester);
    expect(find.text('Alpha video'), findsOneWidget);
    expect(find.text('Beta video'), findsNothing);
  });

  testLibraryWidgets('selects all bookmarks and deletes them in one batch', (
    tester,
  ) async {
    for (final video in const [
      VideoModel(id: 'a', title: 'First', url: 'https://example.com/a'),
      VideoModel(id: 'b', title: 'Second', url: 'https://example.com/b'),
      VideoModel(id: 'c', title: 'Third', url: 'https://example.com/c'),
    ]) {
      await repository.setBookmark(
        sourceId: 'bilibili',
        video: video,
        bookmarked: true,
      );
    }

    await tester.pumpWidget(app(screen()));
    await pumpLibrary(tester);
    await openTab(tester, '收藏');

    await tester.tap(find.text('编辑'));
    await pumpLibrary(tester);
    await tester.tap(find.text('全选'));
    await pumpLibrary(tester);
    expect(find.text('已选择 3 项'), findsOneWidget);
    expect(find.text('取消全选'), findsOneWidget);

    await tester.tap(find.text('删除选中'));
    await pumpRoute(tester);
    await tester.tap(find.text('删除').last);
    await pumpLibrary(tester);

    expect(find.text('还没有收藏'), findsOneWidget);
    expect(await repository.getBookmarks(), isEmpty);
  });

  testLibraryWidgets(
    'announces which bookmark rows are selected in edit mode',
    (tester) async {
      final semantics = tester.ensureSemantics();
      for (final video in const [
        VideoModel(id: 'a', title: 'First', url: 'https://example.com/a'),
        VideoModel(id: 'b', title: 'Second', url: 'https://example.com/b'),
      ]) {
        await repository.setBookmark(
          sourceId: 'bilibili',
          video: video,
          bookmarked: true,
        );
      }

      await tester.pumpWidget(app(screen()));
      await pumpLibrary(tester);
      await openTab(tester, '收藏');
      await tester.tap(find.text('编辑'));
      await pumpLibrary(tester);

      // 对勾图标不产生语义节点，选中状态必须由行本身报告。
      bool selectedOf(String title) =>
          tester
              .getSemantics(find.text(title))
              .getSemanticsData()
              .flagsCollection
              .isSelected ==
          Tristate.isTrue;

      expect(selectedOf('First'), isFalse);
      expect(selectedOf('Second'), isFalse);

      await tester.tap(find.text('First'));
      await pumpLibrary(tester);
      expect(selectedOf('First'), isTrue);
      expect(selectedOf('Second'), isFalse);

      await tester.tap(find.text('Second'));
      await pumpLibrary(tester);
      expect(selectedOf('First'), isTrue);
      expect(selectedOf('Second'), isTrue);

      await tester.tap(find.text('First'));
      await pumpLibrary(tester);
      expect(selectedOf('First'), isFalse);
      expect(selectedOf('Second'), isTrue);
      semantics.dispose();
    },
  );

  testLibraryWidgets(
    'announces which playlist rows are selected in edit mode',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final playlistId = await repository.createPlaylist('bilibili', 'Queue');
      for (final video in const [
        VideoModel(id: 'a', title: 'Alpha', url: 'https://example.com/a'),
        VideoModel(id: 'b', title: 'Beta', url: 'https://example.com/b'),
      ]) {
        await repository.addToPlaylist(
          playlistId: playlistId,
          sourceId: 'bilibili',
          video: video,
        );
      }

      await tester.pumpWidget(app(screen()));
      await pumpLibrary(tester);
      await openTab(tester, '播放列表');
      await tester.tap(find.text('编辑'));
      await pumpLibrary(tester);

      bool selectedOf(String title) =>
          tester
              .getSemantics(find.text(title))
              .getSemanticsData()
              .flagsCollection
              .isSelected ==
          Tristate.isTrue;

      await tester.tap(find.text('Alpha'));
      await pumpLibrary(tester);
      expect(selectedOf('Alpha'), isTrue);
      expect(selectedOf('Beta'), isFalse);
      semantics.dispose();
    },
  );

  testLibraryWidgets(
    'shows a generic message instead of the raw exception text',
    (tester) async {
      final failing = _FailingMoveRepository(
        bookmarksDao: database.bookmarksDao,
        watchLaterDao: database.watchLaterDao,
        subscriptionsDao: database.subscriptionsDao,
        playlistsDao: database.playlistsDao,
      );
      final playlistId = await failing.createPlaylist('bilibili', 'Queue');
      for (final video in const [
        VideoModel(id: 'a', title: 'Alpha', url: 'https://example.com/a'),
        VideoModel(id: 'b', title: 'Beta', url: 'https://example.com/b'),
      ]) {
        await failing.addToPlaylist(
          playlistId: playlistId,
          sourceId: 'bilibili',
          video: video,
        );
      }

      await tester.pumpWidget(app(screen(), value: failing));
      await pumpLibrary(tester);
      await openTab(tester, '播放列表');

      await openPlaylistItemMenu(tester, 1);
      await tester.tap(find.text('上移'));
      await pumpLibrary(tester);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(LocalLibraryScreen)),
      )!;
      expect(find.text(l10n.operationFailedRetry), findsWidgets);
      expect(find.textContaining('SqliteException'), findsNothing);
      expect(find.textContaining('no such table'), findsNothing);
      expect(find.textContaining('app.sqlite'), findsNothing);
    },
  );

  testLibraryWidgets('exports bookmarks to the clipboard', (tester) async {
    await repository.setBookmark(
      sourceId: 'bilibili',
      video: const VideoModel(
        id: 'a',
        title: 'Alpha',
        url: 'https://example.com/a',
      ),
      bookmarked: true,
    );
    final clipboardCalls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboardCalls.add(call);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(app(screen()));
    await pumpLibrary(tester);
    await openTab(tester, '收藏');

    await tester.tap(find.byIcon(AppIcons.copy));
    await pumpLibrary(tester);

    expect(clipboardCalls, hasLength(1));
    final text =
        (clipboardCalls.single.arguments as Map<Object?, Object?>)['text']
            as String;
    expect(text, contains('Alpha'));
    expect(text, contains('https://example.com/a'));
  });

  testLibraryWidgets('renames a playlist through the menu', (tester) async {
    final playlistId = await repository.createPlaylist('bilibili', 'Old name');

    await tester.pumpWidget(app(screen()));
    await pumpLibrary(tester);
    await openTab(tester, '播放列表');
    expect(find.text('Old name'), findsOneWidget);

    await openPlaylistMenu(tester);
    await tester.tap(find.text('重命名播放列表'));
    await pumpRoute(tester);
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'New name',
    );
    await tester.tap(find.text('保存'));
    await pumpLibrary(tester);

    expect(find.text('New name'), findsOneWidget);
    expect(find.text('Old name'), findsNothing);
    final playlists = await repository.getPlaylists();
    expect(playlists.single.name, 'New name');
    expect(playlists.single.internalId, playlistId);
  });

  testLibraryWidgets('batch-deletes selected items from a playlist', (
    tester,
  ) async {
    final playlistId = await repository.createPlaylist('bilibili', 'Queue');
    for (final video in const [
      VideoModel(id: 'a', title: 'Alpha', url: 'https://example.com/a'),
      VideoModel(id: 'b', title: 'Beta', url: 'https://example.com/b'),
      VideoModel(id: 'c', title: 'Gamma', url: 'https://example.com/c'),
    ]) {
      await repository.addToPlaylist(
        playlistId: playlistId,
        sourceId: 'bilibili',
        video: video,
      );
    }

    await tester.pumpWidget(app(screen()));
    await pumpLibrary(tester);
    await openTab(tester, '播放列表');
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsOneWidget);
    expect(find.text('Gamma'), findsOneWidget);

    await tester.tap(find.text('编辑'));
    await pumpLibrary(tester);

    await tester.tap(find.text('Alpha'));
    await tester.tap(find.text('Beta'));
    await pumpLibrary(tester);

    await tester.tap(find.text('删除选中'));
    await pumpRoute(tester);
    await tester.tap(find.text('删除').last);
    await pumpLibrary(tester);

    expect(find.text('Alpha'), findsNothing);
    expect(find.text('Beta'), findsNothing);
    expect(find.text('Gamma'), findsOneWidget);
    final items = await repository.getPlaylistItems(playlistId);
    expect(items.map((item) => item.originalId), ['c']);
  });

  testLibraryWidgets('filters playlist items by search text', (tester) async {
    final playlistId = await repository.createPlaylist('bilibili', 'Queue');
    for (final video in const [
      VideoModel(id: 'a', title: 'Alpha video', url: 'https://example.com/a'),
      VideoModel(id: 'b', title: 'Beta video', url: 'https://example.com/b'),
      VideoModel(id: 'c', title: 'Gamma video', url: 'https://example.com/c'),
    ]) {
      await repository.addToPlaylist(
        playlistId: playlistId,
        sourceId: 'bilibili',
        video: video,
      );
    }

    await tester.pumpWidget(app(screen()));
    await pumpLibrary(tester);
    await openTab(tester, '播放列表');
    expect(find.text('Alpha video'), findsOneWidget);
    expect(find.text('Beta video'), findsOneWidget);
    expect(find.text('Gamma video'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Alpha');
    await pumpLibrary(tester);

    expect(find.text('Alpha video'), findsOneWidget);
    expect(find.text('Beta video'), findsNothing);
    expect(find.text('Gamma video'), findsNothing);
  });

  testLibraryWidgets(
    'builds only the visible playlist rows instead of the whole list',
    (tester) async {
      final playlistId = await repository.createPlaylist('bilibili', 'Queue');
      for (var index = 0; index < 60; index++) {
        await repository.addToPlaylist(
          playlistId: playlistId,
          sourceId: 'bilibili',
          video: VideoModel(
            id: 'v$index',
            title: 'Item ${index.toString().padLeft(2, '0')}',
            url: 'https://example.com/$index',
          ),
        );
      }

      await tester.pumpWidget(app(screen()));
      await pumpLibrary(tester);
      await openTab(tester, '播放列表');

      // Given 60 条条目，全量构建会把 60 个 ListTile 全部挂到树上。
      expect(find.widgetWithText(ListTile, 'Item 00'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Item 59'), findsNothing);
      expect(find.byType(ListTile).evaluate().length, lessThan(60));

      // When 搜索最后一条，只有匹配的行需要构建。
      await tester.enterText(find.byType(TextField), 'Item 59');
      await pumpLibrary(tester);

      expect(find.widgetWithText(ListTile, 'Item 59'), findsOneWidget);
      expect(find.byType(ListTile).evaluate().length, lessThan(5));
    },
  );

  testLibraryWidgets('mounts only the visible playlist cards', (tester) async {
    for (var index = 0; index < 30; index++) {
      await repository.createPlaylist(
        'bilibili',
        'Playlist ${index.toString().padLeft(2, '0')}',
      );
    }

    await tester.pumpWidget(app(screen()));
    await pumpLibrary(tester);
    await openTab(tester, '播放列表');

    // Given 30 张卡片（按 updatedAt 倒序），视口外的卡片不应挂载，
    // 也就不应订阅各自的条目流。
    expect(find.text('Playlist 29'), findsOneWidget);
    expect(find.text('Playlist 00'), findsNothing);
    expect(find.byType(TextField).evaluate().length, lessThan(30));
  });

  testLibraryWidgets(
    'keeps an active playlist search when the card is scrolled away',
    (tester) async {
      for (var index = 0; index < 15; index++) {
        await repository.createPlaylist('bilibili', 'Filler $index');
      }
      await repository.createPlaylist('bilibili', 'Alpha');
      final beta = await repository.createPlaylist('bilibili', 'Beta');
      for (var index = 0; index < 10; index++) {
        await repository.addToPlaylist(
          playlistId: beta,
          sourceId: 'bilibili',
          video: VideoModel(
            id: 'beta$index',
            title: 'Beta $index',
            url: 'https://example.com/beta$index',
          ),
        );
      }

      await tester.pumpWidget(app(screen()));
      await pumpLibrary(tester);
      await openTab(tester, '播放列表');

      // Beta 是最新创建的播放列表，排在第一位。
      final searchField = find.byType(TextField).first;
      final controller = tester.widget<TextField>(searchField).controller;
      await tester.enterText(searchField, 'Beta 9');
      await pumpLibrary(tester);
      expect(find.widgetWithText(ListTile, 'Beta 9'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Beta 0'), findsNothing);

      // 搜索框失焦后 EditableText 不再自带保活，卡片的去留只由本组件决定。
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();

      final position = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(ListView).first,
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pump();
      position.jumpTo(0);
      await tester.pump();

      // 同一个 controller 仍在，搜索词和过滤结果都保留；
      // 状态被重建时 controller 会换新，Beta 0 也会重新出现。
      final restored = tester
          .widget<TextField>(find.byType(TextField).first)
          .controller;
      expect(identical(restored, controller), isTrue);
      expect(restored!.text, 'Beta 9');
      expect(find.widgetWithText(ListTile, 'Beta 9'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Beta 0'), findsNothing);
    },
  );

  testLibraryWidgets(
    'plays the whole playlist in stored order when Play all is tapped',
    (tester) async {
      final playlistId = await repository.createPlaylist('bilibili', 'Queue');
      for (final video in const [
        VideoModel(id: 'a', title: 'Alpha video', url: 'https://example.com/a'),
        VideoModel(id: 'b', title: 'Beta video', url: 'https://example.com/b'),
        VideoModel(id: 'c', title: 'Gamma video', url: 'https://example.com/c'),
      ]) {
        await repository.addToPlaylist(
          playlistId: playlistId,
          sourceId: 'bilibili',
          video: video,
        );
      }

      final calls = <({String sourceId, List<String> videoIds, int start})>[];
      await tester.pumpWidget(
        app(
          screen(
            onPlayPlaylist: (sourceId, videoIds, {required startIndex}) =>
                calls.add((
                  sourceId: sourceId,
                  videoIds: videoIds,
                  start: startIndex,
                )),
          ),
        ),
      );
      await pumpLibrary(tester);
      await openTab(tester, '播放列表');
      expect(find.text('播放全部'), findsOneWidget);

      await tester.tap(find.text('播放全部'));
      await pumpLibrary(tester);

      // 起播的是整张播放列表，而不是搜索过滤后的可见条目。
      expect(calls, hasLength(1));
      expect(calls.single.sourceId, 'bilibili');
      expect(calls.single.videoIds, ['a', 'b', 'c']);
      expect(calls.single.start, 0);
    },
  );

  testLibraryWidgets(
    'Play all keeps the full list while a search narrows the rows',
    (tester) async {
      final playlistId = await repository.createPlaylist('bilibili', 'Queue');
      for (final video in const [
        VideoModel(id: 'a', title: 'Alpha video', url: 'https://example.com/a'),
        VideoModel(id: 'b', title: 'Beta video', url: 'https://example.com/b'),
      ]) {
        await repository.addToPlaylist(
          playlistId: playlistId,
          sourceId: 'bilibili',
          video: video,
        );
      }

      final played = <List<String>>[];
      await tester.pumpWidget(
        app(
          screen(
            onPlayPlaylist: (_, videoIds, {required startIndex}) =>
                played.add(videoIds),
          ),
        ),
      );
      await pumpLibrary(tester);
      await openTab(tester, '播放列表');

      await tester.enterText(find.byType(TextField), 'Alpha');
      await pumpLibrary(tester);
      expect(find.text('Beta video'), findsNothing);

      await tester.tap(find.text('播放全部'));
      await pumpLibrary(tester);

      expect(played.single, ['a', 'b']);
    },
  );

  testLibraryWidgets('drag-reorders playlist items and persists the order', (
    tester,
  ) async {
    final playlistId = await repository.createPlaylist('bilibili', 'Queue');
    for (final video in const [
      VideoModel(id: 'a', title: 'Alpha video', url: 'https://example.com/a'),
      VideoModel(id: 'b', title: 'Beta video', url: 'https://example.com/b'),
      VideoModel(id: 'c', title: 'Gamma video', url: 'https://example.com/c'),
    ]) {
      await repository.addToPlaylist(
        playlistId: playlistId,
        sourceId: 'bilibili',
        video: video,
      );
    }

    await tester.pumpWidget(app(screen()));
    await pumpLibrary(tester);
    await openTab(tester, '播放列表');

    final handles = find.byIcon(AppIcons.dragHandle);
    expect(handles, findsNWidgets(3));

    // Given 抓住第一条的拖拽手柄。
    final gesture = await tester.startGesture(tester.getCenter(handles.first));
    await tester.pump();
    // When 向下拖过另外两条。
    for (var step = 0; step < 10; step++) {
      await gesture.moveBy(const Offset(0, 12));
      await tester.pump();
    }
    await gesture.up();
    await pumpLibrary(tester);

    // Then 落库顺序跟着拖拽结果走。
    final items = await repository.getPlaylistItems(playlistId);
    expect(items.map((item) => item.originalId), ['b', 'c', 'a']);
  });

  testLibraryWidgets(
    'watch later empty state fits a short landscape viewport at 2x text',
    (tester) async {
      tester.view.physicalSize = const Size(640, 240);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        sizedApp(screen(), size: const Size(640, 240), textScale: 2),
      );
      await pumpLibrary(tester);
      await openTab(tester, '稍后观看');

      // #1029：状态区此前直接放 Column，240dp 高的横屏视口里溢出。
      expect(tester.takeException(), isNull);
      expect(find.text('还没有稍后观看的视频'), findsOneWidget);
    },
  );

  testLibraryWidgets(
    'watch later error state scrolls its retry action into view at 2x text',
    (tester) async {
      tester.view.physicalSize = const Size(640, 240);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final failing = _FailingWatchLaterRepository(
        bookmarksDao: database.bookmarksDao,
        watchLaterDao: database.watchLaterDao,
        subscriptionsDao: database.subscriptionsDao,
        playlistsDao: database.playlistsDao,
      );

      await tester.pumpWidget(
        sizedApp(
          screen(),
          size: const Size(640, 240),
          textScale: 2,
          value: failing,
        ),
      );
      await pumpLibrary(tester);
      await openTab(tester, '稍后观看');

      expect(tester.takeException(), isNull);
      final retry = find.widgetWithText(TextButton, '重试');
      expect(retry, findsOneWidget);

      // 文案 + 重试按钮超出 240dp 视口时，状态区自身滚动，按钮仍可完整点到。
      await tester.ensureVisible(retry);
      await tester.pump();
      final rect = tester.getRect(retry);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(240));
      await tester.tap(retry);
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testLibraryWidgets('hides drag handles while searching or editing', (
    tester,
  ) async {
    final playlistId = await repository.createPlaylist('bilibili', 'Queue');
    for (final video in const [
      VideoModel(id: 'a', title: 'Alpha video', url: 'https://example.com/a'),
      VideoModel(id: 'b', title: 'Beta video', url: 'https://example.com/b'),
    ]) {
      await repository.addToPlaylist(
        playlistId: playlistId,
        sourceId: 'bilibili',
        video: video,
      );
    }

    await tester.pumpWidget(app(screen()));
    await pumpLibrary(tester);
    await openTab(tester, '播放列表');
    expect(find.byIcon(AppIcons.dragHandle), findsNWidgets(2));

    await tester.enterText(find.byType(TextField), 'Alpha');
    await pumpLibrary(tester);
    expect(find.byIcon(AppIcons.dragHandle), findsNothing);

    await tester.enterText(find.byType(TextField), '');
    await pumpLibrary(tester);
    expect(find.byIcon(AppIcons.dragHandle), findsNWidgets(2));

    await tester.tap(find.text('编辑'));
    await pumpLibrary(tester);
    expect(find.byIcon(AppIcons.dragHandle), findsNothing);
  });

  testLibraryWidgets(
    'does not hide watch history or bookmarks that match content filter rules',
    (tester) async {
      final preferences = useInMemoryPreferences();
      final saved = await ContentFilterRulesRepository(preferences)
          .save(ContentFilterRules.fromKeywords(['spoiler']));
      expect(saved.isSuccess(), isTrue);

      await repository.setBookmark(
        sourceId: 'bilibili',
        video: const VideoModel(
          id: 'fav-1',
          title: 'Spoiler favorite',
          url: 'https://example.com/fav-1',
        ),
        bookmarked: true,
      );
      await database.videoDao.insertVideo((
        MediaCompanion(
          sourceId: Value('bilibili'),
          originalId: Value('hist-1'),
          title: Value('Spoiler history'),
          url: Value('https://example.com/hist-1'),
        ),
        VideoCompanion(duration: Value(BigInt.from(60))),
      ));
      final media = await database.videoDao.getVideoMedia('bilibili', 'hist-1');
      await database.mediaHistoryDao.insertMediaHistory(
        MediaHistoryCompanion(
          mediaId: Value(media!.$1.internalId),
          accessedAt: Value(DateTime(2026)),
        ),
      );
      final cubit = MediaHistoryCubit(
        mediaHistoryDao: database.mediaHistoryDao,
      );
      addTearDown(() async {
        if (!cubit.isClosed) await cubit.close();
      });

      await tester.pumpWidget(
        app(
          LocalLibraryScreen(
            history: BlocProvider<MediaHistoryCubit>.value(
              value: cubit,
              child: MediaLibraryScreen(onVideoTap: (_, _) {}),
            ),
            onVideoTap: (_, _) {},
            onCreatorTap: (_, _) {},
          ),
        ),
      );
      await pumpLibrary(tester);

      expect(find.text('Spoiler history'), findsOneWidget);
      await openTab(tester, '收藏');
      expect(find.text('Spoiler favorite'), findsOneWidget);
    },
  );
}

MediaSource _bilibili() => const _FakeSource(id: 'bilibili');

MediaSource _youtube() => const _FakeSource(id: 'youtube');
