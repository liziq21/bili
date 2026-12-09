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
/// 需要把多次写入串行化、因而无法在 await 期间持有 context 的调用方（例如
/// 连续切换来源）应同步取好 [repository] 与 [messenger]，再在写队列里调用本
/// 函数。写入失败时通过 [messenger] 提示用户，并返回 false。
Future<bool> persistMediaSourceSelection({
  required UserDataRepository? repository,
  required ScaffoldMessengerState? messenger,
  required String failureMessage,
  required String sourceId,
}) async {
  if (repository == null) return true;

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
}
