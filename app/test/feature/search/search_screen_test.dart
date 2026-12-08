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

  testWidgets('submits with the source selected on this screen', (
    tester,
  ) async {
    final userData = RecordingUserDataRepository();
    final submitted = <(String, String?)>[];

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
          home: SearchScreen(
            onSearchWithSource: (query, sourceId) =>
                submitted.add((query, sourceId)),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('YouTube').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'flutter');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(submitted, [('flutter', 'youtube')]);
  });

  testWidgets('reports a failed source preference write', (tester) async {
    final userData = RecordingUserDataRepository(failOnSetSource: true);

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
          locale: const Locale('en'),
          home: const SearchScreen(),
        ),
      ),
    );

    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('YouTube').last);
    await tester.pumpAndSettle();

    expect(userData.sourceIds, ['youtube']);
    expect(find.text('Operation failed. Please try again.'), findsOneWidget);
    // 写入失败时选择器回到已保存的来源，不能显示一个并未生效的选择。
    expect(find.text('Bilibili'), findsOneWidget);
  });
}
