import 'dart:async';

import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';

import '../../data/model/recent_search_query.dart';
import '../../data/repository/recent_search_query/recent_search_query_repository.dart';
import '../../data/repository/search_suggest_repository.dart';
import '../../data/repository/user_data/user_data_repository.dart';
import '../../datastore/preferences_data_source.dart';
import '../../design/design.dart';
import '../../domain/media_source_selection.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import '../../providers/media_sources_provider.dart';
import '../../routing/navigation_callbacks.dart';
import '../../routing/search_query_draft.dart';
import '../../ui/media_source_save_feedback.dart';
import '../../ui/media_source_selector.dart';
import 'app_search_anchor.dart';
import 'bloc/search_bloc.dart';

/// 页首保持单行所需的最小可用宽度（1.0 字号下）。
///
/// 单行里搜索框的前导图标与清除按钮占掉约 136dp，1.0 字号下来源名约 120dp，
/// 再加上选项菜单与间距，一行需要约 400dp 才既放得下来源名又留得下输入区。
/// 320dp + 200% 字号实测：来源名占 221dp、搜索输入区为 0，来源名本身也被压到
/// 看不见。低于这个宽度时改为两行，搜索框独占首行，来源选择器落到第二行。
const double _singleRowHeaderMinWidth = 400;

/// 单行布局里来源选择器可占用的最大宽度比例。
///
/// 只是安全上限：`DropdownButton` 把条目放在 `Row` 的非 flex 槽位，条目拿到无界
/// 主轴向约束，`TextOverflow.ellipsis` 不生效，来源名会把同排搜索框挤窄。有了
/// 上限后名称在约束内省略，完整语义仍由选中值与 Tooltip 提供。正常宽度下上限
/// 高于名称实际宽度，不会截断。
const double _singleRowSelectorShare = 0.35;

