import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/localization_file/app_localizations.dart';
import '../../routing/routes.dart';

/// 兜底屏的唯一出口：回到首页分支。
///
/// 纯文字按钮而不是 `FilledButton.icon`：带图标的按钮行在极窄宽度下仅
/// 图标加间距就超过可用宽度，会把文字挤成一列并溢出（golden 的 140px 场景
/// 会直接报 RenderFlex overflow）。
///
/// 深链冷启动时兜底屏就是导航栈底，`AppBar` 不会补返回箭头，用户否则只能退出
/// 应用。#1211 已确定「没有可 pop 的页面时统一回 `Routes.home`」，这里沿用同一
/// 落点。用 `go` 而不是 `pop`：它是一个明确的目的地，栈内与栈底都要成立。
class const FallbackHomeButton({
  super.key,
  required final AppLocalizations l10n,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: () => context.go(Routes.home),
      child: Text(l10n.backToHome, textAlign: TextAlign.center),
    );
  }
}
