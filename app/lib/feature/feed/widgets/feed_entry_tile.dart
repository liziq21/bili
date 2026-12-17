import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../database/app_database.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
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

    return ListTile(
      onTap: onTap,
      isThreeLine: summary != null,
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
  /// 用 [Wrap] 而不是 [Row]：窄屏或放大字号时日期换到下一行，类型标签仍然
  /// 完整可读，而不是把标签或日期挤出卡片。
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

    return Wrap(
      spacing: $styles.insets.xs,
      runSpacing: $styles.insets.xxs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(kind.icon, size: 14, color: colorScheme.onSurfaceVariant),
            SizedBox(width: $styles.insets.xxs),
            // 极端字号下标签可以省略，但不能把图标和文字挤出卡片。
            Flexible(
              child: Text(
                kind.label(l10n),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
          ],
        ),
        if (author != null)
          Text(
            author,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        if (date.isNotEmpty) Text(date, style: style),
      ],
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
