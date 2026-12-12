import 'package:app/database/app_database.dart';
import 'package:app/database/dao/bookmarks_dao.dart';
import 'package:drift/native.dart';
import 'package:test/test.dart';

void main() {
  group(BookmarksDao, () {
    late AppDatabase db;
    late BookmarksDao dao;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      dao = db.bookmarksDao;
    });

    tearDown(() => db.close());

    test(
      'upserts by source and original id and removes idempotently',
      () async {
        await dao.saveBookmark(_bookmark('source-a', 'same-id', 'A'));
        await dao.saveBookmark(_bookmark('source-b', 'same-id', 'B'));
        await dao.saveBookmark(_bookmark('source-a', 'same-id', 'A updated'));

        final bookmarks = await dao.getBookmarks();
        expect(bookmarks, hasLength(2));
        expect(
          bookmarks
              .singleWhere((bookmark) => bookmark.sourceId == 'source-a')
              .title,
          'A updated',
        );

        await dao.removeBookmark('source-a', 'same-id');
        await dao.removeBookmark('source-a', 'same-id');

        expect(await dao.isBookmarked('source-a', 'same-id'), isFalse);
        expect(await dao.isBookmarked('source-b', 'same-id'), isTrue);
      },
    );

    test('deletes only the requested bookmarks', () async {
      await dao.saveBookmark(_bookmark('source-a', 'a', 'A'));
      await dao.saveBookmark(_bookmark('source-a', 'b', 'B'));
      await dao.saveBookmark(_bookmark('source-b', 'c', 'C'));

      final all = await dao.getBookmarks();
      await dao.deleteBookmarks(
        internalIds: all
            .where((bookmark) => bookmark.originalId != 'b')
            .map((bookmark) => bookmark.internalId)
            .toList(growable: false),
      );

      final remaining = await dao.getBookmarks();
      expect(remaining.map((bookmark) => bookmark.originalId), ['b']);

      await dao.deleteBookmarks(internalIds: const []);
      expect(await dao.getBookmarks(), hasLength(1));
    });

    test('rejects a blank source or original id', () async {
      await expectLater(
        dao.saveBookmark(_bookmark('  ', 'v1', 'One')),
        throwsArgumentError,
      );
      await expectLater(
        dao.saveBookmark(_bookmark('source-a', '  ', 'One')),
        throwsArgumentError,
      );
      await expectLater(dao.isBookmarked(' ', 'v1'), throwsArgumentError);

      expect(await dao.getBookmarks(), isEmpty);
    });
  });
}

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
