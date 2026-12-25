import 'dart:async';
import 'dart:io';

import 'package:app/database/app_database.dart';
import 'package:app/database/dao/feed_dao.dart';
import 'package:app/database/table/local_library.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:test/test.dart';

void main() {
  group(FeedDao, () {
    late AppDatabase db;
    late FeedDao dao;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      dao = db.feedDao;
      // 时间线、未读聚合与条目计数只覆盖当前仍订阅的频道（ADR-0005 D6），
      // 所以这些用例先把涉及的频道订阅上；退订语义在专门的用例里验证。
      for (final (sourceId, channelId) in const [
        ('bilibili', 'creator-1'),
        ('bilibili', 'creator-2'),
        ('youtube', 'creator-1'),
        ('youtube', 'creator-2'),
        ('youtube', 'tube-1'),
      ]) {
        await db.subscriptionsDao.saveSubscription(
          LocalSubscriptionCompanion.insert(
            sourceId: sourceId,
            originalId: channelId,
            name: channelId,
          ),
        );
      }
    });

    tearDown(() => db.close());

    test('upserts metadata without resetting the read marker', () async {
      final publishedAt = DateTime.utc(2026, 10, 30);
      await dao.upsertEntries([
        _entry(entryId: 'video-1', title: 'Original', publishedAt: publishedAt),
      ]);
      await dao.markAsRead('bilibili', 'creator-1', 'video-1');

      await dao.upsertEntries([
        _entry(
          entryId: 'video-1',
          title: 'Updated',
          publishedAt: publishedAt,
          thumbnailUrl: 'https://img.test/updated.jpg',
        ),
      ]);

      final entries = await dao.getEntries(sourceId: 'bilibili');
      expect(entries, hasLength(1));
      expect(entries.single.title, 'Updated');
      expect(entries.single.thumbnailUrl, 'https://img.test/updated.jpg');
      expect(entries.single.isRead, isTrue);
    });

    test('watches one entry by source, channel and entry id', () async {
      await dao.upsertEntries([
        _entry(entryId: 'shared', title: 'Bilibili entry'),
        _entry(entryId: 'shared', sourceId: 'youtube', title: 'YouTube entry'),
      ]);

      // 三段标识都参与匹配：只给 entryId 会同时命中两个来源。
      final bilibili = await dao
          .watchEntry('bilibili', 'creator-1', 'shared')
          .first;
      final youtube = await dao
          .watchEntry('youtube', 'creator-1', 'shared')
          .first;

      expect(bilibili?.title, 'Bilibili entry');
      expect(youtube?.title, 'YouTube entry');
      expect(
        await dao.watchEntry('bilibili', 'creator-2', 'shared').first,
        isNull,
      );
    });

    test('emits the entry again when its read marker changes', () async {
      await dao.upsertEntries([_entry(entryId: 'video-1')]);

      // 先等未读那一帧，再写入，最后等已读那一帧：只收到一次事件就结束
      // 说明订阅没有跟随写入，测试必须失败而不是靠事件顺序碰巧通过。
      final unread = Completer<void>();
      final read = Completer<void>();
      final emitted = <FeedEntryEntity?>[];
      final subscription = dao
          .watchEntry('bilibili', 'creator-1', 'video-1')
          .listen((entry) {
            emitted.add(entry);
            if (entry == null) return;
            if (!entry.isRead && !unread.isCompleted) unread.complete();
            if (entry.isRead && !read.isCompleted) read.complete();
          });
      addTearDown(subscription.cancel);

      await unread.future.timeout(const Duration(seconds: 5));
      expect(emitted, everyElement(isNotNull));
      expect(emitted.first?.title, 'video-1');
      expect(emitted.first?.isRead, isFalse);

      await dao.markAsRead('bilibili', 'creator-1', 'video-1');
      await read.future.timeout(const Duration(seconds: 5));

      // 每一条发射都是同一个条目，只有已读标记发生变化。
      expect(emitted.map((entry) => entry?.title), everyElement('video-1'));
      expect(emitted.last?.isRead, isTrue);
    });

    test(
      'filters by channel and unread state without crossing sources',
      () async {
        await dao.upsertEntries([
          _entry(entryId: 'a-1', channelId: 'creator-1'),
          _entry(entryId: 'a-2', channelId: 'creator-1'),
          _entry(entryId: 'b-1', channelId: 'creator-2'),
          _entry(
            entryId: 'other-1',
            sourceId: 'youtube',
            channelId: 'creator-1',
          ),
        ]);
        await dao.markAsRead('bilibili', 'creator-1', 'a-1');

        expect(
          (await dao.getEntries(
            sourceId: 'bilibili',
            channelId: 'creator-1',
          )).map((entry) => entry.entryId),
          ['a-2', 'a-1'],
        );
        expect(
          (await dao.getEntries(
            sourceId: 'bilibili',
            channelId: 'creator-1',
            unreadOnly: true,
          )).map((entry) => entry.entryId),
          ['a-2'],
        );
        expect(await dao.getUnreadCount('bilibili', 'creator-1'), 1);
        expect(await dao.getUnreadCount('youtube', 'creator-1'), 1);

        await dao.markAllRead('bilibili', 'creator-1');
        expect(await dao.getUnreadCount('bilibili', 'creator-1'), 0);
      },
    );

    test('reports stored entry ids per channel only', () async {
      await dao.upsertEntries([
        _entry(entryId: 'a-1', channelId: 'creator-1'),
        _entry(entryId: 'a-2', channelId: 'creator-1'),
        _entry(entryId: 'b-1', channelId: 'creator-2'),
        _entry(entryId: 'other-1', sourceId: 'youtube', channelId: 'creator-1'),
      ]);

      expect(
        await dao.getEntryIds(sourceId: 'bilibili', channelId: 'creator-1'),
        {'a-1', 'a-2'},
      );
      expect(
        await dao.getEntryIds(sourceId: 'bilibili', channelId: 'unknown'),
        isEmpty,
      );
    });

    test('counts unread entries across every channel of a source', () async {
      await dao.upsertEntries([
        _entry(entryId: 'a-1', channelId: 'creator-1'),
        _entry(entryId: 'a-2', channelId: 'creator-1'),
        _entry(entryId: 'b-1', channelId: 'creator-2'),
        _entry(entryId: 'other-1', sourceId: 'youtube', channelId: 'creator-1'),
      ]);
      await dao.markAsRead('bilibili', 'creator-1', 'a-1');

      expect(await dao.getUnreadCountForSource('bilibili'), 2);
      expect(await dao.getUnreadCountForSource('youtube'), 1);
      expect(await dao.getUnreadCountForSource('unknown'), 0);
    });

    test(
      'returns every source newest first when no source id is given',
      () async {
        await dao.upsertEntries([
          _entry(entryId: 'b-old', publishedAt: DateTime.utc(2026, 5, 1)),
          _entry(
            entryId: 'y-mid',
            sourceId: 'youtube',
            publishedAt: DateTime.utc(2026, 5, 2),
          ),
          _entry(entryId: 'b-new', publishedAt: DateTime.utc(2026, 5, 3)),
          _entry(entryId: 'y-undated', sourceId: 'youtube'),
        ]);

        final entries = await dao.getEntries();

        expect(entries.map((entry) => entry.entryId), [
          'b-new',
          'y-mid',
          'b-old',
          'y-undated',
        ]);
      },
    );

    test('counts unread entries across all sources', () async {
      await dao.upsertEntries([
        _entry(entryId: 'a-1'),
        _entry(entryId: 'a-2'),
        _entry(entryId: 'y-1', sourceId: 'youtube', channelId: 'creator-2'),
      ]);
      await dao.markAsRead('bilibili', 'creator-1', 'a-1');

      expect(await dao.getUnreadCountForAllSources(), 2);
      expect(await dao.getUnreadCountForSource('bilibili'), 1);
    });

    test('deletes only expired entries in the requested channel', () async {
      final now = DateTime.now();
      await dao.upsertEntries([
        _entry(
          entryId: 'expired',
          channelId: 'creator-1',
          publishedAt: now.subtract(const Duration(days: 31)),
        ),
        _entry(
          entryId: 'recent',
          channelId: 'creator-1',
          publishedAt: now.subtract(const Duration(days: 1)),
        ),
        _entry(
          entryId: 'other-channel',
          channelId: 'creator-2',
          publishedAt: now.subtract(const Duration(days: 31)),
        ),
        _entry(
          entryId: 'other-source',
          sourceId: 'youtube',
          channelId: 'creator-1',
          publishedAt: now.subtract(const Duration(days: 31)),
        ),
        _entry(entryId: 'unknown-date', channelId: 'creator-1'),
      ]);

      await dao.deleteOldEntries('bilibili', 'creator-1');

      expect(
        (await dao.getEntries(sourceId: 'bilibili'))
            .map((entry) => entry.entryId),
        ['recent', 'other-channel', 'unknown-date'],
      );
      expect(await dao.getEntries(sourceId: 'youtube'), hasLength(1));
    });

    test(
      'stores a summary and refreshes it without touching read state',
      () async {
        await dao.upsertEntries([
          _entry(entryId: 'video-1', summary: 'First summary'),
        ]);
        await dao.markAsRead('bilibili', 'creator-1', 'video-1');

        await dao.upsertEntries([
          _entry(entryId: 'video-1', summary: 'Updated summary'),
        ]);

        final entry = (await dao.getEntries(sourceId: 'bilibili')).single;
        expect(entry.summary, 'Updated summary');
        expect(entry.isRead, isTrue);
      },
    );

    test(
      'keeps the first publication time when an entry is re-upserted',
      () async {
        // Given an entry stored with the platform date.
        await dao.upsertEntries([
          _entry(entryId: 'video-1', publishedAt: DateTime.utc(2026, 5, 1)),
        ]);

        // When a later fetch re-estimates the date and then omits it entirely.
        await dao.upsertEntries([
          _entry(entryId: 'video-1', publishedAt: DateTime.utc(2026, 5, 2)),
        ]);
        await dao.upsertEntries([_entry(entryId: 'video-1')]);

        // Then the stored publication time is the first one, not the estimate.
        expect(
          (await dao.getEntries(sourceId: 'bilibili')).single.publishedAt,
          DateTime.utc(2026, 5, 1),
        );
      },
    );

    test(
      'backfills a missing publication time once and never overwrites it',
      () async {
        // Given an entry stored without a platform date.
        await dao.upsertEntries([_entry(entryId: 'video-1')]);

        // When a later fetch provides the date, then re-estimates it.
        await dao.upsertEntries([
          _entry(entryId: 'video-1', publishedAt: DateTime.utc(2026, 5, 1)),
        ]);
        final backfilled = (await dao.getEntries(sourceId: 'bilibili')).single;
        expect(backfilled.publishedAt, DateTime.utc(2026, 5, 1));

        await dao.upsertEntries([
          _entry(entryId: 'video-1', publishedAt: DateTime.utc(2026, 5, 2)),
        ]);
        final stored = (await dao.getEntries(sourceId: 'bilibili')).single;
        expect(stored.publishedAt, DateTime.utc(2026, 5, 1));
      },
    );

    test('keeps equal entry ids from different sources apart', () async {
      await dao.upsertEntries([
        _entry(entryId: 'video-1'),
        _entry(entryId: 'video-1', sourceId: 'youtube'),
      ]);

      final entries = await dao.getEntries();
      expect(entries, hasLength(2));
      expect(entries.map((entry) => entry.sourceId).toSet(), {
        'bilibili',
        'youtube',
      });
    });

    test('marks one entry unread again without touching the others', () async {
      // Given two read entries in the same channel.
      await dao.upsertEntries([
        _entry(entryId: 'video-1', isRead: true),
        _entry(entryId: 'video-2', isRead: true),
      ]);

      // When one of them is marked unread.
      await dao.markAsUnread('bilibili', 'creator-1', 'video-1');

      // Then only that entry flips back.
      final entries = await dao.getEntries(sourceId: 'bilibili');
      expect(
        {for (final entry in entries) entry.entryId: entry.isRead},
        {'video-1': false, 'video-2': true},
      );
    });

    test('marks every source read in one call', () async {
      // Given unread entries from two sources and two channels.
      await dao.upsertEntries([
        _entry(entryId: 'video-1'),
        _entry(entryId: 'video-2', channelId: 'creator-2'),
        _entry(entryId: 'video-1', sourceId: 'youtube'),
      ]);

      // When the whole feed is marked read.
      await dao.markAllEntriesRead();

      // Then every row is read and the global unread count is zero.
      final entries = await dao.getEntries();
      expect(entries, hasLength(3));
      expect(entries.every((entry) => entry.isRead), isTrue);
      expect(await dao.getUnreadCountForAllSources(), 0);
    });

    test('keeps the same entry id unread in another source', () async {
      // Given two sources exposing the same original entry id.
      await dao.upsertEntries([
        _entry(entryId: 'video-1'),
        _entry(entryId: 'video-1', sourceId: 'youtube'),
      ]);

      // When only the bilibili copy is marked read.
      await dao.markAsRead('bilibili', 'creator-1', 'video-1');

      // Then the youtube copy stays unread: identity includes the source.
      final entries = {
        for (final entry in await dao.getEntries())
          entry.sourceId: entry.isRead,
      };
      expect(entries, {'bilibili': true, 'youtube': false});
    });

    test(
      'keeps unread entries unread when a refresh re-upserts them',
      () async {
        // Given an unread entry.
        await dao.upsertEntries([
          _entry(entryId: 'video-1', title: 'Original'),
        ]);

        // When a remote refresh rewrites its metadata.
        await dao.upsertEntries([_entry(entryId: 'video-1', title: 'Updated')]);

        // Then the metadata changed but the read state did not.
        final entry = (await dao.getEntries(sourceId: 'bilibili')).single;
        expect(entry.title, 'Updated');
        expect(entry.isRead, isFalse);
      },
    );

    test('keeps read state after reopening the database', () async {
      // Given a file-backed database with one read and one unread entry.
      final directory = await Directory.systemTemp.createTemp(
        'feed-read-state',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File.fromUri(directory.uri.resolve('app.sqlite'));

      final first = AppDatabase(NativeDatabase(file));
      await first.subscriptionsDao.saveSubscription(
        LocalSubscriptionCompanion.insert(
          sourceId: 'bilibili',
          originalId: 'creator-1',
          name: 'creator-1',
        ),
      );
      await first.feedDao.upsertEntries([
        _entry(entryId: 'video-1', isRead: true),
        _entry(entryId: 'video-2'),
      ]);
      await first.close();

      // When the app reopens the same database.
      final reopened = AppDatabase(NativeDatabase(file));
      addTearDown(reopened.close);
      final entries = await reopened.feedDao.getEntries(sourceId: 'bilibili');

      // Then the read state survived the restart.
      expect(
        {for (final entry in entries) entry.entryId: entry.isRead},
        {'video-1': true, 'video-2': false},
      );
    });

    test('rejects blank identities and unsupported entry types', () async {
      await expectLater(
        dao.upsertEntries([_entry(entryId: 'blank-channel', channelId: '   ')]),
        throwsArgumentError,
      );
      await expectLater(
        dao.upsertEntries([_entry(entryId: 'bad-type', entryType: 'comment')]),
        throwsArgumentError,
      );
      expect(await dao.getEntries(sourceId: 'bilibili'), isEmpty);
    });
    test('pages the timeline in one order and reports more rows', () async {
      // Given 5 dated entries and 2 without a publish time.
      await dao.upsertEntries([
        for (var day = 0; day < 5; day++)
          _entry(
            entryId: 'dated-$day',
            publishedAt: DateTime(2026, 5, 1 + day),
          ),
        _entry(entryId: 'undated-a'),
        _entry(entryId: 'undated-b'),
      ]);

      // When reading growing windows of the same timeline.
      final first = await dao.getEntriesPage(limit: 3);
      final second = await dao.getEntriesPage(limit: 6);
      final all = await dao.getEntriesPage(limit: 20);

      // Then each page is a prefix of the next, and the flag tracks the table.
      expect(first.entries, hasLength(3));
      expect(first.hasMore, isTrue);
      expect(second.entries, hasLength(6));
      expect(second.hasMore, isTrue);
      expect(all.entries, hasLength(7));
      expect(all.hasMore, isFalse);
      expect(
        second.entries.take(3).map((entry) => entry.entryId),
        first.entries.map((entry) => entry.entryId),
      );
      expect(
        all.entries.map((entry) => entry.entryId),
        (await dao.getEntries()).map((entry) => entry.entryId),
      );
      // 没有发布时间的条目排在倒序末尾，且彼此按自增 id 倒序。
      expect(all.entries.map((entry) => entry.entryId).toList().sublist(5), [
        'undated-b',
        'undated-a',
      ]);
    });

    test(
      'walks the timeline with a cursor that survives null publish times',
      () async {
        // Given 5 dated entries and 2 without a publish time.
        await dao.upsertEntries([
          for (var day = 0; day < 5; day++)
            _entry(
              entryId: 'dated-$day',
              publishedAt: DateTime(2026, 5, 1 + day),
            ),
          _entry(entryId: 'undated-a'),
          _entry(entryId: 'undated-b'),
        ]);
        final all = await dao.getEntries();
        expect(all, hasLength(7));

        // When walking the timeline two rows at a time with the cursor.
        final walked = <String>[];
        var cursor = FeedCursor(null, 0);
        var pages = 0;
        while (true) {
          final page = await dao.getEntriesPage(
            after: pages == 0 ? null : cursor,
            limit: 2,
          );
          pages++;
          walked.addAll(page.entries.map((entry) => entry.entryId));
          final next = page.nextCursor;
          if (!page.hasMore || next == null) break;
          cursor = next;
        }

        // Then every row appears exactly once, in the same order as one query,
        // and the undated rows sit at the end without being skipped.
        expect(pages, 4);
        expect(walked, all.map((entry) => entry.entryId).toList());
        expect(walked.toSet(), hasLength(7));
        expect(walked.sublist(5), ['undated-b', 'undated-a']);
      },
    );

    test('keeps cursor pages stable when a newer entry arrives', () async {
      // Given two pages of history.
      await dao.upsertEntries([
        for (var day = 0; day < 4; day++)
          _entry(entryId: 'old-$day', publishedAt: DateTime(2026, 5, 1 + day)),
      ]);
      final first = await dao.getEntriesPage(limit: 2);

      // When a newer entry is written between the two reads.
      await dao.upsertEntries([
        _entry(entryId: 'fresh', publishedAt: DateTime(2026, 5, 9)),
      ]);
      final second = await dao.getEntriesPage(
        after: first.nextCursor,
        limit: 2,
      );

      // Then the second page continues below the first one: 新条目插在已读区
      // 之前，既不会重复出现，也不会把下一页挤掉。
      expect(first.entries.map((entry) => entry.entryId), ['old-3', 'old-2']);
      expect(second.entries.map((entry) => entry.entryId), ['old-1', 'old-0']);
    });

    test('applies the channel filter before the page limit', () async {
      await dao.upsertEntries([
        for (var index = 0; index < 10; index++)
          _entry(
            entryId: 'c1-$index',
            publishedAt: DateTime(2026, 5, 1).add(Duration(minutes: index)),
          ),
        _entry(
          entryId: 'c2-only',
          channelId: 'creator-2',
          publishedAt: DateTime(2026, 4, 1),
        ),
      ]);

      final page = await dao.getEntriesPage(channelId: 'creator-2', limit: 5);

      expect(page.entries.map((entry) => entry.entryId), ['c2-only']);
      expect(page.hasMore, isFalse);
    });

    test('applies the source filter before the page limit', () async {
      // Given 20 entries from one source and 1 from another.
      await dao.upsertEntries([
        for (var index = 0; index < 20; index++)
          _entry(
            entryId: 'bili-$index',
            publishedAt: DateTime(2026, 5, 1).add(Duration(minutes: index)),
          ),
        _entry(
          entryId: 'tube-only',
          sourceId: 'youtube',
          publishedAt: DateTime(2026, 4, 1),
        ),
      ]);

      // When reading a page scoped to the quiet source.
      final page = await dao.getEntriesPage(sourceId: 'youtube', limit: 5);

      // Then the limit applies to the filtered set, not to the whole table.
      expect(page.entries.map((entry) => entry.entryId), ['tube-only']);
      expect(page.hasMore, isFalse);
    });

    test('applies the unread filter before the page limit', () async {
      await dao.upsertEntries([
        for (var index = 0; index < 10; index++)
          _entry(
            entryId: 'read-$index',
            publishedAt: DateTime(2026, 5, 1).add(Duration(minutes: index)),
            isRead: true,
          ),
        _entry(entryId: 'unread', publishedAt: DateTime(2026, 4, 1)),
      ]);

      final page = await dao.getEntriesPage(unreadOnly: true, limit: 5);

      expect(page.entries.map((entry) => entry.entryId), ['unread']);
      expect(page.hasMore, isFalse);
    });

    test('counts entries and unread entries across the whole table', () async {
      await dao.upsertEntries([
        _entry(entryId: 'bili-unread', publishedAt: DateTime(2026, 5, 2)),
        _entry(
          entryId: 'bili-read',
          publishedAt: DateTime(2026, 5, 1),
          isRead: true,
        ),
        _entry(
          entryId: 'tube-unread',
          sourceId: 'youtube',
          channelId: 'tube-1',
          publishedAt: DateTime(2026, 5, 3),
        ),
      ]);

      expect(await dao.getEntryCount(), 3);
      expect(await dao.getEntryCount(sourceId: 'youtube'), 1);
      expect(await dao.getEntryCount(sourceId: 'bilibili'), 2);
      expect(await dao.getUnreadCountForAllSources(), 2);
      expect(await dao.getUnreadCountsByChannel(), {
        'bilibili/creator-1': 1,
        'youtube/tube-1': 1,
      });
    });

    test('reads only requested ids', () async {
      await dao.upsertEntries([
        _entry(entryId: 'known', publishedAt: DateTime(2026, 5, 1)),
        _entry(entryId: 'other', publishedAt: DateTime(2026, 5, 2)),
        _entry(
          entryId: 'known',
          sourceId: 'youtube',
          publishedAt: DateTime(2026, 5, 3),
        ),
      ]);

      final stored = await dao.getEntriesByIds(
        sourceId: 'bilibili',
        channelId: 'creator-1',
        entryIds: ['known', 'missing'],
      );
      expect(stored.keys, ['known']);
      expect(stored['known']?.sourceId, 'bilibili');
    });

    test('hides an unsubscribed channel but keeps its history', () async {
      await dao.upsertEntries([
        _entry(entryId: 'kept', channelId: 'creator-1'),
        _entry(entryId: 'orphan', channelId: 'creator-2'),
      ]);

      await db.subscriptionsDao.removeSubscription('bilibili', 'creator-2');

      expect(
        (await dao.getEntries(sourceId: 'bilibili'))
            .map((entry) => entry.entryId),
        ['kept'],
      );
      expect(await dao.getEntryCount(sourceId: 'bilibili'), 1);
      expect(await dao.getUnreadCountForSource('bilibili'), 1);
      expect(await dao.getUnreadCountForAllSources(), 1);
      expect(await dao.getUnreadCountsByChannel(), {'bilibili/creator-1': 1});
      expect(await dao.getUnreadCount('bilibili', 'creator-2'), 0);
      expect(
        (await dao.getEntriesPage(limit: 10)).entries
            .map((entry) => entry.entryId),
        ['kept'],
      );
      // 历史本身没有被删除：重新订阅后旧条目会回到时间线。
      expect(
        (await dao.getEntriesByIds(
          sourceId: 'bilibili',
          channelId: 'creator-2',
          entryIds: ['orphan'],
        )).keys,
        ['orphan'],
      );

      await db.subscriptionsDao.saveSubscription(
        LocalSubscriptionCompanion.insert(
          sourceId: 'bilibili',
          originalId: 'creator-2',
          name: 'creator-2',
        ),
      );
      expect(
        (await dao.getEntries(sourceId: 'bilibili'))
            .map((entry) => entry.entryId)
            .toSet(),
        {'kept', 'orphan'},
      );
    });

    test(
      'writes entries only while the subscription generation is current',
      () async {
        final generation =
            (await db.subscriptionsDao.getSubscriptions()).first.internalId;

        expect(
          await dao.upsertEntriesForSubscription(
            subscriptionInternalId: generation,
            entries: [_entry(entryId: 'current')],
          ),
          isTrue,
        );

        await db.subscriptionsDao.removeSubscription('bilibili', 'creator-1');
        expect(
          await dao.upsertEntriesForSubscription(
            subscriptionInternalId: generation,
            entries: [_entry(entryId: 'stale')],
          ),
          isFalse,
        );

        await db.subscriptionsDao.saveSubscription(
          LocalSubscriptionCompanion.insert(
            sourceId: 'bilibili',
            originalId: 'creator-1',
            name: 'creator-1',
          ),
        );
        // 重新订阅产生新的 internalId：旧世代的响应仍然写不进来。
        expect(
          await dao.upsertEntriesForSubscription(
            subscriptionInternalId: generation,
            entries: [_entry(entryId: 'old-generation')],
          ),
          isFalse,
        );

        expect(
          (await dao.getEntriesByIds(
            sourceId: 'bilibili',
            channelId: 'creator-1',
            entryIds: ['current', 'stale', 'old-generation'],
          )).keys,
          ['current'],
        );
      },
    );

    test('a stale generation rollback leaves other rows alone', () async {
      final generation =
          (await db.subscriptionsDao.getSubscriptions()).first.internalId;
      await dao.upsertEntries([_entry(entryId: 'written')]);

      await db.subscriptionsDao.removeSubscription('bilibili', 'creator-1');
      await db.subscriptionsDao.saveSubscription(
        LocalSubscriptionCompanion.insert(
          sourceId: 'bilibili',
          originalId: 'creator-1',
          name: 'creator-1',
        ),
      );

      await dao.deleteEntriesForSubscription(
        subscriptionInternalId: generation,
        sourceId: 'bilibili',
        channelId: 'creator-1',
        entryIds: ['written'],
      );

      expect(
        (await dao.getEntriesByIds(
          sourceId: 'bilibili',
          channelId: 'creator-1',
          entryIds: ['written'],
        )).keys,
        ['written'],
      );
    });
  });
}

FeedEntryCompanion _entry({
  String sourceId = 'bilibili',
  String channelId = 'creator-1',
  required String entryId,
  String entryType = FeedEntry.typeVideo,
  String? title,
  String? summary,
  String? thumbnailUrl,
  DateTime? publishedAt,
  bool? isRead,
}) => FeedEntryCompanion.insert(
  sourceId: sourceId,
  channelId: channelId,
  entryId: entryId,
  entryType: entryType,
  title: title ?? entryId,
  url: 'https://example.test/$entryId',
  summary: Value(summary),
  thumbnailUrl: Value(thumbnailUrl),
  publishedAt: Value(publishedAt),
  isRead: isRead == null ? const Value.absent() : Value(isRead),
);
