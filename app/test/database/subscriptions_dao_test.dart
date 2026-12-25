import 'package:app/database/app_database.dart';
import 'package:app/database/dao/subscriptions_dao.dart';
import 'package:app/database/table/local_library.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:test/test.dart';

void main() {
  group(SubscriptionsDao, () {
    late AppDatabase db;
    late SubscriptionsDao dao;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      dao = db.subscriptionsDao;
    });

    tearDown(() => db.close());

    test('preserves subscription groups across metadata upserts', () async {
      await dao.saveSubscription(_subscription('source-a', 'creator-1', 'Old'));
      await dao.setSubscriptionGroup('source-a', 'creator-1', 'Editors');
      await dao.saveSubscription(
        _subscription('source-a', 'creator-1', 'Renamed'),
      );

      final subscription = (await dao.getSubscriptions()).single;
      expect(subscription.name, 'Renamed');
      expect(subscription.groupName, 'Editors');

      await dao.setSubscriptionGroup('source-a', 'creator-1', '');
      expect((await dao.getSubscriptions()).single.groupName, isEmpty);
    });

    test(
      'creates a generation with a UTC subscribedAt and no sync marker',
      () async {
        await dao.saveSubscription(_subscription('source-a', 'creator-1', 'A'));

        final subscription = (await dao.getSubscriptions()).single;
        expect(subscription.subscribedAt.isUtc, isTrue);
        expect(subscription.initialSyncCompletedAt, isNull);
      },
    );

    test(
      'metadata upserts keep the generation, sync marker and read state',
      () async {
        await dao.saveSubscription(_subscription('source-a', 'creator-1', 'A'));
        final created = (await dao.getSubscriptions()).single;
        await dao.markInitialSyncCompleted(created.internalId);
        await db.feedDao.upsertEntries([
          FeedEntryCompanion.insert(
            sourceId: 'source-a',
            channelId: 'creator-1',
            entryId: 'video-1',
            entryType: FeedEntry.typeVideo,
            title: 'Video',
            url: 'https://example.test/video-1',
            isRead: const Value(false),
          ),
        ]);

        await dao.saveSubscription(
          _subscription('source-a', 'creator-1', 'Renamed'),
        );

        final updated = (await dao.getSubscriptions()).single;
        expect(updated.internalId, created.internalId);
        expect(updated.name, 'Renamed');
        expect(updated.subscribedAt, created.subscribedAt);
        expect(updated.initialSyncCompletedAt, isNotNull);
        // 元数据刷新不是新的订阅世代：未读状态不能被改写。
        expect(
          (await db.feedDao.getEntriesByIds(
            sourceId: 'source-a',
            channelId: 'creator-1',
            entryIds: ['video-1'],
          ))['video-1']?.isRead,
          isFalse,
        );
      },
    );

    test('a new generation marks existing channel history read', () async {
      await db.feedDao.upsertEntries([
        FeedEntryCompanion.insert(
          sourceId: 'source-a',
          channelId: 'creator-1',
          entryId: 'video-1',
          entryType: FeedEntry.typeVideo,
          title: 'Video',
          url: 'https://example.test/video-1',
        ),
      ]);
      expect(
        (await db.feedDao.getEntriesByIds(
          sourceId: 'source-a',
          channelId: 'creator-1',
          entryIds: ['video-1'],
        ))['video-1']?.isRead,
        isFalse,
      );

      await dao.saveSubscription(_subscription('source-a', 'creator-1', 'A'));

      expect(
        (await db.feedDao.getEntriesByIds(
          sourceId: 'source-a',
          channelId: 'creator-1',
          entryIds: ['video-1'],
        ))['video-1']?.isRead,
        isTrue,
      );
    });

    test('resubscribing starts a new generation with fresh state', () async {
      await dao.saveSubscription(_subscription('source-a', 'creator-1', 'A'));
      final first = (await dao.getSubscriptions()).single;
      await dao.markInitialSyncCompleted(first.internalId);
      await dao.removeSubscription('source-a', 'creator-1');

      await dao.saveSubscription(_subscription('source-a', 'creator-1', 'A'));
      final second = (await dao.getSubscriptions()).single;

      expect(second.internalId, isNot(first.internalId));
      expect(second.initialSyncCompletedAt, isNull);
      expect(second.subscribedAt.isBefore(first.subscribedAt), isFalse);
    });

    test('rejects a blank source, original id, or name', () async {
      await expectLater(
        dao.saveSubscription(_subscription('  ', 'creator-1', 'Creator')),
        throwsArgumentError,
      );
      await expectLater(
        dao.saveSubscription(_subscription('source-a', '  ', 'Creator')),
        throwsArgumentError,
      );
      await expectLater(
        dao.saveSubscription(_subscription('source-a', 'creator-1', '  ')),
        throwsArgumentError,
      );

      expect(await dao.getSubscriptions(), isEmpty);
    });
  });
}

LocalSubscriptionCompanion _subscription(
  String sourceId,
  String originalId,
  String name,
) => LocalSubscriptionCompanion.insert(
  sourceId: sourceId,
  originalId: originalId,
  name: name,
);
