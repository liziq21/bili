import 'package:app/data/repository/local_library_repository.dart';
import 'package:app/database/app_database.dart';
import 'package:app/database/table/local_library.dart';
import 'package:app/feature/feed/feed_entry_detail_cubit.dart';
import 'package:app/feature/feed/feed_entry_detail_screen.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/routing/source_link_navigation.dart';
import 'package:app/ui/metadata_line.dart';
import 'package:bilibili/bilibili.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:data/data.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:provider/provider.dart';

class const _NoopSource() extends MediaSource {
  @override
  String get id => 'bilibili';

  @override
  SourceCapabilities get capabilities => const SourceCapabilities();
}

final _catalog = MediaSourceCatalog([
  MediaSourceDefinition(
    id: 'bilibili',
    fallbackName: 'Bilibili',
    create: _NoopSource.new,
    linkResolver: const BiliLinkResolver(),
  ),
]);

final class _RecordingLauncher() implements ExternalLinkLauncher {
  final opened = <Uri>[];

  @override
  Future<bool> openExternal(Uri uri) async {
    opened.add(uri);
    return true;
  }
}

/// 收藏写入必然失败的资料库：验证写失败会提示，而不是静默丢掉。
final class _FailingLibrary(AppDatabase db) extends LocalLibraryRepository {
  this
    : super(
        bookmarksDao: db.bookmarksDao,
        watchLaterDao: db.watchLaterDao,
        subscriptionsDao: db.subscriptionsDao,
        playlistsDao: db.playlistsDao,
      );

  @override
  Future<void> setBookmark({
    required String sourceId,
    required VideoModel video,
    required bool bookmarked,
  }) async => throw StateError('bookmark write failed');
}

