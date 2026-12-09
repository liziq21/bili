import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/repository/user_data/user_data_repository.dart';
import '../l10n/localization_file/app_localizations.dart';
import '../main.dart';

/// 持久化来源选择，并在写入失败时提示用户。
///
/// 调用方不应在返回 false 后继续切换页面：持久化失败时 AppBloc 仍停留在
/// 旧来源，继续导航会让可见页面与已保存来源不一致。
Future<bool> saveMediaSourceSelection(BuildContext context, String sourceId) {
  return persistMediaSourceSelection(
    repository: context.read<UserDataRepository?>(),
    messenger: ScaffoldMessenger.maybeOf(context),
    failureMessage: AppLocalizations.of(context)!.operationFailedRetry,
    sourceId: sourceId,
  );
}

/// [saveMediaSourceSelection] 的无 [BuildContext] 版本。
///
/// 写入按 [repository] 实例串行化：同一实例上的多次来源写入排队执行，保证
/// 最后一次选择最后落盘。队列挂在实例上（[Expando]）而不是某个页面 State 上，
/// 所以换源重建子树、销毁页面后队列仍在，旧写入不会与新页面的写入并发乱序。
Future<bool> persistMediaSourceSelection({
  required UserDataRepository? repository,
  required ScaffoldMessengerState? messenger,
  required String failureMessage,
  required String sourceId,
}) {
  if (repository == null) return Future<bool>.value(true);

  final previous = _sourceWriteQueues[repository] ?? Future<void>.value();
  final write = previous.then((_) async {
    final result = await repository.setSourceId(sourceId);
    if (result.isSuccess()) return true;

    if (messenger != null && messenger.mounted) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(failureMessage),
          duration: $styles.snackBarDuration,
        ),
      );
    }
    return false;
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
