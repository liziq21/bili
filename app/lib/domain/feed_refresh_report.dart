import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';

/// 单个来源在一次前台刷新里的结果。
///
/// 只有 [failed] 与 [partiallyFailed] 需要用户处理；其余状态都是「不需要
/// 动作」的正常结果，但要分开记录：把「没有新条目」显示成失败会让人以为来源
/// 坏了，把「没有订阅」当成成功又会让全部来源都没订时看起来像刷新成功。
enum FeedSourceRefreshStatus() {
  /// 拉到了新条目。
  updated,

  /// 请求成功，但没有比本地更新的内容。
  noUpdate,

  /// 该来源下的频道全部失败，或来源创建失败。
  failed,

  /// 该来源至少一个频道拿到了内容，但至少一个频道或能力失败。
  ///
  /// 与 [failed] 分开记录：来源整体没坏，已落库的内容有效，只需重试没成功的
  /// 那部分；把它当成成功又会把「有内容没拉到」藏起来。
  partiallyFailed,

  /// 该来源没有任何订阅频道，本次没有发出请求。
  noSubscriptions,

  /// 该来源不提供频道投稿能力，统一 Feed 不会从它取内容。
  unsupported,

  /// 该来源或它的订阅功能被用户配置关闭，本次没有发出请求。
  disabled,
}

/// 一个来源的刷新结果。
@immutable
final class const FeedSourceRefreshOutcome({
  required final String sourceId,
  required final FeedSourceRefreshStatus status,
  final int newEntryCount = 0,
}) extends Equatable {
  /// 该来源本次没有任何内容刷新成功。
  bool get isFailure => status == FeedSourceRefreshStatus.failed;

  /// 需要用户重试：整体失败，或部分频道/能力失败。
  bool get needsRetry =>
      status == FeedSourceRefreshStatus.failed ||
      status == FeedSourceRefreshStatus.partiallyFailed;

  /// 至少有一个频道或能力拿到了内容，[partiallyFailed] 也算。
  bool get succeeded => didRequest && !isFailure;

  /// 本次是否真的向来源发过请求（成功或失败）。
  ///
  /// 「没有订阅」「不支持」和被用户关闭的来源都没发请求，不参与
  /// 「上次成功更新」的判定。
  bool get didRequest =>
      status == FeedSourceRefreshStatus.updated ||
      status == FeedSourceRefreshStatus.noUpdate ||
      status == FeedSourceRefreshStatus.failed ||
      status == FeedSourceRefreshStatus.partiallyFailed;

  FeedSourceRefreshOutcome copyWith({
    FeedSourceRefreshStatus? status,
    int? newEntryCount,
  }) => FeedSourceRefreshOutcome(
    sourceId: sourceId,
    status: status ?? this.status,
    newEntryCount: newEntryCount ?? this.newEntryCount,
  );

  @override
  List<Object?> get props => [sourceId, status, newEntryCount];
}

/// 一次跨来源前台刷新的完整结果。
@immutable
final class const FeedRefreshReport({
  final List<FeedSourceRefreshOutcome> outcomes = const [],
  final int unreadCount = 0,

  /// 本次刷新完成的时刻；单来源重试不改写它。
  final DateTime? completedAt,
}) extends Equatable {
  int get newEntryCount =>
      outcomes.fold(0, (sum, outcome) => sum + outcome.newEntryCount);

  List<FeedSourceRefreshOutcome> get failures => [
    for (final outcome in outcomes)
      if (outcome.needsRetry) outcome,
  ];

  bool get hasFailures => outcomes.any((outcome) => outcome.needsRetry);

  /// 真正发出过请求、并且至少一个频道拿到内容的来源数。
  ///
  /// 部分失败也算成功：那次请求确实落库了一部分内容，「上次更新」应该推进。
  int get refreshedSourceCount =>
      outcomes.where((outcome) => outcome.succeeded).length;

  /// 有来源需要重试，且没有任何来源拿到内容。
  ///
  /// 界面据此决定空时间线显示失败态而不是「暂无更新」；已有缓存时仍保留内容，
  /// 由逐来源结果给出失败来源和重试入口。
  bool get isTotalFailure => hasFailures && refreshedSourceCount == 0;

  /// 用单来源重试的结果替换对应条目。
  ///
  /// 重试成功不会把整份报告变新：其余来源的结果仍然来自上一次全量刷新，
  /// 时间戳也不变，避免把「刚重试了一个来源」说成「全部来源刚更新」。
  FeedRefreshReport replace(FeedSourceRefreshOutcome outcome) =>
      FeedRefreshReport(
        outcomes: List.unmodifiable([
          for (final existing in outcomes)
            if (existing.sourceId == outcome.sourceId) outcome else existing,
        ]),
        unreadCount: unreadCount,
        completedAt: completedAt,
      );

  @override
  List<Object?> get props => [outcomes, unreadCount, completedAt];
}

/// 统一 Feed 的前台刷新入口。
///
/// 全量刷新与单来源重试走同一条实现：界面只依赖这个契约，不直接持有
/// 加载器或来源实例。
abstract interface class FeedRefresher() {
  /// 逐个已注册来源拉一次增量，返回每个来源的结果。
  ///
  /// 全部来源失败时同样返回报告而不抛异常：调用方需要这份报告保留已缓存
  /// 内容并给出失败来源与重试入口，空时间线的失败态按
  /// [FeedRefreshReport.isTotalFailure] 判断。
  Future<FeedRefreshReport> refreshAll();

  /// 只重试一个来源，用于部分失败后的恢复入口。
  Future<FeedSourceRefreshOutcome> refreshSource(String sourceId);

  /// 上一次有来源成功刷新的时刻；从未成功过时为 null。
  Future<DateTime?> lastSuccessAt();
}
