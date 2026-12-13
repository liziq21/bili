import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import 'history_actions.dart';
import 'history_toolbar.dart';
import 'media_history_cubit.dart';

typedef _HeaderStatus = ({
  int itemCount,
  bool hasError,
  bool isLoading,
  bool hasMore,
});

/// 「观看历史」页头：已载入条数、清空入口与翻页入口。
class const HistoryHeader({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      $styles.insets.sm,
      $styles.insets.sm,
      $styles.insets.sm,
      $styles.insets.xs,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 页面的一级标题由 LocalLibraryScreen 的 AppBar 提供（「我的」）。
        // 这里原先还有一个「我的」H3，和 AppBar 的「本地库」同屏并存两个
        // 不同的页名，且只有历史 Tab 多出这一段（#666）。分组信息已经在
        // 下一行的「观看历史 · 已载入 N 条」里，不再重复。
        // ⚡ Bolt Optimization: Isolate header bar status text and load button rebuilds using BlocSelector.
        // Extracting (itemCount, hasError, isLoading, hasMore) into fine-grained selectors ensures
        // header UI only rebuilds when status flags change, saving unnecessary layout passes.
        BlocSelector<MediaHistoryCubit, MediaHistoryState, _HeaderStatus>(
          selector: (state) => (
            itemCount: state.items.length,
            hasError: state.error != null,
            isLoading: state.isLoading,
            hasMore: state.hasMore,
          ),
          builder: (context, status) => _HeaderToolbar(status: status),
        ),
      ],
    ),
  );
}

/// 工具条本体：正常态显示条数，出错但已有条目时改为内联失败提示。
class const _HeaderToolbar({required final _HeaderStatus status})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // 无条件读一次主题：内联失败提示的颜色来自全局 `$styles`，只有注册了
    // Theme 依赖，切换明暗主题时这一支才会重建并取到新的 error 颜色。
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final buttonEnabled = loadMoreButtonEnabled(
      hasMore: status.hasMore,
      isLoading: status.isLoading,
    );
    // 条数只反映已加载的部分：DAO 是分页查的，表里总数没查过，
    // 写「共 N 项」会让人以为这是全部，翻页后数字还会变。
    final label = status.itemCount == 0
        ? (l10n?.watchHistory ?? 'Watch history')
        : l10n?.watchHistoryLoadedCount(status.itemCount) ?? 'Watch history';

    // 出错且已经有条目时不整页替换：列表内容比错误更该被看见，
    // 但错误不能因此消失，所以在这里补一条。
    if (status.hasError && status.itemCount > 0) {
      return HistoryToolbar(
        label: HistoryToolbarLabel(
          text: l10n?.tabLoadFailed(label) ?? label,
          color: $styles.colors.errorText,
          singleLine: false,
        ),
        actions: (_) => [_RetryButton(l10n: l10n)],
      );
    }

    // 加载期间保留按钮、只把它禁用：换成进度圈会让翻页入口
    // 忽隐忽现（列表为空时页内还有一个），读者刚要按就找不到。
    return HistoryToolbar(
      label: HistoryToolbarLabel(
        text: label,
        color: colorScheme.onSurfaceVariant,
      ),
      actions: (compact) => [
        // 清空入口同样常驻、只按状态禁用：出现/消失会让整行文字在
        // 删除最后一条的瞬间横跳。
        IconButton(
          onPressed: status.itemCount == 0
              ? null
              : () => unawaited(confirmClearHistory(context)),
          tooltip: l10n?.clearAllWatchHistory ?? 'Clear all watch history',
          icon: const Icon(AppIcons.deleteSweep),
        ),
        // 只看 hasMore：整页都是文章 / 动态时列表会短暂为空，而视频在下一页。
        // 附加 items.isNotEmpty 会把唯一的翻页入口一起关掉，那批视频再也到不了。
        //
        // 没有下一页时这里不再放「没有更多了」：工具条在列表之前，
        // 读者会先读到结束标记再看到下面还有记录。结束标记改由列表
        // 末尾的结束标记承载。
        if (status.hasMore)
          _LoadMoreAction(
            compact: compact,
            enabled: buttonEnabled,
            tooltip: tooltipMessage(l10n, isLoading: status.isLoading),
            l10n: l10n,
          ),
      ],
    );
  }
}

/// 内联失败提示的重试入口：重新拉下一页，失败提示随状态一起消失。
class const _RetryButton({required final AppLocalizations? l10n})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () {
      HapticFeedback.lightImpact();
      context.read<MediaHistoryCubit>().loadMore();
    },
    child: Text(l10n?.retry ?? 'Retry'),
  );
}

/// 翻页入口：宽屏是文字按钮，窄屏收成图标但保留 tooltip 与禁用状态。
class const _LoadMoreAction({
  required final bool compact,
  required final bool enabled,
  required final String tooltip,
  required final AppLocalizations? l10n,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    void loadMore() {
      HapticFeedback.lightImpact();
      context.read<MediaHistoryCubit>().loadMore();
    }

    if (compact) {
      // 窄屏大字号下文字按钮本身就超过可用宽度，收成图标后
      // 仍保留 tooltip、读屏标签和禁用状态。
      return IconButton(
        onPressed: enabled ? loadMore : null,
        tooltip: tooltip,
        icon: const Icon(AppIcons.expandMore),
      );
    }
    return Tooltip(
      message: tooltip,
      child: TextButton(
        onPressed: enabled ? loadMore : null,
        child: Text(l10n?.loadMore ?? 'Load more'),
      ),
    );
  }
}
