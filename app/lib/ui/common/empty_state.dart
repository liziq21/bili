import 'package:material_ui/material_ui.dart';

import '../../main.dart';

/// 通用空态 / 消息版式：可选图标、说明文案、可选操作与加载指示。
///
/// 只负责内容排版，不负责居中或滚动：页面级状态由调用点套
/// [ScrollSafeCenter]，列表或卡片内的状态由父级决定布局。Feature 专属的
/// 交互（例如操作按钮的触感反馈、加载时机）留在调用点，避免把业务行为
/// 下沉到共享 UI。
class const EmptyState({
  super.key,
  final IconData? icon,
  final double iconSize = 48,
  final double? iconGap,
  final Color? iconColor,
  required final String message,
  final Widget? action,
  final bool loading = false,
  final EdgeInsetsGeometry? padding,
  final String? semanticLabel,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon case final icon?) ...[
          Icon(
            icon,
            size: iconSize,
            color: iconColor ?? colorScheme.onSurfaceVariant,
          ),
          SizedBox(height: iconGap ?? $styles.insets.sm),
        ],
        Text(
          message,
          textAlign: TextAlign.center,
          style: $styles.text.body.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        if (loading) ...[
          SizedBox(height: $styles.insets.xs),
          const CircularProgressIndicator(),
        ],
        if (action case final action?) ...[
          SizedBox(height: $styles.insets.xs),
          action,
        ],
      ],
    );
    final padded = switch (padding) {
      final padding? => Padding(padding: padding, child: content),
      null => content,
    };
    final label = semanticLabel;
    if (label == null) return padded;
    return Semantics(label: label, excludeSemantics: true, child: padded);
  }
}
