import 'dart:ui' show SemanticsAction;

import 'package:app/data/repository/local_library_repository.dart';
import 'package:app/database/app_database.dart';
import 'package:app/design/app_icons.dart';
import 'package:app/feature/media_library/playlist_picker.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:data/data.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FailOnceRepository({
  required super.bookmarksDao,
  required super.watchLaterDao,
  required super.subscriptionsDao,
  required super.playlistsDao,
}) extends LocalLibraryRepository {
  var failFirstAppend = true;
  var failFirstWatch = true;
  var failFirstCreate = false;

  @override
  Future<int> createPlaylist(String sourceId, String name) {
    if (failFirstCreate) {
      failFirstCreate = false;
      return Future<int>.error(StateError('first create failed'));
    }
    return super.createPlaylist(sourceId, name);
  }

  @override
  Stream<List<LocalPlaylistEntity>> watchPlaylists() {
    if (failFirstWatch) {
      failFirstWatch = false;
      return Stream<List<LocalPlaylistEntity>>.error(
        StateError('first watch failed'),
      );
    }
    return super.watchPlaylists();
  }

  @override
  Future<void> addToPlaylist({
    required int playlistId,
    required String sourceId,
    required VideoModel video,
  }) {
    if (failFirstAppend) {
      failFirstAppend = false;
      return Future<void>.error(StateError('first append failed'));
    }
    return super.addToPlaylist(
      playlistId: playlistId,
      sourceId: sourceId,
      video: video,
    );
  }
}

