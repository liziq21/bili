import 'package:material_ui/material_ui.dart';

/// 内容放得下时居中，父级高度有界且放不下时可滚动。
///
/// 页面级空态/错误态常挂在「高度有界但不滚动」的父级下（Scaffold body、
/// IndexedStack、TabBarView）。矮横屏或大字号时 `Center` + `Column` 会
/// 溢出并把按钮挤出屏幕，这里改为在放不下时让内容自己滚动。
///
/// 高度无界时原样居中返回内容：调用点通常已经在滚动视图或
/// `SliverFillRemaining` 里，再套一层滚动容器会与父级抢手势。
class const ScrollSafeCenter({
  super.key,
  required final Widget child,
  final EdgeInsetsGeometry? padding,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final content = switch (padding) {
      final padding? => Padding(padding: padding, child: child),
      null => child,
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedHeight) return Center(child: content);
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(child: content),
          ),
        );
      },
    );
  }
}
