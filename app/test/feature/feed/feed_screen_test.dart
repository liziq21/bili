import 'package:app/data/repository/feed_repository.dart';
import 'package:app/database/app_database.dart';
import 'package:app/database/table/local_library.dart';
import 'package:app/design/design.dart';
import 'package:app/domain/feed_load_manager.dart';
import 'package:app/feature/feed/feed_cubit.dart';
import 'package:app/feature/feed/feed_screen.dart';
import 'package:app/feature/feed/widgets/feed_channel_header.dart';
import 'package:app/feature/feed/widgets/feed_entry_tile.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../helpers/media_source_fakes.dart';

void main() {
  late AppDatabase db;
  late FeedCubit cubit;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
    );
  });

  tearDown(() async {
    await cubit.close();
    await db.close();
  });

  /// Drift 的 `NativeDatabase.memory()` 仍走真实异步 I/O，widget 测试的假时钟
  /// 推不动它。任何一次读写都要放进 [WidgetTester.runAsync]，否则测试会卡在
  /// 等待 I/O 的 Future 上（实测整轮挂死到超时）。
  Future<T> io<T>(WidgetTester tester, Future<T> Function() action) async {
    final result = await tester.runAsync(action);
    return result as T;
  }

  Future<void> addSubscription(
    WidgetTester tester,
    String channelId,
    String name, {
    String sourceId = 'bilibili',
  }) => io(
    tester,
    () => db.subscriptionsDao.saveSubscription(
      LocalSubscriptionCompanion.insert(
        sourceId: sourceId,
        originalId: channelId,
        name: name,
      ),
    ),
  );

  Future<void> addEntry(
    WidgetTester tester,
    String channelId,
    String entryId, {
    required String title,
    required DateTime publishedAt,
    bool isRead = false,
    String entryType = FeedEntry.typeVideo,
    String sourceId = 'bilibili',
  }) => io(
    tester,
    () => db.feedDao.upsertEntries([
      FeedEntryCompanion.insert(
        sourceId: sourceId,
        channelId: channelId,
        entryId: entryId,
        entryType: entryType,
        title: title,
        url: 'https://example.com/$entryId',
        publishedAt: Value(publishedAt),
        isRead: Value(isRead),
      ),
    ]),
  );

  Future<void> pumpFeed(
    WidgetTester tester, {
    List<MediaSourceDefinition>? sources,
  }) async {
    final app = BlocProvider<FeedCubit>.value(
      value: cubit,
      child: MaterialApp(
        // material_ui fork 的 MaterialApp 要配 fork 的本地化代理：
        // Flutter 自身的 MaterialApp 不提供 fork 的 MaterialLocalizations。
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const FeedScreen(),
      ),
    );
    await tester.pumpWidget(
      sources == null
          ? app
          : Provider<MediaSourceCatalog>.value(
              value: MediaSourceCatalog(sources),
              child: app,
            ),
    );
  }

  /// 交替「让真实 I/O 落地」与「pump 一帧」直到条件成立。
  Future<void> settleUntil(
    WidgetTester tester,
    bool Function() done, {
    int maxRounds = 100,
  }) async {
    for (var round = 0; round < maxRounds; round++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
      if (done()) return;
    }
    fail('feed state did not settle within $maxRounds rounds');
  }

  Future<void> settle(WidgetTester tester) =>
      settleUntil(tester, () => !cubit.state.isLoading);

  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(FeedScreen)))!;

  /// 拦截剪贴板调用：文章/图文条目没有应用内阅读页，只能复制原始链接。
  List<MethodCall> mockClipboard() {
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') calls.add(call);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    return calls;
  }

  testWidgets('renders one section per channel with its entries', (
    tester,
  ) async {
    await addSubscription(tester, 'c1', 'Channel One');
    await addSubscription(tester, 'c2', 'Channel Two');
    await addEntry(
      tester,
      'c1',
      'v1',
      title: 'First channel video',
      publishedAt: DateTime(2026, 5, 1),
    );
    await addEntry(
      tester,
      'c2',
      'v2',
      title: 'Second channel video',
      publishedAt: DateTime(2026, 5, 2),
    );

    await pumpFeed(tester);
    await settleUntil(tester, () => cubit.state.groups.length == 2);

    expect(find.text('Channel One'), findsOneWidget);
    expect(find.text('Channel Two'), findsOneWidget);
    expect(find.text('First channel video'), findsOneWidget);
    expect(find.text('Second channel video'), findsOneWidget);
  });

  testWidgets(
    'filters the unified feed by source without switching the global source',
    (tester) async {
      await addSubscription(tester, 'c1', 'Channel One');
      await addSubscription(tester, 'c2', 'Channel Two', sourceId: 'youtube');
      await addEntry(
        tester,
        'c1',
        'v1',
        title: 'Bilibili video',
        publishedAt: DateTime(2026, 5, 1),
      );
      await addEntry(
        tester,
        'c2',
        'v2',
        title: 'YouTube video',
        publishedAt: DateTime(2026, 5, 2),
        sourceId: 'youtube',
      );

      await pumpFeed(
        tester,
        sources: [
          MediaSourceDefinition(
            id: 'bilibili',
            fallbackName: 'Bilibili',
            create: TestMediaSource.new,
          ),
          MediaSourceDefinition(
            id: 'youtube',
            fallbackName: 'YouTube',
            create: () => const TestMediaSource(id: 'youtube'),
          ),
        ],
      );
      await settleUntil(tester, () => cubit.state.groups.length == 2);

      // 全来源时间线：两个来源的条目同时可见，并按发布时间倒序。
      expect(find.text('Bilibili video'), findsOneWidget);
      expect(find.text('YouTube video'), findsOneWidget);
      expect(cubit.state.groups.map((group) => group.sourceId), [
        'youtube',
        'bilibili',
      ]);

      await tester.tap(find.byIcon(AppIcons.filter));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('YouTube').last);
      await tester.pump();

      expect(cubit.state.sourceFilter, 'youtube');
      expect(find.text('YouTube video'), findsOneWidget);
      expect(find.text('Bilibili video'), findsNothing);

      await tester.tap(find.byIcon(AppIcons.filter));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text(l10nOf(tester).feedFilterAll).last);
      await tester.pump();

      expect(cubit.state.sourceFilter, isNull);
      expect(find.text('Bilibili video'), findsOneWidget);
      expect(find.text('YouTube video'), findsOneWidget);
    },
  );

  testWidgets('tapping the channel header collapses and expands its entries', (
    tester,
  ) async {
    await addSubscription(tester, 'c1', 'Channel One');
    await addEntry(
      tester,
      'c1',
      'v1',
      title: 'Collapsible video',
      publishedAt: DateTime(2026, 5, 1),
    );

    await pumpFeed(tester);
    await settleUntil(tester, () => cubit.state.groups.isNotEmpty);

    expect(find.text('Collapsible video'), findsOneWidget);
    expect(cubit.state.isExpanded('bilibili/c1'), isTrue);

    await tester.tap(find.text('Channel One'));
    await tester.pumpAndSettle();
    expect(cubit.state.isExpanded('bilibili/c1'), isFalse);
    expect(find.text('Collapsible video'), findsNothing);

    await tester.tap(find.text('Channel One'));
    await tester.pumpAndSettle();
    expect(cubit.state.isExpanded('bilibili/c1'), isTrue);
    expect(find.text('Collapsible video'), findsOneWidget);
  });

  testWidgets('collapsing one channel keeps the other channel rendered', (
    tester,
  ) async {
    await addSubscription(tester, 'c1', 'Channel One');
    await addSubscription(tester, 'c2', 'Channel Two');
    await addEntry(
      tester,
      'c1',
      'v1',
      title: 'Collapsed video',
      publishedAt: DateTime(2026, 5, 2),
    );
    await addEntry(
      tester,
      'c2',
      'v2',
      title: 'Still visible video',
      publishedAt: DateTime(2026, 5, 1),
    );

    await pumpFeed(tester);
    await settleUntil(tester, () => cubit.state.groups.length == 2);

    await tester.tap(find.text('Channel Two'));
    await tester.pumpAndSettle();

    // 扁平行列表的下标会随收起整体前移：另一组条目必须仍然渲染在正确位置。
    expect(cubit.state.isExpanded('bilibili/c2'), isFalse);
    expect(find.text('Still visible video'), findsNothing);
    expect(find.text('Collapsed video'), findsOneWidget);
    expect(find.text('Channel One'), findsOneWidget);
    expect(find.text('Channel Two'), findsOneWidget);
  });

  testWidgets('tapping an entry marks it read and forwards its id', (
    tester,
  ) async {
    final opened = <(String, String)>[];
    await addSubscription(tester, 'c1', 'Channel One');
    await addEntry(
      tester,
      'c1',
      'v1',
      title: 'Playable video',
      publishedAt: DateTime(2026, 5, 1),
    );

    await tester.pumpWidget(
      BlocProvider<FeedCubit>.value(
        value: cubit,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: FeedScreen(
            onVideo: (sourceId, videoId) => opened.add((sourceId, videoId)),
          ),
        ),
      ),
    );
    await settleUntil(tester, () => cubit.state.groups.isNotEmpty);

    await tester.tap(find.text('Playable video'));
    await tester.pump();

    expect(opened, [('bilibili', 'v1')]);
    await settleUntil(tester, () => cubit.state.groups.single.unreadCount == 0);
    expect(cubit.state.groups.single.unreadCount, 0);
  });

  testWidgets('opens a video with its own source, not the selected one', (
    tester,
  ) async {
    final opened = <(String, String)>[];
    await addSubscription(tester, 'b1', 'Bili channel');
    await addSubscription(tester, 'y1', 'YouTube channel', sourceId: 'youtube');
    await addEntry(
      tester,
      'b1',
      'v1',
      title: 'Bili video',
      publishedAt: DateTime(2026, 5, 1),
    );
    await addEntry(
      tester,
      'y1',
      'y2',
      title: 'YouTube video',
      publishedAt: DateTime(2026, 5, 2),
      sourceId: 'youtube',
    );

    await tester.pumpWidget(
      BlocProvider<FeedCubit>.value(
        value: cubit,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: FeedScreen(
            onVideo: (sourceId, videoId) => opened.add((sourceId, videoId)),
          ),
        ),
      ),
    );
    await settleUntil(tester, () => cubit.state.groups.length == 2);

    await tester.tap(find.text('YouTube video'));
    await tester.pump();

    // 全局选中来源与条目来源无关：回调必须带上条目自己的来源。
    expect(opened, [('youtube', 'y2')]);
  });

  testWidgets('tapping an article copies its link instead of navigating', (
    tester,
  ) async {
    final opened = <(String, String)>[];
    await addSubscription(tester, 'c1', 'Channel One');
    await addEntry(
      tester,
      'c1',
      'cv1',
      title: 'Article entry',
      publishedAt: DateTime(2026, 5, 1),
      entryType: FeedEntry.typeArticle,
    );

    final clipboardCalls = mockClipboard();

    await tester.pumpWidget(
      BlocProvider<FeedCubit>.value(
        value: cubit,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: FeedScreen(
            onVideo: (sourceId, videoId) => opened.add((sourceId, videoId)),
          ),
        ),
      ),
    );
    await settleUntil(tester, () => cubit.state.groups.isNotEmpty);

    await tester.tap(find.text('Article entry'));
    await tester.pump();

    // 没有应用内文章页：只复制链接，不把 cv 号当视频 id 打开。
    expect(opened, isEmpty);
    expect(clipboardCalls, hasLength(1));
    expect(
      (clipboardCalls.single.arguments as Map<Object?, Object?>)['text'],
      'https://example.com/cv1',
    );
    await settleUntil(tester, () => cubit.state.groups.single.unreadCount == 0);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('renders videos and articles in one timeline by type', (
    tester,
  ) async {
    await addSubscription(tester, 'c1', 'Channel One');
    await addEntry(
      tester,
      'c1',
      'v1',
      title: 'Mixed video',
      publishedAt: DateTime(2026, 5, 1),
    );
    await addEntry(
      tester,
      'c1',
      'cv1',
      title: 'Mixed article',
      publishedAt: DateTime(2026, 5, 2),
      entryType: FeedEntry.typeArticle,
    );

    await pumpFeed(tester);
    await settleUntil(tester, () => cubit.state.groups.isNotEmpty);

    // 同一频道的时间线里，两种类型各自带自己的标签，不会都显示成视频。
    final l10n = l10nOf(tester);
    expect(find.text('Mixed video'), findsOneWidget);
    expect(find.text('Mixed article'), findsOneWidget);
    expect(find.text(l10n.feedEntryTypeVideo), findsOneWidget);
    expect(find.text(l10n.feedEntryTypeArticle), findsOneWidget);
  });

  testWidgets('tapping a post copies its link instead of navigating', (
    tester,
  ) async {
    final opened = <(String, String)>[];
    await addSubscription(tester, 'c1', 'Channel One');
    await addEntry(
      tester,
      'c1',
      'post-1',
      title: 'Post entry',
      publishedAt: DateTime(2026, 5, 1),
      entryType: FeedEntry.typePost,
    );

    final clipboardCalls = mockClipboard();

    await tester.pumpWidget(
      BlocProvider<FeedCubit>.value(
        value: cubit,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: FeedScreen(
            onVideo: (sourceId, videoId) => opened.add((sourceId, videoId)),
          ),
        ),
      ),
    );
    await settleUntil(tester, () => cubit.state.groups.isNotEmpty);

    await tester.tap(find.text('Post entry'));
    await tester.pump();

    // 图文没有应用内浏览页：只复制链接，不按视频打开。
    expect(opened, isEmpty);
    expect(clipboardCalls, hasLength(1));
    expect(
      (clipboardCalls.single.arguments as Map<Object?, Object?>)['text'],
      'https://example.com/post-1',
    );
    await settleUntil(tester, () => cubit.state.groups.single.unreadCount == 0);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('shows the unread badge and drops it once the channel is read', (
    tester,
  ) async {
    await addSubscription(tester, 'c1', 'Channel One');
    await addEntry(
      tester,
      'c1',
      'v1',
      title: 'Unread video',
      publishedAt: DateTime(2026, 5, 1),
    );

    await pumpFeed(tester);
    await settleUntil(tester, () => cubit.state.groups.isNotEmpty);

    final l10n = l10nOf(tester);
    // 角标视觉上只显示数字，读屏文案由 Semantics 标签提供。
    expect(find.byType(UnreadBadge), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(
      tester.widget<UnreadBadge>(find.byType(UnreadBadge)).label,
      l10n.feedUnreadCount(1),
    );
    expect(find.byTooltip(l10n.feedMarkAllRead), findsOneWidget);

    await io(tester, () => cubit.markChannelRead(cubit.state.groups.single));
    await settleUntil(tester, () => cubit.state.groups.single.unreadCount == 0);

    expect(find.byType(UnreadBadge), findsNothing);
    expect(find.byTooltip(l10n.feedMarkAllRead), findsNothing);
  });

  testWidgets('a 120-entry channel builds only the rows on screen', (
    tester,
  ) async {
    // Given one channel with 120 stored entries.
    await addSubscription(tester, 'c1', 'Channel One');
    for (var index = 0; index < 120; index++) {
      await addEntry(
        tester,
        'c1',
        'v$index',
        title: 'Entry $index',
        publishedAt: DateTime(2026, 5, 1).add(Duration(minutes: index)),
      );
    }

    // When the feed renders.
    await pumpFeed(tester);
    await settleUntil(tester, () => cubit.state.groups.isNotEmpty);

    // Then all entries are in state, but only the visible slice is in the tree.
    expect(cubit.state.groups.single.entries, hasLength(120));
    expect(tester.widgetList(find.byType(FeedEntryTile)).length, lessThan(120));
    expect(find.byType(FeedEntryTile), findsWidgets);
  });

  testWidgets('renders the empty state when nothing is stored', (tester) async {
    await pumpFeed(tester);
    await settle(tester);

    final l10n = l10nOf(tester);
    expect(find.text(l10n.feedEmptyTitle), findsOneWidget);
    expect(find.text(l10n.feedEmptyDescription), findsOneWidget);
  });

  testWidgets('refreshes when the retained branch becomes visible again', (
    tester,
  ) async {
    final manager = _RecordingFeedLoadManager();
    final feedCubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      sourceId: 'bilibili',
      feedLoadManager: manager,
    );
    addTearDown(feedCubit.close);

    Widget build({required bool visible}) => TickerMode(
      enabled: visible,
      child: BlocProvider<FeedCubit>.value(
        value: feedCubit,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const FeedScreen(),
        ),
      ),
    );

    await tester.pumpWidget(build(visible: false));
    await tester.pump();
    final loadsOnEntry = manager.loadedSourceIds.length;
    expect(loadsOnEntry, 1);

    await tester.pumpWidget(build(visible: true));
    await tester.pump();

    expect(manager.loadedSourceIds.length, loadsOnEntry + 1);
  });

  testWidgets('the app bar refresh action triggers an incremental load', (
    tester,
  ) async {
    final manager = _RecordingFeedLoadManager();
    final feedCubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      sourceId: 'bilibili',
      feedLoadManager: manager,
    );
    addTearDown(feedCubit.close);

    await tester.pumpWidget(
      BlocProvider<FeedCubit>.value(
        value: feedCubit,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const FeedScreen(),
        ),
      ),
    );
    await tester.pump();

    // 进入页面已经拉过一次；按钮再触发一次。
    final loadsBeforeTap = manager.loadedSourceIds.length;
    expect(find.byIcon(AppIcons.refresh), findsOneWidget);

    await tester.tap(find.byIcon(AppIcons.refresh));
    await tester.pump();

    expect(manager.loadedSourceIds.length, loadsBeforeTap + 1);
    expect(manager.loadedSourceIds, everyElement('bilibili'));
  });

  testWidgets('the app bar refresh action sits on the content margin', (
    tester,
  ) async {
    // 与首页的齿轮图标共用同一个内边距 token：两页切换时右上角的图标不能
    // 相差几个像素（#834 之后两页仍各自调数值，这里锁住结果）。
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final manager = _RecordingFeedLoadManager();
    final feedCubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      sourceId: 'bilibili',
      feedLoadManager: manager,
    );
    addTearDown(feedCubit.close);

    await tester.pumpWidget(
      BlocProvider<FeedCubit>.value(
        value: feedCubit,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const FeedScreen(),
        ),
      ),
    );
    await tester.pump();

    final action = tester.getRect(find.byIcon(AppIcons.refresh));
    final title = tester.getRect(
      find
          .descendant(of: find.byType(AppBar), matching: find.byType(Text))
          .first,
    );

    expect(title.left, moreOrLessEquals(16));
    expect(action.right, moreOrLessEquals(400 - 16));
  });
}

final class _RecordingFeedLoadManager() implements FeedLoadManager {
  final loadedSourceIds = <String>[];

  @override
  Future<FeedLoadResult> load({required String sourceId}) async {
    loadedSourceIds.add(sourceId);
    return const FeedLoadResult();
  }
}