void main() {
  late AppDatabase db;
  late LocalLibraryRepository library;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    library = LocalLibraryRepository(
      bookmarksDao: db.bookmarksDao,
      watchLaterDao: db.watchLaterDao,
      subscriptionsDao: db.subscriptionsDao,
      playlistsDao: db.playlistsDao,
    );
  });

  tearDown(() async {
    await db.close();
  });

  /// Drift 走真实异步 I/O，假时钟推不动它，读写都要放进 [WidgetTester.runAsync]。
  Future<void> addEntry(
    WidgetTester tester, {
    String entryId = 'cv1',
    String sourceId = 'bilibili',
    String channelId = 'c1',
    String title = 'Article entry',
    String? summary,
    String? creatorName,
    String? thumbnailUrl,
    String entryType = FeedEntry.typeArticle,
    bool isRead = false,
  }) => tester.runAsync(() async {
    // 详情页读取的条目属于当前订阅的频道（ADR-0005 D6）。
    if (!await db.subscriptionsDao.isSubscribed(sourceId, channelId)) {
      await db.subscriptionsDao.saveSubscription(
        LocalSubscriptionCompanion.insert(
          sourceId: sourceId,
          originalId: channelId,
          name: channelId,
        ),
      );
    }
    await db.feedDao.upsertEntries([
      FeedEntryCompanion.insert(
        sourceId: sourceId,
        channelId: channelId,
        entryId: entryId,
        entryType: entryType,
        title: title,
        summary: Value(summary),
        url: 'https://example.com/$entryId',
        thumbnailUrl: Value(thumbnailUrl),
        creatorProfileName: Value(creatorName),
        publishedAt: Value(DateTime(2026, 5, 1)),
        isRead: Value(isRead),
      ),
    ]);
  });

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
    fail('detail state did not settle within $maxRounds rounds');
  }

  Future<FeedEntryDetailCubit> pumpDetail(
    WidgetTester tester, {
    String sourceId = 'bilibili',
    String channelId = 'c1',
    String entryId = 'cv1',
    ValueChanged<FeedEntryEntity>? onOpenVideo,
    VoidCallback? onBackClick,
    LocalLibraryRepository? repository,
    _RecordingLauncher? launcher,
  }) async {
    final cubit = FeedEntryDetailCubit(
      feedDao: db.feedDao,
      library: repository ?? library,
      sourceId: sourceId,
      channelId: channelId,
      entryId: entryId,
    );
    addTearDown(cubit.close);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MediaSourceCatalog>.value(value: _catalog),
          Provider<ExternalLinkLauncher>.value(
            value: launcher ?? _RecordingLauncher(),
          ),
        ],
        child: BlocProvider<FeedEntryDetailCubit>.value(
          value: cubit,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: FeedEntryDetailScreen(
              onBackClick: onBackClick ?? () {},
              onOpenVideo: onOpenVideo,
            ),
          ),
        ),
      ),
    );
    await settleUntil(tester, () => !cubit.state.loading);
    return cubit;
  }

  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(FeedEntryDetailScreen)))!;

  /// 拦截剪贴板调用：原文链接是页面上唯一能到达全文的入口。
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

  group(FeedEntryDetailScreen, () {
    testWidgets('shows an article summary and states the reading boundary', (
      tester,
    ) async {
      // Given an article entry with the excerpt the platform provided.
      await addEntry(
        tester,
        title: 'Column article',
        summary: 'The first paragraph of the column.',
        creatorName: 'Columnist',
      );

      // When its detail page opens.
      await pumpDetail(tester);

      // Then the readable part is on screen and the boundary is explicit.
      final l10n = l10nOf(tester);
      expect(find.text('Column article'), findsOneWidget);
      expect(find.text('The first paragraph of the column.'), findsOneWidget);
      // 类型与作者画在 MetadataLine 的自定义渲染对象里，不是 Text。
      final parts = tester
          .widgetList<MetadataLine>(find.byType(MetadataLine))
          .expand((line) => line.parts)
          .map((part) => part.text);
      expect(parts, containsAll([l10n.feedEntryTypeArticle, 'Columnist']));
      expect(find.text(l10n.feedEntryNoInlineContent), findsOneWidget);
      expect(find.text(l10n.feedEntryOpenOriginal), findsOneWidget);
      expect(find.text(l10n.feedEntryPlayInApp), findsNothing);
      expect(find.byType(CachedNetworkImage), findsNothing);
    });

    testWidgets('offers in-app playback for a video entry', (tester) async {
      // Given a video entry reached through the detail route (deep link).
      await addEntry(tester, entryType: FeedEntry.typeVideo);
      final opened = <FeedEntryEntity>[];

      // When the play action is tapped.
      await pumpDetail(tester, onOpenVideo: opened.add);
      final l10n = l10nOf(tester);
      expect(find.text(l10n.feedEntryNoInlineContent), findsNothing);

      await tester.tap(find.text(l10n.feedEntryPlayInApp));
      await tester.pump();

      // Then the existing player flow gets the entry, not a web view.
      expect(opened.single.entryId, 'cv1');
    });

    testWidgets('says so when the platform sent no excerpt', (tester) async {
      // Given an article without a summary.
      await addEntry(tester);

      // When its detail page opens.
      await pumpDetail(tester);

      // Then the missing part is stated, not left blank.
      expect(find.text(l10nOf(tester).feedEntryNoSummary), findsOneWidget);
    });

    testWidgets('opens the original link in the browser', (tester) async {
      // Given an article link no source resolver claims.
      await addEntry(tester, entryId: 'cv9');
      final launcher = _RecordingLauncher();

      // When the open action is tapped.
      await pumpDetail(tester, entryId: 'cv9', launcher: launcher);
      await tester.tap(find.text(l10nOf(tester).feedEntryOpenOriginal));
      await tester.pumpAndSettle();

      // Then the platform link went to the external launcher.
      expect(launcher.opened.single.toString(), 'https://example.com/cv9');
    });

    testWidgets('copies the original link and confirms it', (tester) async {
      // Given an article whose full text only exists on the platform.
      await addEntry(tester, entryId: 'cv9');
      final clipboardCalls = mockClipboard();

      // When the copy action is tapped.
      await pumpDetail(tester, entryId: 'cv9');
      final l10n = l10nOf(tester);
      await tester.tap(find.text(l10n.feedEntryCopyOriginal));
      await tester.pump();

      // Then the link is on the clipboard and the user is told.
      expect(
        (clipboardCalls.single.arguments as Map<Object?, Object?>)['text'],
        'https://example.com/cv9',
      );
      expect(find.text(l10n.trackCopiedToClipboard), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('marks the entry read on open and lets the user undo it', (
      tester,
    ) async {
      // Given an unread article.
      await addEntry(tester);

      // When the detail page opens.
      final cubit = await pumpDetail(tester);

      // Then the unified read rule applied.
      await settleUntil(tester, () => cubit.state.entry!.isRead);

      // And the app bar offers the inverse action.
      final l10n = l10nOf(tester);
      await tester.tap(find.byTooltip(l10n.feedMarkEntryUnread));
      await settleUntil(tester, () => !cubit.state.entry!.isRead);

      final stored = await tester.runAsync(
        () => db.feedDao.getEntries(sourceId: 'bilibili', channelId: 'c1'),
      );
      expect(stored!.single.isRead, isFalse);
    });

    testWidgets('bookmarks the entry from the detail page', (tester) async {
      // Given an article entry.
      await addEntry(tester, title: 'Save me');

      // When it is bookmarked.
      final cubit = await pumpDetail(tester);
      final l10n = l10nOf(tester);
      await tester.tap(find.text(l10n.favorite));
      await settleUntil(tester, () => cubit.state.bookmarked);

      // Then the action flips and the local library holds the entry.
      expect(find.text(l10n.unfavorite), findsOneWidget);
      final saved = await tester.runAsync(() => db.bookmarksDao.getBookmarks());
      expect(saved!.single.originalId, 'cv1');
      expect(saved.single.title, 'Save me');
    });

    testWidgets('tells the user when a save fails', (tester) async {
      // Given a library whose writes fail.
      await addEntry(tester);

      // When the bookmark write throws.
      await pumpDetail(tester, repository: _FailingLibrary(db));
      final l10n = l10nOf(tester);
      await tester.tap(find.text(l10n.favorite));
      await tester.pump();
      await tester.pump();

      // Then the failure is surfaced and the button stays unsaved.
      expect(find.text(l10n.feedEntrySaveFailed), findsOneWidget);
      expect(find.text(l10n.favorite), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('reports an entry that no longer exists locally', (
      tester,
    ) async {
      // Given a stale link to an entry that was cleaned up.
      // When its detail page opens.
      await pumpDetail(tester, entryId: 'gone');

      // Then the page says so instead of spinning forever.
      expect(find.text(l10nOf(tester).feedEntryMissing), findsOneWidget);
    });

    testWidgets('renders the cover when the entry has one', (tester) async {
      // Given an entry with a thumbnail.
      await addEntry(tester, thumbnailUrl: 'https://example.com/cover.jpg');

      // When the detail page opens with image loading mocked.
      await mockNetworkImagesFor(() async {
        await pumpDetail(tester);
        expect(find.byType(CachedNetworkImage), findsOneWidget);
      });
    });

    testWidgets('calls back when the user leaves the page', (tester) async {
      // Given an open detail page.
      await addEntry(tester);
      var backs = 0;
      await pumpDetail(tester, onBackClick: () => backs++);

      // When the back button is tapped.
      await tester.tap(find.byTooltip(l10nOf(tester).back));
      await tester.pump();

      // Then the host decides where to go.
      expect(backs, 1);
    });
  });
}