/// 独立搜索页（底部导航第二项）
///
/// 本页只负责展示搜索框与最近搜索；提交关键词后交由 [onSearch] 跳转结果页。
/// 做成可直达的独立页面，而不是把 [AppSearchAnchor] 塞进首页 AppBar，是为了让
/// 底栏每个目的地都能被直接唤起（导航语义：点按当前项回到该分支根）。
class const SearchScreen({
  super.key,
  final SearchNavCallback? onSearch,

  /// 带来源的提交回调。来源取用户在当前页选中的值，而不是 AppBloc 里的
  /// 持久化值：写偏好是异步的，用户选完源立刻提交时 AppBloc 可能还没更新。
  final void Function(String query, String? sourceId)? onSearchWithSource,

  /// 登记聚焦入口的回调，由页面内的搜索框在挂载时以聚焦函数调用，返回注销句柄
  ///
  /// 底栏重复点「搜索」时用它：已经在搜索页就继续打字，而不是回到页首。
  final VoidCallback Function(VoidCallback focus)? onFocusInputReady,

  /// 最近搜索最多展示的条数
  final int recentQueryLimit = 20,
}) extends StatefulWidget {
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState() extends State<SearchScreen> {
  String? _selectedSourceId;
  String? _lastContextSourceId;
  bool _changingSource = false;
  SearchQueryDraft? _draft;

  /// 最近一次成功写入持久化层的来源，写入失败时回滚到它。
  String? _persistedSourceId;

  /// 每次换源递增；只有最新请求可以提交 UI 状态或执行回滚。
  int _sourceRequestId = 0;

  /// 「进入搜索页自动展开键盘」的当前值，初值与读取失败时都取默认关闭。
  bool _autoExpandKeyboard = false;

  /// 最近一次确认的持久化值：读取或写入成功后更新，写入失败时回滚到它。
  ///
  /// 回滚基准必须是它而不是「这次切换前的临时值」：连续切换时临时值可能从未
  /// 落盘，用它回滚会把界面停在存储里并不存在的状态。
  bool _persistedAutoExpandKeyboard = false;

  /// 用户是否已经改过开关。读取结果迟到时只更新基准，不覆盖用户的选择。
  bool _autoExpandTouched = false;

  /// 是否有写入正在进行；进行中时后续切换只记录最新值，串行落盘。
  bool _autoExpandWriting = false;

  /// 等待落盘的最新选择；null 表示没有待写值。
  bool? _queuedAutoExpandKeyboard;

  @override
  void initState() {
    super.initState();
    unawaited(_loadAutoExpandKeyboard());
  }

  Future<void> _loadAutoExpandKeyboard() async {
    final preferences = context.read<PreferencesDataSource?>();
    if (preferences == null) return;
    final result = await preferences.get(
      PreferencesKey.autoExpandSearchKeyboard,
    );
    if (!mounted || result is! Success<bool, Exception>) return;
    _persistedAutoExpandKeyboard = result.success;
    // 读取期间用户已经切换过：以用户的选择为准，读取结果只作为回滚基准。
    if (_autoExpandTouched || result.success == _autoExpandKeyboard) return;
    setState(() => _autoExpandKeyboard = result.success);
  }

  Future<void> _setAutoExpandKeyboard(bool enabled) async {
    _autoExpandTouched = true;
    setState(() => _autoExpandKeyboard = enabled);
    _queuedAutoExpandKeyboard = enabled;
    // 已有写入在跑：它结束后会写最新值，避免两次写入乱序覆盖。
    if (_autoExpandWriting) return;

    _autoExpandWriting = true;
    // 写入可能 await 期间重建子树并销毁本 State，因此在持有 context 时先把
    // 依赖取好。
    final preferences = context.read<PreferencesDataSource?>();
    final messenger = ScaffoldMessenger.maybeOf(context);
    final failureMessage = AppLocalizations.of(context)!.operationFailedRetry;
    try {
      while (_queuedAutoExpandKeyboard != null) {
        final value = _queuedAutoExpandKeyboard!;
        _queuedAutoExpandKeyboard = null;
        final result = preferences == null
            ? null
            : await preferences.set(
                PreferencesKey.autoExpandSearchKeyboard,
                value,
              );
        if (result is Success<void, Exception>) {
          _persistedAutoExpandKeyboard = value;
          continue;
        }
        // 持久化失败不能让界面假装已保存：丢弃待写值，回到已确认的持久化值。
        _queuedAutoExpandKeyboard = null;
        if (mounted) {
          setState(() => _autoExpandKeyboard = _persistedAutoExpandKeyboard);
        }
        if (messenger != null && messenger.mounted) {
          showMediaSourceSaveFailure(messenger, failureMessage);
        }
        return;
      }
    } finally {
      _autoExpandWriting = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _draft = context.read<SearchQueryDraft?>();
    final contextSourceId = context.read<MediaSource?>()?.id;
    // 别的页面换源后回到搜索页：本页可能一直留在导航栈里，必须跟随全局
    // 来源。写入偏好期间不能覆盖用户刚选的值，否则会闪回旧来源。
    if (_selectedSourceId == null ||
        (!_changingSource && contextSourceId != _lastContextSourceId)) {
      _selectedSourceId = contextSourceId;
      // 来自 AppBloc 的全局来源即已持久化的值，作为失败回滚的目标。
      _persistedSourceId = contextSourceId;
    }
    _lastContextSourceId = contextSourceId;
  }

  void _submit(String query) {
    final withSource = widget.onSearchWithSource;
    if (withSource != null) {
      withSource(query, _selectedSourceId);
      return;
    }
    widget.onSearch?.call(query);
  }

  Future<void> _changeSource(String sourceId) async {
    final requestId = ++_sourceRequestId;
    // 写入可能在 await 期间重建子树并销毁本 State，因此在持有 context 时
    // 先把依赖取好；串行化在 persistMediaSourceSelection 内按仓库实例完成。
    final repository = context.read<UserDataRepository?>();
    final messenger = ScaffoldMessenger.maybeOf(context);
    final failureMessage = AppLocalizations.of(context)!.operationFailedRetry;

    _changingSource = true;
    setState(() => _selectedSourceId = sourceId);

    MediaSourceSelectionResult result;
    try {
      result = await persistMediaSourceSelection(
        repository: repository,
        sourceId: sourceId,
      );
    } finally {
      if (requestId == _sourceRequestId) _changingSource = false;
    }

    if (result == MediaSourceSelectionResult.saved) {
      _persistedSourceId = sourceId;
    }
    // 已有更新的请求接管状态：旧请求无论成功或失败都不再改动 UI，也不提示。
    if (requestId != _sourceRequestId) return;
    if (result != MediaSourceSelectionResult.saved &&
        messenger != null &&
        messenger.mounted) {
      showMediaSourceSaveFailure(messenger, failureMessage);
    }
    if (result != MediaSourceSelectionResult.saved && mounted) {
      setState(() => _selectedSourceId = _persistedSourceId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sources =
        context.read<MediaSourceCatalog?>()?.definitions ?? const [];
    final activeSourceId = _selectedSourceId;
    return Scaffold(
      // 搜索页不设标题栏：顶部空间留给搜索框本身。来源切换与选项菜单固定在
      // 页首，不进入滚动区；宽度不够时来源选择器换到第二行。
      body: SafeArea(
        // 搜索框固定在页首，不进滚动区：Android 的 Material 3 拉伸回弹会把
        // 滚动区里的内容整体拉长，搜索框跟着变高变扁，松手再缩回去。
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                $styles.insets.sm,
                $styles.insets.sm,
                $styles.insets.xs,
                0,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) => _header(
                  context,
                  constraints: constraints,
                  sources: sources,
                  activeSourceId: activeSourceId,
                ),
              ),
            ),
            Expanded(
              child: CustomScrollView(
                slivers: [
                  _RecentSearches(
                    limit: widget.recentQueryLimit,
                    onSearch: _submit,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 页首：搜索框、来源选择器与选项菜单。
  ///
  /// 宽度够时三者同排；不够时来源选择器落到第二行，见
  /// [_singleRowHeaderMinWidth]。判据按当前字号缩放，因为大字号下搜索框的固定
  /// 内边距占比更高、来源名更宽。
  ///
  /// 两种布局共用同一层 `Column > Row`，搜索框始终是 `Row` 的第 0 个子项：
  /// 宽度越过断点时它的 element 不会被卸载，输入框的焦点与选区不跟着丢。
  Widget _header(
    BuildContext context, {
    required BoxConstraints constraints,
    required List<MediaSourceDefinition> sources,
    required String? activeSourceId,
  }) {
    // 搜索结果来自当前来源：入口页就要能换源，否则只能回发现页操作。
    final sourceId = sources.length > 1 ? activeSourceId : null;
    // 以正文字号的缩放倍数换算判据：Android 14 起的非线性字号曲线下，
    // `scale(14)` 才是正文实际拿到的倍数。
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final singleRow =
        constraints.maxWidth >= _singleRowHeaderMinWidth * textScale;

    MediaSourceSelector selector(String activeId, double maxWidth) =>
        MediaSourceSelector(
          sources: sources,
          activeSourceId: activeId,
          maxWidth: maxWidth,
          onSourceChanged: (changed) => unawaited(_changeSource(changed)),
        );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: _searchField(context)),
            if (sourceId != null && singleRow) ...[
              SizedBox(width: $styles.insets.xs),
              selector(
                sourceId,
                constraints.maxWidth * _singleRowSelectorShare,
              ),
            ],
            _SearchOptionsMenu(
              autoExpandKeyboard: _autoExpandKeyboard,
              onAutoExpandKeyboardChanged: (enabled) =>
                  unawaited(_setAutoExpandKeyboard(enabled)),
            ),
          ],
        ),
        if (sourceId != null && !singleRow)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: EdgeInsets.only(top: $styles.insets.xs),
              child: selector(sourceId, constraints.maxWidth),
            ),
          ),
      ],
    );
  }

  Widget _searchField(BuildContext context) {
    // 建议能力依赖 SearchBloc 注入的 SearchSuggestRepository。数据源不支持
    // 建议时（provider 未注入）传空仓库，让输入与提交照常工作而不是抛
    // ProviderNotFoundException。
    final suggest = context.read<SearchSuggestRepository?>();
    // 删除 / 清空都通过 repository 落库，再由仓库的 watch 流回推到
    // SearchBloc，浮层与页面上的历史列表一起刷新。
    final repository = context.read<RecentSearchQueryRepository?>();
    void deleteHistory(String query) {
      if (repository == null) return;
      unawaited(
        repository.deleteRecentSearchQuery(query).onError((error, _) {
          // 删除失败不该打断输入，下一次读库会自愈。
        }),
      );
    }

    void clearHistory() {
      if (repository == null) return;
      unawaited(
        repository.clearRecentSearchQueries().onError((error, _) {
          // 同上：历史只是辅助信息。
        }),
      );
    }

    final history = context.select<SearchBloc?, List<RecentSearchQuery>>(
      (bloc) => bloc?.state.recentSearchQueries ?? const [],
    );

    if (suggest == null) {
      return AppSearchAnchor(
        onFocusInputReady: widget.onFocusInputReady,
        initialQuery: _draft?.query ?? '',
        onQueryChanged: _draft?.update,
        recentSearchQuery: history,
        onDeleteRecentSearch: repository == null ? null : deleteHistory,
        onClearRecentSearch: repository == null ? null : clearHistory,
        // 数据源无建议能力时 navigateToSearchResult 必须留空：
        // AppSearchAnchor._handleSearch 会把 onSearch 与 navigateToSearchResult
        // 两个都调一遍，两者指同一个函数就会跳两次结果页。
        onSearch: _submit,
      );
    }
    return AppSearchAnchor(
      onFocusInputReady: widget.onFocusInputReady,
      initialQuery: _draft?.query ?? '',
      onQueryChanged: _draft?.update,
      recentSearchQuery: history,
      onDeleteRecentSearch: repository == null ? null : deleteHistory,
      onClearRecentSearch: repository == null ? null : clearHistory,
      // 有建议时走 navigateToSearchResult（它负责关闭浮层）。onSearch 留空：
      // 它与 navigateToSearchResult 在 _handleSearch 里都会被调一遍，
      // 给它一个真实现等于把同一次提交执行两次。
      onSearch: (_) {},
      navigateToSearchResult: _submit,
    );
  }
}

/// 搜索框右侧的选项菜单。
///
/// 用 [CheckedPopupMenuItem] 而不是自绘开关：它把 `checked` 通过
/// `SemanticsRole.menuItemCheckbox` 暴露给读屏，菜单项同时保留文案与开关状态。
class const _SearchOptionsMenu({
  required final bool autoExpandKeyboard,
  required final ValueChanged<bool> onAutoExpandKeyboardChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopupMenuButton<void>(
      tooltip: l10n?.searchOptions ?? 'Search options',
      icon: const Icon(AppIcons.moreVert),
      itemBuilder: (context) => [
        CheckedPopupMenuItem<void>(
          checked: autoExpandKeyboard,
          onTap: () => onAutoExpandKeyboardChanged(!autoExpandKeyboard),
          child: Text(l10n?.autoExpandSearchKeyboard ?? 'Auto-expand keyboard'),
        ),
      ],
    );
  }
}

/// 最近搜索列表
///
/// [SearchBloc] 通过 [MonitorRecentSearches] 订阅仓库的变更流，这里只渲染
/// 快照。bloc 缺失时（数据源不支持建议）整块不渲染。
class const _RecentSearches({
  required final int limit,
  final SearchNavCallback? onSearch,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final bloc = context.read<SearchBloc?>();
    if (bloc == null) return const SliverToBoxAdapter();

    final l10n = AppLocalizations.of(context);
    return BlocSelector<SearchBloc, SearchState, List<RecentSearchQuery>>(
      selector: (state) => state.recentSearchQueries,
      builder: (context, queries) {
        if (queries.isEmpty) return const SliverToBoxAdapter();

        final theme = Theme.of(context);
        return SliverPadding(
          padding: EdgeInsets.fromLTRB(
            $styles.insets.sm,
            $styles.insets.md,
            $styles.insets.sm,
            $styles.insets.xl,
          ),
          sliver: SliverList.list(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n?.recentSearches ?? 'Recent searches',
                      style: $styles.text.title2.copyWith(
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  Tooltip(
                    message:
                        l10n?.clearRecentSearchHistory ??
                        'Clear recent search history',
                    child: TextButton(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        context.read<SearchBloc>().add(
                          ClearRecentSearchesPressed(),
                        );
                      },
                      child: Text(l10n?.clear ?? 'Clear'),
                    ),
                  ),
                ],
              ),
              for (final q in queries.take(limit))
                Tooltip(
                  message: l10n?.searchQueryLabel(q.query),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      AppIcons.history,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    title: Text(q.query),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      onSearch?.call(q.query);
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
