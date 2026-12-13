import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../main.dart';
import '../../../ui/common/empty_state.dart';

/// 空态 / 错误态的统一版式。
///
/// 留在 media_library feature 内：操作按钮的触感反馈是 Feature 交互，
/// 共享 [EmptyState] 只负责图标、文案与操作区的排版。
class const HistoryMessage({
  super.key,
  required final IconData icon,
  required final String message,
  final String? actionLabel,
  final VoidCallback? onAction,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: $styles.insets.md),
        child: EmptyState(
          icon: icon,
          message: message,
          action: onAction == null
              ? null
              : TextButton(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    onAction?.call();
                  },
                  child: Text(actionLabel ?? ''),
                ),
        ),
      ),
    );
  }
}
