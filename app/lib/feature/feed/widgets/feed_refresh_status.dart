import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../ui/video_card.dart';
import '../feed_cubit.dart';

/// 状态条上图标的尺寸：比正文行高略小，和行内文字基线对齐。
const double _statusIconSize = 16;

/// 刷新状态条：区分「正在刷新 / 有更新 / 已是最新 / 部分失败」。
///
/// 失败行给出单来源重试入口：一次刷新里某个来源失败时，其余来源的结果仍
/// 显示在列表里，用户只需要重试那一个，而不是再拉一遍全部来源。
class const FeedRefreshStatus({
  super.key,
  required final FeedState state,
  required final String Function(String sourceId) sourceLabel,
  required final ValueChanged<String> onRetrySource,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final failures = state.failedSources;
    final report = state.refreshReport;
    final lastRefreshAt = state.lastRefreshAt;

    final headline = switch (state) {
      FeedState(isRefreshing: true) => l10n.feedRefreshInProgress,
      _ when failures.isNotEmpty => l10n.feedRefreshPartialFailure(
        failures.length,
      ),
      _ when report != null && report.newEntryCount > 0 =>
        l10n.feedRefreshUpdated(report.newEntryCount),
      _ when report != null && report.refreshedSourceCount > 0 =>
        l10n.feedRefreshUpToDate,
      _ => null,
    };

    if (headline == null && failures.isEmpty && lastRefreshAt == null) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      color: failures.isEmpty
          ? colorScheme.surfaceContainerLow
          : colorScheme.errorContainer,
      padding: EdgeInsets.symmetric(
        horizontal: $styles.insets.md,
        vertical: $styles.insets.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (state.isRefreshing)
                const SizedBox.square(
                  dimension: _statusIconSize,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (failures.isNotEmpty)
                Icon(
                  AppIcons.cloudOff,
                  size: _statusIconSize,
                  color: colorScheme.onErrorContainer,
                ),
              if (state.isRefreshing || failures.isNotEmpty)
                SizedBox(width: $styles.insets.sm),
              if (headline != null)
                Expanded(
                  child: Semantics(
                    // 刷新结束不会移动焦点，读屏用户只能靠实时区域得知结果；
                    // 标题文字已并入 label，排除其语义避免同一句播报两次。
                    container: true,
                    liveRegion: true,
                    label: headline,
                    excludeSemantics: true,
                    child: Text(
                      headline,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: failures.isEmpty
                            ? colorScheme.onSurfaceVariant
                            : colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                )
              else
                const Spacer(),
              if (lastRefreshAt != null)
                Text(
                  l10n.feedRefreshLastUpdated(
                    VideoCard.formatRelativeDate(lastRefreshAt, l10n),
                  ),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: failures.isEmpty
                        ? colorScheme.onSurfaceVariant
                        : colorScheme.onErrorContainer,
                  ),
                ),
            ],
          ),
          for (final failure in failures)
            _FailedSourceRow(
              label: sourceLabel(failure.sourceId),
              retrying: state.retryingSourceIds.contains(failure.sourceId),
              onRetry: () => onRetrySource(failure.sourceId),
            ),
        ],
      ),
    );
  }
}

class const _FailedSourceRow({
  required final String label,
  required final bool retrying,
  required final VoidCallback onRetry,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colorScheme.onErrorContainer),
          ),
        ),
        if (retrying)
          const SizedBox.square(
            dimension: _statusIconSize,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else
          IconButton(
            tooltip: l10n.feedRefreshRetrySource(label),
            onPressed: onRetry,
            icon: const Icon(AppIcons.refresh),
            visualDensity: VisualDensity.compact,
            color: colorScheme.onErrorContainer,
          ),
      ],
    );
  }
}
