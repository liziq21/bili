import 'package:app/database/app_database.dart';
import 'package:app/database/dao/watch_later_dao.dart';
import 'package:drift/native.dart';
import 'package:test/test.dart';

void main() {
  group(WatchLaterDao, () {
    late AppDatabase db;
    late WatchLaterDao dao;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      dao = db.watchLaterDao;
    });

    tearDown(() => db.close());

    test('keeps watch later separate from bookmarks', () async {
      await dao.saveWatchLater(_watchLater('source-a', 'v1', 'One'));
      await db.bookmarksDao.saveBookmark(_bookmark('source-a', 'v1', 'One'));

      expect(await dao.isInWatchLater('source-a', 'v1'), isTrue);
      expect(await db.bookmarksDao.isBookmarked('source-a', 'v1'), isTrue);

      await dao.removeFromWatchLater('source-a', 'v1');

      expect(await dao.isInWatchLater('source-a', 'v1'), isFalse);
      expect(await db.bookmarksDao.isBookmarked('source-a', 'v1'), isTrue);
    });

    test(
      'refreshes a saved watch later entry instead of duplicating it',
      () async {
        await dao.saveWatchLater(_watchLater('source-a', 'v1', 'One'));
        await dao.saveWatchLater(_watchLater('source-a', 'v1', 'One updated'));
        await dao.saveWatchLater(_watchLater('source-b', 'v1', 'Other source'));

        final entries = await dao.getWatchLater();
        expect(entries, hasLength(2));
        expect(
          entries.singleWhere((entry) => entry.sourceId == 'source-a').title,
          'One updated',
        );
      },
    );

    test('rejects a blank source or original id', () async {
      await expectLater(
        dao.saveWatchLater(_watchLater('  ', 'v1', 'One')),
        throwsArgumentError,
      );
      await expectLater(
        dao.saveWatchLater(_watchLater('source-a', '  ', 'One')),
        throwsArgumentError,
      );
      await expectLater(dao.isInWatchLater(' ', 'v1'), throwsArgumentError);

      expect(await dao.getWatchLater(), isEmpty);
    });
  });
}

LocalWatchLaterCompanion _watchLater(
  String sourceId,
  String id,
  String title,
) => LocalWatchLaterCompanion.insert(
  sourceId: sourceId,
  originalId: id,
  title: title,
  url: 'https://example.com/$id',
);

LocalBookmarkCompanion _bookmark(
  String sourceId,
  String originalId,
  String title,
) => LocalBookmarkCompanion.insert(
  sourceId: sourceId,
  originalId: originalId,
  title: title,
  url: 'https://example.test/$originalId',
);
