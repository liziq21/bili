import 'package:app/database/app_database.dart';
import 'package:app/database/dao/subscriptions_dao.dart';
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
