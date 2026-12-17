import 'package:app/database/app_database.dart';
import 'package:app/database/table/local_library.dart';
import 'package:app/design/app_icons.dart';
import 'package:app/design/design.dart';
import 'package:app/feature/feed/widgets/feed_entry_tile.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/ui/metadata_line.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

FeedEntryEntity _entry({
  String entryType = FeedEntry.typeVideo,
  String title = 'Entry title',
  String? summary,
  String? thumbnailUrl,
  String? creatorProfileName,
  DateTime? publishedAt,
  bool isRead = false,
}) => FeedEntryEntity(
  internalId: 1,
  sourceId: 'bilibili',
  channelId: 'creator-1',
  entryId: 'entry-1',
  entryType: entryType,
  title: title,
  summary: summary,
  url: 'https://example.test/entry-1',
  thumbnailUrl: thumbnailUrl,
  creatorProfileName: creatorProfileName,
  publishedAt: publishedAt,
  isRead: isRead,
  insertedAt: DateTime.utc(2026, 12, 1),
);

Future<AppLocalizations> _pump(
  WidgetTester tester,
  FeedEntryEntity entry, {
  VoidCallback? onToggleRead,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: FeedEntryTile(
          entry: entry,
          onTap: () {},
          onToggleRead: onToggleRead,
        ),
      ),
    ),
  );
  return AppLocalizations.of(tester.element(find.byType(FeedEntryTile)))!;
}

RenderMetadataLine _metadata(WidgetTester tester) =>
    tester.renderObject<RenderMetadataLine>(find.byType(MetadataLine));

String _renderedMetadata(WidgetTester tester) => _metadata(tester).renderedText;

void main() {
  testWidgets('renders the type, summary, author and publication date', (
    tester,
  ) async {
    final l10n = await _pump(
      tester,
      _entry(
        summary: 'A short summary',
        creatorProfileName: 'Channel One',
        publishedAt: DateTime.now().subtract(const Duration(days: 2)),
      ),
    );

    expect(find.text('Entry title'), findsOneWidget);
    expect(find.text('A short summary'), findsOneWidget);
    final rendered = _renderedMetadata(tester);
    expect(rendered, contains(l10n.feedEntryTypeVideo));
    expect(rendered, contains(l10n.daysAgo(2)));
    expect(rendered, contains('Channel One'));
  });

  testWidgets('labels an article and uses the article placeholder icon', (
    tester,
  ) async {
    final l10n = await _pump(
      tester,
      _entry(entryType: FeedEntry.typeArticle, title: 'An article'),
    );

    expect(_renderedMetadata(tester), startsWith(l10n.feedEntryTypeArticle));
    expect(find.byIcon(AppIcons.article), findsWidgets);
    expect(find.byIcon(AppIcons.movie), findsNothing);
  });

  testWidgets('labels a post with its own type instead of a video', (
    tester,
  ) async {
    final l10n = await _pump(
      tester,
      _entry(entryType: FeedEntry.typePost, title: 'A post'),
    );

    expect(_renderedMetadata(tester), startsWith(l10n.feedEntryTypePost));
    expect(find.byIcon(AppIcons.post), findsWidgets);
    expect(find.byIcon(AppIcons.movie), findsNothing);
  });

  testWidgets('degrades an unknown type to a link label', (tester) async {
    final l10n = await _pump(
      tester,
      _entry(entryType: 'live', title: 'Unsupported entry'),
    );

    expect(_renderedMetadata(tester), startsWith(l10n.feedEntryTypeLink));
    expect(find.byIcon(AppIcons.openInNew), findsWidgets);
    expect(find.byIcon(AppIcons.movie), findsNothing);
  });

  testWidgets('omits a missing summary, author and date without an empty row', (
    tester,
  ) async {
    final l10n = await _pump(tester, _entry());

    final tile = tester.widget<ListTile>(find.byType(ListTile));
    expect(tile.isThreeLine, isFalse);
    expect(find.text('Entry title'), findsOneWidget);
    expect(_renderedMetadata(tester), l10n.feedEntryTypeVideo);
  });

  testWidgets('clamps a long title and summary to two lines', (tester) async {
    await _pump(
      tester,
      _entry(title: 'Long title ' * 40, summary: 'Long summary ' * 60),
    );

    final texts = tester.widgetList<Text>(find.byType(Text));
    final longTexts = texts.where(
      (text) => (text.data ?? '').startsWith('Long '),
    );
    expect(longTexts, hasLength(2));
    for (final text in longTexts) {
      expect(text.maxLines, 2);
      expect(text.overflow, TextOverflow.ellipsis);
    }
  });

  testWidgets(
    'keeps the type and date readable on a narrow large-text layout',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final l10n = await _pump(
        tester,
        _entry(
          entryType: FeedEntry.typeArticle,
          title: 'An article with a long title that has to wrap',
          creatorProfileName: 'A very long creator name that has to shrink',
          publishedAt: DateTime.now().subtract(const Duration(minutes: 59)),
        ),
      );

      // 元信息行不溢出；类型是最高优先级，宽度不够时先丢日期而不是丢类型。
      expect(tester.takeException(), isNull);
      expect(_renderedMetadata(tester), startsWith(l10n.feedEntryTypeArticle));
    },
  );

  testWidgets('renders a read entry with a lighter title weight', (
    tester,
  ) async {
    await _pump(tester, _entry(title: 'Read entry', isRead: true));

    final title = tester.widget<Text>(find.text('Read entry'));
    expect(title.style?.fontWeight, FontWeight.normal);
  });

  testWidgets('marks an unread entry read from the entry menu', (tester) async {
    var toggled = 0;
    final l10n = await _pump(
      tester,
      _entry(isRead: false),
      onToggleRead: () => toggled++,
    );

    await tester.tap(find.byIcon(AppIcons.moreVert));
    await tester.pumpAndSettle();
    expect(find.text(l10n.feedMarkEntryRead), findsOneWidget);

    await tester.tap(find.text(l10n.feedMarkEntryRead));
    await tester.pumpAndSettle();

    expect(toggled, 1);
  });

  testWidgets('offers mark-as-unread for a read entry', (tester) async {
    final l10n = await _pump(tester, _entry(isRead: true), onToggleRead: () {});

    await tester.tap(find.byIcon(AppIcons.moreVert));
    await tester.pumpAndSettle();

    expect(find.text(l10n.feedMarkEntryUnread), findsOneWidget);
    expect(find.text(l10n.feedMarkEntryRead), findsNothing);
  });

  testWidgets('hides the entry menu when no toggle is wired', (tester) async {
    await _pump(tester, _entry());

    expect(find.byIcon(AppIcons.moreVert), findsNothing);
  });
}
