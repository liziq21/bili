import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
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
}) extends StatelessWidget {
  /// 行宽低于此值时，「全部已读」只保留图标 + tooltip。
  ///
  /// 320dp 的行上 chevron、角标与文字按钮会把频道名挤到约 115dp；换成图标
  /// 按钮后省下约 60dp，频道名能多放 4~5 个字符。
  static const double _labeledMarkReadMinWidth = 360;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final tooltip = expanded
        ? (l10n?.feedCollapseChannel(group.channelName) ?? group.channelName)
        : (l10n?.feedExpandChannel(group.channelName) ?? group.channelName);
    final markAllRead = l10n?.feedMarkAllRead ?? 'Mark all as read';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final showMarkReadLabel =
                !constraints.maxWidth.isFinite ||
                constraints.maxWidth >= _labeledMarkReadMinWidth;
            // 整行是一个切换目标：chevron 只做指示，不再套一个同样 onPressed
            // 的 IconButton，否则同一动作会有两个焦点与两条语义。InkWell 本身
            // 只声明 tap 动作，补 button 标记让读屏仍把它念成按钮。
            return Semantics(
              button: true,
              child: Tooltip(
                message: tooltip,
                child: InkWell(
                  onTap: onToggle,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: kMinInteractiveDimension,
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: $styles.insets.sm,
                        vertical: $styles.insets.xxs,
                      ),
                      child: Row(
                        children: [
                          AnimatedRotation(
                            turns: expanded ? 0 : -0.25,
                            duration: $styles.motion.quick,
                            child: const Icon(AppIcons.expandMore),
                          ),
                          SizedBox(width: $styles.insets.xxs),
                          Expanded(
                            child: Text(
                              group.channelName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: $styles.text.title2.copyWith(
                                color: colorScheme.onSurface,
                              ),
                            ),
                          ),
                          if (group.hasUnread) ...[
                            UnreadBadge(
                              count: group.unreadCount,
                              label:
                                  l10n?.feedUnreadCount(group.unreadCount) ??
                                  '${group.unreadCount}',
                            ),
                            SizedBox(width: $styles.insets.xxs),
                            if (showMarkReadLabel)
                              TextButton(
                                onPressed: onMarkChannelRead,
                                child: Text(markAllRead),
                              )
                            else
                              IconButton(
                                tooltip: markAllRead,
                                onPressed: onMarkChannelRead,
                                icon: const Icon(AppIcons.markAllRead),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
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
