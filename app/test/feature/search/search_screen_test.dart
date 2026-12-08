import 'package:app/feature/search/search_screen.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/ui/media_source_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../helpers/media_source_fakes.dart';

void main() {
  testWidgets('switches source from the search app bar', (tester) async {
    final userData = RecordingUserDataRepository();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MediaSourceCatalog>.value(
            value: MediaSourceCatalog([
              MediaSourceDefinition(
                id: 'bilibili',
                name: 'Bilibili',
                create: TestMediaSource.new,
              ),
              MediaSourceDefinition(
                id: 'youtube',
                name: 'YouTube',
                create: () =>
                    const TestMediaSource(id: 'youtube', name: 'YouTube'),
              ),
            ]),
          ),
          Provider<MediaSource>.value(value: const TestMediaSource()),
          Provider<UserDataRepository>.value(value: userData),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SearchScreen(),
        ),
      ),
    );

    expect(find.byType(MediaSourceSelector), findsOneWidget);

    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('YouTube').last);
    await tester.pumpAndSettle();

    expect(userData.sourceIds, ['youtube']);
  });
}
