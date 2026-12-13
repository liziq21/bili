import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../database/app_database.dart';
import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../routing/navigation_callbacks.dart';
import 'library_leading.dart';
import 'library_message.dart';

/// 本地「稍后观看」列表：只做查看与移除，条目本身由视频卡片的操作面板写入。
class const WatchLaterTab({
  super.key,
  required final Stream<List<LocalWatchLaterEntity>> stream,
  required final String? sourceId,
  required final String? Function(String?) sourceName,
  final MediaLibraryVideoNavCallback? onVideoTap,
  required final VoidCallback onRetry,
  required final bool busy,
  required final Future<void> Function(LocalWatchLaterEntity entry) onRemove,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return StreamBuilder<List<LocalWatchLaterEntity>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return LibraryMessage(
            icon: AppIcons.watchLater,
            message: l10n.loadingWatchLater,
            loading: true,
          );
        }
        if (snapshot.hasError) {
          return LibraryMessage(
            icon: AppIcons.error,
            message: l10n.watchLaterLoadFailed,
            actionLabel: l10n.retry,
            onAction: onRetry,
          );
        }
        final entries = (snapshot.data ?? const <LocalWatchLaterEntity>[])
            .where((entry) => sourceId == null || entry.sourceId == sourceId)
            .toList(growable: false);
        if (entries.isEmpty) {
          return LibraryMessage(
            icon: AppIcons.watchLater,
            message: l10n.watchLaterEmpty,
          );
        }
        return ListView.builder(
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[index];
            return ListTile(
              leading: const LibraryLeading(icon: AppIcons.watchLater),
              title: Text(
                entry.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                [
                  ?sourceName(entry.sourceId),
                  if (entry.creatorProfileName case final name?
                      when name.isNotEmpty)
                    name,
                ].join(l10n.spacedDot),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () {
                HapticFeedback.lightImpact();
                onVideoTap?.call(entry.sourceId, entry.originalId);
              },
              trailing: IconButton(
                tooltip: l10n.removeFromWatchLater,
                icon: const Icon(AppIcons.close),
                onPressed: busy ? null : () => onRemove(entry),
              ),
            );
          },
        );
      },
    );
  }
}
