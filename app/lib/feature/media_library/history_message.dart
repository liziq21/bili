import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../main.dart';

/// 空态 / 错误态的统一版式
///
/// 留在 media_library feature 内：跨 feature 的空态/错误态抽取由 #972 决定，
/// 这里只负责把版式从页面文件里拆出来。
class const HistoryMessage({
  super.key,
  required final IconData icon,
  required final String message,
  final String? actionLabel,
  final VoidCallback? onAction,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: $styles.insets.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: theme.colorScheme.onSurfaceVariant),
            SizedBox(height: $styles.insets.sm),
            Text(
              message,
              style: $styles.text.body.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (onAction != null) ...[
              SizedBox(height: $styles.insets.xs),
              TextButton(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  onAction?.call();
                },
                child: Text(actionLabel ?? ''),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
