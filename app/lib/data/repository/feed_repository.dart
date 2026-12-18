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

/// 订阅 Feed 的增量加载。
///
/// 逐订阅频道拉第一页投稿与专栏文章，遇到已落库的条目即停止翻页，只把新
/// 条目追加落库。两种能力都是可选的：来源只提供其中一种时照常加载，两种都
/// 没有时加载为空。单种能力失败只影响该频道的该种条目，另一种仍会落库。
///
/// 单频道请求数受 [loadIncremental] 的 `maxPagesPerChannel` 约束：两种能力
/// 都存在时按各自至少一页、总数不超过预算分配。一次加载中途失败时，已为
/// 该能力写入的条目会回滚，避免半页数据被下次加载误当成同步边界。
class FeedRepository({
  required final FeedDao _feedDao,
  required final SubscriptionsDao _subscriptionsDao,
  final UserVideosRemoteDataSource? videoDataSource,
  final UserArticlesRemoteDataSource? articleDataSource,
  final int pageSize = 30,

  /// 日常增量的单频道翻页上限：正常情况下第一页就会撞上本地边界，这个值
  /// 只兜住长时间没打开应用时积压的多页更新。
  final int maxPagesPerChannel = 3,

  /// 首次补齐（该频道本地一条都没有）的单频道翻页上限。
  ///
  /// 新订阅的频道要从头攒出一屏内容，用日常增量的小预算会只落十几条；
  /// 但这个值也不能无上限：首次订阅十个频道就等于几十个请求。
  final int backfillPagesPerChannel = 5,
}) {
  final UserVideosRemoteDataSource? _videoDataSource = videoDataSource;
  final UserArticlesRemoteDataSource? _articleDataSource = articleDataSource;
  final _log = Logger('FeedRepository');

  /// 逐频道增量加载 [sourceId] 下的订阅投稿与专栏文章。
  ///
  /// [maxPagesPerChannel] 限制单频道最多翻几页，避免首次订阅大量历史条目时
  /// 在启动路径上打出长串请求。
  Future<FeedLoadResult> loadIncremental({
    required String sourceId,
    int? maxPagesPerChannel,
  }) async {
    final videos = _videoDataSource;
    final articles = _articleDataSource;
    if (videos == null && articles == null) return const FeedLoadResult();

    final subscriptions = await _subscriptionsDao.getSubscriptions();
    var newEntryCount = 0;
    var attemptedChannelCount = 0;
    var succeededChannelCount = 0;
    final failedChannelIds = <String>{};
    for (final subscription in subscriptions) {
      if (subscription.sourceId != sourceId) continue;
      attemptedChannelCount++;
      try {
        final result = await _loadChannel(
          sourceId: sourceId,
          subscription: subscription,
          videos: videos,
          articles: articles,
          maxPagesPerChannel: maxPagesPerChannel ?? this.maxPagesPerChannel,
          // 显式传入的预算同时压住首次补齐：调用方说了最多几页就是几页。
          backfillPages: maxPagesPerChannel ?? backfillPagesPerChannel,
        );
        newEntryCount += result.added;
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

    return FeedLoadResult(
      newEntryCount: newEntryCount,
      unreadCount: await _feedDao.getUnreadCountForSource(sourceId),
      totalUnreadCount: await _feedDao.getUnreadCountForAllSources(),
      attemptedChannelCount: attemptedChannelCount,
      succeededChannelCount: succeededChannelCount,
      failedChannelIds: List.unmodifiable(failedChannelIds),
    );
  }

  /// 加载单个频道，返回新增条目数、是否有能力失败、是否有能力成功。
  Future<({int added, bool failed, bool succeeded})> _loadChannel({
    required String sourceId,
    required LocalSubscriptionEntity subscription,
    required UserVideosRemoteDataSource? videos,
    required UserArticlesRemoteDataSource? articles,
    required int maxPagesPerChannel,
    required int backfillPages,
  }) async {
    final channelId = subscription.originalId;
    // 存在性判断只看一行：读整频道历史来决定翻页预算，会让每次刷新都随
    // 频道历史线性变贵（#1157）。
    final hasStoredEntries = await _feedDao.hasEntriesForChannel(
      sourceId: sourceId,
      channelId: channelId,
    );
    // 本地一条都没有说明这是首次补齐：给更大的翻页预算，让新订阅的频道
    // 一次就能填满一屏，而不是靠用户反复刷新慢慢攒。
    final pageBudget = !hasStoredEntries
        ? (backfillPages > maxPagesPerChannel
              ? backfillPages
              : maxPagesPerChannel)
        : maxPagesPerChannel;
    var added = 0;
    var failed = false;
    var succeeded = false;

    // One shared request budget per channel; when both capabilities exist each
    // keeps at least one page. Videos take the odd page because they are the
    // primary feed content.
    final capabilityCount =
        (videos == null ? 0 : 1) + (articles == null ? 0 : 1);
    final totalPageBudget = pageBudget < capabilityCount
        ? capabilityCount
        : pageBudget;
    var videoPageBudget = 0;
    var articlePageBudget = 0;
    if (videos != null && articles != null) {
      videoPageBudget = totalPageBudget - totalPageBudget ~/ 2;
      articlePageBudget = totalPageBudget ~/ 2;
    } else if (videos != null) {
      videoPageBudget = totalPageBudget;
    } else if (articles != null) {
      articlePageBudget = totalPageBudget;
    }

    Future<void> load<T>({
      required String capability,
      required Future<Result<Page<T>, Exception>> Function(int page) fetch,
      required String Function(T item) idOf,
      required FeedEntryCompanion Function(T item) companionOf,
      required int maxPages,
    }) async {
      try {
        added += await _loadPaged<T>(
          sourceId: sourceId,
          channelId: channelId,
          fetch: fetch,
          idOf: idOf,
          companionOf: companionOf,
          maxPages: maxPages,
        );
        succeeded = true;
      } on Object catch (error, stackTrace) {
        failed = true;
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
        companionOf: (video) =>
            _videoCompanion(sourceId, channelId, subscription.name, video),
        maxPages: videoPageBudget,
      );
    }
    if (articles case final articles? when articlePageBudget > 0) {
      await load<ArticleModel>(
        capability: 'articles',
        fetch: (page) => articles.fetchUserArticles(
          channelId: channelId,
          page: page,
          pageSize: pageSize,
        ),
        idOf: (article) => article.id,
        companionOf: (article) =>
            _articleCompanion(sourceId, channelId, subscription.name, article),
        maxPages: articlePageBudget,
      );
    }

    return (added: added, failed: failed, succeeded: succeeded);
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
  /// 失败时回滚本次已写入的条目：半截数据一旦留下，下次加载会把整页都
  /// 已知误判成「已追平」，失败的后续页就再也不会被重试。
  Future<int> _loadPaged<T>({
    required String sourceId,
    required String channelId,
    required Future<Result<Page<T>, Exception>> Function(int page) fetch,
    required String Function(T item) idOf,
    required FeedEntryCompanion Function(T item) companionOf,
    required int maxPages,
  }) async {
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
          await _feedDao.upsertEntries([
            ...changed,
            for (final item in fresh) companionOf(item),
          ]);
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
      await _feedDao.deleteEntries(
        sourceId: sourceId,
        channelId: channelId,
        entryIds: insertedIds,
      );
      rethrow;
    }
    return insertedIds.length;
  }

  /// 远端元数据是否与库内不同，需要重写这一行。
  ///
  /// 与 [FeedDao.upsertEntries] 的 `ON CONFLICT DO UPDATE` 列保持同步：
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

  /// 摘要只保留平台给出的非空文本；空白摘要按「没有摘要」处理，避免卡片上
  /// 出现一条只剩空白的行。
  String? _summaryOrNull(String? summary) => switch (summary?.trim()) {
    final value? when value.isNotEmpty => value,
    _ => null,
  };

  FeedEntryCompanion _videoCompanion(
    String sourceId,
    String channelId,
    String channelName,
    VideoModel video,
  ) => FeedEntryCompanion.insert(
    sourceId: sourceId,
    channelId: channelId,
    entryId: video.id,
    entryType: FeedEntry.typeVideo,
    title: video.title,
    summary: Value(_summaryOrNull(video.desc)),
    url: video.url,
    thumbnailUrl: Value(video.thumbnailUrl),
    creatorProfileId: Value(video.creatorProfileId ?? channelId),
    creatorProfileName: Value(video.creatorProfileName ?? channelName),
    publishedAt: Value(video.uploadDate),
  );

  FeedEntryCompanion _articleCompanion(
    String sourceId,
    String channelId,
    String channelName,
    ArticleModel article,
  ) => FeedEntryCompanion.insert(
    sourceId: sourceId,
    channelId: channelId,
    entryId: article.id,
    entryType: FeedEntry.typeArticle,
    title: article.title,
    summary: Value(_summaryOrNull(article.summary)),
    url: article.url,
    thumbnailUrl: Value(article.thumbnailUrl),
    creatorProfileId: Value(article.creatorProfileId ?? channelId),
    creatorProfileName: Value(article.creatorProfileName ?? channelName),
    publishedAt: Value(article.publishedAt),
  );
}
