import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../bloc/live_bloc.dart';

/// 把页面可见性转发给 [LiveBloc]，让它停掉/恢复房间详情的后台轮询。
///
/// 直播页是根级推入路由，被其他路由盖住时 State 仍挂载。`TickerMode` 是
/// 仓库里判断「页面是否可见」的权威信号（见 feed 的 `_RefreshOnVisible`），
/// 再叠加应用前后台状态覆盖切后台的场景。
class const LiveVisibilityReporter({super.key, required final Widget child})
    extends StatefulWidget {
  @override
  State<LiveVisibilityReporter> createState() => _LiveVisibilityReporterState();
}

class _LiveVisibilityReporterState()
    extends State<LiveVisibilityReporter>
    with WidgetsBindingObserver {
  bool _tickerEnabled = true;
  bool _appActive = true;
  bool? _reported;

  @override
  void initState() {
    super.initState();
    // 页面可能在应用已进入非 resumed 状态后才挂载（例如从任务切换器回来
    // 前推入路由）；不读当前状态会让轮询在后台启动。
    _appActive = _isForeground(
      WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed,
    );
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _report();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = _isForeground(state);
    if (active == _appActive) return;
    _appActive = active;
    _report();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _report() {
    final visible = _tickerEnabled && _appActive;
    if (visible == _reported) return;
    _reported = visible;
    context.read<LiveBloc>().add(SetLiveVisibility(visible));
  }

  /// 只有 `resumed` 与 `inactive` 仍可能产生用户可见的帧：桌面端窗口失焦
  /// 会进入 `inactive`，此时画面仍可见，不能因此停掉轮询。
  static bool _isForeground(AppLifecycleState state) => switch (state) {
    AppLifecycleState.resumed || AppLifecycleState.inactive => true,
    AppLifecycleState.hidden ||
    AppLifecycleState.paused ||
    AppLifecycleState.detached => false,
  };

  @override
  Widget build(BuildContext context) => widget.child;
}
