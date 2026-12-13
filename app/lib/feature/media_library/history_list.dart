import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../l10n/source_name_resolver.dart';
import '../../main.dart';
import '../../providers/media_sources_provider.dart';
import '../../routing/navigation_callbacks.dart';
import '../../ui/common/sliver_width_builder.dart';
import 'history_actions.dart';
import 'history_message.dart';
import 'history_row.dart';
import 'media_history_cubit.dart';

/// 历史列表：加载中 / 出错 / 空 / 有内容 四态
///
/// 历史为空是正常状态（新装用户）而不是故障，所以与错误态分开表达。
class const HistoryList({
  super.key,
  final MediaLibraryVideoNavCallback? onVideoTap,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // ⚡ Bolt Optimization: Replace broad BlocBuilder with BlocSelector for non-content states (loading, error, empty).
    // When items are present, history rows are rendered via context.select in HistoryRowsContent,
    // avoiding top-level list container rebuilds when unrelated state fields (e.g., error string changes) occur.
    return BlocSelector<
      MediaHistoryCubit,
      MediaHistoryState,
      ({bool isLoading, bool hasError, bool isEmpty})
    >(
      selector: (state) => (
        isLoading: state.isLoading,
        hasError: state.error != null,
        isEmpty: state.items.isEmpty,
      ),
      builder: (context, listState) {
        if (listState.isLoading && listState.isEmpty) {
          return const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: CircularProgressIndicator()),
          );
        }

        if (listState.hasError && listState.isEmpty) {
          return SliverFillRemaining(
            hasScrollBody: false,
            child: HistoryMessage(
              icon: AppIcons.error,
              message: l10n?.historyLoadFailed ?? 'Failed to load history',
              actionLabel: l10n?.retry ?? 'Retry',
              onAction: () => context.read<MediaHistoryCubit>().loadMore(),
            ),
          );
        }

        if (listState.isEmpty) {
          return SliverFillRemaining(
            hasScrollBody: false,
            child: HistoryMessage(
              icon: AppIcons.history,
              message: l10n?.noWatchHistory ?? 'No watch history yet',
            ),
          );
        }

        return HistoryRowsContent(onVideoTap: onVideoTap);
      },
    );
  }
}

/// Content wrapper that selects list data to isolate list row rebuilding.
class const HistoryRowsContent({
  super.key,
  final MediaLibraryVideoNavCallback? onVideoTap,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final history = context
        .select<
          MediaHistoryCubit,
          ({
            List<MediaHistoryItem> items,
            Map<MediaHistoryProgressKey, MediaHistoryProgress> progressByMedia,
            bool hasMore,
          })
        >(
          (cubit) => (
            items: cubit.state.items,
            progressByMedia: cubit.state.progressByMedia,
            hasMore: cubit.state.hasMore,
          ),
        );
    return HistoryRows(
      items: history.items,
      progressByMedia: history.progressByMedia,
      hasMore: history.hasMore,
      onVideoTap: onVideoTap,
    );
  }
}

/// 行式历史条目列表
///
/// 缩略图尺寸按可用宽度算并封顶：宽屏下固定尺寸会在行首留一大片空白，
/// 而封顶后条目宽度仍跟着窗口走，分隔线与标题左边缘始终对齐。
class const HistoryRows({
  super.key,
  required final List<MediaHistoryItem> items,
  required final Map<MediaHistoryProgressKey, MediaHistoryProgress>
  progressByMedia,
  required final bool hasMore,
  final MediaLibraryVideoNavCallback? onVideoTap,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // ⚡ Bolt Optimization: Pre-compute source name lookup map and divider style parameters.
    // Reading the immutable catalog once at the top of HistoryRows avoids repeated
    // InheritedWidget lookups and list iterations per item built on scroll.
    final nameResolver =
        context.read<SourceNameResolver?>() ?? fallbackSourceNameResolver;
    final sourceNames = {
      for (final source in context.mediaSourceDefinitions)
        source.id: nameResolver.sourceName(
          context,
          source.id,
          fallback: source.name,
        ),
    };

    return SliverMainAxisGroup(
      slivers: [
        SliverWidthBuilder(
          builder: (context, width) {
            final thumbWidth = (width * 0.32).clamp(96.0, 200.0);
            final dividerThickness = MediaQuery.textScalerOf(context).scale(1);
            final dividerIndent = thumbWidth + $styles.insets.sm;
            final dividerColor = Theme.of(context).colorScheme.outlineVariant;

            return SliverList.separated(
              itemCount: items.length,
              separatorBuilder: (context, index) => Divider(
                height: 1,
                thickness: dividerThickness,
                // 分隔线自标题左边缘起（缩略图宽度 + 间距），不贯穿整行：
                // 贯穿会让每行读起来像表格，缩略图与文字之间的关系反而被切断。
                indent: dividerIndent,
                color: dividerColor,
              ),
              itemBuilder: (context, index) {
                final item = items[index];
                final navigate = onVideoTap;
                return HistoryRow(
                  item: item,
                  progress:
                      progressByMedia[(
                        sourceId: item.sourceId,
                        originalId: item.video.id,
                      )],
                  thumbWidth: thumbWidth,
                  sourceLabel: sourceNames[item.sourceId],
                  onTap: navigate == null
                      ? null
                      : () => navigate(item.sourceId, item.video.id),
                  onLongPress: () =>
                      unawaited(confirmDeleteHistoryItem(context, item)),
                );
              },
            );
          },
        ),
        // 结束标记必须跟最后一条记录之后，而不是列表之前的工具条里。
        if (!hasMore) const SliverToBoxAdapter(child: HistoryFooter()),
      ],
    );
  }
}

/// 列表末尾的「没有更多了」：只在确实列出了一条以上记录时出现。
///
/// 空态已有自己的空列表提示，再补一条「没有更多了」等于告诉读者列表底部
/// 还有内容可以看。
class const HistoryFooter({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: $styles.insets.md),
      child: Center(
        child: Text(
          l10n.noMoreItems,
          style: $styles.text.bodySmall.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
