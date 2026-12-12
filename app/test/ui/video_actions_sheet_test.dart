import 'dart:async';

import 'package:app/data/repository/local_library_repository.dart';
import 'package:app/database/app_database.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/ui/video_actions_sheet.dart';
import 'package:data/data.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

  const video = VideoModel(
    id: 'video-1',
    title: 'Video title',
    url: 'https://example.com/video-1',
    creatorProfileName: 'Creator',
  );

  void testSheet(
    String description,
    Future<void> Function(WidgetTester tester) body,
  ) {
    testWidgets(description, (tester) async {
      try {
        await body(tester);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });
  }

  // 数据访问由调用方注入：面板不再从 Provider 读 Repository，测试直接接真实
  // 仓库，覆盖读、写和失败路径。
  Widget app([LocalLibraryRepository? repositoryOverride]) {
    final target = repositoryOverride ?? repository;
    return MaterialApp(
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('zh'),
      home: Builder(
        builder: (context) => Scaffold(
          body: FilledButton(
            onPressed: () => VideoActionsSheet.show(
              context,
              video: video,
              watchSaved: () => target.watchInWatchLater('bilibili', video.id),
              onSetSaved: (saved) => target.setWatchLater(
                sourceId: 'bilibili',
                video: video,
                saved: saved,
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
  }

  /// 帧推进之外还要让真实的数据库 I/O 跑完：`pump` 只清微任务，drift 的查询
  /// 完成得靠事件循环，否则断言可能早于写入完成。
  Future<void> settle(WidgetTester tester) async {
    for (var index = 0; index < 8; index++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> pumpSheet(WidgetTester tester) async {
    await tester.tap(find.text('open'));
    await settle(tester);
  }

  testSheet('saves the video to the local watch later list', (tester) async {
    await tester.pumpWidget(app());
    await pumpSheet(tester);

    final l10n = AppLocalizations.of(
      tester.element(find.byType(ListTile).first),
    )!;
    expect(find.text(l10n.saveToWatchLater), findsOneWidget);

    await tester.tap(find.text(l10n.saveToWatchLater));
    await settle(tester);

    expect(await repository.isInWatchLater('bilibili', 'video-1'), isTrue);
    expect(find.text(l10n.savedToWatchLater), findsOneWidget);
    // 保存后面板自己关掉，不用用户再点一次。
    expect(find.byType(VideoActionsSheet), findsNothing);
  });

  testSheet('offers removal when the video is already saved', (tester) async {
    await repository.setWatchLater(
      sourceId: 'bilibili',
      video: video,
      saved: true,
    );
    await tester.pumpWidget(app());
    await pumpSheet(tester);

    final l10n = AppLocalizations.of(
      tester.element(find.byType(ListTile).first),
    )!;
    expect(find.text(l10n.removeFromWatchLater), findsOneWidget);

    await tester.tap(find.text(l10n.removeFromWatchLater));
    await settle(tester);

    expect(await repository.isInWatchLater('bilibili', 'video-1'), isFalse);
    expect(find.text(l10n.removedFromWatchLater), findsOneWidget);
  });

  testSheet('ignores a watch later entry saved under another source', (
    tester,
  ) async {
    await repository.setWatchLater(
      sourceId: 'other-source',
      video: video,
      saved: true,
    );
    await tester.pumpWidget(app());
    await pumpSheet(tester);

    final l10n = AppLocalizations.of(
      tester.element(find.byType(ListTile).first),
    )!;
    // 同一条目 ID 在别的来源下保存，不该被当前来源当成「已在列表里」。
    expect(find.text(l10n.saveToWatchLater), findsOneWidget);
    expect(find.text(l10n.removeFromWatchLater), findsNothing);
  });

  testSheet(
    'reflects a removal made on another screen instead of removing again',
    (tester) async {
      await repository.setWatchLater(
        sourceId: 'bilibili',
        video: video,
        saved: true,
      );
      await tester.pumpWidget(app());
      await pumpSheet(tester);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ListTile).first),
      )!;
      expect(find.text(l10n.removeFromWatchLater), findsOneWidget);

      // 面板保持打开时，在「稍后观看」里移除同一条目（另一条路由）。
      await repository.setWatchLater(
        sourceId: 'bilibili',
        video: video,
        saved: false,
      );
      await settle(tester);

      // 打开的面板跟随数据库翻转成「保存」，不再对已移除条目提供「移除」。
      expect(find.text(l10n.removeFromWatchLater), findsNothing);
      expect(find.text(l10n.saveToWatchLater), findsOneWidget);

      await tester.tap(find.text(l10n.saveToWatchLater));
      await settle(tester);

      // 第二次交互是一次真正的保存，而不是又一次「移除成功」的假提示。
      expect(find.text(l10n.removedFromWatchLater), findsNothing);
      expect(await repository.isInWatchLater('bilibili', 'video-1'), isTrue);
    },
  );

  testSheet('leaves the retry view once the watch later stream recovers', (
    tester,
  ) async {
    final recovering = _RecoveringWatchLaterRepository(
      bookmarksDao: database.bookmarksDao,
      watchLaterDao: database.watchLaterDao,
      subscriptionsDao: database.subscriptionsDao,
      playlistsDao: database.playlistsDao,
    );
    addTearDown(recovering.close);
    await tester.pumpWidget(app(recovering));
    await pumpSheet(tester);

    final l10n = AppLocalizations.of(
      tester.element(find.byType(ListTile).first),
    )!;

    recovering.emitError(Exception('boom'));
    await settle(tester);
    expect(find.text(l10n.loadFailedRetryLater), findsOneWidget);

    // 同一个订阅恢复后，数据是权威状态，重试视图必须让位给真实条目。
    recovering.emit(const []);
    await settle(tester);
    expect(find.text(l10n.loadFailedRetryLater), findsNothing);
    expect(find.text(l10n.saveToWatchLater), findsOneWidget);
  });

  testSheet('reports a failed read instead of offering save', (tester) async {
    await database.customStatement('DROP TABLE local_watch_later');
    await tester.pumpWidget(app());
    await pumpSheet(tester);

    final l10n = AppLocalizations.of(
      tester.element(find.byType(ListTile).first),
    )!;
    expect(find.text(l10n.loadFailedRetryLater), findsOneWidget);
    expect(find.text(l10n.retry), findsOneWidget);
    expect(find.text(l10n.saveToWatchLater), findsNothing);
    expect(find.text(l10n.removeFromWatchLater), findsNothing);
  });

  testSheet('keeps the sheet open and reports a failed write', (tester) async {
    await tester.pumpWidget(app());
    await pumpSheet(tester);

    final l10n = AppLocalizations.of(
      tester.element(find.byType(ListTile).first),
    )!;
    await database.customStatement('DROP TABLE local_watch_later');

    await tester.tap(find.text(l10n.saveToWatchLater));
    await settle(tester);

    expect(find.byType(VideoActionsSheet), findsOneWidget);
    // 只显示通用原因：原始异常带着失败语句、表名与数据库路径。
    expect(find.text(l10n.operationFailedRetry), findsOneWidget);
    expect(find.textContaining('SqliteException'), findsNothing);
    expect(find.textContaining('no such table'), findsNothing);
    expect(find.textContaining('.sqlite'), findsNothing);
  });
}

/// 用可控流模拟「先出错、后恢复」的稍后观看订阅。
class _RecoveringWatchLaterRepository({
  required super.bookmarksDao,
  required super.watchLaterDao,
  required super.subscriptionsDao,
  required super.playlistsDao,
}) extends LocalLibraryRepository {
  final StreamController<List<LocalWatchLaterEntity>> _states =
      StreamController<List<LocalWatchLaterEntity>>.broadcast();

  @override
  Stream<List<LocalWatchLaterEntity>> watchWatchLater() => _states.stream;

  void emitError(Object error) => _states.addError(error);

  void emit(List<LocalWatchLaterEntity> entries) => _states.add(entries);

  Future<void> close() => _states.close();
}
