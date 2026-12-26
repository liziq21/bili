import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../database/app_database.dart';
import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../routing/navigation_callbacks.dart';
import 'library_leading.dart';
import 'library_message.dart';

/// 订阅列表：每个分组用一条 [SliverList] 承载组头与订阅行，按行懒构建。
///
/// 关注量大时默认分组会承载数百条订阅。整组塞进一个 `Column` 会让该组在进入
/// 布局的那一帧 inflate 全部行（含视口外），而 `busy` 翻转和 Drift 全表发射
/// 又会把它们全部重建。改成 sliver 列表后只有视口（含 cacheExtent）内的行参与
/// 构建与布局，`busy` 与数据更新也只重建可见行。
class const SubscriptionsTab({
  super.key,
  required final Stream<List<LocalSubscriptionEntity>> stream,
  required final String? sourceId,
  required final String? Function(String?) sourceName,
  final CreatorNavCallback? onCreatorTap,
  required final VoidCallback onRetry,
  required final bool busy,
  required final Future<void> Function(LocalSubscriptionEntity subscription)
  onUnsubscribe,
  required final Future<void> Function(LocalSubscriptionEntity subscription)
  onSetGroup,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return StreamBuilder<List<LocalSubscriptionEntity>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return LibraryMessage(
            icon: AppIcons.personAdd,
            message: l10n.loadingSubscriptions,
            loading: true,
          );
        }
        if (snapshot.hasError) {
          return LibraryMessage(
            icon: AppIcons.error,
            message: l10n.subscriptionsLoadFailed,
            action: (label: l10n.retry, onPressed: onRetry),
          );
        }
        final subscriptions =
            (snapshot.data ?? const <LocalSubscriptionEntity>[])
                .where(
                  (subscription) =>
                      sourceId == null || subscription.sourceId == sourceId,
                )
                .toList(growable: false);
        if (subscriptions.isEmpty) {
          return LibraryMessage(
            icon: AppIcons.personAdd,
            message: l10n.noSubscriptionsYet,
          );
        }

        final groups =
            <
              ({String groupName, String sourceId}),
              List<LocalSubscriptionEntity>
            >{};
        for (final subscription in subscriptions) {
          final group = subscription.groupName.trim();
          final key = (sourceId: subscription.sourceId, groupName: group);
          groups.putIfAbsent(key, () => []).add(subscription);
        }
        final sortedGroups = groups.keys.toList()
          ..sort((a, b) {
            final groupOrder = _groupCompare(a.groupName, b.groupName);
            return groupOrder == 0
                ? a.sourceId.compareTo(b.sourceId)
                : groupOrder;
          });
        return CustomScrollView(
          slivers: [
            for (final group in sortedGroups)
              if (groups[group] case final groupSubscriptions?)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    $styles.insets.sm,
                    $styles.insets.xs,
                    $styles.insets.sm,
                    0,
                  ),
                  sliver: SliverList.builder(
                    itemCount: groupSubscriptions.length + 1,
                    itemBuilder: (context, index) => _GroupRow(
                      isFirst: index == 0,
                      isLast: index == groupSubscriptions.length,
                      child: index == 0
                          ? _GroupHeaderRow(
                              groupName: group.groupName.isEmpty
                                  ? l10n.ungrouped
                                  : group.groupName,
                              sourceLabel: sourceName(group.sourceId),
                            )
                          : _SubscriptionRow(
                              subscription: groupSubscriptions[index - 1],
                              busy: busy,
                              onCreatorTap: onCreatorTap,
                              onUnsubscribe: onUnsubscribe,
                              onSetGroup: onSetGroup,
                            ),
                    ),
                  ),
                ),
            SliverToBoxAdapter(child: SizedBox(height: $styles.insets.md)),
          ],
        );
      },
    );
  }

  static int _groupCompare(String a, String b) {
    if (a.isEmpty) return 1;
    if (b.isEmpty) return -1;
    return a.compareTo(b);
  }
}

/// 分组卡片的一行：组头与订阅行各占一段，只有组首/组尾保留外侧圆角，左右
/// 边框逐段相连，合起来仍是原来「每组一张卡片」的轮廓。
///
/// 这里没有用 `Card`：一张 `Card` 的圆角与阴影都按单个子项绘制，逐行放会在
/// 行界多出一条阴影线；把整组交给一个绘制层（如 `DecoratedSliver`）画阴影，
/// 又会让长分组的阴影每帧重新模糊。分段的填充与描边每帧只画矩形，行界也没有
/// 多余的线。
class const _GroupRow({
  required final bool isFirst,
  required final bool isLast,
  required final Widget child,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cardTheme = theme.cardTheme;
    final side = BorderSide(color: theme.colorScheme.outline);
    // 与 `Card` 的 M3 默认形状一致。
    final radius = BorderRadius.vertical(
      top: isFirst ? const Radius.circular(12) : Radius.zero,
      bottom: isLast ? const Radius.circular(12) : Radius.zero,
    );
    // 底色由外层 `DecoratedBox` 的装饰绘制；这层透明 `Material` 只提供波纹的
    // 绘制层，没有它，`ListTile` 的波纹会画到卡片背后而看不见。圆角只出现在
    // 组首/组尾，其余行不套裁剪层。
    final Widget content = Material(
      type: MaterialType.transparency,
      child: child,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: cardTheme.color ?? theme.colorScheme.surfaceContainerLow,
        borderRadius: radius,
        border: Border(
          top: isFirst ? side : BorderSide.none,
          bottom: isLast ? side : BorderSide.none,
          left: side,
          right: side,
        ),
      ),
      // 裁剪让波纹停在圆角内，与原来 `Card(clipBehavior: Clip.antiAlias)` 一致。
      child: isFirst || isLast
          ? ClipRRect(borderRadius: radius, child: content)
          : content,
    );
  }
}

/// 分组标题行：每组卡片的第一行。
class const _GroupHeaderRow({
  required final String groupName,
  required final String? sourceLabel,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListTile(
      dense: true,
      title: Text(
        groupName,
        style: $styles.text.bodyBold.copyWith(
          color: $styles.colors.onSurfaceStrong,
        ),
      ),
      subtitle: sourceLabel == null
          ? null
          : Text(l10n.sourceLabel(sourceLabel!)),
    );
  }
}

class const _SubscriptionRow({
  required final LocalSubscriptionEntity subscription,
  required final bool busy,
  final CreatorNavCallback? onCreatorTap,
  required final Future<void> Function(LocalSubscriptionEntity subscription)
  onUnsubscribe,
  required final Future<void> Function(LocalSubscriptionEntity subscription)
  onSetGroup,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListTile(
      leading: const LibraryLeading(icon: AppIcons.creator),
      title: Text(subscription.name),
      onTap: () {
        HapticFeedback.lightImpact();
        onCreatorTap?.call(subscription.sourceId, subscription.originalId);
      },
      trailing: PopupMenuButton<_SubscriptionAction>(
        enabled: !busy,
        tooltip: l10n.subscriptionActions,
        onSelected: (action) {
          switch (action) {
            case _SubscriptionAction.group:
              if (!busy) onSetGroup(subscription);
            case _SubscriptionAction.remove:
              if (!busy) onUnsubscribe(subscription);
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: _SubscriptionAction.group,
            child: Text(l10n.setGroup),
          ),
          PopupMenuItem(
            value: _SubscriptionAction.remove,
            child: Text(l10n.unfollow),
          ),
        ],
      ),
    );
  }
}

enum _SubscriptionAction() {
  group,
  remove,
}
