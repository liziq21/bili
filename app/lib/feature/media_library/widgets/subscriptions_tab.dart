import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../database/app_database.dart';
import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../routing/navigation_callbacks.dart';
import 'library_leading.dart';
import 'library_message.dart';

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
            actionLabel: l10n.retry,
            onAction: onRetry,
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
        return ListView(
          padding: EdgeInsets.only(bottom: $styles.insets.md),
          children: [
            for (final group in sortedGroups)
              _SubscriptionGroup(
                groupName: group.groupName.isEmpty
                    ? l10n.ungrouped
                    : group.groupName,
                sourceName: sourceName(group.sourceId),
                subscriptions: groups[group]!,
                onCreatorTap: onCreatorTap,
                onUnsubscribe: onUnsubscribe,
                onSetGroup: onSetGroup,
                busy: busy,
              ),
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

class const _SubscriptionGroup({
  required final String groupName,
  required final String? sourceName,
  required final List<LocalSubscriptionEntity> subscriptions,
  final CreatorNavCallback? onCreatorTap,
  required final Future<void> Function(LocalSubscriptionEntity subscription)
  onUnsubscribe,
  required final Future<void> Function(LocalSubscriptionEntity subscription)
  onSetGroup,
  required final bool busy,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Card(
      margin: EdgeInsets.fromLTRB(
        $styles.insets.sm,
        $styles.insets.xs,
        $styles.insets.sm,
        0,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            dense: true,
            title: Text(
              groupName,
              style: $styles.text.bodyBold.copyWith(
                color: $styles.colors.onSurfaceStrong,
              ),
            ),
            subtitle: sourceName == null
                ? null
                : Text(l10n.sourceLabel(sourceName!)),
          ),
          for (final subscription in subscriptions)
            ListTile(
              leading: const LibraryLeading(icon: AppIcons.creator),
              title: Text(subscription.name),
              onTap: () {
                HapticFeedback.lightImpact();
                onCreatorTap?.call(
                  subscription.sourceId,
                  subscription.originalId,
                );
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
