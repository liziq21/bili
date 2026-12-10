import 'dart:async';

import '../data/repository/user_data/user_data_repository.dart';

/// 持久化来源选择的结果。
///
/// 调用方应只把 [saved] 当作已保存；[unavailable] 与 [failed] 都表示来源没有
/// 写入，不能据此认为切换已经生效。
enum MediaSourceSelectionResult() {
  /// 仓库接受了新的来源 ID。
  saved,

  /// 没有可用的 [UserDataRepository]，因此没有写入任何内容。
  unavailable,

  /// 仓库拒绝写入或写入过程抛出异常。
  failed,
}

/// 通过 [repository] 持久化 [sourceId]，并按仓库实例串行化写入。
///
/// 同一实例上的多次来源写入按提交顺序执行，保证最后一次选择最后落盘。队列挂在
/// 实例上（[Expando]）而不是某个页面 State 上，所以换源重建子树、销毁页面后
/// 队列仍在，旧写入不会与新页面的写入并发乱序。
///
/// 本函数只做持久化，不接触 `BuildContext` 或 SnackBar；写入失败的反馈由调用方
/// 根据返回的 [MediaSourceSelectionResult] 决定。仓库抛出 [Exception] 时收敛为
/// [MediaSourceSelectionResult.failed]；[Error]（编程错误）继续向上抛，避免被
/// 静默当成可重试的写入失败。
Future<MediaSourceSelectionResult> persistMediaSourceSelection({
  required UserDataRepository? repository,
  required String sourceId,
}) {
  if (repository == null) {
    return Future<MediaSourceSelectionResult>.value(
      MediaSourceSelectionResult.unavailable,
    );
  }

  final previous = _sourceWriteQueues[repository] ?? Future<void>.value();
  final write = previous.then((_) async {
    try {
      final result = await repository.setSourceId(sourceId);
      return result.isSuccess()
          ? MediaSourceSelectionResult.saved
          : MediaSourceSelectionResult.failed;
    } on Exception {
      return MediaSourceSelectionResult.failed;
    }
  });
  // 一次写入失败不能中断后续写入，队列始终延续。
  _sourceWriteQueues[repository] = write.then<void>(
    (_) {},
    onError: (Object _) {},
  );
  return write;
}

/// 每个 [UserDataRepository] 实例一条写入队列。以实例身份为键、随实例回收，
/// 避免静态 Map 持有仓库造成泄漏。
final Expando<Future<void>> _sourceWriteQueues = Expando<Future<void>>();
