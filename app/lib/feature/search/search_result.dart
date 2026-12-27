import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import '../../ui/common/empty_state.dart';
import '../../ui/common/rate_limit_retry.dart';
import 'bloc/search_result_bloc.dart';

/// 带格子宽度的 item 构建器。
///
/// 网格已经算出每格宽度，卡片不必再套一层 [LayoutBuilder] 量一次；这对
/// 依赖固有尺寸的布局也更重要——`LayoutBuilder` 无法回答固有尺寸查询。
typedef SearchResultItemBuilder<T> = Widget Function(
  BuildContext context,
  T item,
  int index,
  double itemWidth,
);

class const SearchResult<T>({
  super.key,

  /// 不带格子宽度的 item 构建器；与 [itemBuilderWithWidth] 必须二选一。
  final ItemWidgetBuilder<T>? itemBuilder,

  /// 带格子宽度的 item 构建器；与 [itemBuilder] 必须二选一。
  final SearchResultItemBuilder<T>? itemBuilderWithWidth,

  /// 冷却分组：同一来源的同一个结果端点共用一个 key。
  ///
  /// 按实例计数会让「切走 tab 再切回」变成一次全新挂载，冷却从满额重来；
  /// 上游的限流窗口不随界面重建重置，所以 key 必须来自上游身份。
  required final String scope,

  final double itemAspectRatio = 1.0,
  final double maxCrossAxisExtent = 200.0,

  /// 格子之间的水平与垂直间距。
  ///
  /// 视频卡片自己四周内缩一圈，网格再留间距会让相邻封面之间空出双份；
  /// 视频结果页因此传 0，让卡片内缩独自决定留白。创作者与直播卡片没有
  /// 内缩，沿用默认间距。
  final double gridSpacing = 10.0,

  /// 由格子宽度计算主轴高度；为 null 时按 [itemAspectRatio] 计算。
  ///
  /// `childAspectRatio` 只能表达固定比例。卡片的高度由封面与文字共同决定，
  /// 没有固定比例：窄格子按比例算会偏高，卡片下方留下一条空白。已知卡片
  /// 布局的调用方应传这个回调，让格子高度贴合内容。
  final double Function(BuildContext context, double itemWidth)?
  itemExtentBuilder,

  /// 宽屏下允许的最大列数。为 null 时不限制，列数完全由
  /// [maxCrossAxisExtent] 决定。
  ///
  /// 没有上限时，1280 宽会排出 7 列约 168px 的卡片，创作者与时长在这么
  /// 窄的卡片里会被丢弃；限制列数后每张卡片更宽，关键信息才放得下。
  final int? maxColumns,
}) extends StatefulWidget {
  this
    : assert(
        (itemBuilder == null) != (itemBuilderWithWidth == null),
        'SearchResult needs exactly one of itemBuilder or itemBuilderWithWidth.',
      );

  @override
  State<SearchResult<T>> createState() => _SearchResultState<T>();
}

class _SearchResultState<T>() extends State<SearchResult<T>> {
  String get _firstPageScope => 'search.${widget.scope}.first';
  String get _nextPageScope => 'search.${widget.scope}.next';

  /// 把 [maxCrossAxisExtent] 放大到刚好只排得下 [SearchResult.maxColumns] 列。
  ///
  /// [SliverGridDelegateWithMaxCrossAxisExtent] 的列数是
  /// `ceil(width / (extent + spacing))`。要让宽度更富余时不再增加列，
  /// 就抬高 extent，使这个商刚好落在 [SearchResult.maxColumns] 上。
  double _effectiveMaxExtent(double availableWidth) {
    final maxColumns = widget.maxColumns;
    final extent = widget.maxCrossAxisExtent;
    if (maxColumns == null || maxColumns <= 0) return extent;

    final widthForColumns =
        (availableWidth - widget.gridSpacing * (maxColumns - 1)) / maxColumns;
    return widthForColumns > extent && widthForColumns.isFinite
        ? widthForColumns
        : extent;
  }

