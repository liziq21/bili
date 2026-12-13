import 'package:material_ui/material_ui.dart';

import '../../../main.dart';

double channelTabBarHeight(BuildContext context) {
  final textScaler = MediaQuery.textScalerOf(context);
  final content =
      textScaler.scale($styles.text.bodySmall.fontSize ?? 14) * 1.4 +
      $styles.insets.xs * 2;
  return content < kTextTabBarHeight ? kTextTabBarHeight : content;
}

class const ChannelTabBar({
  required final TabBar tabBar,
  required final double height,
}) extends SliverPersistentHeaderDelegate {
  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => Material(
    color: Theme.of(context).colorScheme.surface,
    elevation: overlapsContent ? 2 : 0,
    child: SizedBox(height: height, child: tabBar),
  );

  @override
  bool shouldRebuild(ChannelTabBar oldDelegate) =>
      oldDelegate.tabBar != tabBar || oldDelegate.height != height;
}
