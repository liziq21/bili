import 'package:material_ui/material_ui.dart';

import '../main.dart';

/// 展示「来源偏好写入失败」的 SnackBar。
///
/// 是否提示以及提示文案由调用方决定；本 helper 只负责渲染，不读取仓库、不做
/// 持久化。调用方应在发起写入前取好 [messenger] 与 [failureMessage]，避免
/// `await` 之后页面已退出树时再取。
void showMediaSourceSaveFailure(
  ScaffoldMessengerState messenger,
  String failureMessage,
) {
  messenger.showSnackBar(
    SnackBar(content: Text(failureMessage), duration: $styles.snackBarDuration),
  );
}
