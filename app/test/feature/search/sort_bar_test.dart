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

Widget _host({required String sourceId, required List<SortOption> options}) =>
    MaterialApp(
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
          body: SortBar(sourceId: sourceId, sortOptions: options),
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
    expect(find.text(ArticleSearchSort.pubdate.label), findsNothing);
  });

  testWidgets('falls back to the neutral label for an unknown source', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(sourceId: 'missing', options: const [ArticleSearchSort.pubdate]),
    );

    expect(find.text(ArticleSearchSort.pubdate.label), findsOneWidget);
  });
}
