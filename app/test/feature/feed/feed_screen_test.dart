import 'dart:async';

import 'package:app/data/repository/feed_repository.dart';
import 'package:app/database/app_database.dart';
import 'package:app/database/table/local_library.dart';
import 'package:app/design/design.dart';
import 'package:app/domain/feed_load_manager.dart';
import 'package:app/domain/feed_refresh_report.dart';
import 'package:app/feature/feed/feed_cubit.dart';
import 'package:app/feature/feed/feed_screen.dart';
import 'package:app/feature/feed/widgets/feed_channel_header.dart';
import 'package:app/feature/feed/widgets/feed_entry_tile.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/routing/navigation_callbacks.dart';
import 'package:app/ui/metadata_line.dart';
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

  /// 用例内自建的 cubit 在这里登记，由文件级 [tearDown] 关闭。
  ///
  /// 不能在用例体内 `addTearDown(cubit.close)`：那里跑在假时钟区域里，取消
  /// Drift 查询流要等一个零延迟 timer，假时钟推不动，`db.close()` 会一直等。
  final extraCubits = <FeedCubit>[];

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
    );
  });

  tearDown(() async {
    await cubit.close();
    for (final extra in extraCubits) {
      await extra.close();
    }
    extraCubits.clear();
    // 不 await：用例结束时可能还有未落地的查询，假时钟推不动它们，等下去会
    // 让 teardown 永久卡住。内存库随测试进程结束回收。
    unawaited(db.close());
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
    SourceVideoNavCallback? onVideo,
    ValueChanged<FeedEntryEntity>? onOpenEntry,
    FeedCubit? target,
    Locale? locale,
  }) async {
    final app = BlocProvider<FeedCubit>.value(
      value: target ?? cubit,
      child: MaterialApp(
        // material_ui fork 的 MaterialApp 要配 fork 的本地化代理：
        // Flutter 自身的 MaterialApp 不提供 fork 的 MaterialLocalizations。
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: FeedScreen(onVideo: onVideo, onOpenEntry: onOpenEntry),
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
      // 来源筛选下推到 SQL，新一页要走一次真实查询，不能只 pump 一帧。
      await settleUntil(
        tester,
        () => cubit.state.sourceFilter == 'youtube' && !cubit.state.isLoading,
      );
      await settleUntil(tester, () => cubit.state.groups.length == 1);

      expect(cubit.state.sourceFilter, 'youtube');
      expect(find.text('YouTube video'), findsOneWidget);
      expect(find.text('Bilibili video'), findsNothing);

      await tester.tap(find.byIcon(AppIcons.filter));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text(l10nOf(tester).feedFilterAll).last);
      await tester.pump();
      await settleUntil(
        tester,
        () =>
            cubit.state.sourceFilter == null && cubit.state.groups.length == 2,
      );

      expect(cubit.state.sourceFilter, isNull);
      expect(find.text('Bilibili video'), findsOneWidget);
      expect(find.text('YouTube video'), findsOneWidget);

      // 每次重建查询流都会取消上一条 Drift 流，Drift 用零延迟 timer 延迟释放
      // 缓存；测试结束前把 timer 走完，否则会被判成遗留 timer。
      await tester.pump(const Duration(milliseconds: 10));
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

    await pumpFeed(
      tester,
      onVideo: (sourceId, videoId) => opened.add((sourceId, videoId)),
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

    await pumpFeed(
      tester,
      onVideo: (sourceId, videoId) => opened.add((sourceId, videoId)),
    );
    await settleUntil(tester, () => cubit.state.groups.length == 2);

    await tester.tap(find.text('YouTube video'));
    await tester.pump();

    // 全局选中来源与条目来源无关：回调必须带上条目自己的来源。
    expect(opened, [('youtube', 'y2')]);
  });

  testWidgets('tapping an article opens its detail page, not the player', (
    tester,
  ) async {
    final opened = <(String, String)>[];
    final detailed = <FeedEntryEntity>[];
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

    await pumpFeed(
      tester,
      onVideo: (sourceId, videoId) => opened.add((sourceId, videoId)),
      onOpenEntry: detailed.add,
    );
    await settleUntil(tester, () => cubit.state.groups.isNotEmpty);

    await tester.tap(find.text('Article entry'));
    await tester.pump();

    // 详情页拿到三段标识，cv 号不会被当视频 id 打开，也不会被悄悄复制。
    expect(opened, isEmpty);
    expect(clipboardCalls, isEmpty);
    expect(detailed.single.sourceId, 'bilibili');
    expect(detailed.single.channelId, 'c1');
    expect(detailed.single.entryId, 'cv1');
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
    final labels = tester
        .widgetList<MetadataLine>(find.byType(MetadataLine))
        .map((line) => line.parts.first.text);
    expect(
      labels,
      containsAll([l10n.feedEntryTypeVideo, l10n.feedEntryTypeArticle]),
    );
  });

  testWidgets('tapping a post opens its detail page, not the player', (
    tester,
  ) async {
    final opened = <(String, String)>[];
    final detailed = <FeedEntryEntity>[];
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

    await pumpFeed(
      tester,
      onVideo: (sourceId, videoId) => opened.add((sourceId, videoId)),
      onOpenEntry: detailed.add,
    );
    await settleUntil(tester, () => cubit.state.groups.isNotEmpty);

    await tester.tap(find.text('Post entry'));
    await tester.pump();

    // 图文走详情页，不按视频打开。
    expect(opened, isEmpty);
    expect(clipboardCalls, isEmpty);
    expect(detailed.single.entryId, 'post-1');
    await settleUntil(tester, () => cubit.state.groups.single.unreadCount == 0);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets(
    'keeps the feed branch and scroll position after a detail visit',
    (tester) async {
      // Given a long filtered timeline and a detail page pushed over it.
      await addSubscription(tester, 'c1', 'Channel One');
      await addSubscription(tester, 'c2', 'Channel Two', sourceId: 'youtube');
      for (var index = 0; index < 12; index++) {
        await addEntry(
          tester,
          'c1',
          'cv$index',
          title: 'Article $index',
          publishedAt: DateTime(2026, 5, 1).add(Duration(days: index)),
          entryType: FeedEntry.typeArticle,
        );
      }
      await addEntry(
        tester,
        'c2',
        'cv-hidden',
        title: 'Hidden article',
        publishedAt: DateTime(2026, 5, 1),
        entryType: FeedEntry.typeArticle,
        sourceId: 'youtube',
      );

      await tester.pumpWidget(
        BlocProvider<FeedCubit>.value(
          value: cubit,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => FeedScreen(
                onOpenEntry: (entry) => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (context) => Scaffold(
                      appBar: AppBar(),
                      body: const Center(child: Text('Detail page')),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await settleUntil(tester, () => cubit.state.groups.isNotEmpty);
      cubit
        ..setSourceFilter('bilibili')
        ..setUnreadOnly(unreadOnly: true);
      await tester.pump();
      await settleUntil(
        tester,
        () => cubit.state.sourceFilter == 'bilibili' && cubit.state.unreadOnly,
      );

      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pump();
      final feedElement = tester.element(find.byType(FeedScreen));
      final offsetBefore = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .pixels;
      expect(offsetBefore, greaterThan(0));

      // When the detail page is pushed and popped.
      await tester.tap(find.byType(FeedEntryTile).first);
      await tester.pumpAndSettle();
      expect(find.text('Detail page'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();

      // Then the feed branch was never rebuilt: same element, same offset, and
      // the same cubit still carries both filters. 前两条抓「分支被替换」，
      // 后两条抓「实例没换但筛选被清空」——两种回归的形态不同，都要守。
      expect(tester.element(find.byType(FeedScreen)), same(feedElement));
      expect(find.text('Hidden article'), findsNothing);
      expect(cubit.state.sourceFilter, 'bilibili');
      expect(cubit.state.unreadOnly, isTrue);
      final offsetAfter = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .pixels;
      expect(offsetAfter, offsetBefore);
    },
  );

  testWidgets('copies the link when the host provides no detail page', (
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

    await pumpFeed(
      tester,
      onVideo: (sourceId, videoId) => opened.add((sourceId, videoId)),
    );
    await settleUntil(tester, () => cubit.state.groups.isNotEmpty);

    await tester.tap(find.text('Article entry'));
    await tester.pump();

    // 没有可推的详情页时点击不能落空：退回复制原文链接。
    expect(opened, isEmpty);
    expect(clipboardCalls, hasLength(1));
    expect(
      (clipboardCalls.single.arguments as Map<Object?, Object?>)['text'],
      'https://example.com/cv1',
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
    expect(
      find.descendant(of: find.byType(UnreadBadge), matching: find.text('1')),
      findsOneWidget,
    );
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

  testWidgets(
    'a long channel loads one page at a time and builds visible rows',
    (tester) async {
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

      // Then only the first page is in state, and only the visible slice is built.
      expect(cubit.state.groups.single.entries, hasLength(50));
      expect(cubit.state.hasMoreEntries, isTrue);
      expect(
        tester.widgetList(find.byType(FeedEntryTile)).length,
        lessThan(50),
      );
      expect(find.byType(FeedEntryTile), findsWidgets);

      // 加载更多按页追加：点两次补齐三页，第三次之后没有更多。
      for (final expected in [100, 120]) {
        await tester.scrollUntilVisible(
          find.text(l10nOf(tester).feedLoadMore),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text(l10nOf(tester).feedLoadMore));
        await tester.pump();
        await settleUntil(
          tester,
          () => cubit.state.groups.single.entries.length == expected,
        );
      }

      expect(cubit.state.hasMoreEntries, isFalse);
      expect(find.text(l10nOf(tester).feedLoadMore), findsNothing);
      expect(
        tester.widgetList(find.byType(FeedEntryTile)).length,
        lessThan(120),
      );
    },
  );

  testWidgets('renders the empty state when nothing is stored', (tester) async {
    await pumpFeed(tester);
    await settle(tester);

    final l10n = l10nOf(tester);
    expect(find.text(l10n.feedEmptyTitle), findsOneWidget);
    expect(find.text(l10n.feedEmptyDescription), findsOneWidget);
  });

  testWidgets(
    'does not refresh when the retained branch becomes visible again',
    (tester) async {
      final manager = _RecordingFeedLoadManager();
      final feedCubit = FeedCubit(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
        sourceId: 'bilibili',
        feedLoadManager: manager,
      );
      extraCubits.add(feedCubit);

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
      await settleUntil(tester, () => !feedCubit.state.isLoading);
      final loadsOnEntry = manager.loadedSourceIds.length;
      expect(loadsOnEntry, 1);

      // Switching back to the feed tab only shows the local data: the branch
      // becoming visible again is not a reason to hit the network (#1172).
      await tester.pumpWidget(build(visible: true));
      await tester.pump();
      expect(manager.loadedSourceIds.length, loadsOnEntry);
    },
  );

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
    extraCubits.add(feedCubit);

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

  testWidgets('names the app bar refresh progress while a refresh runs', (
    tester,
  ) async {
    // Given a refresh that has not finished yet.
    final gate = Completer<FeedRefreshReport>();
    final feedCubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      refresher: _PendingRefresher(gate.future),
    );
    extraCubits.add(feedCubit);

    final semantics = tester.ensureSemantics();
    try {
      await pumpFeed(tester, target: feedCubit);
      await settleUntil(tester, () => feedCubit.state.isRefreshing);

      // Then the spinner that replaces the refresh button still carries a
      // name, instead of leaving screen readers with an unnamed progress.
      final l10n = l10nOf(tester);
      expect(find.byIcon(AppIcons.refresh), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.bySemanticsLabel(l10n.feedRefreshInProgress),
        ),
        findsOneWidget,
      );
    } finally {
      gate.complete(const FeedRefreshReport());
      semantics.dispose();
    }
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
    extraCubits.add(feedCubit);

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

  testWidgets('shows the total unread count in the app bar', (tester) async {
    await addSubscription(tester, 'c1', 'Channel One');
    await addEntry(
      tester,
      'c1',
      'v1',
      title: 'Unread video',
      publishedAt: DateTime(2026, 5, 2),
    );
    await addEntry(
      tester,
      'c1',
      'v2',
      title: 'Read video',
      publishedAt: DateTime(2026, 5, 1),
      isRead: true,
    );

    await pumpFeed(tester);
    await settleUntil(tester, () => cubit.state.unreadCount == 1);

    // 频道头部的未读角标也是 Material `Badge`，这里只看 AppBar 里的总数。
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.widgetWithText(Badge, '1'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('announces the app bar unread total instead of a bare number', (
    tester,
  ) async {
    await addSubscription(tester, 'c1', 'Channel One');
    await addEntry(
      tester,
      'c1',
      'v1',
      title: 'Unread video',
      publishedAt: DateTime(2026, 5, 2),
    );

    final semantics = tester.ensureSemantics();
    try {
      await pumpFeed(tester);
      await settleUntil(tester, () => cubit.state.totalUnreadCount == 1);

      final l10n = l10nOf(tester);
      final label = l10n.feedUnreadCount(1);
      final appBarBadge = find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(Badge),
      );
      // 视觉仍是裸数字。
      expect(appBarBadge, findsOneWidget);
      expect(
        find.descendant(of: appBarBadge, matching: find.text('1')),
        findsOneWidget,
      );
      // 读屏拿到的是「1 条未读」，而不是一个孤立数字。
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.bySemanticsLabel(label),
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('1'), findsNothing);

      // 「只看未读」开关自身的名称与动作没有被角标语义吃掉。
      expect(find.byTooltip(l10n.feedFilterUnreadOnly), findsOneWidget);
      await tester.tap(find.byTooltip(l10n.feedFilterUnreadOnly));
      await tester.pump();
      expect(cubit.state.unreadOnly, isTrue);

      // 未读清零后角标不再产生语义节点。
      unawaited(cubit.markAllSourcesRead());
      await settleUntil(tester, () => cubit.state.totalUnreadCount == 0);
      expect(find.bySemanticsLabel(label), findsNothing);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('toggles the unread filter and restores read entries', (
    tester,
  ) async {
    await addSubscription(tester, 'c1', 'Channel One');
    await addEntry(
      tester,
      'c1',
      'v1',
      title: 'Unread video',
      publishedAt: DateTime(2026, 5, 2),
    );
    await addEntry(
      tester,
      'c1',
      'v2',
      title: 'Read video',
      publishedAt: DateTime(2026, 5, 1),
      isRead: true,
    );

    await pumpFeed(tester);
    await settleUntil(tester, () => cubit.state.groups.isNotEmpty);
    expect(find.text('Read video'), findsOneWidget);

    await tester.tap(find.byIcon(AppIcons.unreadFilter));
    await tester.pump();

    expect(cubit.state.unreadOnly, isTrue);
    expect(find.text('Read video'), findsNothing);
    expect(find.text('Unread video'), findsOneWidget);

    // 选中态换成实心字形，按钮仍在原位置。
    await tester.tap(find.byIcon(AppIcons.unreadFilterSelected));
    await tester.pump();

    expect(cubit.state.unreadOnly, isFalse);
    expect(find.text('Read video'), findsOneWidget);
  });

  testWidgets('marks a read entry unread from the entry menu', (tester) async {
    await addSubscription(tester, 'c1', 'Channel One');
    await addEntry(
      tester,
      'c1',
      'v1',
      title: 'Read video',
      publishedAt: DateTime(2026, 5, 1),
      isRead: true,
    );

    await pumpFeed(tester);
    await settleUntil(tester, () => cubit.state.groups.isNotEmpty);

    await tester.tap(find.byIcon(AppIcons.moreVert));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10nOf(tester).feedMarkEntryUnread));
    await tester.pumpAndSettle();

    await settleUntil(tester, () => cubit.state.unreadCount == 1);
    expect(cubit.state.groups.single.entries.single.isRead, isFalse);
    expect(find.byType(UnreadBadge), findsOneWidget);
  });

  testWidgets('marks every source read from the app bar', (tester) async {
    await addSubscription(tester, 'c1', 'Bili channel');
    await addSubscription(tester, 'c2', 'Tube channel', sourceId: 'youtube');
    await addEntry(
      tester,
      'c1',
      'v1',
      title: 'Bili video',
      publishedAt: DateTime(2026, 5, 1),
    );
    await addEntry(
      tester,
      'c2',
      'v2',
      title: 'Tube video',
      publishedAt: DateTime(2026, 5, 2),
      sourceId: 'youtube',
    );

    await pumpFeed(tester);
    await settleUntil(tester, () => cubit.state.unreadCount == 2);
    expect(find.byType(UnreadBadge), findsNWidgets(2));

    await tester.tap(find.byTooltip(l10nOf(tester).feedMarkAllSourcesRead));
    await settleUntil(tester, () => cubit.state.unreadCount == 0);

    expect(find.byType(UnreadBadge), findsNothing);
    expect(find.text('Bili video'), findsOneWidget);
    expect(find.text('Tube video'), findsOneWidget);
  });

  testWidgets('keeps every app bar action on a narrow large-text screen', (
    tester,
  ) async {
    // 4 个动作 + 标题是应用栏最挤的组合：360dp、1.3 倍字体仍不能溢出。
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await addSubscription(tester, 'c1', 'A rather long channel name');
    await addSubscription(tester, 'c2', 'Second channel', sourceId: 'youtube');
    await addEntry(
      tester,
      'c1',
      'v1',
      title: 'Video',
      publishedAt: DateTime(2026, 5, 1),
    );
    await addEntry(
      tester,
      'c2',
      'v2',
      title: 'Second video',
      publishedAt: DateTime(2026, 5, 2),
      sourceId: 'youtube',
    );

    // cubit 在种子数据之后创建：它的首次读取会和 runAsync 里的写入抢同一个
    // 数据库队列，先建 cubit 会让后续写入卡住。
    final refreshCubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      refresher: _NoopRefresher(),
    );
    extraCubits.add(refreshCubit);

    await tester.pumpWidget(
      BlocProvider<FeedCubit>.value(
        value: refreshCubit,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const FeedScreen(),
        ),
      ),
    );
    await settleUntil(tester, () => refreshCubit.state.groups.isNotEmpty);

    expect(tester.takeException(), isNull);
    // 分组头部也有「全部已读」，这里只断言应用栏自己的动作仍在。
    Finder inAppBar(IconData icon) =>
        find.descendant(of: find.byType(AppBar), matching: find.byIcon(icon));
    expect(inAppBar(AppIcons.filter), findsOneWidget);
    expect(inAppBar(AppIcons.unreadFilter), findsOneWidget);
    expect(inAppBar(AppIcons.markAllRead), findsOneWidget);
    expect(inAppBar(AppIcons.refresh), findsOneWidget);
  });

  testWidgets('keeps the global unread count while a source filter is on', (
    tester,
  ) async {
    await addSubscription(tester, 'c1', 'Bili channel');
    await addSubscription(tester, 'c2', 'Tube channel', sourceId: 'youtube');
    await addEntry(
      tester,
      'c1',
      'v1',
      title: 'Bili video',
      publishedAt: DateTime(2026, 5, 1),
    );
    await addEntry(
      tester,
      'c2',
      'v2',
      title: 'Tube video',
      publishedAt: DateTime(2026, 5, 2),
      isRead: true,
      sourceId: 'youtube',
    );

    await pumpFeed(tester);
    await settleUntil(tester, () => cubit.state.totalUnreadCount == 1);

    // 筛选到已经全部读完的来源：角标仍是全来源的 1 条。
    cubit.setSourceFilter('youtube');
    await tester.pump();
    await settleUntil(tester, () => cubit.state.groups.length == 1);
    expect(
      find.descendant(of: find.byType(Badge), matching: find.text('1')),
      findsOneWidget,
    );

    // 「全部标记为已读」覆盖所有来源，不能因为当前来源没有未读而禁用。
    await tester.tap(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(AppIcons.markAllRead),
      ),
    );
    await settleUntil(tester, () => cubit.state.totalUnreadCount == 0);

    expect(find.byType(UnreadBadge), findsNothing);
  });

  testWidgets('shows the nothing-unread state when the filter has no matches', (
    tester,
  ) async {
    await addSubscription(tester, 'c1', 'Channel One');
    await addEntry(
      tester,
      'c1',
      'v1',
      title: 'Read video',
      publishedAt: DateTime(2026, 5, 1),
      isRead: true,
    );

    await pumpFeed(tester);
    await settleUntil(tester, () => cubit.state.groups.isNotEmpty);

    await tester.tap(find.byIcon(AppIcons.unreadFilter));
    await tester.pump();

    final l10n = l10nOf(tester);
    expect(find.text(l10n.feedNoUnreadTitle), findsOneWidget);
    expect(find.text(l10n.feedEmptyTitle), findsNothing);
  });

  testWidgets('scrolling the list keeps entries unread', (tester) async {
    await addSubscription(tester, 'c1', 'Channel One');
    for (var index = 0; index < 20; index++) {
      await addEntry(
        tester,
        'c1',
        'v$index',
        title: 'Video $index',
        publishedAt: DateTime(2026, 5, 1).add(Duration(minutes: index)),
      );
    }

    await pumpFeed(tester);
    await settleUntil(tester, () => cubit.state.unreadCount == 20);

    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pump();

    expect(cubit.state.unreadCount, 20);
    expect(
      await io(tester, () => db.feedDao.getUnreadCountForAllSources()),
      20,
    );
  });
  testWidgets('refreshes on resume only after the auto refresh cooldown', (
    tester,
  ) async {
    // Given a feed page whose first refresh already finished at 12:00.
    var now = DateTime(2026, 5, 1, 12);
    final refresher = _CountingRefresher();
    final feedCubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      refresher: refresher,
      now: () => now,
    );
    extraCubits.add(feedCubit);
    await pumpFeed(tester, target: feedCubit);
    await settleUntil(tester, () => refresher.calls == 1);

    // When the app returns to the foreground within the cooldown.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    // Then no second round of requests goes out.
    expect(refresher.calls, 1);

    // When it returns again five minutes after the last completion.
    now = now.add(const Duration(minutes: 5));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settleUntil(tester, () => refresher.calls == 2);

    // Then exactly one extra check ran on resume, and nothing polls after it:
    // ten more minutes of clock time add no further request.
    expect(refresher.calls, 2);
    await tester.pump(const Duration(minutes: 10));
    expect(refresher.calls, 2);
  });

  testWidgets(
    'names the app bar refresh entry point after refreshing, not retrying',
    (tester) async {
      // Given a healthy feed whose only refresh entry point is the app bar.
      final feedCubit = FeedCubit(
        feedDao: db.feedDao,
        subscriptionsDao: db.subscriptionsDao,
        refresher: _NoopRefresher(),
      );
      extraCubits.add(feedCubit);

      // The wording itself is the contract here, so it is spelled out rather
      // than read back from the same ARB the widget reads: a wrong translation
      // of feedRefresh must fail this test.
      for (final (locale, label) in const [
        (Locale('en'), 'Refresh'),
        (Locale('zh'), '刷新'),
      ]) {
        await pumpFeed(tester, target: feedCubit, locale: locale);
        await settleUntil(tester, () => !feedCubit.state.isRefreshing);

        final l10n = l10nOf(tester);

        // Then the button reads as a refresh. Nothing on a healthy feed is in
        // an error state, so the generic retry label must not appear at all:
        // on desktop this button is the only refresh entry point.
        expect(l10n.feedRefresh, label);
        expect(l10n.retry, isNot(label));
        expect(find.byTooltip(label), findsOneWidget);
        expect(find.byTooltip(l10n.retry), findsNothing);
      }
    },
  );

  testWidgets('shows which source failed and retries only that source', (
    tester,
  ) async {
    // Given a refresh that left one source failing.
    final refresher = _CountingRefresher(
      report: const FeedRefreshReport(
        outcomes: [
          FeedSourceRefreshOutcome(
            sourceId: 'bilibili',
            status: FeedSourceRefreshStatus.noUpdate,
          ),
          FeedSourceRefreshOutcome(
            sourceId: 'youtube',
            status: FeedSourceRefreshStatus.failed,
          ),
        ],
      ),
    );
    await addSubscription(tester, 'c1', 'One');
    await addEntry(
      tester,
      'c1',
      'v1',
      title: 'Cached video',
      publishedAt: DateTime(2026, 5, 1),
    );
    final feedCubit = FeedCubit(
      feedDao: db.feedDao,
      subscriptionsDao: db.subscriptionsDao,
      refresher: refresher,
    );
    extraCubits.add(feedCubit);
    await pumpFeed(
      tester,
      target: feedCubit,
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
    final l10n = AppLocalizations.of(tester.element(find.byType(FeedScreen)))!;
    await settleUntil(
      tester,
      () => find.text(l10n.feedRefreshPartialFailure(1)).evaluate().isNotEmpty,
    );

    // Then the cached entries stay visible next to the failure notice.
    expect(find.text('Cached video'), findsOneWidget);

    // When the user retries from the failed row.
    await tester.tap(find.byTooltip(l10n.feedRefreshRetrySource('YouTube')));
    await settleUntil(tester, () => refresher.retried.isNotEmpty);

    // Then only the failed source is retried.
    expect(refresher.retried, ['youtube']);
    expect(refresher.calls, 1);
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

/// 只让页面具备刷新入口的最小刷新器：状态条与刷新按钮的布局用例不关心
/// 刷新结果，返回一份「没有任何来源」的报告即可。
final class _NoopRefresher() implements FeedRefresher {
  @override
  Future<FeedRefreshReport> refreshAll() async => const FeedRefreshReport();

  @override
  Future<FeedSourceRefreshOutcome> refreshSource(String sourceId) async =>
      FeedSourceRefreshOutcome(
        sourceId: sourceId,
        status: FeedSourceRefreshStatus.noSubscriptions,
      );

  @override
  Future<DateTime?> lastSuccessAt() async => null;
}

/// 刷新结果由外部挂起的刷新器：用来让页面停在「刷新中」这一状态。
final class _PendingRefresher(final Future<FeedRefreshReport> pending)
    implements FeedRefresher {
  @override
  Future<FeedRefreshReport> refreshAll() => pending;

  @override
  Future<FeedSourceRefreshOutcome> refreshSource(String sourceId) async =>
      FeedSourceRefreshOutcome(
        sourceId: sourceId,
        status: FeedSourceRefreshStatus.noUpdate,
      );

  @override
  Future<DateTime?> lastSuccessAt() async => null;
}

/// 记录调用次数的刷新器：报告可定制，重试结果固定为「没有新条目」。
final class _CountingRefresher({
  final FeedRefreshReport report = const FeedRefreshReport(),
}) implements FeedRefresher {
  int calls = 0;
  final retried = <String>[];

  @override
  Future<FeedRefreshReport> refreshAll() async {
    calls += 1;
    return report;
  }

  @override
  Future<FeedSourceRefreshOutcome> refreshSource(String sourceId) async {
    retried.add(sourceId);
    return FeedSourceRefreshOutcome(
      sourceId: sourceId,
      status: FeedSourceRefreshStatus.noUpdate,
    );
  }

  @override
  Future<DateTime?> lastSuccessAt() async => null;
}
