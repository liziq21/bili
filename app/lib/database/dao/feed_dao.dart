import 'package:drift/drift.dart';

import '../app_database.dart';
import '../table/local_library.dart';

part 'feed_dao.g.dart';

@DriftAccessor(tables: [FeedEntry])
class FeedDao(super.db)
    extends DatabaseAccessor<AppDatabase>
    with _$FeedDaoMixin {
  Future<void> upsertEntries(List<FeedEntryCompanion> entries) async {
    if (entries.isEmpty) return;
    for (final entry in entries) {
      _validateEntry(entry);
    }

    await transaction(() async {
      final rowsWithoutDate = await _rowsWithoutPublishedAt(entries);
      for (final entry in entries) {
        final normalized = entry.copyWith(internalId: const Value.absent());
        final identity = (
          normalized.sourceId.value,
          normalized.channelId.value,
          normalized.entryId.value,
        );
        await into(feedEntry).insert(
          normalized,
          onConflict: DoUpdate(
            // publishedAt 只在库里还没有值时补一次：相对时间来源（如 YouTube）
            // 每次抓取都会重新估算，覆盖会让没有新投稿的频道在时间线上前后
            // 跳动；后一次抓取缺日期时也不该把已存的时间抹掉。
            (_) => FeedEntryCompanion(
              entryType: normalized.entryType,
              title: normalized.title,
              summary: normalized.summary,
              url: normalized.url,
              thumbnailUrl: normalized.thumbnailUrl,
              creatorProfileId: normalized.creatorProfileId,
              creatorProfileName: normalized.creatorProfileName,
              publishedAt: rowsWithoutDate.contains(identity)
                  ? normalized.publishedAt
                  : const Value.absent(),
            ),
            target: [
              feedEntry.sourceId,
              feedEntry.channelId,
              feedEntry.entryId,
            ],
          ),
        );
      }
    });
  }

  /// 已入库且 [FeedEntry.publishedAt] 为 null 的条目身份。
  ///
  /// 刷新只给这些行补发布时间，已经存过时间的行保持首次入库时的值。
  Future<Set<(String, String, String)>> _rowsWithoutPublishedAt(
    List<FeedEntryCompanion> entries,
  ) async {
    final identities = {
      for (final entry in entries)
        (entry.sourceId.value, entry.channelId.value, entry.entryId.value),
    };
    final rows =
        await (selectOnly(feedEntry)
              ..addColumns([
                feedEntry.sourceId,
                feedEntry.channelId,
                feedEntry.entryId,
              ])
              ..where(
                feedEntry.publishedAt.isNull() &
                    feedEntry.sourceId.isIn({
                      for (final identity in identities) identity.$1,
                    }) &
                    feedEntry.channelId.isIn({
                      for (final identity in identities) identity.$2,
                    }) &
                    feedEntry.entryId.isIn({
                      for (final identity in identities) identity.$3,
                    }),
              ))
            .get();
    return {
      for (final row in rows)
        (
          row.read(feedEntry.sourceId)!,
          row.read(feedEntry.channelId)!,
          row.read(feedEntry.entryId)!,
        ),
    }.intersection(identities);
  }

  Future<List<FeedEntryEntity>> getEntries({
    String? sourceId,
    String? channelId,
    bool? unreadOnly,
    int? limit,
    int? offset,
  }) {
    var query = select(feedEntry);
    if (sourceId != null) {
      query = query..where((e) => e.sourceId.equals(sourceId));
    }
    if (channelId != null) {
      query = query..where((e) => e.channelId.equals(channelId));
    }
    if (unreadOnly == true) {
      query = query..where((e) => e.isRead.equals(false));
    }
    query = query
      ..orderBy([
        (e) => OrderingTerm.desc(e.publishedAt),
        (e) => OrderingTerm.desc(e.internalId),
      ]);
    if (limit != null) query = query..limit(limit, offset: offset);
    return query.get();
  }

  Stream<List<FeedEntryEntity>> watchEntries({
    String? sourceId,
    String? channelId,
    bool? unreadOnly,
    int? limit,
  }) {
    var query = select(feedEntry);
    if (sourceId != null) {
      query = query..where((e) => e.sourceId.equals(sourceId));
    }
    if (channelId != null) {
      query = query..where((e) => e.channelId.equals(channelId));
    }
    if (unreadOnly == true) {
      query = query..where((e) => e.isRead.equals(false));
    }
    query = query
      ..orderBy([
        (e) => OrderingTerm.desc(e.publishedAt),
        (e) => OrderingTerm.desc(e.internalId),
      ]);
    if (limit != null) query = query..limit(limit);
    return query.watch();
  }

  /// 订阅单条条目：详情页按「来源 + 频道 + 条目」三段标识读取。
  ///
  /// 只用 `entryId` 不够：不同来源、不同频道都可能有相同的原始 id，单条件
  /// 查询会读到别人的内容。
  Stream<FeedEntryEntity?> watchEntry(
    String sourceId,
    String channelId,
    String entryId,
  ) =>
      (select(feedEntry)..where(
            (e) =>
                e.sourceId.equals(sourceId) &
                e.channelId.equals(channelId) &
                e.entryId.equals(entryId),
          ))
          .watchSingleOrNull();

  Future<void> markAsRead(
    String sourceId,
    String channelId,
    String entryId,
  ) async {
    await (update(feedEntry)..where(
          (e) =>
              e.sourceId.equals(sourceId) &
              e.channelId.equals(channelId) &
              e.entryId.equals(entryId),
        ))
        .write(const FeedEntryCompanion(isRead: Value(true)));
  }

  /// 指定频道已落库的条目，按条目 id 索引。
  ///
  /// 供增量加载判定「哪些是新条目」与「哪些已知条目的元数据确实变了」：
  /// 一次取回整频道，避免逐条查询，也避免把未变化的已知条目重新写库。
  Future<Map<String, FeedEntryEntity>> getEntriesForChannel({
    required String sourceId,
    required String channelId,
  }) async {
    final rows =
        await (select(feedEntry)..where(
              (e) =>
                  e.sourceId.equals(sourceId) & e.channelId.equals(channelId),
            ))
            .get();
    return {for (final row in rows) row.entryId: row};
  }

  /// 指定频道已落库的条目 id 集合。
  ///
  /// 供只需要存在性判断的调用方使用；增量加载用 [getEntriesForChannel]
  /// 同时取回元数据以跳过未变化的写入。
  Future<Set<String>> getEntryIds({
    required String sourceId,
    required String channelId,
  }) async {
    final query = selectOnly(feedEntry)
      ..addColumns([feedEntry.entryId])
      ..where(
        feedEntry.sourceId.equals(sourceId) &
            feedEntry.channelId.equals(channelId),
      );
    final rows = await query.get();
    return {for (final row in rows) row.read(feedEntry.entryId)!};
  }

  /// 整个数据源下未读条目总数（跨频道）。
  ///
  /// 更新通知按「整个订阅 Feed 新增了多少」判断，不按单频道。
  Future<int> getUnreadCountForSource(String sourceId) async {
    final count = feedEntry.internalId.count();
    final query = selectOnly(feedEntry)
      ..addColumns([count])
      ..where(
        feedEntry.sourceId.equals(sourceId) & feedEntry.isRead.equals(false),
      );
    return (await query.getSingle()).read(count) ?? 0;
  }

  /// 全来源未读条目总数。
  ///
  /// 统一 Feed 的更新通知按「所有来源一共新增多少」判断，不按单来源。
  Future<int> getUnreadCountForAllSources() async {
    final count = feedEntry.internalId.count();
    final query = selectOnly(feedEntry)
      ..addColumns([count])
      ..where(feedEntry.isRead.equals(false));
    return (await query.getSingle()).read(count) ?? 0;
  }

  /// 全来源未读总数的订阅流。
  ///
  /// Feed 页面只读取最近窗口内的条目（见 `FeedCubit.entryWindow`），未读数不能
  /// 从窗口内求和：窗口被截断时会少算。这里交给数据库聚合，读数与历史总量无关。
  Stream<int> watchUnreadCount() {
    final count = feedEntry.internalId.count();
    final query = selectOnly(feedEntry)
      ..addColumns([count])
      ..where(feedEntry.isRead.equals(false));
    return query.map((row) => row.read(count) ?? 0).watchSingle();
  }

  Future<void> markAsUnread(
    String sourceId,
    String channelId,
    String entryId,
  ) async {
    await (update(feedEntry)..where(
          (e) =>
              e.sourceId.equals(sourceId) &
              e.channelId.equals(channelId) &
              e.entryId.equals(entryId),
        ))
        .write(const FeedEntryCompanion(isRead: Value(false)));
  }

  Future<void> markAllRead(String sourceId, String channelId) async {
    await (update(feedEntry)..where(
          (e) => e.sourceId.equals(sourceId) & e.channelId.equals(channelId),
        ))
        .write(const FeedEntryCompanion(isRead: Value(true)));
  }

  /// 全来源全部标记已读。
  ///
  /// 统一 Feed 的批量操作覆盖所有来源；频道级的 [markAllRead] 仍留给分组
  /// 头部，二者都只写 `is_read`。
  Future<void> markAllEntriesRead() async {
    await (update(feedEntry)..where((e) => e.isRead.equals(false))).write(
      const FeedEntryCompanion(isRead: Value(true)),
    );
  }

  Future<int> getUnreadCount(String sourceId, String channelId) async {
    return (select(feedEntry)..where(
          (e) =>
              e.sourceId.equals(sourceId) &
              e.channelId.equals(channelId) &
              e.isRead.equals(false),
        ))
        .get()
        .then((rows) => rows.length);
  }

  /// 删除指定频道下给定 id 的条目。
  ///
  /// 仅供增量加载在失败时回滚本次新写入的条目：这些 id 可能来自尚未完成
  /// 的整页遍历，留下就会成为下次加载的假边界。
  Future<void> deleteEntries({
    required String sourceId,
    required String channelId,
    required Iterable<String> entryIds,
  }) async {
    final ids = entryIds.toSet();
    if (ids.isEmpty) return;
    await (delete(feedEntry)..where(
          (e) =>
              e.sourceId.equals(sourceId) &
              e.channelId.equals(channelId) &
              e.entryId.isIn(ids),
        ))
        .go();
  }

  Future<void> deleteOldEntries(
    String sourceId,
    String channelId, {
    int keepDays = 30,
  }) async {
    if (keepDays < 0) {
      throw ArgumentError.value(keepDays, 'keepDays', 'must not be negative');
    }
    final cutoff = DateTime.now().subtract(Duration(days: keepDays));
    await (delete(feedEntry)..where(
          (e) =>
              e.sourceId.equals(sourceId) &
              e.channelId.equals(channelId) &
              e.publishedAt.isSmallerThanValue(cutoff),
        ))
        .go();
  }

  void _validateEntry(FeedEntryCompanion entry) {
    _requireNonBlank(_requiredValue(entry.sourceId, 'sourceId'), 'sourceId');
    _requireNonBlank(_requiredValue(entry.channelId, 'channelId'), 'channelId');
    _requireNonBlank(_requiredValue(entry.entryId, 'entryId'), 'entryId');
    final entryType = _requiredValue(entry.entryType, 'entryType');
    if (!const {
      FeedEntry.typeVideo,
      FeedEntry.typeArticle,
      FeedEntry.typePost,
    }.contains(entryType)) {
      throw ArgumentError.value(
        entryType,
        'entryType',
        'must be video, article, or post',
      );
    }
  }

  String _requiredValue(Value<String> value, String name) {
    if (!value.present) throw ArgumentError('Missing required $name');
    return value.value;
  }

  void _requireNonBlank(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'must not be blank');
    }
  }
}
