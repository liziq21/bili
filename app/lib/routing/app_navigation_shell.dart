import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../design/design.dart';
import '../ui/common/utils/layout_breakpoints.dart';

/// 重复选择当前目的地时，目的地处理器返回的结果
///
/// [handled] 表示处理器已经消费这次重复选择，导航层不再执行默认回退；
/// [unhandled] 表示处理器没有消费，导航层按默认行为回到该分支的根。
enum AppNavReselectResult() {
  handled,
  unhandled,
}

/// 底部导航 / 侧边导航栏的一个目的地
///
/// 目的地索引与 [StatefulNavigationShell.currentIndex] 一一对应，切换目的地
/// 必须走 [StatefulNavigationShell.goBranch]，不能自己改 index，否则分支导航栈
/// 不会跟着变。
@immutable
final class const AppNavDestination({
  /// 目的地文案，底部与侧边导航共用
  required final String label,

  /// 未选中图标（空心，R10）
  required final IconData icon,

  /// 选中图标（实心，R10）。没有空心/实心两套字形的图标（如搜索）传 [icon]。
  required final IconData selectedIcon,

  /// 首次切换到该目的地后执行的动作
  ///
  /// 搜索分支用它把焦点交回输入框：从别的 tab 点「搜索」时，用户同样期待
  /// 落地后能直接打字。分支此时可能还没挂载，[SearchFocusController] 会把
  /// 这次请求挂起，等搜索页注册时补发。
  final VoidCallback? onSelected,

  /// 重复点按当前目的地时的处理器
  ///
  /// 处理器返回 [AppNavReselectResult.handled] 表示它消费了这次点按，导航层
  /// 不再回到分支根；返回 [AppNavReselectResult.unhandled] 表示未消费，导航层
  /// 执行默认行为。未提供处理器等价于未消费。搜索分支用它把焦点交回输入框 ——
  /// 已经在搜索页时再点「搜索」，用户期待的是能直接打字，而不是被带回分支根。
  final AppNavReselectResult Function()? onReselect,
});

/// 应用的导航骨架容器
///
/// 紧凑宽度用底部 [NavigationBar]，宽屏（[LayoutSize.expanded]）换成
/// [NavigationRail]。两侧都只调 [StatefulNavigationShell.goBranch]，导航栈由
/// go_router 的 shell 分支自己维护。
final class const AppNavigationShell({
  super.key,
  required final StatefulNavigationShell navigationShell,
  required final List<AppNavDestination> destinations,

  /// 判定用宽度，缺省时取整屏宽度
  ///
  /// 显式传入是为了让侧边导航的判定基于「导航栏 + 内容」的实际排版宽度：
  /// 按整屏宽度判会在临界宽度附近反复横跳。
  final double? width,
}) extends StatelessWidget {
  void _goBranch(int index) {
    final isReselect = index == navigationShell.currentIndex;
    if (!isReselect) {
      navigationShell.goBranch(index);
      destinations[index].onSelected?.call();
      return;
    }
    // 重复点当前目的地：先问目的地是否消费这次事件。处理器消费了就不再回到
    // 分支根——goBranch(initialLocation: true) 会先把用户带到根路由，之后再执行
    // 的动作等于作用在一个用户看不到的页面上。未消费或没有处理器时执行默认行为。
    final result =
        destinations[index].onReselect?.call() ??
        AppNavReselectResult.unhandled;
    if (result == AppNavReselectResult.unhandled) {
      navigationShell.goBranch(index, initialLocation: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final resolvedWidth = width ?? MediaQuery.sizeOf(context).width;
    final useRail = LayoutSize.fromWidth(resolvedWidth) == LayoutSize.expanded;

    if (useRail) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: _goBranch,
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final d in destinations)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon),
                    label: Text(d.label),
                  ),
              ],
            ),
            // 分隔线随文字缩放变粗：固定 1 在高缩放下会显得过细。width 只是占位
            // 宽度，线条粗细由 thickness 决定，两者都要跟着缩放。
            VerticalDivider(
              width: MediaQuery.textScalerOf(context).scale(1),
              thickness: MediaQuery.textScalerOf(context).scale(1),
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
            Expanded(child: navigationShell),
          ],
        ),
      );
    }

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        // 底栏与页面底同色时导航区域没有视觉边界。读 Theme 而不是全局
        // `$styles`：主题切换时本 widget 必须重建，否则背景会停在旧主题。
        // 承载面由 AppColors 从当前 ColorScheme 派生，动态色下自动跟随。
        backgroundColor: AppColors.navigationSurfaceOf(
          Theme.of(context).colorScheme,
        ),
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: _goBranch,
        destinations: [
          for (final d in destinations)
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selectedIcon),
              label: d.label,
            ),
        ],
      ),
    );
  }
}
