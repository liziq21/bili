import 'package:app/feature/search/common_widgets/sort_bar.dart';
import 'package:app/feature/search/search_label_resolver.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/providers/search_label_provider.dart';
import 'package:bilibili/bilibili.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

Widget _host({
  required String sourceId,
  required List<SortOption> options,
  SortOption? current,
}) => MaterialApp(
  localizationsDelegates: [
    ...AppLocalizations.localizationsDelegates,
    ...GlobalMaterialLocalizations.delegates,
    ...sourceLocalizationsDelegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Provider<SearchLabelResolver>.value(
    value: searchLabelResolver,
    child: Scaffold(
      body: SortBar(sourceId: sourceId, sortOptions: options, current: current),
    ),
  ),
);

void main() {
  testWidgets('resolves sort labels inside the scoped source', (tester) async {
    final l10n = lookupBilibiliLocalizations(const Locale('en'));

    await tester.pumpWidget(
      _host(sourceId: 'bilibili', options: const [ArticleSearchSort.pubdate]),
    );

    expect(find.text(l10n.sortPubDate), findsOneWidget);
    // The neutral fallback and the machine token must not leak when the source
    // resolves the option.
    expect(find.text(ArticleSearchSort.pubdate.label), findsNothing);
    expect(find.text(ArticleSearchSort.pubdate.value), findsNothing);
  });

  testWidgets('falls back to the display label for an unknown source', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(sourceId: 'missing', options: const [ArticleSearchSort.pubdate]),
    );

    expect(find.text(ArticleSearchSort.pubdate.label), findsOneWidget);
    // An unregistered source falls back to display copy, never the API token.
    expect(find.text(ArticleSearchSort.pubdate.value), findsNothing);
  });

  group('value selection', () {
    SortOption? selectedValue(WidgetTester tester) => tester
        .widget<DropdownButton<SortOption>>(
          find.byType(DropdownButton<SortOption>),
        )
        .value;

    testWidgets('renders nothing for an empty option list', (tester) async {
      // Given no options to offer.
      await tester.pumpWidget(_host(sourceId: 'bilibili', options: const []));

      // Then no dropdown is built and nothing reads the first element.
      expect(tester.takeException(), isNull);
      expect(find.byType(DropdownButton<SortOption>), findsNothing);
    });

    testWidgets('keeps a current option that is in the list', (tester) async {
      await tester.pumpWidget(
        _host(
          sourceId: 'bilibili',
          options: const [
            ArticleSearchSort.totalrank,
            ArticleSearchSort.pubdate,
          ],
          current: ArticleSearchSort.pubdate,
        ),
      );

      expect(selectedValue(tester), ArticleSearchSort.pubdate);
    });

    testWidgets('falls back to the first option for a null current', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          sourceId: 'bilibili',
          options: const [
            ArticleSearchSort.totalrank,
            ArticleSearchSort.pubdate,
          ],
        ),
      );

      expect(selectedValue(tester), ArticleSearchSort.totalrank);
    });

    testWidgets('falls back to the first option for a foreign current', (
      tester,
    ) async {
      // Given a sort value left over from another source's option list.
      await tester.pumpWidget(
        _host(
          sourceId: 'bilibili',
          options: const [
            ArticleSearchSort.totalrank,
            ArticleSearchSort.pubdate,
          ],
          current: LiveRoomSearchSort.online,
        ),
      );

      // Then the dropdown shows a value it actually lists instead of asserting.
      expect(tester.takeException(), isNull);
      expect(selectedValue(tester), ArticleSearchSort.totalrank);
    });
  });
}