void main() {
  late AppDatabase database;
  late LocalLibraryRepository repository;

  setUp(() {
    database = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    repository = LocalLibraryRepository(
      bookmarksDao: database.bookmarksDao,
      watchLaterDao: database.watchLaterDao,
      subscriptionsDao: database.subscriptionsDao,
      playlistsDao: database.playlistsDao,
    );
  });

  tearDown(() => database.close());

  void testPickerWidgets(
    String description,
    Future<void> Function(WidgetTester tester) body,
  ) {
    testWidgets(description, (tester) async {
      try {
        await body(tester);
      } finally {
        // Drift defers removal of an unused query stream with Timer.run().
        // Unmount while the test's fake-async zone is still active, then pump
        // that timer before tearDown closes the database.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });
  }

  Widget app(LocalLibraryRepository value) => MaterialApp(
    localizationsDelegates: const [
      ...AppLocalizations.localizationsDelegates,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('zh'),
    home: RepositoryProvider<LocalLibraryRepository>.value(
      value: value,
      child: Builder(
        builder: (context) => Scaffold(
          body: FilledButton(
            onPressed: () => showLocalPlaylistPicker(
              context,
              sourceId: 'bilibili',
              video: const VideoModel(
                id: 'video-1',
                title: 'Saved video',
                url: 'https://example.com/video-1',
              ),
            ),
            child: const Text('选择列表'),
          ),
        ),
      ),
    ),
  );

  Future<void> pumpDb(WidgetTester tester) async {
    for (var index = 0; index < 8; index++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> pumpRoute(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  testPickerWidgets('creates a playlist and appends the video', (tester) async {
    await tester.pumpWidget(app(repository));
    await pumpDb(tester);

    await tester.tap(find.text('选择列表'));
    await pumpRoute(tester);
    await tester.tap(find.text('新建播放列表'));
    await pumpRoute(tester);
    await tester.enterText(find.byType(TextField), 'Watch later');
    // The Create action enables on the frame after the name becomes valid.
    await tester.pump();
    await tester.tap(find.text('创建'));
    await pumpDb(tester);

    final playlists = await repository.getPlaylists();
    expect(playlists, hasLength(1));
    expect(playlists.single.name, 'Watch later');
    final items = await repository.getPlaylistItems(
      playlists.single.internalId,
    );
    expect(items, hasLength(1));
    expect(items.single.originalId, 'video-1');
  });

  testPickerWidgets(
    'keeps the create action disabled until the name is filled',
    (tester) async {
      await tester.pumpWidget(app(repository));
      await pumpDb(tester);

      await tester.tap(find.text('选择列表'));
      await pumpRoute(tester);
      await tester.tap(find.text('新建播放列表'));
      await pumpRoute(tester);

      FilledButton createButton() =>
          tester.widget<FilledButton>(find.widgetWithText(FilledButton, '创建'));

      expect(createButton().onPressed, isNull);

      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(createButton().onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'Watch later');
      await tester.pump();
      expect(createButton().onPressed, isNotNull);
    },
  );

  testPickerWidgets(
    'explains the required name when the keyboard submits an empty one',
    (tester) async {
      await tester.pumpWidget(app(repository));
      await pumpDb(tester);

      await tester.tap(find.text('选择列表'));
      await pumpRoute(tester);
      await tester.tap(find.text('新建播放列表'));
      await pumpRoute(tester);

      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.decoration?.errorText, '请输入播放列表名称');
      expect(find.byType(TextField), findsOneWidget);
    },
  );

  testPickerWidgets(
    'retries a failed stream and a failed append without closing',
    (tester) async {
      final failingRepository = _FailOnceRepository(
        bookmarksDao: database.bookmarksDao,
        watchLaterDao: database.watchLaterDao,
        subscriptionsDao: database.subscriptionsDao,
        playlistsDao: database.playlistsDao,
      );
      final playlistId = await failingRepository.createPlaylist(
        'bilibili',
        'Watch later',
      );

      await tester.pumpWidget(app(failingRepository));
      await pumpDb(tester);
      await tester.tap(find.text('选择列表'));
      await pumpRoute(tester);

      expect(find.text('播放列表加载失败'), findsOneWidget);
      await tester.tap(find.text('重试'));
      await pumpDb(tester);
      expect(find.text('Watch later'), findsOneWidget);

      expect(find.byTooltip('添加到 Watch later'), findsOneWidget);
      expect(find.bySemanticsLabel('添加到播放列表 Watch later'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label == '添加到播放列表 Watch later' &&
              widget.excludeSemantics == true,
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Watch later'));
      await pumpDb(tester);
      expect(find.text('操作失败，请重试。'), findsOneWidget);
      expect(find.textContaining('first append failed'), findsNothing);
      expect(find.text('添加到播放列表'), findsOneWidget);

      await tester.tap(find.text('Watch later'));
      await pumpDb(tester);
      expect(find.text('添加到播放列表'), findsNothing);
      expect(
        await failingRepository.getPlaylistItems(playlistId),
        hasLength(1),
      );
    },
  );

  testPickerWidgets('shows a generic message instead of the raw create error', (
    tester,
  ) async {
    final failingRepository =
        _FailOnceRepository(
            bookmarksDao: database.bookmarksDao,
            watchLaterDao: database.watchLaterDao,
            subscriptionsDao: database.subscriptionsDao,
            playlistsDao: database.playlistsDao,
          )
          ..failFirstWatch = false
          ..failFirstCreate = true;

    await tester.pumpWidget(app(failingRepository));
    await pumpDb(tester);
    await tester.tap(find.text('选择列表'));
    await pumpRoute(tester);
    await tester.tap(find.text('新建播放列表'));
    await pumpRoute(tester);
    await tester.enterText(find.byType(TextField), 'Watch later');
    await tester.pump();
    await tester.tap(find.text('创建'));
    await pumpDb(tester);

    expect(find.text('操作失败，请重试。'), findsOneWidget);
    expect(find.textContaining('first create failed'), findsNothing);
    expect(find.text('添加到播放列表'), findsOneWidget);
  });

  testPickerWidgets(
    'a playlist row appends the video from a screen-reader tap action',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final playlistId = await repository.createPlaylist(
        'bilibili',
        'Watch later',
      );

      await tester.pumpWidget(app(repository));
      await pumpDb(tester);
      await tester.tap(find.text('选择列表'));
      await pumpRoute(tester);

      // 列表行用「本地播放列表」的字形（videoLibrary），不是播放队列的
      // queue：两者同属播放相关，但一个是持久库、一个是本次播放队列（#1177）。
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Watch later'),
          matching: find.byIcon(AppIcons.videoLibrary),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Watch later'),
          matching: find.byIcon(AppIcons.queue),
        ),
        findsNothing,
      );

      final node = tester.getSemantics(
        find.bySemanticsLabel('添加到播放列表 Watch later'),
      );
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);

      node.owner!.performAction(node.id, SemanticsAction.tap);
      await pumpDb(tester);

      expect(await repository.getPlaylistItems(playlistId), hasLength(1));
      semantics.dispose();
    },
  );
}
