import 'package:drift/drift.dart';
import 'package:meta/meta.dart';

import '../app_database.dart';
import '../table/local_library.dart';

part 'feed_dao.g.dart';

/// 时间线排序键上的游标：上一页最后一行的 `(publishedAt, internalId)`。
///
/// 排序是 `published_at DESC, internal_id DESC`，而 `internal_id` 唯一，所以这个
/// 二元组唯一确定一个位置：翻页期间即使有新条目写入，也不会重复或漏行。
/// `publishedAt` 可以为空（平台没给发布时间）；空值在 SQLite 的 `DESC` 里排在
/// 最后，游标条件按同一顺序表达「它之后的那些行」。
@immutable
final class const FeedCursor(final DateTime? publishedAt, final int internalId);

/// 时间线的一页：[entries] 最多 `limit` 行，[hasMore] 表示后面还有。
@immutable
final class const FeedEntryPage(
  final List<FeedEntryEntity> entries,
  final bool hasMore,
) {
  /// 下一页的游标；空页没有游标。
  FeedCursor? get nextCursor {
    if (entries.isEmpty) return null;
    final last = entries.last;
    return FeedCursor(last.publishedAt, last.internalId);
  }
}

@DriftAccessor(tables: [FeedEntry, LocalSubscription])
class FeedDao(super.db)
    extends DatabaseAccessor<AppDatabase>
    with _$FeedDaoMixin {
  Future<void> upsertEntries(List<FeedEntryCompanion> entries) async {
    if (entries.isEmpty) return;
    for (final entry in entries) {
      _validateEntry(entry);
    }

    await transaction(() => _upsertEntries(entries));
  }

  /// Upserts [entries] only while [subscriptionInternalId] is still the
  /// subscription generation that produced them.
  ///
  /// A load captures the generation when its request starts; if the user
  /// unsubscribed (or resubscribed) meanwhile, the response must not reach the
  /// database. The check and the writes share one transaction so a concurrent
  /// unsubscribe cannot slip in between them. Returns false when the generation
  /// is gone and nothing was written.
  Future<bool> upsertEntriesForSubscription({
    required int subscriptionInternalId,
    required List<FeedEntryCompanion> entries,
  }) async {
    if (entries.isEmpty) return true;
    for (final entry in entries) {
      _validateEntry(entry);
    }

    final first = entries.first;
    return transaction(() async {
      if (!await _isCurrentGeneration(
        internalId: subscriptionInternalId,
        sourceId: first.sourceId.value,
        channelId: first.channelId.value,
      )) {
        return false;
      }
      await _upsertEntries(entries);
      return true;
    });
  }

  /// Deletes entries inserted by a failed load page, but only while
  /// [subscriptionInternalId] is still the generating subscription.
  ///
  /// The rollback must not erase rows written by another generation or another
  /// concurrent load once the subscription has been removed and recreated.
  Future<void> deleteEntriesForSubscription({
    required int subscriptionInternalId,
    required String sourceId,
    required String channelId,
    required Iterable<String> entryIds,
  }) async {
    final ids = entryIds.toSet();
    if (ids.isEmpty) return;
    await transaction(() async {
      if (!await _isCurrentGeneration(
        internalId: subscriptionInternalId,
        sourceId: sourceId,
        channelId: channelId,
      )) {
        return;
      }
      await _deleteEntries(sourceId, channelId, ids);
    });
  }

  Future<void> _upsertEntries(List<FeedEntryCompanion> entries) async {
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
          target: [feedEntry.sourceId, feedEntry.channelId, feedEntry.entryId],
        ),
      );
    }
  }

  /// Whether [internalId] is still the subscription row for this channel.
  ///
  /// Unsubscribing deletes the row and resubscribing inserts a new one with a
  /// new id, so an id mismatch means the request belongs to a dead generation.
  Future<bool> _isCurrentGeneration({
    required int internalId,
    required String sourceId,
    required String channelId,
  }) async {
    final row =
        await (selectOnly(localSubscription)
              ..addColumns([localSubscription.internalId])
              ..where(
                localSubscription.internalId.equals(internalId) &
                    localSubscription.sourceId.equals(sourceId) &
                    localSubscription.originalId.equals(channelId),
              )
              ..limit(1))
            .getSingleOrNull();
    return row != null;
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

  /// 时间线与来源菜单相关的表变更通知：`feed_entry` 与 `local_subscription`。
  ///
  /// 不用无参的 `tableUpdates()`：同一个数据库还存着播放进度等表，那些无关
  /// 写入（例如每 10 秒一次的历史记录）不该让 Feed 重读分页与统计。
  Stream<Set<TableUpdate>> watchTimelineChanges() => tableUpdates(
    TableUpdateQuery.onAllTables([feedEntry, localSubscription]),
  );

  Future<List<FeedEntryEntity>> getEntries({
    String? sourceId,
    String? channelId,
    bool? unreadOnly,
    int? limit,
    int? offset,
  }) {
    final query = _orderedQuery(
      sourceId: sourceId,
      channelId: channelId,
      unreadOnly: unreadOnly,
    );
    if (limit != null) query.limit(limit, offset: offset);
    return query.get();
  }

  Stream<List<FeedEntryEntity>> watchEntries({
    String? sourceId,
    String? channelId,
    bool? unreadOnly,
    int? limit,
    FeedCursor? after,
  }) {
    final query = _orderedQuery(
      sourceId: sourceId,
      channelId: channelId,
      unreadOnly: unreadOnly,
      after: after,
    );
    if (limit != null) query.limit(limit);
    return query.watch();
  }

  /// 读取一页时间线。
  ///
  /// 来源、频道、未读三个筛选与游标都下推到 SQL，先于分页生效；调用方拿到的
  /// 永远是最多 [limit] 行，与表里存了多少历史无关（#1157）。多取一行用来判断
  /// 是否还有下一页，返回前丢掉。
  Future<FeedEntryPage> getEntriesPage({
    String? sourceId,
    String? channelId,
    bool? unreadOnly,
    FeedCursor? after,
    required int limit,
  }) async {
    final rows = await _pageQuery(
      sourceId: sourceId,
      channelId: channelId,
      unreadOnly: unreadOnly,
      after: after,
      limit: limit,
    ).get();
    return rows.length <= limit
        ? FeedEntryPage(rows, false)
        : FeedEntryPage(rows.sublist(0, limit), true);
  }

  /// 时间线的规范顺序：发布时间倒序，同一时间按自增 id 倒序。
  ///
  /// 顺序只在这里定义：分页、游标与聚合都复用它，避免不同查询之间排序不一致
  /// 造成的跨页重复或漏行。默认时间线只包含当前仍订阅的频道：退订保留历史
  /// 行，但历史不再出现在 Feed 里（ADR-0005 D6）。过滤在 SQL 里于分页之前
  /// 生效，不能靠调用方分组时隐藏。
  SimpleSelectStatement<$FeedEntryTable, FeedEntryEntity> _orderedQuery({
    String? sourceId,
    String? channelId,
    bool? unreadOnly,
    FeedCursor? after,
  }) {
    var query = select(feedEntry)..where((e) => _hasActiveSubscription(e));
    if (sourceId != null) {
      query = query..where((e) => e.sourceId.equals(sourceId));
    }
    if (channelId != null) {
      query = query..where((e) => e.channelId.equals(channelId));
    }
    if (unreadOnly == true) {
      query = query..where((e) => e.isRead.equals(false));
    }
    if (after case final cursor?) {
      query = query..where((e) => _afterCursor(e, cursor));
    }
    return query..orderBy([
      (e) => OrderingTerm.desc(e.publishedAt),
      (e) => OrderingTerm.desc(e.internalId),
    ]);
  }

  /// 多取一行用来判断是否还有下一页；返回给调用方前把多出来的那行丢掉。
  SimpleSelectStatement<$FeedEntryTable, FeedEntryEntity> _pageQuery({
    String? sourceId,
    String? channelId,
    bool? unreadOnly,
    FeedCursor? after,
    required int limit,
  }) => _orderedQuery(
    sourceId: sourceId,
    channelId: channelId,
    unreadOnly: unreadOnly,
    after: after,
  )..limit(limit + 1);

  /// 该条目所属频道当前仍被订阅。
  ///
  /// 用 `EXISTS` 子查询而不是 join：时间线查询保持单表形态，游标、排序与
  /// `limit` 都不受连接影响。
  Expression<bool> _hasActiveSubscription($FeedEntryTable entry) => existsQuery(
    selectOnly(localSubscription)
      ..addColumns([localSubscription.internalId])
      ..where(
        localSubscription.sourceId.equalsExp(entry.sourceId) &
            localSubscription.originalId.equalsExp(entry.channelId),
      ),
  );

  /// 游标之后的行：`published_at DESC, internal_id DESC` 下的严格后继。
  ///
  /// 非空游标之后有三类：发布时间更早的行、发布时间相同但 id 更小的行，以及
  /// 所有发布时间为空的行（空值排在倒序末尾）。空游标之后只剩最后一类。
  Expression<bool> _afterCursor($FeedEntryTable e, FeedCursor cursor) {
    final publishedAt = cursor.publishedAt;
    final internalId = cursor.internalId;
    if (publishedAt == null) {
      return e.publishedAt.isNull() &
          e.internalId.isSmallerThanValue(internalId);
    }
    return e.publishedAt.isNull() |
        e.publishedAt.isSmallerThanValue(publishedAt) |
        (e.publishedAt.equals(publishedAt) &
            e.internalId.isSmallerThanValue(internalId));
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

  /// 按条目 id 取回指定频道里已落库的行，按条目 id 索引。
  ///
  /// 增量加载只关心本次翻到的这些条目是否已存在、元数据是否变了，逐页查询
  /// 即可，不需要把整频道历史读进内存。
  Future<Map<String, FeedEntryEntity>> getEntriesByIds({
    required String sourceId,
    required String channelId,
    required Iterable<String> entryIds,
  }) async {
    final ids = entryIds.toSet();
    if (ids.isEmpty) return const {};
    final rows =
        await (select(feedEntry)..where(
              (e) =>
                  e.sourceId.equals(sourceId) &
                  e.channelId.equals(channelId) &
                  e.entryId.isIn(ids),
            ))
            .get();
    return {for (final row in rows) row.entryId: row};
  }

  /// 指定频道已落库的条目 id 集合。
  ///
  /// 供只需要 id 集合的调用方使用。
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
        feedEntry.sourceId.equals(sourceId) &
            feedEntry.isRead.equals(false) &
            _hasActiveSubscription(feedEntry),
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
      ..where(
        feedEntry.isRead.equals(false) & _hasActiveSubscription(feedEntry),
      );
    return (await query.getSingle()).read(count) ?? 0;
  }

  /// 指定来源（null 表示全来源）已落库的条目数。
  ///
  /// 页面用它区分「整个 Feed 为空」与「未读筛选下没有内容」：这个判断不能
  /// 依赖当前加载了哪些条目，也不能依赖未读筛选。
  Future<int> getEntryCount({String? sourceId}) async {
    final count = feedEntry.internalId.count();
    final query = selectOnly(feedEntry)
      ..addColumns([count])
      ..where(_hasActiveSubscription(feedEntry));
    if (sourceId != null) {
      query.where(feedEntry.sourceId.equals(sourceId));
    }
    final row = await query.getSingle();
    return row.read(count) ?? 0;
  }

  /// 按 `sourceId/channelId` 聚合的未读数。
  ///
  /// 频道头部的未读角标与全局角标必须同源：只按已加载页求和会让同一个频道
  /// 在「加载更多」前后显示不同的数字。
  Future<Map<String, int>> getUnreadCountsByChannel() async {
    final count = feedEntry.internalId.count();
    final query = selectOnly(feedEntry)
      ..addColumns([feedEntry.sourceId, feedEntry.channelId, count])
      ..where(
        feedEntry.isRead.equals(false) & _hasActiveSubscription(feedEntry),
      )
      ..groupBy([feedEntry.sourceId, feedEntry.channelId]);
    final rows = await query.get();
    return {
      for (final row in rows)
        '${row.read(feedEntry.sourceId)}/${row.read(feedEntry.channelId)}':
            row.read(count) ?? 0,
    };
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
              e.isRead.equals(false) &
              _hasActiveSubscription(e),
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
    await _deleteEntries(sourceId, channelId, ids);
  }

  Future<void> _deleteEntries(
    String sourceId,
    String channelId,
    Set<String> ids,
  ) =>
      (delete(feedEntry)..where(
            (e) =>
                e.sourceId.equals(sourceId) &
                e.channelId.equals(channelId) &
                e.entryId.isIn(ids),
          ))
          .go();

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