  /// [SliverGridDelegateWithMaxCrossAxisExtent] 实际分给每个格子的宽度。
  double _itemWidth(double availableWidth, double maxExtent) {
    if (!availableWidth.isFinite) return maxExtent;
    final crossAxisCount = (availableWidth / (maxExtent + widget.gridSpacing))
        .ceil();
    final usable = availableWidth - widget.gridSpacing * (crossAxisCount - 1);
    return usable / crossAxisCount;
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<SearchResultBloc<T>, SearchResultState<T>>(
      listenWhen: (previous, current) {
        final paging = current.pagingState;
        return !paging.isLoading &&
            paging.error == null &&
            paging.pages.isNotEmpty;
      },
      // 请求成功后清零：一次成功之后的首次拒绝应从头开始，而不是沿用上一轮。
      listener: (context, state) {
        resetRateLimitCooldown(_firstPageScope);
        resetRateLimitCooldown(_nextPageScope);
      },
      child:
          BlocSelector<
            SearchResultBloc<T>,
            SearchResultState<T>,
            ({
              PagingState<int, T> pagingState,
              bool refreshing,
              bool stale,
              bool rawHasItems,
              bool loading,
              bool hasMore,
            })
          >(
            selector: (state) => (
              pagingState: state.visiblePagingState,
              refreshing: state.pendingRefresh,
              stale: state.isShowingStaleResults,
              rawHasItems: state.hasRawItems,
              loading: state.pagingState.isLoading,
              hasMore: state.pagingState.hasNextPage,
            ),
            builder: (context, data) {
              final state = data.pagingState;
              return LayoutBuilder(
                builder: (context, constraints) {
                  final maxExtent = _effectiveMaxExtent(constraints.maxWidth);
                  final itemWidth = _itemWidth(constraints.maxWidth, maxExtent);
                  final mainAxisExtent = widget.itemExtentBuilder?.call(
                    context,
                    itemWidth,
                  );
                  final scrollView = CustomScrollView(
                    slivers: [
                      PagedSliverGrid<int, T>(
                        state: state,
                        fetchNextPage: () {
                          final bloc = context.read<SearchResultBloc<T>>();
                          // infinite_scroll_pagination 6.0.0 在
                          // subsequentPageError 状态下滚动到阈值仍会触发
                          // fetchNextPage；失败态（含限流冷却期）只能由重试按钮
                          // 显式触发，避免滚动绕过冷却并自动重发请求。
                          if (bloc.state.pagingState.error != null) return;
                          bloc.add(const FetchNextPage());
                        },
                        builderDelegate: PagedChildBuilderDelegate(
                          itemBuilder: (context, item, index) {
                            final withWidth = widget.itemBuilderWithWidth;
                            if (withWidth != null) {
                              if (widget.itemBuilder != null) {
                                throw StateError(
                                  'SearchResult accepts only one of itemBuilder '
                                  'and itemBuilderWithWidth.',
                                );
                              }
                              return withWidth(context, item, index, itemWidth);
                            }
                            final builder = widget.itemBuilder;
                            if (builder == null) {
                              throw StateError(
                                'SearchResult needs one of itemBuilder or '
                                'itemBuilderWithWidth.',
                              );
                            }
                            return builder(context, item, index);
                          },
                          firstPageErrorIndicatorBuilder: (context, error) =>
                              _SearchErrorView<T>(
                                error: error,
                                scope: _firstPageScope,
                              ),
                          newPageErrorIndicatorBuilder: (context, error) =>
                              _NewPageErrorIndicator<T>(
                                error: error,
                                // 刷新失败时，顶部与尾部都在重试同一个首屏请求，
                                // 必须共享冷却；真正的续页失败仍使用独立 scope。
                                scope: data.refreshing
                                    ? _firstPageScope
                                    : _nextPageScope,
                                refreshing: data.refreshing,
                              ),
                          noItemsFoundIndicatorBuilder: (context) {
                            if (!data.rawHasItems) {
                              return const _EmptySearchIndicator();
                            }
                            if (data.loading) {
                              return const Center(
                                child: CircularProgressIndicator(),
                              );
                            }
                            return _FilteredEmptySearchIndicator(
                              hasMore: data.hasMore,
                              onContinue: () => context
                                  .read<SearchResultBloc<T>>()
                                  .add(const FetchNextPage()),
                            );
                          },
                        ),
                        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: maxExtent,
                          mainAxisSpacing: widget.gridSpacing,
                          crossAxisSpacing: widget.gridSpacing,
                          mainAxisExtent: mainAxisExtent,
                          childAspectRatio: widget.itemAspectRatio,
                        ),
                      ),
                    ],
                  );
                  // 条件变了但新首屏还没回来时，屏幕上仍是上一个查询的结果。
                  // 不加标识就等于把旧结果冒充成当前选择的结果。
                  //
                  // 提示条必须放在滚动视图之外：条件变化不会重置滚动位置，
                  // 作为 sliver 会和旧结果一起滚出视口，用户继续浏览旧结果时
                  // 反而看不到它。
                  return Column(
                    children: [
                      if (data.stale)
                        _StaleResultsNotice(
                          error: state.error,
                          scope: _firstPageScope,
                          onRetry: () => context
                              .read<SearchResultBloc<T>>()
                              .add(const FetchNextPage()),
                        ),
                      Expanded(child: scrollView),
                    ],
                  );
                },
              );
            },
          ),
    );
  }
}

/// 状态条上图标的尺寸：比正文行高略小，和行内文字基线对齐。
const double _noticeIconSize = 16;

