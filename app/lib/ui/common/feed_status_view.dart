import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import 'rate_limit_retry.dart';

/// Feed 加载失败 / 空结果 / 功能占位的统一提示视图
class const FeedStatusView({
  super.key,
  required final IconData icon,
  required final String message,
  final String? description,
  final Widget? action,
  final VoidCallback? onRetry,
  final String? failureTitle,
  final String? emptyTitle,
  final Object? error,
  final String retryScope = 'feed',
}) extends StatelessWidget {
  /// 加载失败提示
  ///
  /// [error] 用来区分限流与断网：被风控拒绝时重试立刻再发同一个请求只会再被
  /// 拒一次，所以要换成限流文案并先冷静一段时间（[RetryCooldownBuilder]）。
  factory failure({
    Key? key,
    required String title,
    required VoidCallback onRetry,
    Object? error,
    String retryScope = 'feed',
  }) => FeedStatusView(
    key: key,
    icon: AppIcons.cloudOff,
    message: title,
    failureTitle: title,
    onRetry: onRetry,
    error: error,
    retryScope: retryScope,
  );

  /// 空结果提示
  factory empty({Key? key, required String title}) => FeedStatusView(
    key: key,
    icon: AppIcons.inbox,
    message: title,
    emptyTitle: title,
  );

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final isFailure = failureTitle != null;
    final rateLimited = isFailure && isRateLimited(error);
    final resolvedMessage = isFailure
        ? (l10n?.sectionLoadFailed(failureTitle!) ?? '$failureTitle failed')
        : emptyTitle != null
        ? (l10n?.sectionEmpty(emptyTitle!) ?? '$emptyTitle is empty')
        : message;
    final desc = isFailure
        ? rateLimited
              ? (l10n?.rateLimitedRetryLater ??
                    'Too many requests, retry later')
              : (l10n?.checkNetworkRetry ?? 'Check your connection and retry')
        : description;

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: $styles.insets.sm,
        vertical: $styles.insets.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: $styles.insets.lg, color: colorScheme.outline),
          SizedBox(height: $styles.insets.xs),
          Text(
            resolvedMessage,
            textAlign: TextAlign.center,
            style: $styles.text.bodySmallBold.copyWith(
              color: colorScheme.onSurface,
            ),
          ),
          if (desc != null) ...[
            SizedBox(height: $styles.insets.xxs),
            Text(
              desc,
              textAlign: TextAlign.center,
              style: $styles.text.bodySmall.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (action != null) ...[SizedBox(height: $styles.insets.sm), action!],
          if (onRetry != null) ...[
            SizedBox(height: $styles.insets.xs),
            if (rateLimited)
              RetryCooldownBuilder(
                rateLimited: true,
                scope: retryScope,
                failure: error,
                onRetry: onRetry!,
                builder: (_, label, _, onPressed) => OutlinedButton.icon(
                  onPressed: onPressed,
                  icon: const Icon(AppIcons.refresh),
                  label: Text(label),
                ),
              )
            else
              OutlinedButton.icon(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  onRetry!();
                },
                icon: const Icon(AppIcons.refresh),
                label: Text(l10n?.retry ?? 'Retry'),
              ),
          ],
        ],
      ),
    );
  }
}

/// 列表追加页时的行内加载指示器。
class const FeedInlineLoadingIndicator({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: $styles.insets.md),
    child: Center(
      child: SizedBox.square(
        dimension: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    ),
  );
}

/// 首屏骨架的语义外壳。
///
/// 骨架是纯 [Container]，本身不产生语义节点：加载期间读屏用户听到的是一片
/// 空白，无法区分「正在加载」「没有内容」与「加载失败」。整段骨架只由第一张
/// 卡片承载一个实时区域，其余骨架不再单独播报，避免读成一串重复占位项。
///
/// [label] 为空（宿主没有挂本地化代理，例如纯布局的 golden 测试）时不播报，
/// 而不是把加载态当成构建错误。
class const FeedLoadingSemantics({
  super.key,
  required final String? label,
  required final Widget child,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final label = this.label;
    if (label == null) return child;
    return Semantics(
      container: true,
      liveRegion: true,
      label: label,
      excludeSemantics: true,
      child: child,
    );
  }
}

/// 卡片骨架占位，用于首屏加载
class const FeedSkeletonCard({super.key, final bool showTextLines = true})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final placeholderColor = colorScheme.surfaceContainerHighest;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: placeholderColor,
              borderRadius: BorderRadius.circular($styles.corners.md),
            ),
          ),
        ),
        if (showTextLines) ...[
          SizedBox(height: $styles.insets.xs),
          Container(
            height: $styles.insets.xs,
            decoration: BoxDecoration(
              color: placeholderColor,
              borderRadius: BorderRadius.circular($styles.corners.sm),
            ),
          ),
          SizedBox(height: $styles.insets.xxs),
          FractionallySizedBox(
            widthFactor: 0.6,
            alignment: Alignment.centerLeft,
            child: Container(
              height: $styles.insets.xs,
              decoration: BoxDecoration(
                color: placeholderColor,
                borderRadius: BorderRadius.circular($styles.corners.sm),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
