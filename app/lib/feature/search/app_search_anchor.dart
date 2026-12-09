import 'dart:async';

import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/model/recent_search_query.dart';
import '../../design/design.dart';
import '../../l10n/localization_file/app_localizations.dart';
import 'bloc/search_bloc.dart';

class const AppSearchAnchor({
  super.key,
  required final void Function(String query) onSearch,
  final List<RecentSearchQuery> recentSearchQuery = const [],
  final Function(String)? navigateToSearchResult,
  final SearchAnchorChildBuilder? builder,

  /// 最近搜索最多展示的条数。
  final int recentQueryLimit = 20,

  /// 删除单条搜索历史的回调。为 null 时不展示删除入口。
  ///
  /// 由页面注入：浮层是挂到 Navigator overlay 上的一条路由，位于本组件的
  /// provider 子树之外，所以在浮层里读 `context.read` 拿不到仓库。
  final void Function(String query)? onDeleteRecentSearch,

  /// 清空全部搜索历史的回调。为 null 时不展示「清空」入口。
  final void Function()? onClearRecentSearch,

  /// 登记聚焦入口的回调，由本组件在挂载时以 `focusInput` 调用
  ///
  /// 外部（底栏导航的搜索目的地）需要在「已在搜索页又点一次搜索」时把焦点移回
  /// 输入框。bar 模式的输入框由 `SearchBar` 自建焦点节点且 `SearchAnchor.bar`
  /// 不透传 `focusNode`，外部拿不到那个节点，所以只能由本组件自己暴露入口。
  /// 传入聚焦函数，返回注销句柄；句柄按注册身份注销，乱序销毁不会误删他人。
  /// 为 null 时不注册，组件内部仍照常工作。
  final VoidCallback Function(VoidCallback focus)? onFocusInputReady,

  /// 搜索关键词的最大长度。SearchAnchor 的 SearchBar 没有暴露 maxLength，
  /// 这里在 viewOnChanged 里截断，等价于旧 TextField 的
  /// [MaxLengthEnforcement.enforced]。
  final int maxQueryLength = 200,

  /// 初始填入输入框的关键词。搜索结果页用它回显当前查询。
  final String initialQuery = '',

  /// 输入内容变化时回调，用于把未提交的关键词保存到重建边界之外。
  final ValueChanged<String>? onQueryChanged,

  /// bar 模式下搜索框自身的尺寸约束。
  ///
  /// 默认最大宽度 800，宽屏下会与右侧内容之间留下大片空白；搜索结果页传入
  /// 放开上限的约束，让搜索框铺满可用宽度。
  final BoxConstraints? barConstraints,
}) extends StatefulWidget {
  @override
  State<AppSearchAnchor> createState() => _AppSearchAnchorState();
}

/// 等待建议状态的上限。firstWhere 需要 currentQuery 精确匹配，若该查询被
/// debounce 合并掉就永远等不到，因此必须兜一个超时而不是无限期挂起。
const Duration _suggestionTimeout = Duration(seconds: 5);

/// 提交搜索时等待在途建议请求的上限。
///
/// 正常情况下建议请求在几百毫秒内返回，等它是为了不和结果请求挤进同一个风控
/// 窗口；但建议接口卡住时不能连带把搜索结果页也卡住。
const Duration _pendingSuggestsWait = Duration(seconds: 1);

/// 把建议词与历史记录合并成一份去重后的建议列表。
///
/// 历史记在 [history] 里（通常按时间倒序），建议词来自远端按相关度排序。
/// 合并规则：
///
/// 1. 当前输入 [query] 本身不进入结果——它已经在输入框里，再列一条没有意义；
/// 2. 建议词在前，历史在后，各自保持原有顺序；
/// 3. 按「忽略大小写 + 去掉首尾空白」判重，先出现的赢，且输出的是先出现的
///    那一份原文，不会因为后出现的写法不同而改变大小写。
///
/// 纯函数，便于对去重规则单测，也避免把这条规则埋在两个 widget 的构造顺序里。
List<String> mergeSuggestions({
  required String query,
  required Iterable<String> suggests,
  required Iterable<RecentSearchQuery> history,
}) {
  final normalizedQuery = query.trim().toLowerCase();
  final seen = <String>{};
  final merged = <String>[];

  void add(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return;
    final key = value.toLowerCase();
    if (key == normalizedQuery) return;
    if (!seen.add(key)) return;
    merged.add(value);
  }

  for (final suggest in suggests) {
    add(suggest);
  }
  for (final item in history) {
    add(item.query);
  }
  return merged;
}