/// 旧结果标识条：说明屏幕上的条目属于上一个查询。
///
/// 刷新进行中与刷新失败必须区分：前者只是慢，后者需要用户决定是否重试。
/// 重试入口放在提示条里并固定在视口顶部：失败时旧列表可能已到最后一页
/// （尾部错误格只在还有下一页时渲染），长列表里尾部入口也要滚到底才能看到。
/// 读屏用户靠实时区域得知旧结果的状态。
class const _StaleResultsNotice({
  required final Object? error,
  required final String scope,
  required final VoidCallback onRetry,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final failed = error != null;
    final message = failed
        ? l10n.searchStaleResultsFailed
        : l10n.searchStaleResultsRefreshing;
    return Container(
      width: double.infinity,
      color: colorScheme.surfaceContainerLow,
      padding: EdgeInsets.symmetric(
        horizontal: $styles.insets.sm,
        vertical: $styles.insets.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (failed)
                Icon(
                  // 列表级错误视图用的是 AppIcons.error；这里只说明「现在看到的
                  // 是上一次结果」，不要再叠加一个错误图标。
                  AppIcons.info,
                  size: _noticeIconSize,
                  color: colorScheme.onSurfaceVariant,
                )
              else
                const SizedBox.square(
                  dimension: _noticeIconSize,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              SizedBox(width: $styles.insets.xs),
              Expanded(
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  label: message,
                  excludeSemantics: true,
                  child: Text(
                    message,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
            ],
          ),
          if (failed) ...[
            SizedBox(height: $styles.insets.xs),
            // 单独占一行并给按钮有界宽度：大字号与长文案下按钮里的标签换行，
            // 不和提示文字挤在同一行里溢出。
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: RetryCooldownInlineButton(
                rateLimited: isRateLimited(error),
                scope: scope,
                failure: error,
                onRetry: onRetry,
                label: l10n.refreshFailedRetry,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 首页搜索失败视图：图标 + 提示文案 + 明确重试按钮 + 触觉反馈 + 屏幕阅读器语义
///
/// 搜索的风控窗口里接口会返回 `code: 0` 但只有 `v_voucher`，服务包把它适配成
/// [RateLimitedFailure]；此时换成限流文案并让重试先冷静一段时间。
class const _SearchErrorView<T>({
  required final Object? error,
  required final String scope,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final rateLimited = isRateLimited(error);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(AppIcons.error, size: 48, color: colorScheme.error),
          SizedBox(height: $styles.insets.sm),
          Text(
            rateLimited
                ? l10n.rateLimitedRetryLater
                : l10n.loadFailedRetryLater,
            style: $styles.text.body.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          SizedBox(height: $styles.insets.xs),
          // 这里不包固定 label 的 Semantics：那会盖掉按钮自己的倒计时文案与
          // 禁用状态，读屏用户就听不到冷静期了。
          RetryCooldownButton(
            style: TextButton.styleFrom(),
            rateLimited: rateLimited,
            scope: scope,
            failure: error,
            onRetry: () =>
                context.read<SearchResultBloc<T>>().add(const FetchNextPage()),
          ),
        ],
      ),
    );
  }
}

/// 翻页加载失败视图：单行可点击重试区域 + 触觉反馈 + 屏幕阅读器语义
class const _NewPageErrorIndicator<T>({
  required final Object? error,
  required final String scope,
  final bool refreshing = false,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rateLimited = isRateLimited(error);
    return Padding(
      padding: EdgeInsets.all($styles.insets.sm),
      child: Center(
        // 限流时也保留入口，只是先走冷却倒计时：分页失败后用户仍然要能接着
        // 往下翻，只是不能立刻重发同一个被拒的请求。
        child: RetryCooldownInlineButton(
          rateLimited: rateLimited,
          scope: scope,
          failure: error,
          onRetry: () =>
              context.read<SearchResultBloc<T>>().add(const FetchNextPage()),
          label: rateLimited
              ? l10n.rateLimitedRetryLater
              : refreshing
              ? l10n.refreshFailedRetry
              : l10n.moreLoadFailedRetry,
        ),
      ),
    );
  }
}

/// 全部结果被本地内容过滤规则隐藏时的视图。
///
/// 与来源本来就没有结果区分；来源仍有下一页时提供继续加载入口，不宣告结束。
class const _FilteredEmptySearchIndicator({
  required final bool hasMore,
  required final VoidCallback onContinue,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: EmptyState(
        icon: AppIcons.filter,
        iconGap: $styles.insets.xs,
        iconColor: colorScheme.outline,
        message: l10n.searchResultsFiltered,
        semanticLabel: l10n.searchResultsFiltered,
        action: hasMore
            ? TextButton(
                onPressed: onContinue,
                child: Text(l10n.continueLoading),
              )
            : null,
      ),
    );
  }
}

/// 空搜索结果视图：图标 + 文字 + 屏幕阅读器整体语义
class const _EmptySearchIndicator() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final message = l10n?.nothingFound ?? 'Nothing found';
    return Center(
      child: EmptyState(
        icon: AppIcons.searchOff,
        iconGap: $styles.insets.xs,
        iconColor: colorScheme.outline,
        message: message,
        semanticLabel: message,
      ),
    );
  }
}
