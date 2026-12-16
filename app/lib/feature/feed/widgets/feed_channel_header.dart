import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../design/motion.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../feed_state.dart';

/// 一个频道分组的头部：频道名 + 未读数 + 展开/收起 + 全部已读。
///
/// 条目不由本组件持有：[FeedScreen] 把展开的条目摊平成同一个列表逐行构建，
/// 收起时这些行根本不进树，而不是建出来再隐藏。
class const FeedChannelHeader({
  super.key,
  required final FeedChannelGroup group,
  required final bool expanded,
  required final VoidCallback onToggle,
  required final VoidCallback onMarkChannelRead,

  /// 全来源时间线下显示来源名；单来源筛选时为空，避免重复信息。
  final String? sourceName,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final tooltip = expanded
        ? (l10n?.feedCollapseChannel(group.channelName) ?? group.channelName)
        : (l10n?.feedExpandChannel(group.channelName) ?? group.channelName);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: $styles.insets.sm,
            vertical: $styles.insets.xxs,
          ),
          child: Row(
            children: [
              Expanded(
                // 整行只有一个展开/收起交互：语义节点同时承担按钮角色与
                // 点击动作，内部图标只作视觉指示，不再嵌套可点击的
                // IconButton（两者同一回调会形成重复的手势与语义）。
                child: Semantics(
                  button: true,
                  expanded: expanded,
                  label: tooltip,
                  onTap: onToggle,
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: onToggle,
                    child: Row(
                      children: [
                        SizedBox.square(
                          dimension: kMinInteractiveDimension,
                          // 频道名被省略时，悬停箭头仍能看全名；语义已由
                          // 外层 Semantics 提供，这里不重复。
                          child: Tooltip(
                            message: tooltip,
                            excludeFromSemantics: true,
                            child: Center(
                              child: AnimatedRotation(
                                turns: expanded ? 0 : -0.25,
                                duration: $styles.motion.quick,
                                curve: Motion.easingStandard,
                                child: const Icon(AppIcons.expandMore),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  group.channelName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: $styles.text.title2.copyWith(
                                    color: colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              if (sourceName case final sourceName?) ...[
                                SizedBox(width: $styles.insets.xs),
                                Flexible(
                                  child: Text(
                                    sourceName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: $styles.text.bodySmall.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (group.hasUnread) ...[
                SizedBox(width: $styles.insets.xs),
                UnreadBadge(
                  count: group.unreadCount,
                  label:
                      l10n?.feedUnreadCount(group.unreadCount) ??
                      '${group.unreadCount}',
                ),
                // 窄屏上「全部已读」用图标而不是文字按钮：频道名、角标和
                // 操作共享单行时，文字按钮会吃掉名称的可读宽度。tooltip 与
                // 读屏标签仍是完整的「全部已读」。
                IconButton(
                  tooltip: l10n?.feedMarkAllRead ?? 'Mark all as read',
                  onPressed: onMarkChannelRead,
                  icon: const Icon(AppIcons.markAllRead),
                ),
              ],
            ],
          ),
        ),
        Divider(
          height: 1,
          thickness: 1,
          color: colorScheme.outlineVariant.withValues(alpha: 0.3),
        ),
      ],
    );
  }
}

/// 未读计数角标
///
/// 只显示数字，读屏文案交给 [label]：视觉上仍是紧凑的数字块，语义是
/// 「3 条未读」。
class const UnreadBadge({
  super.key,
  required final int count,
  required final String label,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Semantics(
      label: label,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: $styles.insets.xs,
          vertical: 2,
        ),
        decoration: BoxDecoration(
          color: colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular($styles.corners.sm),
        ),
        child: Text(
          '$count',
          style: $styles.text.bodySmall.copyWith(
            fontWeight: FontWeight.bold,
            color: colorScheme.onPrimaryContainer,
          ),
        ),
      ),
    );
  }
}
