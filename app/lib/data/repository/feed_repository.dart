import 'package:data/data.dart';
import 'package:drift/drift.dart';
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:model/model.dart';

import '../../database/app_database.dart';
import '../../database/dao/feed_dao.dart';
import '../../database/dao/subscriptions_dao.dart';
import '../../database/table/local_library.dart';

/// 一次订阅 Feed 加载的汇总。
@immutable
final class const FeedLoadResult({
  /// 本次新落库的条目数（已存在的条目不算）。
  final int newEntryCount = 0,

  /// 加载结束后该数据源下未读条目总数。
  final int unreadCount = 0,

  /// 加载结束后全部来源的未读条目总数。
  ///
  /// 通知基线只有一个，必须用全来源总数写入；混入单来源计数会在交替刷新时
  /// 把基线拉低，再次进入统一 Feed 时重复提醒旧投稿。
  final int totalUnreadCount = 0,

  /// 本次尝试加载的频道数。
  final int attemptedChannelCount = 0,

  /// 至少有一种能力成功返回的频道数。
  ///
  /// 与 [attemptedChannelCount] 一起区分「来源没有订阅」和「所有请求都失败」：
  /// 前者无需失败态，后者不应显示成「暂无更新」。
  final int succeededChannelCount = 0,

  /// 拉取失败的频道 id；非空表示这次加载不完整，下次可重试。
  final List<String> failedChannelIds = const [],
}) {
  bool get isComplete => failedChannelIds.isEmpty;
}