/// 两份历史快照是否展示同一批词。
///
/// [RecentSearchQuery] 没有值相等语义，只能逐项比 query；时间戳不参与比较：
/// 同一条搜索被重新记录时浮层里的行没有变化，不需要重建。
bool _sameQueries(List<RecentSearchQuery> a, List<RecentSearchQuery> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].query != b[i].query) return false;
  }
  return true;
}

class _AppSearchAnchorState() extends State<AppSearchAnchor> {
  final _log = Logger('AppSearchAnchor');
  int _submitId = 0;
  final SearchController _controller = SearchController();

  /// 当前聚焦入口注册的注销句柄；为 null 表示未注册。
  VoidCallback? _cancelFocusRegistration;

  /// 视图已打开但输入框尚未就位时的重试次数，避免无限追帧。
  static const int _maxFocusRetries = 3;
  int _focusRetries = 0;
  late Iterable<Widget> _lastOptions = <Widget>[];

  /// 浮层当前展示的历史快照。
  ///
  /// 浮层是挂在 overlay 上的一条独立路由：父页面重建（[AppSearchAnchor] 的
  /// `recentSearchQuery` 变了）不会重建它，material_ui 的浮层只在输入文本
  /// 变化时重跑 `suggestionsBuilder`。删除一条历史后输入文本没变，于是浮层
  /// 一直显示已经删掉的行。历史由本组件持有，[didUpdateWidget] 同步父级推来的
  /// 新快照，浮层里的列表监听它重建。
  final ValueNotifier<List<RecentSearchQuery>> _history = ValueNotifier(
    const [],
  );

  /// [SearchAnchor] 把建议浮层作为一条路由推进最近的 [Navigator]，该路由挂在
  /// Navigator 的 overlay 上，位于本路由子树之外，因此在浮层里
  /// `context.read<SearchBloc>()` 只会得到 null 或直接抛
  /// [ProviderNotFoundException]。这里在 anchor 一侧（bloc 可见处）抓住实例，
  /// 供浮层回调使用。
  SearchBloc? _searchBloc;

