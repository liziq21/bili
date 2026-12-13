import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';

/// 状态容器：内容不足一屏时居中，矮视口下可滚动查看。
class const LiveScrollableStatus({
  super.key,
  required final Widget child,
  final EdgeInsetsGeometry? padding,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: constraints.maxHeight.isFinite ? constraints.maxHeight : 0,
        ),
        child: Center(
          child: Padding(
            padding: padding ?? EdgeInsets.all($styles.insets.lg),
            child: child,
          ),
        ),
      ),
    ),
  );
}

/// 详情加载态：转圈 + 文案，矮视口下可滚动查看。
class const LiveLoadingView({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return LiveScrollableStatus(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: $styles.colors.accentFill),
          const Gap(8),
          Text(l10n.liveRoomLoading, style: $styles.text.body),
        ],
      ),
    );
  }
}

/// 整页错误态：详情加载失败时显示。
///
/// 原始异常不上屏（可能带签名参数），只显示本地化分类与重试。
class const LiveErrorView({super.key, required final VoidCallback onRetry})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return LiveScrollableStatus(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            AppIcons.cloudOff,
            size: 48,
            color: $styles.colors.onSurfaceVariant,
          ),
          const Gap(16),
          Text(l10n.liveRoomError, style: $styles.text.h3),
          const Gap(16),
          FilledButton(
            onPressed: () {
              HapticFeedback.lightImpact();
              onRetry();
            },
            child: Text(l10n.retry),
          ),
        ],
      ),
    );
  }
}
