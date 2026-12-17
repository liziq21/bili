import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../database/app_database.dart';
import '../../../design/app_icons.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../ui/metadata_line.dart';
import '../../../ui/video_card.dart';
import '../feed_entry_type.dart';

/// 一条动态条目。
///
/// 类型由 [FeedEntryKind] 从条目的稳定 `entryType` 映射：元信息行始终显示
/// 类型图标与文案，没有封面时占位图也用类型图标，视频不会被文章/图文借用。
/// 空封面、空摘要、空作者与空发布时间只省略对应内容，标题与点击区域不变。
class const FeedEntryTile({
  super.key,
  required final FeedEntryEntity entry,
  required final VoidCallback onTap,

  /// 手动切换这条的已读/未读；为空时不显示条目菜单。
  final VoidCallback? onToggleRead,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final kind = FeedEntryKind.fromEntryType(entry.entryType);
    final summary = switch (entry.summary?.trim()) {
      final value? when value.isNotEmpty => value,
      _ => null,
    };
    final onToggleRead = this.onToggleRead;

    return ListTile(
      onTap: onTap,
      isThreeLine: summary != null,
      trailing: onToggleRead == null
          ? null
          : PopupMenuButton<_FeedEntryAction>(
              tooltip: l10n.feedEntryActions,
              icon: const Icon(AppIcons.moreVert),
              onSelected: (_) => onToggleRead(),
              itemBuilder: (context) => [
                PopupMenuItem<_FeedEntryAction>(
                  value: _FeedEntryAction.toggleRead,
                  child: Row(
                    children: [
                      Icon(
                        entry.isRead
                            ? AppIcons.radioUnchecked
                            : AppIcons.checkCircle,
                      ),
                      SizedBox(width: $styles.insets.sm),
                      Flexible(
                        child: Text(
                          entry.isRead
                              ? l10n.feedMarkEntryUnread
                              : l10n.feedMarkEntryRead,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
      leading: _thumbnail(colorScheme, kind),
      title: Text(
        entry.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: $styles.text.body.copyWith(
          color: colorScheme.onSurface,
          // 未读加粗：角标只给数量，逐条区分只能靠字重。
          fontWeight: entry.isRead ? FontWeight.normal : FontWeight.w600,
        ),
      ),
      subtitle: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (summary != null) ...[
            Text(
              summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: $styles.text.bodySmall.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            SizedBox(height: $styles.insets.xxs),
          ],
          _metadata(colorScheme, l10n, kind),
        ],
      ),
    );
  }

  /// 类型 + 作者 + 发布时间。三者都可缺失，只有类型一定存在。
  ///
  /// 复用 [MetadataLine]：宽度不够时先截断作者，再丢弃作者，最后才动日期，
  /// 类型标签始终保留；整行不会溢出，读屏仍能读到完整字段。
  Widget _metadata(
    ColorScheme colorScheme,
    AppLocalizations l10n,
    FeedEntryKind kind,
  ) {
    final style = $styles.text.bodySmall.copyWith(
      color: colorScheme.onSurfaceVariant,
    );
    final author = switch (entry.creatorProfileName?.trim()) {
      final value? when value.isNotEmpty => value,
      _ => null,
    };
    final publishedAt = entry.publishedAt;
    final date = publishedAt == null
        ? ''
        : VideoCard.formatRelativeDate(publishedAt, l10n);

    return MetadataLine(
      parts: [
        MetadataPart(kind.label(l10n), icon: kind.icon, priority: 3),
        if (date.isNotEmpty) MetadataPart(date, priority: 2),
        if (author != null)
          MetadataPart(author, priority: 1, truncatable: true),
      ],
      separator: '  ',
      style: style,
    );
  }

  Widget _thumbnail(ColorScheme colorScheme, FeedEntryKind kind) {
    final url = entry.thumbnailUrl;
    final fallback = Container(
      width: 72,
      height: 40,
      color: colorScheme.surfaceContainerHighest,
      child: Icon(kind.icon, color: colorScheme.onSurfaceVariant),
    );
    if (url == null || url.isEmpty) return fallback;

    return ClipRRect(
      borderRadius: BorderRadius.circular($styles.corners.sm),
      child: CachedNetworkImage(
        imageUrl: url,
        width: 72,
        height: 40,
        memCacheWidth: 240,
        fit: BoxFit.cover,
        errorBuilder: (context, url, error) => fallback,
      ),
    );
  }
}

/// 条目菜单里的动作。当前只有已读/未读切换，保留枚举是为了后续动作有稳定值。
enum _FeedEntryAction() {
  toggleRead,
}
