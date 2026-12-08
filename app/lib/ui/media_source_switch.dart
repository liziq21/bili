import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/repository/user_data/user_data_repository.dart';
import '../l10n/localization_file/app_localizations.dart';
import '../main.dart';

/// 持久化来源选择，并在写入失败时提示用户。
///
/// 调用方不应在返回 false 后继续切换页面：持久化失败时 AppBloc 仍停留在
/// 旧来源，继续导航会让可见页面与已保存来源不一致。
Future<bool> saveMediaSourceSelection(
  BuildContext context,
  String sourceId,
) async {
  final repository = context.read<UserDataRepository?>();
  if (repository == null) return true;

  final messenger = ScaffoldMessenger.maybeOf(context);
  final message = AppLocalizations.of(context)!.operationFailedRetry;
  final result = await repository.setSourceId(sourceId);
  if (result.isSuccess()) return true;

  if (messenger != null && messenger.mounted) {
    messenger.showSnackBar(
      SnackBar(content: Text(message), duration: $styles.snackBarDuration),
    );
  }
  return false;
}
