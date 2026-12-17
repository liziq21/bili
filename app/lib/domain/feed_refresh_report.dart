import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';

/// 单个来源在一次前台刷新里的结果。
///
/// 只有 [failed] 需要用户处理；其余三种都是「不需要动作」的正常结果，但要
/// 分开记录：把「没有新条目」显示成失败会让人以为来源坏了，把「没有订阅」
/// 当成成功又会让全部来源都没订时看起来像刷新成功。
enum FeedSourceRefreshStatus() {
  /// 拉到了新条目。
  updated,

  /// 请求成功，但没有比本地更新的内容。
  noUpdate,

  /// 该来源下的频道全部失败，或来源创建失败。
  failed,

  /// 该来源没有任何订阅频道，本次没有发出请求。
  noSubscriptions,

  /// 该来源不提供频道投稿能力，统一 Feed 不会从它取内容。
  unsupported,
}

/// 一个来源的刷新结果。
@immutable
final class const FeedSourceRefreshOutcome({
  required final String sourceId,
  required final FeedSourceRefreshStatus status,
  final int newEntryCount = 0,
}) extends Equatable {
  bool get isFailure => status == FeedSourceRefreshStatus.failed;

  /// 本次是否真的向来源发过请求（成功或失败）。
  ///
  /// 「没有订阅」和「不支持」都没发请求，不参与「上次成功更新」的判定。
  bool get didRequest =>
      status == FeedSourceRefreshStatus.updated ||
      status == FeedSourceRefreshStatus.noUpdate ||
      status == FeedSourceRefreshStatus.failed;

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
      if (outcome.isFailure) outcome,
  ];

  bool get hasFailures => outcomes.any((outcome) => outcome.isFailure);

  /// 真正发出过请求、并且没有失败的来源数。
  int get refreshedSourceCount => outcomes
      .where((outcome) => outcome.didRequest && !outcome.isFailure)
      .length;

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
  Future<FeedRefreshReport> refreshAll();

  /// 只重试一个来源，用于部分失败后的恢复入口。
  Future<FeedSourceRefreshOutcome> refreshSource(String sourceId);

  /// 上一次有来源成功刷新的时刻；从未成功过时为 null。
  Future<DateTime?> lastSuccessAt();
}
