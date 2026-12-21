import 'package:material_ui/material_ui.dart';

import '../../l10n/localization_file/app_localizations.dart';

/// 兜底屏的唯一出口：由路由层注入的「回首页」动作。
///
/// 落点（`Routes.home`）与跳转方式（`go` 而不是 `pop`）由路由层决定：Feature
/// 不依赖 Router 具体实现（`app/lib/AGENTS.md`「Routing … 它可以依赖 Feature；
/// Feature 不应依赖 Router 具体实现」）。#1211 已确定「根级推入页没有可 pop 的
/// 页面时统一回 `Routes.home`」，栈内与栈底都成立。
///
/// 纯文字按钮而不是 `FilledButton.icon`：带图标的按钮行在极窄宽度下仅图标加
/// 间距就超过可用宽度，会把文字挤成一列并溢出（golden 的 140px 场景直接报
/// RenderFlex overflow）。
class const FallbackHomeButton({
  super.key,
  required final AppLocalizations l10n,
  required final VoidCallback onGoHome,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onGoHome,
      child: Text(l10n.backToHome, textAlign: TextAlign.center),
    );
  }
}
