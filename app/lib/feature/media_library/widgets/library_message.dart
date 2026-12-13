import 'package:material_ui/material_ui.dart';

import '../../../main.dart';

class const LibraryMessage({
  super.key,
  required final IconData icon,
  required final String message,
  final ({String label, VoidCallback onPressed})? action,
  final bool loading = false,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final content = Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: $styles.insets.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: $styles.colors.onSurfaceVariant),
            SizedBox(height: $styles.insets.sm),
            Text(
              message,
              style: $styles.text.body.copyWith(
                color: $styles.colors.onSurfaceVariant,
              ),
            ),
            if (loading) ...[
              SizedBox(height: $styles.insets.xs),
              const CircularProgressIndicator(),
            ],
            if (action case final action?) ...[
              SizedBox(height: $styles.insets.xs),
              TextButton(
                onPressed: action.onPressed,
                child: Text(action.label),
              ),
            ],
          ],
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // 播放列表卡片里的条目区高度无界：按内容高度排列，不套滚动容器。
        if (!constraints.hasBoundedHeight) return content;
        // 页面内的状态区高度有界：矮横屏或大字号下图标 + 文案 + 按钮放不下时
        // 让它滚动，而不是让 Column 溢出。父级（Expanded 里的 IndexedStack）
        // 本身不滚动，因此不会形成嵌套滚动冲突。
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: content,
          ),
        );
      },
    );
  }
}
