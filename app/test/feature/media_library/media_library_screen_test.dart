// ignore_for_file: use_declaring_parameters

import 'dart:ui' show SemanticsAction;

import 'package:app/app_scaffold.dart';
import 'package:app/database/app_database.dart';
import 'package:app/database/dao/media_history_dao.dart';
import 'package:app/database/table/media.dart';
import 'package:app/feature/media_library/media_history_cubit.dart';
import 'package:app/feature/media_library/history_row.dart';
import 'package:app/feature/media_library/media_library_screen.dart';
import 'package:app/ui/metadata_line.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/l10n/localization_file/app_localizations_en.dart';
import 'package:app/l10n/localization_file/app_localizations_zh.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:data/data.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:provider/provider.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:app/design/design.dart';

/// `MediaSource` without the service clients behind it: the screen only reads
/// `id` and `name` to label the source badge.
final class _FakeMediaSource({required this.id}) extends MediaSource {
  @override
  final String id;

  @override
  SourceCapabilities get capabilities => const SourceCapabilities();
}

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  /// 测试时钟基准
  ///
  /// 既有测试的「观看于」断言依赖固定锚点，所以默认 2026-01-01。需要验证相对
  /// 时间表述的用例必须传 `anchor: testClock`：从 2026-01-01 往前推算出的
  /// 「5 分钟前」在真实运行时其实是几个月前，相对表述根本不会出现。
  final testClock = DateTime.now();
  Future<void> addVideo(
    String originalId, {
    required String sourceId,
    required int minutesAgo,
    DateTime? anchor,
    int? progressSeconds,
    bool completed = false,
    String? creatorProfileName,
  }) async {
    await db.videoDao.insertVideo((
      MediaCompanion(
        sourceId: Value(sourceId),
        originalId: Value(originalId),
        title: Value('Video $originalId'),
        url: Value('https://example.com/$originalId'),
        creatorProfileName: Value(creatorProfileName),
      ),
      VideoCompanion(duration: Value(BigInt.from(60))),
    ));
    final media = await db.videoDao.getVideoMedia(sourceId, originalId);
    await db.mediaHistoryDao.insertMediaHistory(
      MediaHistoryCompanion(
        mediaId: Value(media!.$1.internalId),
        accessedAt: Value(
          (anchor ?? DateTime(2026)).subtract(Duration(minutes: minutesAgo)),
        ),
        progressSeconds: progressSeconds == null
            ? const Value.absent()
            : Value(BigInt.from(progressSeconds)),
        completed: Value(completed),
      ),
    );
  }

  Future<void> addArticle(String originalId, {required int minutesAgo}) async {
    await db.articleDao.insertArticle((
      MediaCompanion(
        sourceId: const Value('bilibili'),
        originalId: Value(originalId),
        title: Value('Article $originalId'),
        url: Value('https://example.com/$originalId'),
      ),
      ArticleCompanion(content: const Value('body')),
    ));
    final media = await db.articleDao.getArticleMedia('bilibili', originalId);
    await db.mediaHistoryDao.insertMediaHistory(
      MediaHistoryCompanion(
        mediaId: Value(media!.$1.internalId),
        accessedAt: Value(
          DateTime(2026).subtract(Duration(minutes: minutesAgo)),
        ),
      ),
    );
  }

  Future<void> settle(MediaHistoryCubit cubit) async {
    if (!cubit.state.isLoading) return;
    await cubit.stream
        .firstWhere((state) => !state.isLoading)
        .timeout(const Duration(seconds: 10));
  }

  /// Mounts the page with its source catalog, cubit and localizations.
  ///
  /// Pass [themeMode] to drive light/dark switching: the page then sits under
  /// [AppScaffold], which is what republishes `$styles` from the live theme.
  Future<void> pumpLibrary(
    WidgetTester tester,
    MediaHistoryCubit cubit, {
    Locale locale = const Locale('en'),
    Size? size,
    double textScale = 1,
    ValueNotifier<ThemeMode>? themeMode,
  }) async {
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final tapped = <MediaHistoryItem>[];
    final page = MediaLibraryScreen(
      onVideoTap: (sourceId, videoId) => tapped.add((
        video: VideoModel(
          id: videoId,
          title: 'Video $videoId',
          url: 'https://example.com/$videoId',
        ),
        sourceId: sourceId,
        viewedAt: DateTime.now(),
      )),
    );

    Widget app(ThemeMode? mode) => MaterialApp(
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      theme: mode == null ? null : ThemeData(brightness: Brightness.light),
      darkTheme: mode == null ? null : ThemeData(brightness: Brightness.dark),
      themeMode: mode,
      home: mode == null ? page : AppScaffold(child: page),
    );

    await tester.pumpWidget(
      Provider<MediaSourceCatalog>.value(
        value: MediaSourceCatalog([
          MediaSourceDefinition(
            id: 'bilibili',
            fallbackName: 'Bilibili',
            create: () => _FakeMediaSource(id: 'bilibili'),
          ),
        ]),
        child: BlocProvider<MediaHistoryCubit>.value(
          value: cubit,
          child: themeMode == null
              ? app(null)
              : ValueListenableBuilder<ThemeMode>(
                  valueListenable: themeMode,
                  builder: (context, mode, _) => app(mode),
                ),
        ),
      ),
    );
    await tester.pump();
  }

  /// 行副标题由 [MetadataLine] 的渲染对象绘制，不是 `Text`，所以只能从渲染
  /// 对象读出实际排下的文字。
  List<String> subtitles(WidgetTester tester) => tester
      .renderObjectList<RenderMetadataLine>(find.byType(MetadataLine))
      .map((line) => line.renderedText)
      .toList();

  void registerHistoryCleanup(WidgetTester tester, MediaHistoryCubit cubit) {
    addTearDown(() async {
      // Detach the widget listener before canceling the cubit's bounded Drift
      // stream. This also runs when an assertion fails before the test reaches
      // its normal cleanup path.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      if (!cubit.isClosed) await cubit.close();
    });
  }

  testWidgets('a history row never prints the view count it does not have', (
    tester,
  ) async {
    await addVideo('v1', sourceId: 'bilibili', minutesAgo: 1);

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: db.mediaHistoryDao,
      pageSize: 10,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);
    await pumpLibrary(tester, cubit);

    expect(find.textContaining('Video v1'), findsOneWidget);
    // `media` has no view count column, so the row subtitle would read
    // "null views" if it interpolated the missing value.
    expect(subtitles(tester).where((text) => text.contains('null')), isEmpty);
  });

  testWidgets('the history header names the items it loaded', (tester) async {
    await addVideo('v1', sourceId: 'bilibili', minutesAgo: 1);

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: db.mediaHistoryDao,
      pageSize: 10,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);
    await pumpLibrary(tester, cubit);

    // `pumpLibrary` renders in English; the count needs a noun to be a label.
    expect(find.text('Watch history · 1 item loaded'), findsOneWidget);
  });

  test('the history header count pluralizes in English', () {
    final en = AppLocalizationsEn();

    expect(en.watchHistoryLoadedCount(1), 'Watch history · 1 item loaded');
    expect(en.watchHistoryLoadedCount(12), 'Watch history · 12 items loaded');
  });

  testWidgets('load more stays available while the list is still empty', (
    tester,
  ) async {
    // More non-video rows than a single load may consume, so the first read ends
    // on the page cap with nothing shown and rows left to read.
    for (var i = 0; i < 24; i++) {
      await addArticle('a$i', minutesAgo: 60 - i);
    }

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: db.mediaHistoryDao,
      pageSize: 2,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);
    await pumpLibrary(tester, cubit);

    expect(cubit.state.items, isEmpty);
    expect(cubit.state.hasMore, isTrue);

    // The empty-list branch renders no action of its own, so the header's button
    // is the only one: it must not be disabled just because the list is empty.
    final button = tester.widget<TextButton>(find.byType(TextButton));
    expect(button.onPressed, isNotNull);

    // Header load button should expose Semantics and Tooltip for accessibility.
    expect(find.byType(Tooltip), findsWidgets);
    expect(find.byTooltip('Load more history'), findsOneWidget);
  });

  testWidgets(
    'no end-of-list marker in the header when there is nothing more to load',
    (tester) async {
      final cubit = MediaHistoryCubit(
        mediaHistoryDao: db.mediaHistoryDao,
        pageSize: 10,
      );
      registerHistoryCleanup(tester, cubit);
      await settle(cubit);
      await pumpLibrary(tester, cubit);

      expect(cubit.state.items, isEmpty);
      expect(cubit.state.hasMore, isFalse);

      // The header toolbar sits above the list, so an end-of-list marker there
      // would be read before the rows it is supposed to follow. With no rows at
      // all the empty state already explains the list, so no footer either.
      expect(find.text('No more items'), findsNothing);
    },
  );

  testWidgets('end-of-list marker follows the last history row', (
    tester,
  ) async {
    await addVideo('v1', sourceId: 'bilibili', minutesAgo: 1);

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: db.mediaHistoryDao,
      pageSize: 10,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);
    await pumpLibrary(tester, cubit);

    expect(cubit.state.items, hasLength(1));
    expect(cubit.state.hasMore, isFalse);

    final row = tester.getRect(
      find
          .ancestor(of: find.text('Video v1'), matching: find.byType(InkWell))
          .first,
    );
    final footer = tester.getRect(find.text('No more items'));
    expect(footer.top, greaterThanOrEqualTo(row.bottom));
  });

  testWidgets('labels each row with its source and when it was watched', (
    tester,
  ) async {
    // Two sources watched at different times: the row must say which service the
    // entry came from and how long ago, otherwise a cross-source history reads
    // as one undifferentiated list.
    await addVideo(
      'v1',
      sourceId: 'bilibili',
      minutesAgo: 5,
      anchor: testClock,
    );
    await addVideo(
      'v2',
      sourceId: 'bilibili',
      minutesAgo: 60 * 5,
      anchor: testClock,
    );
    // Past 24 hours the hour bucket would read oddly ("30 小时前" for yesterday
    // afternoon), so the day bucket takes over.
    await addVideo(
      'v3',
      sourceId: 'bilibili',
      minutesAgo: 60 * 30,
      anchor: testClock,
    );

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: db.mediaHistoryDao,
      pageSize: 10,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);
    await pumpLibrary(tester, cubit);

    // The row subtitle leads with the source display name rather than the raw
    // id: the id is an internal identifier and would mean nothing to a reader.
    expect(subtitles(tester), [
      'Bilibili · 5 minutes ago',
      'Bilibili · 5 hours ago',
      'Bilibili · 1 day ago',
    ]);
  });

  testWidgets('keeps the thumbnail 16:9 beside a top-aligned text column', (
    tester,
  ) async {
    // 这一条锁住 HistoryRow 的布局契约：缩略图按断点宽度算 16:9，高度随宽度
    // 增长（800dp 视口下 200×112.5），文本列在它右侧且顶部对齐。
    // 换成 ListTile 会破坏它——ListTile 把 leading 的高度约束在
    // 56dp（dense 48dp），见 flutter/lib/src/material/list_tile.dart 的
    // `iconConstraints`，112.5dp 的缩略图会被压扁或溢出。
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await addVideo('v1', sourceId: 'bilibili', minutesAgo: 1);

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: db.mediaHistoryDao,
      pageSize: 10,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);
    await pumpLibrary(tester, cubit);

    final thumbnail = find.descendant(
      of: find.byType(HistoryRow),
      matching: find.byType(AspectRatio),
    );
    final thumbRect = tester.getRect(thumbnail);
    expect(thumbRect.width, moreOrLessEquals(200));
    expect(thumbRect.height, moreOrLessEquals(112.5));
    expect(thumbRect.width / thumbRect.height, closeTo(16 / 9, 0.01));
    expect(thumbRect.height, greaterThan(56));

    final titleRect = tester.getRect(find.textContaining('Video v1'));
    expect(titleRect.left, greaterThan(thumbRect.right));
    expect(titleRect.top, lessThan(thumbRect.top + 8));
  });

  testWidgets('falls back to a date once a row is older than a week', (
    tester,
  ) async {
    // `addVideo` anchors the access time to DateTime(2026) (1 Jan), months
    // before the test clock, so the row must render a date rather than a
    // relative phrase. The exact date is not pinned: it crosses a year boundary
    // depending on when the suite runs, so asserting it would make the test fail
    // on a clock change rather than on a real regression.
    await addVideo('v1', sourceId: 'bilibili', minutesAgo: 60 * 24 * 30);

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: db.mediaHistoryDao,
      pageSize: 10,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);
    await pumpLibrary(tester, cubit);

    expect(find.textContaining('ago'), findsNothing);
    expect(find.textContaining('today'), findsNothing);
    // MM-DD inside one year, YYYY-MM-DD across one.
    expect(
      subtitles(tester).where(
        (text) => RegExp(r'^Bilibili · (\d{4}-)?\d{2}-\d{2}$').hasMatch(text),
      ),
      hasLength(1),
    );
  });

  testWidgets('shows saved playback progress in the history subtitle', (
    tester,
  ) async {
    await addVideo(
      'v1',
      sourceId: 'bilibili',
      minutesAgo: 5,
      anchor: testClock,
      progressSeconds: 61,
    );

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: db.mediaHistoryDao,
      pageSize: 10,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);
    await pumpLibrary(tester, cubit);

    expect(subtitles(tester).single, startsWith('Bilibili · Watched 01:01 · '));
  });

  testWidgets('keeps the saved progress when the creator cannot fit', (
    tester,
  ) async {
    // #682：360dp 宽时一行只剩约 190dp，「Bilibili · 作者 · Watched 00:18 ·
    // 7 分钟前」整串省略，被吃掉的正是播放进度。改成按优先级丢字段后，作者
    // 名先让位，进度必须完整留在行内。
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await addVideo(
      'v1',
      sourceId: 'bilibili',
      minutesAgo: 5,
      anchor: testClock,
      progressSeconds: 18,
      creatorProfileName: '长名字创作者长名字创作者长名字创作者',
    );

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: db.mediaHistoryDao,
      pageSize: 10,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);
    await pumpLibrary(tester, cubit);

    final subtitle = tester.renderObject<RenderMetadataLine>(
      find.byType(MetadataLine),
    );
    debugPrint('PROBE360=${subtitle.renderedText}');
    expect(subtitle.renderedText, contains('Watched 00:18'));
  });

  testWidgets('adds the watch time back once the row is wide enough', (
    tester,
  ) async {
    // 观看时间只比播放进度低一档：宽一点就该回来，而不是被永久丢掉。
    tester.view.physicalSize = const Size(600, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await addVideo(
      'v1',
      sourceId: 'bilibili',
      minutesAgo: 5,
      anchor: testClock,
      progressSeconds: 18,
      creatorProfileName: 'Creator',
    );

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: db.mediaHistoryDao,
      pageSize: 10,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);
    await pumpLibrary(tester, cubit);

    final subtitle = tester.renderObject<RenderMetadataLine>(
      find.byType(MetadataLine),
    );
    expect(subtitle.renderedText, 'Watched 00:18 · 5 minutes ago');
    expect(subtitle.textWasClipped, isFalse);
  });

  testWidgets('long-press deletes the row after confirmation', (tester) async {
    await addVideo('v1', sourceId: 'bilibili', minutesAgo: 1);
    await addVideo('v2', sourceId: 'bilibili', minutesAgo: 2);

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: db.mediaHistoryDao,
      pageSize: 10,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);
    await pumpLibrary(tester, cubit);

    await tester.longPress(find.textContaining('Video v1'));
    await tester.pumpAndSettle();
    expect(find.text('Delete "Video v1" from history?'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    // 删除先写库再发提示，库操作是真实异步 I/O：假时钟推不动它，必须让出
    // 真实时间；随后只 pump 一帧断言提示，pumpAndSettle 会把 SnackBar 的
    // 自动消失计时一起走完。
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();

    expect(find.text('Removed from history'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.textContaining('Video v1'), findsNothing);
    expect(find.textContaining('Video v2'), findsOneWidget);
    // 确认框只是界面动作，库里的行必须真的没了，否则重进页面又出现。
    final rows = await db.mediaHistoryDao.getHistoryWithMedia();
    expect(rows.map((row) => row.media.originalId), ['v2']);
  });

  testWidgets('cancelling the delete dialog keeps the row', (tester) async {
    await addVideo('v1', sourceId: 'bilibili', minutesAgo: 1);

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: db.mediaHistoryDao,
      pageSize: 10,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);
    await pumpLibrary(tester, cubit);

    await tester.longPress(find.textContaining('Video v1'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Video v1'), findsOneWidget);
    expect(await db.mediaHistoryDao.getHistoryWithMedia(), hasLength(1));
  });

  testWidgets('the header clear action empties the list after confirmation', (
    tester,
  ) async {
    await addVideo('v1', sourceId: 'bilibili', minutesAgo: 1);
    await addVideo('v2', sourceId: 'bilibili', minutesAgo: 2);

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: db.mediaHistoryDao,
      pageSize: 10,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);
    await pumpLibrary(tester, cubit);

    await tester.tap(find.byTooltip('Clear all watch history'));
    await tester.pumpAndSettle();
    expect(find.text('Clear all watch history?'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    // 同上：清空同样先写库，真实 I/O 需要让出真实时间。
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();

    expect(find.text('Watch history cleared'), findsOneWidget);
    await tester.pumpAndSettle();

    expect(cubit.state.items, isEmpty);
    expect(find.text('No watch history yet'), findsOneWidget);
    expect(await db.mediaHistoryDao.getHistoryWithMedia(), isEmpty);
  });

  testWidgets('a failed delete shows no success snack bar', (tester) async {
    await addVideo('v1', sourceId: 'bilibili', minutesAgo: 1);

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: _FailingDeleteHistoryDao(db),
      pageSize: 10,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);
    await pumpLibrary(tester, cubit);

    await tester.longPress(find.textContaining('Video v1'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    // 先等对话框退场，否则它的标题里也含「Video v1」，与列表行的断言撞在一起。
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();

    // 写库失败时行还在树上，提示不能说「已移除」——那与用户看到的画面矛盾。
    expect(find.text('Removed from history'), findsNothing);
    expect(find.textContaining('Video v1'), findsOneWidget);
    expect(cubit.state.error, isNotNull);
  });

  testWidgets('the clear action is disabled while the list is empty', (
    tester,
  ) async {
    final cubit = MediaHistoryCubit(
      mediaHistoryDao: db.mediaHistoryDao,
      pageSize: 10,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);
    await pumpLibrary(tester, cubit);

    // 空列表上清空没有意义；常驻但禁用，比忽隐忽现更容易预期。
    final button = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, AppIcons.deleteSweep),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('tapping a row hands over the source that row was loaded from', (
    tester,
  ) async {
    await addVideo('v1', sourceId: 'bilibili', minutesAgo: 1);

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: db.mediaHistoryDao,
      pageSize: 10,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);

    final tapped = <MediaHistoryItem>[];
    await tester.pumpWidget(
      Provider<MediaSourceCatalog>.value(
        value: MediaSourceCatalog([
          MediaSourceDefinition(
            id: 'bilibili',
            fallbackName: 'Bilibili',
            create: () => _FakeMediaSource(id: 'bilibili'),
          ),
        ]),
        child: BlocProvider<MediaHistoryCubit>.value(
          value: cubit,
          child: MaterialApp(
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: MediaLibraryScreen(
              onVideoTap: (sourceId, videoId) => tapped.add((
                video: VideoModel(
                  id: videoId,
                  title: 'Video $videoId',
                  url: 'https://example.com/$videoId',
                ),
                sourceId: sourceId,
                viewedAt: DateTime.now(),
              )),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.textContaining('Video v1'));
    await tester.pump();

    expect(tapped, hasLength(1));
    expect(tapped.single.video.id, 'v1');
    expect(tapped.single.sourceId, 'bilibili');
  });

  testWidgets('a history row carries a screen-reader tap action', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await addVideo('v1', sourceId: 'bilibili', minutesAgo: 1);

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: db.mediaHistoryDao,
      pageSize: 10,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);

    final tapped = <MediaHistoryItem>[];
    await tester.pumpWidget(
      Provider<MediaSourceCatalog>.value(
        value: MediaSourceCatalog([
          MediaSourceDefinition(
            id: 'bilibili',
            fallbackName: 'Bilibili',
            create: () => _FakeMediaSource(id: 'bilibili'),
          ),
        ]),
        child: BlocProvider<MediaHistoryCubit>.value(
          value: cubit,
          child: MaterialApp(
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: MediaLibraryScreen(
              onVideoTap: (sourceId, videoId) => tapped.add((
                video: VideoModel(
                  id: videoId,
                  title: 'Video $videoId',
                  url: 'https://example.com/$videoId',
                ),
                sourceId: sourceId,
                viewedAt: DateTime.now(),
              )),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final node = tester.getSemantics(find.bySemanticsLabel(RegExp('Video v1')));
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);

    node.owner!.performAction(node.id, SemanticsAction.tap);
    await tester.pump();

    expect(tapped, hasLength(1));
    expect(tapped.single.video.id, 'v1');
    semantics.dispose();
  });

  testWidgets('a history row without a tap callback exposes no tap action', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await addVideo('v1', sourceId: 'bilibili', minutesAgo: 1);

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: db.mediaHistoryDao,
      pageSize: 10,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);

    await tester.pumpWidget(
      Provider<MediaSourceCatalog>.value(
        value: MediaSourceCatalog([
          MediaSourceDefinition(
            id: 'bilibili',
            fallbackName: 'Bilibili',
            create: () => _FakeMediaSource(id: 'bilibili'),
          ),
        ]),
        child: BlocProvider<MediaHistoryCubit>.value(
          value: cubit,
          child: const MaterialApp(
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: MediaLibraryScreen(),
          ),
        ),
      ),
    );
    await tester.pump();

    final node = tester.getSemantics(find.bySemanticsLabel(RegExp('Video v1')));
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
    semantics.dispose();
  });

  AppLocalizations stringsFor(Locale locale) =>
      locale.languageCode == 'en' ? AppLocalizationsEn() : AppLocalizationsZh();

  /// `find.byTooltip` only sees the tooltip semantics, and the toolbar label
  /// deliberately opts out of them (the `Text` already carries the full
  /// string), so match the widget's message instead.
  Finder tooltipWithMessage(String message) => find.byWidgetPredicate(
    (widget) => widget is Tooltip && widget.message == message,
    description: 'tooltip "$message"',
  );

  /// Locale and text-scale pairs the toolbar must survive at 320dp.
  const toolbarVariants = <(Locale, double)>[
    (Locale('en'), 2.0),
    (Locale('en'), 3.0),
    (Locale('zh'), 2.0),
    (Locale('zh'), 3.0),
  ];

  /// Pumps the screen at the reported 320dp viewport and asserts the toolbar
  /// itself did not overflow. The height matches the issue's repro.
  Future<void> expectToolbarFits(
    WidgetTester tester, {
    required MediaHistoryCubit cubit,
    required Locale locale,
    required double textScale,
  }) async {
    await pumpLibrary(
      tester,
      cubit,
      locale: locale,
      size: const Size(320, 240),
      textScale: textScale,
    );
    expect(
      tester.takeException(),
      isNull,
      reason: 'toolbar overflowed at ${locale.languageCode} x$textScale',
    );
  }

  testWidgets('the empty history toolbar fits 320dp at 2x and 3x', (
    tester,
  ) async {
    for (final (locale, textScale) in toolbarVariants) {
      final l10n = stringsFor(locale);
      final cubit = MediaHistoryCubit(
        mediaHistoryDao: db.mediaHistoryDao,
        pageSize: 10,
      );
      registerHistoryCleanup(tester, cubit);
      await settle(cubit);
      await expectToolbarFits(
        tester,
        cubit: cubit,
        locale: locale,
        textScale: textScale,
      );

      // The label keeps the full string for screen readers and shows it in a
      // tooltip; only the paint is ellipsized.
      final label = tester.widget<Text>(find.text(l10n.watchHistory));
      expect(label.maxLines, 1);
      expect(label.overflow, TextOverflow.ellipsis);
      expect(tooltipWithMessage(l10n.watchHistory), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, AppIcons.deleteSweep),
            )
            .onPressed,
        isNull,
      );
      expect(find.byIcon(AppIcons.expandMore), findsNothing);
    }
  });

  testWidgets('the loaded history toolbar fits 320dp at 2x and 3x', (
    tester,
  ) async {
    await addVideo('v1', sourceId: 'bilibili', minutesAgo: 1);
    await addVideo('v2', sourceId: 'bilibili', minutesAgo: 2);

    for (final (locale, textScale) in toolbarVariants) {
      final l10n = stringsFor(locale);
      final cubit = MediaHistoryCubit(
        mediaHistoryDao: db.mediaHistoryDao,
        pageSize: 1,
      );
      registerHistoryCleanup(tester, cubit);
      await settle(cubit);
      expect(cubit.state.items, hasLength(1));
      expect(cubit.state.hasMore, isTrue);

      await expectToolbarFits(
        tester,
        cubit: cubit,
        locale: locale,
        textScale: textScale,
      );

      final label = tester.widget<Text>(
        find.text(l10n.watchHistoryLoadedCount(1)),
      );
      expect(label.maxLines, 1);
      expect(label.overflow, TextOverflow.ellipsis);
      expect(find.byTooltip(l10n.loadMoreHistory), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, AppIcons.expandMore),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, AppIcons.deleteSweep),
            )
            .onPressed,
        isNotNull,
      );
    }
  });

  testWidgets('the error history toolbar fits 320dp at 2x and 3x', (
    tester,
  ) async {
    for (final (locale, textScale) in toolbarVariants) {
      final l10n = stringsFor(locale);
      final cubit = MediaHistoryCubit(
        mediaHistoryDao: _FailingLoadHistoryDao(db),
        pageSize: 10,
      );
      registerHistoryCleanup(tester, cubit);
      await settle(cubit);
      expect(cubit.state.error, isNotNull);
      expect(cubit.state.items, isEmpty);

      await expectToolbarFits(
        tester,
        cubit: cubit,
        locale: locale,
        textScale: textScale,
      );

      expect(find.text(l10n.watchHistory), findsOneWidget);
      expect(find.text(l10n.historyLoadFailed), findsOneWidget);
    }
  });

  testWidgets('the inline load-error toolbar fits 320dp at 2x and 3x', (
    tester,
  ) async {
    await addVideo('v1', sourceId: 'bilibili', minutesAgo: 1);
    await addVideo('v2', sourceId: 'bilibili', minutesAgo: 2);

    for (final (locale, textScale) in toolbarVariants) {
      final l10n = stringsFor(locale);
      final cubit = MediaHistoryCubit(
        mediaHistoryDao: _FailAfterFirstLoadHistoryDao(db),
        pageSize: 1,
      );
      registerHistoryCleanup(tester, cubit);
      await settle(cubit);
      expect(cubit.state.items, hasLength(1));

      // The failing fetch ends in a microtask-only future; the fake-async
      // test zone only drains it inside runAsync.
      await tester.runAsync(cubit.loadMore);
      expect(cubit.state.error, isNotNull);
      expect(cubit.state.items, hasLength(1));

      await expectToolbarFits(
        tester,
        cubit: cubit,
        locale: locale,
        textScale: textScale,
      );

      final banner = l10n.tabLoadFailed(l10n.watchHistoryLoadedCount(1));
      final bannerLabel = tester.widget<Text>(find.text(banner));
      expect(bannerLabel.maxLines, isNull);
      expect(bannerLabel.overflow, TextOverflow.clip);
      expect(find.widgetWithText(TextButton, l10n.retry), findsOneWidget);
    }
  });

  testWidgets('the inline failure colour follows a brightness change', (
    tester,
  ) async {
    await addVideo('v1', sourceId: 'bilibili', minutesAgo: 1);
    await addVideo('v2', sourceId: 'bilibili', minutesAgo: 2);

    final cubit = MediaHistoryCubit(
      mediaHistoryDao: _FailAfterFirstLoadHistoryDao(db),
      pageSize: 1,
    );
    registerHistoryCleanup(tester, cubit);
    await settle(cubit);
    expect(cubit.state.items, hasLength(1));

    await tester.runAsync(cubit.loadMore);
    expect(cubit.state.error, isNotNull);

    final themeMode = ValueNotifier(ThemeMode.light);
    addTearDown(themeMode.dispose);
    await pumpLibrary(tester, cubit, themeMode: themeMode);

    final l10n = stringsFor(const Locale('en'));
    final banner = l10n.tabLoadFailed(l10n.watchHistoryLoadedCount(1));
    Color bannerColour() =>
        tester.widget<Text>(find.text(banner)).style!.color!;

    final lightColour = bannerColour();
    expect(lightColour, $styles.colors.errorText);

    // Only the theme changes here: the cubit state stays on the inline failure,
    // so a repaint proves the header registered a Theme dependency.
    themeMode.value = ThemeMode.dark;
    // MaterialApp animates between themes, so the first frame still renders the
    // old brightness and the tokens update on the frames after it.
    await tester.pump();
    await tester.pumpAndSettle();

    expect(bannerColour(), $styles.colors.errorText);
    expect(bannerColour(), isNot(lightColour));
  });
}

/// 删除必然失败的 DAO 包装：只覆盖删除路径，查询仍走真实数据库。
final class _FailingDeleteHistoryDao(super.db) extends MediaHistoryDao {
  @override
  Future<int> deleteHistoryForMediaKey({
    required String sourceId,
    required String originalId,
    String type = Media.typeVideo,
  }) async => throw StateError('delete failed');
}

/// 查询必然失败的 DAO 包装：验证整页错误态下工具条仍然可用。
final class _FailingLoadHistoryDao(super.db) extends MediaHistoryDao {
  @override
  Future<List<MediaHistoryWithMedia>> getHistoryWithMedia({
    int limit = 20,
    int offset = 0,
  }) async => throw StateError('load failed');
}

/// 首次查询走真实数据库，之后失败：验证「已有条目 + 加载失败」的内联错误条。
final class _FailAfterFirstLoadHistoryDao(super.db) extends MediaHistoryDao {
  var _calls = 0;

  @override
  Future<List<MediaHistoryWithMedia>> getHistoryWithMedia({
    int limit = 20,
    int offset = 0,
  }) {
    if (_calls++ > 0) throw StateError('load failed');
    return super.getHistoryWithMedia(limit: limit, offset: offset);
  }
}