  /// 当前建议浮层的路由。
  ///
  /// 浮层由 `SearchAnchor` 推成一条 popup 路由，`SearchController.closeView`
  /// 只是发起一次带收起动画的 pop。提交搜索后若在动画结束前就 dispose 掉
  /// [SearchController]（宿主路由被替换时发生），浮层仍会用已销毁的 controller
  /// 重建（#853）。[suggestionsBuilder] 拿到的 context 位于浮层路由内，在这里
  /// 记住路由，提交时等它真正 pop 完再导航。
  ///
  /// 浮层收起过程中保留该引用：收起动画没结束时又收到一次提交，也必须拿到
  /// 同一条路由继续等，不能因为 `onClose` 已触发就当成已经收好。
  ModalRoute<Object?>? _viewRoute;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _searchBloc = context.read<SearchBloc?>();
  }

  @override
  void initState() {
    super.initState();
    _history.value = widget.recentSearchQuery;
    _controller.text = widget.initialQuery;
    _controller.addListener(_reportQuery);
    _registerFocusEntry();
  }

  /// 登记聚焦入口，保留注销句柄。只在注册与注销之间持有回调：外部可能在
  /// dispose 之后仍持有它，那时调用会打到已销毁的 controller。
  void _registerFocusEntry() {
    _cancelFocusRegistration = widget.onFocusInputReady?.call(focusInput);
  }

  void _unregisterFocusEntry() {
    _cancelFocusRegistration?.call();
    _cancelFocusRegistration = null;
  }

  void _reportQuery() => widget.onQueryChanged?.call(_controller.text);

  @override
  void didUpdateWidget(AppSearchAnchor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialQuery != widget.initialQuery &&
        _controller.text != widget.initialQuery) {
      _controller.text = widget.initialQuery;
    }
    if (!_sameQueries(oldWidget.recentSearchQuery, widget.recentSearchQuery)) {
      // 浮层里的列表监听 [_history]，而 didUpdateWidget 处在 build 阶段：
      // 在这里通知监听者会让 overlay 里的 builder 在 build 过程中被标脏，
      // 直接抛断言。推到帧末再通知，下一帧浮层就用上新快照。
      final next = widget.recentSearchQuery;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _sameQueries(_history.value, next)) return;
        _history.value = next;
      });
    }
    if (oldWidget.onFocusInputReady != widget.onFocusInputReady) {
      _unregisterFocusEntry();
      _registerFocusEntry();
    }
  }

  @override
  void dispose() {
    _unregisterFocusEntry();
    _controller.removeListener(_reportQuery);
    _history.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// 把焦点交回搜索输入框。
  ///
  /// bar 模式下输入框由 [SearchBar] 自建焦点节点，`SearchAnchor.bar` 不透传
  /// `focusNode`，外部拿不到那个节点。可用的入口只有 [SearchController.openView]：
  /// 它推进搜索视图路由，视图内的输入框会自行获得焦点（material_ui 的
  /// `_SearchPageState` 在路由就位后请求焦点）。若搜索视图已处于打开状态
  /// （[_controller.isOpen] 为 true），不能再推一条视图路由，改为把焦点直接
  /// 交给视图里的输入框。
  void focusInput() {
    if (!_controller.isAttached) {
      // 分支刚建好、SearchBar 还没 attach 控制器时，直接 return 会让那次
      // 点按被静默丢掉。推迟到帧末再试，最多三帧：低端机上首帧可能还没
      // build 完搜索栏，只试一次仍会漏掉。
      if (_focusRetries < _maxFocusRetries) {
        _focusRetries++;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          focusInput();
        });
        WidgetsBinding.instance.scheduleFrame();
      }
      return;
    }
    if (_controller.isOpen) {
      // 视图展开后点过空白处，焦点已经离开输入框，输入连接随之关闭：此时只
      // 调 `TextInput.show` 什么也不会发生，键盘弹不出来。必须先把焦点交回
      // 视图输入框，键盘才会跟着起来。
      if (_focusViewInput()) {
        _focusRetries = 0;
        return;
      }
      // 刚打开视图的那一两帧里 `_viewRoute` 可能还没被建议回调赋值，
      // 输入框也还没 build：直接放弃会让这次点按静默失效，表现为「有时
      // 键盘不起来」。等下一帧再试，最多三帧。
      if (_focusRetries < _maxFocusRetries) {
        _focusRetries++;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          focusInput();
        });
        WidgetsBinding.instance.scheduleFrame();
        return;
      }
      _focusRetries = 0;
      // 视图正在收起、确实找不到输入框时兜底：焦点若仍留在输入框上，
      // 重新 show 就能把被返回键收起的键盘唤回。
      unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.show'));
      return;
    }
    _focusRetries = 0;
    _controller.openView();
  }

  /// 把焦点交给展开视图里的输入框，并唤起软键盘。
  ///
  /// [SearchAnchor] 不透传视图输入框的 FocusNode，只能从视图路由的子树里找到
  /// 那个 [EditableTextState]：`requestKeyboard()` 会把焦点交给它自己的节点并
  /// 重新建立输入连接，等价于用户点了一下输入框。
  bool _focusViewInput() {
    final subtree = _viewRoute?.subtreeContext;
    if (subtree == null) return false;
    final editable = _firstEditableState(subtree);
    if (editable == null) return false;
    editable.requestKeyboard();
    return true;
  }

  /// 子树里第一个可编辑文本的状态，没有则为 null。
  EditableTextState? _firstEditableState(BuildContext subtree) {
    EditableTextState? found;
    void visit(Element element) {
      if (found != null) return;
      if (element is StatefulElement && element.state is EditableTextState) {
        found = element.state as EditableTextState;
        return;
      }
      element.visitChildElements(visit);
    }

    (subtree as Element).visitChildElements(visit);
    return found;
  }

  void _handleSearch(String query) {
    // 纯空白输入与空输入等价：直接拦在这里，否则会打开一个关键词为空的结果页，
    // 并把空白写进最近搜索。先推进 _submitId 再返回：否则在途的
    // _submitAfterPendingSuggests 仍会通过 ID 检查，把上一个查询的结果页打开。
    final submitId = ++_submitId;
    final normalized = query.trim();
    if (normalized.isEmpty) return;
    final bloc = _searchBloc;
    final viewRoute = _viewRoute;
    _controller.closeView(normalized); // 搜索后关闭建议视图
    // 必须在此时（动画还活着）就挂上监听：后面的建议等待可能比收起动画更久，
    // 等到那时路由已销毁，再读 `viewRoute.animation` 会撞上 disposed 断言。
    final viewClosed = _waitForRouteDismissed(viewRoute?.animation);

    // 建议请求与首个结果请求落在同一风控窗口时，结果请求会被判「操作过快」。
    // 先把没发出去的建议请求作废，再等在途的那些落地，之后才让页面去建
    // 结果 bloc。等待有上限：建议接口卡住时不能让搜索页永远打不开。
    if (bloc == null || bloc.isClosed) {
      unawaited(_submitAfterViewClosed(viewClosed, normalized, submitId));
      return;
    }
    bloc.skipPendingSuggests();
    unawaited(
      _submitAfterPendingSuggests(bloc, normalized, submitId, viewClosed),
    );
  }

  /// 等建议浮层真正收起后再提交。
  ///
  /// 建议浮层是压在宿主路由之上的一条 popup 路由，`closeView` 只发起一次带
  /// 收起动画的 pop。搜索结果页提交时会 `pushReplacement` 掉宿主路由，
  /// `SearchAnchor` 随之 dispose 掉 [SearchController]；若浮层收起动画还没
  /// 结束，它会继续拿这个已销毁的 controller 重建，抛
  /// `SearchController was used after being disposed`，紧跟着整棵子树
  /// deactivate 时断言 `_dependents.isEmpty` 失败（#853）。所以先等浮层路由
  /// pop 完成再导航。
  Future<void> _submitAfterViewClosed(
    Future<void> viewClosed,
    String query,
    int submitId,
  ) async {
    await viewClosed;
    if (!mounted) return;
    _submit(query, submitId);
  }

  /// 等 [animation] 反向播放到完全收起。
  ///
  /// `Route.popped` 在 pop 开始时就已经完成，早于收起动画结束，不能用来判断
  /// 浮层是否已经从 overlay 上消失；动画进入 `dismissed` 才是真正的终点。
  ///
  /// 这里刻意不加超时：超时后继续导航会在浮层仍可能重建时 dispose 掉
  /// [SearchController]，正是 #853 的崩溃路径。动画销毁（路由被强制移除）
  /// 时会被视为已收起——那种情况下 host 子树也在一起销毁，提交不会再落地。
  Future<void> _waitForRouteDismissed(Animation<double>? animation) {
    if (animation == null) return Future<void>.value();
    try {
      if (animation.isDismissed) return Future<void>.value();
    } catch (_) {
      return Future<void>.value();
    }

    final completer = Completer<void>();
    late final void Function(AnimationStatus) listener;
    listener = (status) {
      if (status != AnimationStatus.dismissed) return;
      try {
        animation.removeStatusListener(listener);
      } catch (_) {
        // 路由可能已连同动画一起销毁。
      }
      if (!completer.isCompleted) completer.complete();
    };

    try {
      animation.addStatusListener(listener);
    } catch (_) {
      return Future<void>.value();
    }
    return completer.future;
  }

  /// 浮层收起完成后释放路由引用。
  ///
  /// 不能在 `onClose`（pop 开始）时立刻置空：收起动画期间若又收到一次提交，
  /// 必须还能拿到这条路由继续等它真正 dismissed。
  void _handleViewClosed() {
    final route = _viewRoute;
    if (route == null) return;
    unawaited(
      _waitForRouteDismissed(route.animation).then((_) {
        if (identical(_viewRoute, route)) _viewRoute = null;
      }),
    );
  }

  Future<void> _submitAfterPendingSuggests(
    SearchBloc bloc,
    String query,
    int submitId,
    Future<void> viewClosed,
  ) async {
    final pending = bloc.pendingSuggests;
    if (pending != null) {
      try {
        await pending.timeout(_pendingSuggestsWait);
      } on TimeoutException {
        _log.warning('Suggestion request still pending, searching anyway');
      } catch (error) {
        _log.fine('Suggestion request failed before search: $error');
      }
    }
    if (!mounted) return;
    await _submitAfterViewClosed(viewClosed, query, submitId);
  }

  /// 只有最新一次提交能落地：连按两次回车时，先排队的等待结束时不能把旧
  /// 查询的路由压到新查询上面。
  void _submit(String query, int submitId) {
    if (submitId != _submitId) return;
    widget.onSearch(query);
    widget.navigateToSearchResult?.call(query);
  }

  /// 把超长输入截断回 [AppSearchAnchor.maxQueryLength]。
  ///
  /// SearchBar 没有暴露 `inputFormatters`，只能在 `viewOnChanged` 里回写。
  /// 用 SDK 的 [LengthLimitingTextInputFormatter] 而不是
  /// `value.substring(0, limit)`：后者按 UTF-16 code unit 切，会把 emoji 的
  /// 代理对劈成半个字符，而且经由 `.text` 赋值会丢掉选区和输入法 composing
  /// 状态（中文输入法的候选窗会因此跳字）。
  ///
  /// 走 `formatEditUpdate` 而不是 SDK 内部的 `truncate` 静态方法——后者标了
  /// `@visibleForTesting`。显式传 `enforced`：默认值在 linux 桌面上是
  /// `truncateAfterCompositionEnds`，会让 composing 期间的输入突破上限。
  void _handleViewChanged(String value) => _enforceMaxQueryLength();

  /// 把 controller 里的文本截回 [AppSearchAnchor.maxQueryLength]。
  void _enforceMaxQueryLength() {
    final limit = widget.maxQueryLength;
    if (limit <= 0) return;

    final current = _controller.value;
    if (current.text.characters.length <= limit) return;

    // oldValue 传空值：这里的语义是「本次编辑的结果超限了，截断它」，
    // 而不是「已到上限还想再加」——后者会把用户正在输的最后一个字弹回去。
    _controller.value = LengthLimitingTextInputFormatter(
      limit,
      maxLengthEnforcement: MaxLengthEnforcement.enforced,
    ).formatEditUpdate(const TextEditingValue(), current);
  }

  @override
  Widget build(BuildContext context) {
    // ⚡ Bolt Optimization: Build SearchAnchor directly without wrapping in a BlocSelector.
    // SearchAnchor UI does not depend on recent search query state emissions. Suggestions
    // subscribe directly to SearchBloc via stream listeners in _getSuggestions, avoiding
    // unnecessary rebuild passes of the SearchAnchor and FocusScope subtrees whenever
    // recent search queries are added or updated in state.
    return _buildAnchor(context);
  }

  Widget _buildAnchor(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final anchor = widget.builder == null
        ? SearchAnchor.bar(
            searchController: _controller,
            barHintText: l10n?.searchHint ?? 'Search...',
            barElevation: const WidgetStatePropertyAll(0.0),
            constraints: widget.barConstraints,
            barTrailing: [
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _controller,
                builder: (context, value, _) => value.text.isEmpty
                    ? const SizedBox.shrink()
                    : IconButton(
                        icon: const Icon(AppIcons.close),
                        tooltip: l10n?.clear ?? 'Clear',
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          _controller.clear();
                        },
                      ),
              ),
            ],
            suggestionsBuilder: _getSuggestions,
            textInputAction: .search,
            onSubmitted: _handleSearch,
            onChanged: _handleViewChanged,
            onClose: _handleViewClosed,
          )
        : SearchAnchor(
            searchController: _controller,
            builder: widget.builder!,
            suggestionsBuilder: _getSuggestions,
            textInputAction: .search,
            viewOnSubmitted: _handleSearch,
            viewOnChanged: _handleViewChanged,
            viewOnClose: _handleViewClosed,
          );

    // bar 模式自带的 TextField 必须留在 Tab 序列里：搜索结果页是顶层路由，
    // 底栏被整页替换，键盘用户只能靠它改词后回车重新搜索。禁用子节点聚焦
    // 会让这个页面成为导航陷阱（#836）。
    return anchor;
  }

  Future<Iterable<Widget>> _getSuggestions(
    BuildContext context,
    SearchController controller,
  ) async {
    // 浮层的 context 位于浮层路由内部：只在路由仍 active（浮层打开）时记录。
    // 收起动画期间的重建不要再写回，否则清理之后可能留下已销毁的路由引用。
    final viewRoute = ModalRoute.of(context);
    if (viewRoute != null && viewRoute.isActive) {
      _viewRoute = viewRoute;
    }
    // SearchAnchor.bar 没有 viewOnChanged（material_ui 1.4.0 的 API 缺口），
    // 它打开的浮层是另一个 TextField，只接 bar 自己的 onChanged 拦不住。
    // suggestionsBuilder 是两种模式浮层输入的共同路径，所以在这里兜底。
    _enforceMaxQueryLength();

    final query = controller.text;

    // 输入为空时没有可联想的东西，浮层就是历史页：最近的搜索 + 清空入口。
    if (query.trim().isEmpty) {
      _lastOptions = [_buildHistoryList(context)];
      return _lastOptions;
    }

    final bloc = _searchBloc;
    if (bloc == null || bloc.isClosed) {
      // 数据源不支持建议时不发请求，但历史仍然要能点、能填回输入框。
      _lastOptions = [
        _buildSuggestionList(context, query: query, suggests: const []),
      ];
      return _lastOptions;
    }

    // bloc 在等待期间可能被关闭（用户提交或直接离开搜索页），此时
    // `stream.first` 会抛 `Bad state: No element`，直接吃掉返回上一次结果。
    //
    // 只接受 currentQuery 与本次查询一致的状态：switchMap 取消的是订阅，
    // 不是已经 in-flight 的 getSuggests，那次请求完成后 emit 仍会进 stream，
    // 所以 stream.first 可能拿到属于上一个查询的 suggests。
    List<String> options;
    try {
      bloc.requestSuggests(query);
      final state = await bloc.stream
          .firstWhere((s) => s.currentQuery == query)
          .timeout(_suggestionTimeout);
      options = state.suggests;
    } on StateError {
      return _lastOptions;
    } on TimeoutException {
      return _lastOptions;
    }

    // 等待期间用户可能又改了输入，此时这份结果已经过期。
    if (query != controller.text) return _lastOptions;

    // 浮层是挂在 overlay 上的路由，await 之后本组件可能已经销毁。此时不读
    // context，直接沿用上一次结果，避免对已卸载的 element 求 l10n/theme。
    if (!context.mounted || !mounted) return _lastOptions;

    _lastOptions = [
      _buildSuggestionList(context, query: query, suggests: options),
    ];
    return _lastOptions;
  }

  /// 当前可展示的历史记录，按 [AppSearchAnchor.recentQueryLimit] 截断。
  List<RecentSearchQuery> _visibleHistory(List<RecentSearchQuery> all) {
    final limit = widget.recentQueryLimit;
    if (limit <= 0) return all;
    return all.length <= limit ? all : all.sublist(0, limit);
  }

  /// 构造合并后的建议列表。
  ///
  /// 单条渲染同一个 [ListTile]：点击直接搜索，右侧按钮把词填回输入框。
  /// 历史项额外带长按删除（由 [AppSearchAnchor.onDeleteRecentSearch] 决定
  /// 是否存在），建议项没有——它不是用户留下的记录。
  ///
  /// 列表跟随 [_history] 重建：删掉一条历史后，与它同名的建议行要立刻失去
  /// 删除入口，而不是留着一个指向已删除记录的按钮。
  Widget _buildSuggestionList(
    BuildContext context, {
    required String query,
    required List<String> suggests,
  }) {
    return ValueListenableBuilder<List<RecentSearchQuery>>(
      valueListenable: _history,
      builder: (context, all, _) {
        final history = _visibleHistory(all);
        return _suggestionColumn(
          context,
          mergeSuggestions(query: query, suggests: suggests, history: history),
          history: history,
        );
      },
    );
  }

  Widget _suggestionColumn(
    BuildContext context,
    List<String> items, {
    required List<RecentSearchQuery> history,
  }) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final historyKeys = {
      for (final item in history) item.query.trim().toLowerCase(),
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                l10n?.nothingFound ?? 'Nothing found',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        for (final item in items)
          _buildTile(
            context: context,
            item: item,
            isHistory: historyKeys.contains(item.toLowerCase()),
          ),
      ],
    );
  }

  /// 只展示历史的浮层（输入为空，或数据源没有建议能力）。
  ///
  /// 跟随 [_history] 重建，删除 / 清空后浮层里的行立刻消失。
  Widget _buildHistoryList(BuildContext context) {
    return ValueListenableBuilder<List<RecentSearchQuery>>(
      valueListenable: _history,
      builder: (context, all, _) =>
          _historyColumn(context, _visibleHistory(all)),
    );
  }

  Widget _historyColumn(BuildContext context, List<RecentSearchQuery> history) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final canClear = widget.onClearRecentSearch != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n?.recentSearches ?? 'Recent searches',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (canClear && history.isNotEmpty)
                TextButton(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    widget.onClearRecentSearch?.call();
                  },
                  child: Text(
                    l10n?.clearAllSearchHistory ?? 'Clear all search history',
                  ),
                ),
            ],
          ),
        ),
        if (history.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                l10n?.noSearchHistory ?? 'No search history yet',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          for (final item in history)
            _buildTile(context: context, item: item.query, isHistory: true),
      ],
    );
  }

  Widget _buildTile({
    required BuildContext context,
    required String item,
    required bool isHistory,
  }) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final canDelete = isHistory && widget.onDeleteRecentSearch != null;

    return ListTile(
      leading: Icon(
        isHistory ? AppIcons.history : AppIcons.web,
        color: isHistory ? theme.colorScheme.onSurfaceVariant : null,
      ),
      title: Text(item),
      onTap: () => _handleSearch(item),
      // 长按删除只对历史项开放。建议项不是用户留下的记录，删它没有语义。
      onLongPress: canDelete
          ? () {
              HapticFeedback.mediumImpact();
              widget.onDeleteRecentSearch?.call(item);
            }
          : null,
      trailing: IconButton(
        icon: const Icon(AppIcons.fillQuery),
        // The tooltip names the suggestion it fills, so a screen-reader user
        // moving between rows can tell them apart. Wording stays inside the
        // golden font subset (app/test/fonts/subset-characters.txt); adding a
        // character outside it fails golden_font_contract_test.
        tooltip: l10n?.putIntoSearchBox(item),
        onPressed: () {
          HapticFeedback.lightImpact();
          _controller.text = item;
        },
      ),
    );
  }
}
