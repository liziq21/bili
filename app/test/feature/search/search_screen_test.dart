import 'package:app/feature/search/search_screen.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/routing/search_query_draft.dart';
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

  testWidgets('keeps the typed query when the source branch rebuilds', (
    tester,
  ) async {
    final draft = SearchQueryDraft();
    addTearDown(draft.dispose);

    Widget build(String branchKey) => MultiProvider(
      providers: [
        ChangeNotifierProvider<SearchQueryDraft>.value(value: draft),
        Provider<MediaSourceCatalog>.value(
          value: MediaSourceCatalog([
            MediaSourceDefinition(
              id: 'bilibili',
              name: 'Bilibili',
              create: TestMediaSource.new,
            ),
          ]),
        ),
        Provider<MediaSource>.value(value: const TestMediaSource()),
        Provider<UserDataRepository>.value(
          value: RecordingUserDataRepository(),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: KeyedSubtree(
          key: ValueKey(branchKey),
          child: const SearchScreen(),
        ),
      ),
    );

    await tester.pumpWidget(build('bilibili'));
    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'flutter');
    await tester.pumpAndSettle();
    expect(draft.query, 'flutter');

    // `_ScopedSourceBuilder` 换源时按新 key 重建整棵子树。
    await tester.pumpWidget(build('youtube'));
    await tester.pumpAndSettle();

    expect(find.text('flutter'), findsOneWidget);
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

  testWidgets('reports when no repository can persist the source', (
    tester,
  ) async {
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
          // 故意不提供 UserDataRepository：持久化不可用，不能当作已保存。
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

    expect(find.text('Operation failed. Please try again.'), findsOneWidget);
    // 没有仓库时同样回滚，避免把未保存的选择显示成已生效。
    expect(find.text('Bilibili'), findsOneWidget);
  });

  group('rapid source switching', () {
    Widget buildSearch(DeferredUserDataRepository userData) => MultiProvider(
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
            MediaSourceDefinition(
              id: 'niconico',
              name: 'NicoNico',
              create: () =>
                  const TestMediaSource(id: 'niconico', name: 'NicoNico'),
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
    );

    Future<void> selectSource(WidgetTester tester, String name) async {
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    // DropdownButton 用 IndexedStack 常驻所有条目，find.text 无法区分选中项，
    // 直接读按钮的 value 才是真实选择。
    String? selectedSource(WidgetTester tester) => tester
        .widget<DropdownButton<String>>(find.byType(DropdownButton<String>))
        .value;

    testWidgets('serializes writes so the last selection is written last', (
      tester,
    ) async {
      final userData = DeferredUserDataRepository();
      await tester.pumpWidget(buildSearch(userData));

      await selectSource(tester, 'YouTube');
      // 第一次写入未完成时，第二次切换只排队，不并发写。
      expect(userData.sourceIds, ['youtube']);
      expect(selectedSource(tester), 'youtube');

      await selectSource(tester, 'NicoNico');
      expect(userData.sourceIds, ['youtube']);
      expect(selectedSource(tester), 'niconico');

      userData.completeSource('youtube');
      await tester.pumpAndSettle();
      // 前一次写入完成后才开始下一次，落盘顺序与点击顺序一致。
      expect(userData.sourceIds, ['youtube', 'niconico']);
      expect(userData.hasPending('niconico'), isTrue);
      expect(selectedSource(tester), 'niconico');

      userData.completeSource('niconico');
      await tester.pumpAndSettle();
      expect(selectedSource(tester), 'niconico');
    });

    testWidgets('an earlier failed write does not roll back the latest', (
      tester,
    ) async {
      final userData = DeferredUserDataRepository();
      await tester.pumpWidget(buildSearch(userData));

      await selectSource(tester, 'YouTube');
      await selectSource(tester, 'NicoNico');

      userData.completeSource('youtube', success: false);
      await tester.pumpAndSettle();
      // 较早的请求失败，但已有更新的选择，不能回滚，也不应为过期请求提示。
      expect(selectedSource(tester), 'niconico');
      expect(userData.hasPending('niconico'), isTrue);
      expect(find.text('Operation failed. Please try again.'), findsNothing);

      userData.completeSource('niconico');
      await tester.pumpAndSettle();
      expect(selectedSource(tester), 'niconico');
    });

    testWidgets('a failed latest write rolls back to the initial source', (
      tester,
    ) async {
      final userData = DeferredUserDataRepository();
      await tester.pumpWidget(buildSearch(userData));

      await selectSource(tester, 'YouTube');
      await selectSource(tester, 'NicoNico');

      userData.completeSource('youtube', success: false);
      await tester.pumpAndSettle();
      expect(find.text('Operation failed. Please try again.'), findsNothing);
      userData.completeSource('niconico', success: false);
      await tester.pumpAndSettle();

      // 两次都失败，持久化仍是初始来源；只有最新请求失败才提示。
      expect(selectedSource(tester), 'bilibili');
      expect(find.text('Operation failed. Please try again.'), findsOneWidget);
    });

    testWidgets('a failed latest write rolls back to the earlier success', (
      tester,
    ) async {
      final userData = DeferredUserDataRepository();
      await tester.pumpWidget(buildSearch(userData));

      await selectSource(tester, 'YouTube');
      await selectSource(tester, 'NicoNico');

      userData.completeSource('youtube');
      await tester.pumpAndSettle();
      userData.completeSource('niconico', success: false);
      await tester.pumpAndSettle();

      // YouTube 已写入成功，最新一次失败后回滚到它而不是初始来源。
      expect(selectedSource(tester), 'youtube');
    });
  });
}