/// 订阅 Feed 的加载。
///
/// 逐订阅频道拉第一页投稿与专栏文章，遇到已落库的条目即停止翻页，只把新
/// 条目追加落库。两种能力都是可选的：来源只提供其中一种时照常加载，两种都
/// 没有时加载为空。单种能力失败只影响该频道的该种条目，另一种仍会落库。
///
/// 首次同步与日常增量按订阅行区分（ADR-0005）：`initialSyncCompletedAt`
/// 为空表示当前世代还没跑过首轮，只请求每个已启用能力的最新一页；全部能力
/// 成功返回（成功空页也算）后才写入完成时间，之后才使用
/// [maxPagesPerChannel] 的日常预算。是否首次同步不再由「本地有没有条目」
/// 推断，退订遗留的历史或空的成功页都不会给错答案。
///
/// 新条目的初始已读状态由来源声明的时间精度与订阅时刻决定：只有 exact 且
/// 严格晚于 `subscribedAt` 的条目未读，历史、相对时间和未知时间一律已读。
/// 写入前会在同一个事务里校验订阅世代，请求期间退订或重新订阅的响应不会
/// 落库。
class FeedRepository({
  required final FeedDao _feedDao,
  required final SubscriptionsDao _subscriptionsDao,
  final UserVideosRemoteDataSource? videoDataSource,
  final UserArticlesRemoteDataSource? articleDataSource,
  final int pageSize = 30,

  /// 日常增量的单频道翻页上限：正常情况下第一页就会撞上本地边界，这个值
  /// 只兜住长时间没打开应用时积压的多页更新。首次同步不使用这个预算。
  final int maxPagesPerChannel = 3,
}) {
  final UserVideosRemoteDataSource? _videoDataSource = videoDataSource;
  final UserArticlesRemoteDataSource? _articleDataSource = articleDataSource;
  final _log = Logger('FeedRepository');

  /// 逐频道加载 [sourceId] 下的订阅投稿与专栏文章。
  ///
  /// [maxPagesPerChannel] 只覆盖完成首次同步之后的日常预算；首轮同步始终
  /// 每个已启用能力最多一页，避免新订阅打开完整历史回填。
  Future<FeedLoadResult> loadIncremental({
    required String sourceId,
    int? maxPagesPerChannel,
  }) async {
    final videos = _videoDataSource;
    final articles = _articleDataSource;
    if (videos == null && articles == null) return const FeedLoadResult();

    final subscriptions = await _subscriptionsDao.getSubscriptions();
    final stopwatch = Stopwatch()..start();
    var newEntryCount = 0;
    var attemptedChannelCount = 0;
    var initialSyncChannelCount = 0;
    var succeededChannelCount = 0;
    var capabilityRequestCount = 0;
    var succeededCapabilityCount = 0;
    var failedCapabilityCount = 0;
    final failureKinds = <String>{};
    final failedChannelIds = <String>{};
    for (final subscription in subscriptions) {
      if (subscription.sourceId != sourceId) continue;
      attemptedChannelCount++;
      if (subscription.initialSyncCompletedAt == null) {
        initialSyncChannelCount++;
      }
      try {
        final result = await _loadChannel(
          sourceId: sourceId,
          subscription: subscription,
          videos: videos,
          articles: articles,
          incrementalBudget: maxPagesPerChannel ?? this.maxPagesPerChannel,
        );
        // 请求期间退订或重新订阅：响应没有写入，也不是一次失败。
        if (result.cancelled) {
          attemptedChannelCount--;
          if (subscription.initialSyncCompletedAt == null) {
            initialSyncChannelCount--;
          }
          continue;
        }
        newEntryCount += result.added;
        capabilityRequestCount += result.capabilityRequests;
        succeededCapabilityCount += result.succeededCapabilities;
        failedCapabilityCount += result.failedCapabilities;
        failureKinds.addAll(result.failureKinds);
        if (result.succeeded) succeededChannelCount++;
        if (result.failed) failedChannelIds.add(subscription.originalId);
      } on Object catch (error, stackTrace) {
        // 渠道级读写失败（例如本地库异常）只标记该频道，不拖停后续订阅。
        _log.warning(
          'Failed to load feed channel ${subscription.originalId}',
          error,
          stackTrace,
        );
        failedChannelIds.add(subscription.originalId);
      }
    }

    _log.info(
      'Loaded subscription feed: source=$sourceId '
      'channels=$attemptedChannelCount '
      'initial=${initialSyncChannelCount > 0} '
      'initialChannels=$initialSyncChannelCount '
      'capabilityRequests=$capabilityRequestCount '
      'capabilitiesSucceeded=$succeededCapabilityCount '
      'capabilitiesFailed=$failedCapabilityCount '
      'failureKinds=${failureKinds.isEmpty ? 'none' : failureKinds.join('|')} '
      'channelsSucceeded=$succeededChannelCount '
      'channelsFailed=${failedChannelIds.length} '
      'new=$newEntryCount elapsedMs=${stopwatch.elapsedMilliseconds}',
    );

    return FeedLoadResult(
      newEntryCount: newEntryCount,
      unreadCount: await _feedDao.getUnreadCountForSource(sourceId),
      totalUnreadCount: await _feedDao.getUnreadCountForAllSources(),
      attemptedChannelCount: attemptedChannelCount,
      succeededChannelCount: succeededChannelCount,
      failedChannelIds: List.unmodifiable(failedChannelIds),
    );
  }

  /// 加载单个频道，返回新增条目数、能力请求与成功/失败计数、失败类别，以及
  /// 是否因订阅世代失效而放弃（ADR-0005 D10）。
  Future<
    ({
      int added,
      bool failed,
      bool succeeded,
      bool cancelled,
      int capabilityRequests,
      int succeededCapabilities,
      int failedCapabilities,
      Set<String> failureKinds,
    })
  >
  _loadChannel({
    required String sourceId,
    required LocalSubscriptionEntity subscription,
    required UserVideosRemoteDataSource? videos,
    required UserArticlesRemoteDataSource? articles,
    required int incrementalBudget,
  }) async {
    final channelId = subscription.originalId;
    final internalId = subscription.internalId;
    final isInitialSync = subscription.initialSyncCompletedAt == null;
    final enabledCapabilityCount =
        (videos == null ? 0 : 1) + (articles == null ? 0 : 1);
    final (videoPageBudget, articlePageBudget) = _pageBudgets(
      isInitialSync: isInitialSync,
      enabledCapabilityCount: enabledCapabilityCount,
      incrementalBudget: incrementalBudget,
    );
    var added = 0;
    var failed = false;
    var cancelled = false;
    var capabilityRequestCount = 0;
    var succeededCapabilityCount = 0;
    var failedCapabilityCount = 0;
    final failureKinds = <String>{};

    Future<void> load<T>({
      required String capability,
      required Future<Result<Page<T>, Exception>> Function(int page) fetch,
      required String Function(T item) idOf,
      required FeedEntryCompanion Function(T item) companionOf,
      required int maxPages,
    }) async {
      try {
        final page = await _loadPaged<T>(
          subscription: subscription,
          fetch: (page) {
            capabilityRequestCount++;
            return fetch(page);
          },
          idOf: idOf,
          companionOf: companionOf,
          maxPages: maxPages,
        );
        if (page.cancelled) {
          cancelled = true;
          return;
        }
        added += page.added;
        succeededCapabilityCount++;
      } on Object catch (error, stackTrace) {
        failed = true;
        failedCapabilityCount++;
        failureKinds.add(_failureKindOf(error));
        _log.warning(
          'Failed to load $capability for channel $channelId',
          error,
          stackTrace,
        );
      }
    }

    if (videos case final videos? when videoPageBudget > 0) {
      await load<VideoModel>(
        capability: 'videos',
        fetch: (page) => videos.fetchUserVideos(
          channelId: channelId,
          page: page,
          pageSize: pageSize,
        ),
        idOf: (video) => video.id,
        companionOf: (video) => _videoCompanion(sourceId, subscription, video),
        maxPages: videoPageBudget,
      );
    }
    if (articles case final articles?
        when !cancelled && articlePageBudget > 0) {
      await load<ArticleModel>(
        capability: 'articles',
        fetch: (page) => articles.fetchUserArticles(
          channelId: channelId,
          page: page,
          pageSize: pageSize,
        ),
        idOf: (article) => article.id,
        companionOf: (article) =>
            _articleCompanion(sourceId, subscription, article),
        maxPages: articlePageBudget,
      );
    }

    if (cancelled) {
      return (
        added: added,
        failed: false,
        succeeded: false,
        cancelled: true,
        capabilityRequests: capabilityRequestCount,
        succeededCapabilities: 0,
        failedCapabilities: 0,
        failureKinds: failureKinds,
      );
    }

    // 首轮同步只有当前启用且实际注入的能力全部成功才完成；任何失败都保持
    // 未完成，下次仍按一页预算重试，已成功的条目靠稳定身份去重。
    if (!failed &&
        isInitialSync &&
        succeededCapabilityCount == enabledCapabilityCount) {
      await _subscriptionsDao.markInitialSyncCompleted(internalId);
    }
    return (
      added: added,
      failed: failed,
      succeeded: succeededCapabilityCount > 0,
      cancelled: false,
      capabilityRequests: capabilityRequestCount,
      succeededCapabilities: succeededCapabilityCount,
      failedCapabilities: failedCapabilityCount,
      failureKinds: failureKinds,
    );
  }

  /// 每频道、每能力的翻页预算。
  ///
  /// 首轮同步每个已启用能力最多一页；日常增量保持「每能力至少一页、总数不超过
  /// 共享预算」的分配，视频拿奇数页，因为它是订阅 Feed 的主要内容。
  (int, int) _pageBudgets({
    required bool isInitialSync,
    required int enabledCapabilityCount,
    required int incrementalBudget,
  }) {
    if (enabledCapabilityCount == 0) return (0, 0);
    if (isInitialSync) return (1, 1);
    final totalBudget = incrementalBudget < enabledCapabilityCount
        ? enabledCapabilityCount
        : incrementalBudget;
    if (enabledCapabilityCount == 1) return (totalBudget, totalBudget);
    return (totalBudget - totalBudget ~/ 2, totalBudget ~/ 2);
  }

  /// 新条目是否已读：只有可信且严格晚于订阅时刻的发布时间才算新动态。
  ///
  /// 时间恰好等于订阅时刻按历史处理（ADR-0005 D1）；相对时间、未知时间与
  /// 缺失时间一律已读，避免把估算当成订阅后的发布。
  bool _isInitiallyRead(
    LocalSubscriptionEntity subscription,
    DateTime? publishedAt,
    PublishedAtPrecision? precision,
  ) {
    if (publishedAt == null || precision != PublishedAtPrecision.exact) {
      return true;
    }
    return !publishedAt.toUtc().isAfter(subscription.subscribedAt.toUtc());
  }

  /// 翻页直到追上本地已有的边界或达到 [maxPages]。
  ///
  /// 每页只读这一页涉及的已知行：判定「哪些是新条目」「哪些已知条目的元数据
  /// 变了」只需要本页的 id 与元数据，把整频道历史读进内存会让刷新成本随历史
  /// 无界增长（#1157）。
  ///
  /// 只写新条目与元数据确实变化的已知条目：远端没有新内容时，第一页整页
  /// 都已在库里且未变化，本轮不产生任何写入，依赖该表的查询流也不会重跑。
  ///
  /// 写入前校验订阅世代：请求期间退订或重新订阅时返回 `cancelled`，响应
  /// 不落库。失败时回滚本次已写入的条目：半截数据一旦留下，下次加载会把
  /// 整页都已知误判成「已追平」，失败的后续页就再也不会被重试。
  Future<({int added, bool cancelled})> _loadPaged<T>({
    required LocalSubscriptionEntity subscription,
    required Future<Result<Page<T>, Exception>> Function(int page) fetch,
    required String Function(T item) idOf,
    required FeedEntryCompanion Function(T item) companionOf,
    required int maxPages,
  }) async {
    final sourceId = subscription.sourceId;
    final channelId = subscription.originalId;
    final insertedIds = <String>[];
    // 本轮已经写入的 id：同一轮里跨页去重，避免重复写入同一个条目。
    final seenIds = <String>{};
    try {
      for (var page = 1; page <= maxPages; page++) {
        final result = await fetch(page);
        final (items, totalPages) = switch (result) {
          Success(:final success) => (success.data, success.totalPages),
          Error(:final error) => throw error,
        };
        if (items.isEmpty) break;

        final stored = await _feedDao.getEntriesByIds(
          sourceId: sourceId,
          channelId: channelId,
          entryIds: items.map(idOf),
        );
        final fresh = [
          for (final item in items)
            if (!stored.containsKey(idOf(item)) &&
                !seenIds.contains(idOf(item)))
              item,
        ];
        // 已知条目只在元数据真的变了（例如平台改了标题/封面，或 v10 之前
        // 落库的行还缺摘要、缺发布时间）时重写；内容没变就不写库，避免空
        // 刷新逐行 upsert 并触发整表重读。重写不算新增、不参与分页边界与
        // 失败回滚，已读状态与首次入库时间保持不变。
        final changed = [
          for (final item in items)
            if (stored[idOf(item)] case final existing?
                when _metadataChanged(existing, companionOf(item)))
              companionOf(item),
        ];
        if (fresh.isNotEmpty || changed.isNotEmpty) {
          final written = await _feedDao.upsertEntriesForSubscription(
            subscriptionInternalId: subscription.internalId,
            entries: [...changed, for (final item in fresh) companionOf(item)],
          );
          if (!written) {
            return (added: insertedIds.length, cancelled: true);
          }
        }
        // 整页都已在库里：说明已经追上上次加载的边界。上面的元数据刷新保留，
        // 然后停止翻页。
        if (fresh.isEmpty) break;
        final freshIds = [for (final item in fresh) idOf(item)];
        insertedIds.addAll(freshIds);
        seenIds.addAll(freshIds);

        // 本页与库内已有条目相交，说明边界已到，后面的页只会更旧。
        if (fresh.length < items.length) break;
        if (page >= totalPages) break;
      }
    } on Object {
      await _feedDao.deleteEntriesForSubscription(
        subscriptionInternalId: subscription.internalId,
        sourceId: sourceId,
        channelId: channelId,
        entryIds: insertedIds,
      );
      rethrow;
    }
    return (added: insertedIds.length, cancelled: false);
  }

  /// 远端元数据是否与库内不同，需要重写这一行。
  ///
  /// 与 [FeedDao.upsertEntriesForSubscription] 的 `ON CONFLICT DO UPDATE` 列保持同步：
  /// [publishedAt] 只在库里还没有值时补一次，因此两边都有时间时不计为变化
  /// ——相对时间来源每次抓取都会重新估算，否则会永远重写。
  bool _metadataChanged(FeedEntryEntity stored, FeedEntryCompanion incoming) {
    bool differs<T>(Value<T> value, T current) =>
        value.present && value.value != current;
    return differs(incoming.entryType, stored.entryType) ||
        differs(incoming.title, stored.title) ||
        differs(incoming.summary, stored.summary) ||
        differs(incoming.url, stored.url) ||
        differs(incoming.thumbnailUrl, stored.thumbnailUrl) ||
        differs(incoming.creatorProfileId, stored.creatorProfileId) ||
        differs(incoming.creatorProfileName, stored.creatorProfileName) ||
        (stored.publishedAt == null &&
            incoming.publishedAt.present &&
            incoming.publishedAt.value != null);
  }

  /// 失败类别：优先用 packages/data 的中立分类，其余只写异常类型名。异常
  /// 消息可能带 URL 或用户内容，不进日志（ADR-0005 D10）。
  String _failureKindOf(Object error) => switch (error) {
    RateLimitedFailure() => 'rate_limited',
    PaginationChainBrokenFailure() => 'pagination_broken',
    _ => error.runtimeType.toString(),
  };

  /// 摘要只保留平台给出的非空文本；空白摘要按「没有摘要」处理，避免卡片上
  /// 出现一条只剩空白的行。
  String? _summaryOrNull(String? summary) => switch (summary?.trim()) {
    final value? when value.isNotEmpty => value,
    _ => null,
  };

  FeedEntryCompanion _videoCompanion(
    String sourceId,
    LocalSubscriptionEntity subscription,
    VideoModel video,
  ) => FeedEntryCompanion.insert(
    sourceId: sourceId,
    channelId: subscription.originalId,
    entryId: video.id,
    entryType: FeedEntry.typeVideo,
    title: video.title,
    summary: Value(_summaryOrNull(video.desc)),
    url: video.url,
    thumbnailUrl: Value(video.thumbnailUrl),
    creatorProfileId: Value(video.creatorProfileId ?? subscription.originalId),
    creatorProfileName: Value(video.creatorProfileName ?? subscription.name),
    publishedAt: Value(video.uploadDate),
    isRead: Value(
      _isInitiallyRead(
        subscription,
        video.uploadDate,
        video.publishedAtPrecision,
      ),
    ),
  );

  FeedEntryCompanion _articleCompanion(
    String sourceId,
    LocalSubscriptionEntity subscription,
    ArticleModel article,
  ) => FeedEntryCompanion.insert(
    sourceId: sourceId,
    channelId: subscription.originalId,
    entryId: article.id,
    entryType: FeedEntry.typeArticle,
    title: article.title,
    summary: Value(_summaryOrNull(article.summary)),
    url: article.url,
    thumbnailUrl: Value(article.thumbnailUrl),
    creatorProfileId: Value(
      article.creatorProfileId ?? subscription.originalId,
    ),
    creatorProfileName: Value(article.creatorProfileName ?? subscription.name),
    publishedAt: Value(article.publishedAt),
    isRead: Value(
      _isInitiallyRead(
        subscription,
        article.publishedAt,
        article.publishedAtPrecision,
      ),
    ),
  );
}
