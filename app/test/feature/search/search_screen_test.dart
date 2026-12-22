import 'dart:async';

import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/feature/search/app_search_anchor.dart';
import 'package:app/feature/search/search_screen.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/l10n/localization_file/app_localizations_en.dart';
import 'package:app/l10n/localization_file/app_localizations_zh.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/routing/search_query_draft.dart';
import 'package:app/ui/media_source_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../helpers/media_source_fakes.dart';
import '../../helpers/preferences_fakes.dart';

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
                fallbackName: 'Bilibili',
                create: TestMediaSource.new,
              ),
              MediaSourceDefinition(
                id: 'youtube',
                fallbackName: 'YouTube',
                create: () => const TestMediaSource(id: 'youtube'),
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
                fallbackName: 'Bilibili',
                create: TestMediaSource.new,
              ),
              MediaSourceDefinition(
                id: 'youtube',
                fallbackName: 'YouTube',
                create: () => const TestMediaSource(id: 'youtube'),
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
              fallbackName: 'Bilibili',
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
                fallbackName: 'Bilibili',
                create: TestMediaSource.new,
              ),
              MediaSourceDefinition(
                id: 'youtube',
                fallbackName: 'YouTube',
                create: () => const TestMediaSource(id: 'youtube'),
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
                fallbackName: 'Bilibili',
                create: TestMediaSource.new,
              ),
              MediaSourceDefinition(
                id: 'youtube',
                fallbackName: 'YouTube',
                create: () => const TestMediaSource(id: 'youtube'),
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
              fallbackName: 'Bilibili',
              create: TestMediaSource.new,
            ),
            MediaSourceDefinition(
              id: 'youtube',
              fallbackName: 'YouTube',
              create: () => const TestMediaSource(id: 'youtube'),
            ),
            MediaSourceDefinition(
              id: 'niconico',
              fallbackName: 'NicoNico',
              create: () => const TestMediaSource(id: 'niconico'),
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
  group('search options menu', () {
    Widget buildSearch({
      required FakePreferencesDataSource preferences,
      int sourceCount = 1,
      ValueChanged<String>? onSearch,
      Locale locale = const Locale('en'),
      UserDataRepository? userData,
    }) {
      return MultiProvider(
        providers: [
          Provider<MediaSourceCatalog>.value(
            value: MediaSourceCatalog([
              MediaSourceDefinition(
                id: 'bilibili',
                fallbackName: 'Bilibili',
                create: TestMediaSource.new,
              ),
              if (sourceCount > 1)
                MediaSourceDefinition(
                  id: 'youtube',
                  fallbackName: 'YouTube',
                  create: () => const TestMediaSource(id: 'youtube'),
                ),
            ]),
          ),
          Provider<MediaSource>.value(value: const TestMediaSource()),
          Provider<UserDataRepository>.value(
            value: userData ?? RecordingUserDataRepository(),
          ),
          Provider<PreferencesDataSource>.value(value: preferences),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          home: SearchScreen(onSearch: onSearch),
        ),
      );
    }

    Future<void> openMenu(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Search options'));
      await tester.pumpAndSettle();
    }

    bool menuChecked(WidgetTester tester) => tester
        .widget<CheckedPopupMenuItem<void>>(
          find.byType(CheckedPopupMenuItem<void>),
        )
        .checked;

    testWidgets('replaces the title app bar with a header row', (tester) async {
      await tester.pumpWidget(
        buildSearch(preferences: FakePreferencesDataSource(), sourceCount: 2),
      );
      await tester.pumpAndSettle();

      // 搜索页不再占用独立标题栏：顶部空间留给搜索框本身。
      expect(find.byType(AppBar), findsNothing);
      // 多数据源切换能力保留在页首同一行，入口页仍可直接换源。
      expect(find.byType(MediaSourceSelector), findsOneWidget);
      expect(find.byTooltip('Search options'), findsOneWidget);
      expect(find.byType(SearchBar), findsOneWidget);
    });

    testWidgets('opens unchecked and writes the toggle', (tester) async {
      final preferences = FakePreferencesDataSource();
      await tester.pumpWidget(buildSearch(preferences: preferences));
      await tester.pumpAndSettle();

      await openMenu(tester);
      expect(menuChecked(tester), isFalse);

      expect(find.text('Auto-expand keyboard'), findsOneWidget);
      await tester.tap(find.byType(CheckedPopupMenuItem<void>));
      await tester.pumpAndSettle();

      expect(preferences.writes, [('AUTO_EXPAND_SEARCH_KEYBOARD', true)]);
      await openMenu(tester);
      expect(menuChecked(tester), isTrue);
    });

    testWidgets('shows the persisted value', (tester) async {
      final preferences = FakePreferencesDataSource()
        ..seed(PreferencesKey.autoExpandSearchKeyboard, true);
      await tester.pumpWidget(buildSearch(preferences: preferences));
      await tester.pumpAndSettle();

      await openMenu(tester);

      expect(menuChecked(tester), isTrue);
    });

    testWidgets('rolls back and reports a failed write', (tester) async {
      final preferences = FakePreferencesDataSource()..failWrites = true;
      await tester.pumpWidget(buildSearch(preferences: preferences));
      await tester.pumpAndSettle();

      await openMenu(tester);
      await tester.tap(find.byType(CheckedPopupMenuItem<void>));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // 写入失败不能让界面假装已保存：提示并回到已持久化的值。
      expect(find.text('Operation failed. Please try again.'), findsOneWidget);
      expect(preferences.storedValue('AUTO_EXPAND_SEARCH_KEYBOARD'), isNull);

      await openMenu(tester);
      expect(menuChecked(tester), isFalse);
    });

    testWidgets('serializes overlapping writes so the last choice wins', (
      tester,
    ) async {
      final gate = Completer<void>();
      final preferences = FakePreferencesDataSource()..writeGate = gate;
      await tester.pumpWidget(buildSearch(preferences: preferences));
      await tester.pumpAndSettle();

      await openMenu(tester);
      await tester.tap(find.byType(CheckedPopupMenuItem<void>));
      await tester.pump();
      await openMenu(tester);
      await tester.tap(find.byType(CheckedPopupMenuItem<void>));
      await tester.pump();
      // 第一次写入还没落盘：第二次只排队，不并发写。
      expect(preferences.writes, isEmpty);

      gate.complete();
      await tester.pumpAndSettle();

      expect(preferences.writes, [
        ('AUTO_EXPAND_SEARCH_KEYBOARD', true),
        ('AUTO_EXPAND_SEARCH_KEYBOARD', false),
      ]);
      expect(preferences.storedValue('AUTO_EXPAND_SEARCH_KEYBOARD'), isFalse);
    });

    testWidgets('a failed write rolls back to the persisted value', (
      tester,
    ) async {
      final gate = Completer<void>();
      final preferences = FakePreferencesDataSource()
        ..writeGate = gate
        ..failWrites = true;
      await tester.pumpWidget(buildSearch(preferences: preferences));
      await tester.pumpAndSettle();

      await openMenu(tester);
      await tester.tap(find.byType(CheckedPopupMenuItem<void>));
      await tester.pump();
      await openMenu(tester);
      await tester.tap(find.byType(CheckedPopupMenuItem<void>));
      await tester.pump();

      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // 两次临时切换都没有落盘：回滚基准必须是已确认的持久化值（关闭），
      // 而不是上一次临时勾选（开启）。
      expect(find.text('Operation failed. Please try again.'), findsOneWidget);
      expect(preferences.storedValue('AUTO_EXPAND_SEARCH_KEYBOARD'), isNull);
      await openMenu(tester);
      expect(menuChecked(tester), isFalse);
    });

    testWidgets('keeps searching when the preference read fails', (
      tester,
    ) async {
      final preferences = FakePreferencesDataSource()..failReads = true;
      final queries = <String>[];
      await tester.pumpWidget(
        buildSearch(preferences: preferences, onSearch: queries.add),
      );
      await tester.pumpAndSettle();

      await openMenu(tester);
      // 读取失败回落到默认值（关闭），不阻塞页面。
      expect(menuChecked(tester), isFalse);

      await tester.tapAt(const Offset(400, 500));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField).first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'flutter');
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(queries, ['flutter']);
    });

    testWidgets('keeps a 48dp tap target on the source selector', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildSearch(preferences: FakePreferencesDataSource(), sourceCount: 2),
      );
      await tester.pumpAndSettle();

      // #1109：页首行的来源切换入口与搜索框、选项菜单同排，命中区不能只有
      // 文字行那么高；56dp 高的搜索框足够容纳 48dp 的按钮。
      final target = tester.getRect(find.byType(DropdownButton<String>));
      expect(target.height, greaterThanOrEqualTo(kMinInteractiveDimension));
      expect(tester.takeException(), isNull);
    });

    testWidgets('lays out the header on a narrow screen', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        buildSearch(preferences: FakePreferencesDataSource(), sourceCount: 2),
      );
      await tester.pumpAndSettle();

      // 窄屏下搜索框、来源选择器与菜单都必须留在页首，且不得溢出。
      expect(tester.takeException(), isNull);
      expect(find.byType(MediaSourceSelector), findsOneWidget);
    });
  });

  group('header layout at narrow widths and large text', () {
    Future<void> pumpHeader(
      WidgetTester tester, {
      required Size size,
      required double textScale,
      Locale locale = const Locale('en'),
      RecordingUserDataRepository? userData,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<MediaSourceCatalog>.value(
              value: MediaSourceCatalog([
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
              ]),
            ),
            Provider<MediaSource>.value(value: const TestMediaSource()),
            Provider<UserDataRepository>.value(
              value: userData ?? RecordingUserDataRepository(),
            ),
            Provider<PreferencesDataSource>.value(
              value: FakePreferencesDataSource(),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: locale,
            home: const SearchScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    /// 页首行内搜索框输入区的矩形。
    Rect inputRect(WidgetTester tester) => tester.getRect(
      find.descendant(
        of: find.byType(SearchBar).first,
        matching: find.byType(TextField),
      ),
    );

    for (final (label, locale, l10n) in [
      ('English', const Locale('en'), AppLocalizationsEn()),
      ('Chinese', const Locale('zh'), AppLocalizationsZh()),
    ]) {
      testWidgets(
        'keeps the search input usable at 320dp and 200% text ($label)',
        (tester) async {
          await pumpHeader(
            tester,
            size: const Size(320, 640),
            textScale: 2,
            locale: locale,
          );

          // #1108：来源名曾经把同排的搜索框挤到 0 宽。现在选择器换到第二行，
          // 输入区仍有可用宽度，来源选择器完整落在屏幕内。
          expect(tester.takeException(), isNull);
          final bar = tester.getRect(find.byType(SearchBar).first);
          final selector = tester.getRect(find.byType(MediaSourceSelector));
          expect(inputRect(tester).width, greaterThan(80));
          expect(bar.width, greaterThan(200));
          expect(selector.top, greaterThanOrEqualTo(bar.bottom));
          expect(selector.width, greaterThan(0));
          expect(selector.right, lessThanOrEqualTo(320));
        },
      );

      testWidgets('does not overflow at 320dp and 300% text ($label)', (
        tester,
      ) async {
        await pumpHeader(
          tester,
          size: const Size(320, 640),
          textScale: 3,
          locale: locale,
        );

        expect(tester.takeException(), isNull);
        final selector = tester.getRect(find.byType(MediaSourceSelector));
        expect(selector.right, lessThanOrEqualTo(320));
        expect(inputRect(tester).width, greaterThan(0));
      });

      testWidgets(
        'keeps the query visible after typing at 320dp and 200% text ($label)',
        (tester) async {
          await pumpHeader(
            tester,
            size: const Size(320, 640),
            textScale: 2,
            locale: locale,
          );

          await tester.tap(find.byType(TextField).first);
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField).last, 'flutter');
          await tester.pumpAndSettle();

          // 清除按钮出现后输入区不能归零，否则输入的文字完全看不见。
          expect(tester.takeException(), isNull);
          expect(inputRect(tester).width, greaterThan(80));
          expect(
            find.descendant(
              of: find.byType(SearchBar).first,
              matching: find.byTooltip(l10n.clear),
            ),
            findsOneWidget,
          );
        },
      );
    }

    testWidgets('keeps the source selector operable at 320dp and 200% text', (
      tester,
    ) async {
      final userData = RecordingUserDataRepository();
      await pumpHeader(
        tester,
        size: const Size(320, 640),
        textScale: 2,
        userData: userData,
      );

      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('YouTube').last);
      await tester.pumpAndSettle();

      expect(userData.sourceIds, ['youtube']);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'keeps the search field mounted when the header switches layout',
      (tester) async {
        await pumpHeader(tester, size: const Size(320, 640), textScale: 1);

        // 320dp 走两行布局。
        final narrowBar = tester.getRect(find.byType(SearchBar).first);
        final narrowSelector = tester.getRect(find.byType(MediaSourceSelector));
        expect(narrowSelector.top, greaterThanOrEqualTo(narrowBar.bottom));
        final anchorState = tester.state(find.byType(AppSearchAnchor));

        // 越过断点后改回单行：搜索框的 element 必须被复用而不是重建，否则输入框
        // 的焦点与选区会在旋转、窗口缩放时丢掉。
        tester.view.physicalSize = const Size(1280, 800);
        await tester.pumpAndSettle();

        final wideBar = tester.getRect(find.byType(SearchBar).first);
        final wideSelector = tester.getRect(find.byType(MediaSourceSelector));
        expect(wideSelector.top, lessThan(wideBar.bottom));
        expect(
          identical(tester.state(find.byType(AppSearchAnchor)), anchorState),
          isTrue,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'keeps the search field state when text scale crosses the breakpoint',
      (tester) async {
        await pumpHeader(tester, size: const Size(480, 640), textScale: 1);

        // 480dp 在 1 倍字号下单行放得下。
        final narrowSelector = tester.getRect(find.byType(MediaSourceSelector));
        final bar = tester.getRect(find.byType(SearchBar).first);
        expect(narrowSelector.top, lessThan(bar.bottom));

        final anchorState = tester.state(find.byType(AppSearchAnchor));
        await tester.tap(find.byType(TextField).first);
        await tester.enterText(find.byType(TextField).first, 'flutter');
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isTrue);

        // 只调系统字号也能越过断点（判据按缩放后的 400dp 计算）。搜索框的
        // element 必须被复用：否则 `SearchController` 随重建被 dispose，
        // 输入焦点、键盘与已输入内容一起丢。
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        await tester.pumpAndSettle();

        final wideSelector = tester.getRect(find.byType(MediaSourceSelector));
        final wideBar = tester.getRect(find.byType(SearchBar).first);
        expect(wideSelector.top, greaterThanOrEqualTo(wideBar.bottom));
        expect(
          identical(tester.state(find.byType(AppSearchAnchor)), anchorState),
          isTrue,
        );
        // 已输入的内容仍在同一个输入框里，键盘也没有收起。
        final field = tester.widget<TextField>(find.byType(TextField).first);
        expect(field.controller?.text, 'flutter');
        expect(tester.testTextInput.isVisible, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('keeps the single-row header at 1280dp', (tester) async {
      await pumpHeader(tester, size: const Size(1280, 800), textScale: 1);

      // 宽屏保持 #1083 的单行布局：选择器与搜索框同排，来源名完整显示。
      final bar = tester.getRect(find.byType(SearchBar).first);
      final selector = tester.getRect(find.byType(MediaSourceSelector));
      expect(selector.top, lessThan(bar.bottom));
      expect(selector.center.dy, closeTo(bar.center.dy, 8));
      expect(find.text('Bilibili'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
