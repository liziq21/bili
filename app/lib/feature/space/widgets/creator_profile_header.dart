import 'dart:async';

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:data/data.dart';
import 'package:provider/provider.dart';

import '../../../l10n/compact_count.dart';
import '../../../l10n/creator_audience_count_resolver.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../ui/creator_subscribe_button.dart';

typedef SubscribeToggle = Future<void> Function(CreatorProfile profile);

class const CreatorProfileHeader({
  super.key,
  required final CreatorProfile profile,
  required final String? sourceId,
  required final ColorScheme colorScheme,
  required final bool? isSubscribed,
  required final SubscribeToggle? onToggleSubscribe,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final description = profile.description?.trim();
    // 只展示来源真实提供的账号名。没有账号名时整行不出现：把平台内部 ID
    // 加 `@` 当账号名（`@125526`）会让用户以为能按它搜索。
    final handle = profile.handle?.trim();
    final creatorLabel = handle == null || handle.isEmpty
        ? null
        : l10n.creatorLabel(handle);
    final stats = <String>[
      if (profile.subscribers case final subscribers?)
        (context.read<CreatorAudienceCountResolver?>() ??
                fallbackCreatorAudienceCountResolver)
            .audienceCountLabel(
              context,
              sourceId: sourceId,
              count: _formatCount(subscribers, l10n),
            ),
      if (profile.videos case final videos?)
        l10n.videosCount(_formatCount(videos, l10n)),
      if (profile.isLive == true) l10n.liveNow,
    ];
    final subscribed = isSubscribed;
    final toggleSubscribe = onToggleSubscribe;

    return Padding(
      padding: EdgeInsets.all($styles.insets.sm),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: EdgeInsets.all($styles.insets.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                container: true,
                label: [
                  profile.name,
                  ?creatorLabel,
                  if (description != null && description.isNotEmpty)
                    description,
                  ...stats,
                ].join(l10n.commaSeparator),
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ProfileIdentity(
                      profile: profile,
                      colorScheme: colorScheme,
                      creatorLabel: creatorLabel,
                    ),
                    SizedBox(height: $styles.insets.sm),
                    _ProfileDescription(
                      description: description,
                      fallback: l10n.spaceDescriptionUnavailable,
                    ),
                    if (stats.isNotEmpty) ...[
                      SizedBox(height: $styles.insets.sm),
                      _ProfileStats(stats: stats),
                    ],
                  ],
                ),
              ),
              if (subscribed != null && toggleSubscribe != null) ...[
                SizedBox(height: $styles.insets.sm),
                _ProfileActions(
                  profile: profile,
                  isSubscribed: subscribed,
                  onToggleSubscribe: toggleSubscribe,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 头像、名称与账号名。
class const _ProfileIdentity({
  required final CreatorProfile profile,
  required final ColorScheme colorScheme,
  required final String? creatorLabel,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _CreatorAvatar(profile: profile, colorScheme: colorScheme),
      SizedBox(width: $styles.insets.sm),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              profile.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: $styles.text.h3.copyWith(
                color: $styles.colors.onSurfaceStrong,
              ),
            ),
            if (creatorLabel case final label?) ...[
              SizedBox(height: $styles.insets.xxs),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: $styles.text.bodySmall.copyWith(
                  color: $styles.colors.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}

/// 简介；来源没有简介时显示兜底文案。
class const _ProfileDescription({
  required final String? description,
  required final String fallback,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final text = description;
    return Text(
      text != null && text.isNotEmpty ? text : fallback,
      maxLines: 4,
      overflow: TextOverflow.ellipsis,
      style: $styles.text.bodySmall.copyWith(
        color: $styles.colors.onSurface,
        height: 1.4,
      ),
    );
  }
}

/// 订阅数、投稿数与直播状态。
class const _ProfileStats({required final List<String> stats})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: $styles.insets.sm,
    runSpacing: $styles.insets.xxs,
    children: [
      for (final stat in stats)
        Text(
          stat,
          style: $styles.text.bodySmallBold.copyWith(
            color: $styles.colors.accentText,
          ),
        ),
    ],
  );
}

/// 关注 / 订阅操作。
class const _ProfileActions({
  required final CreatorProfile profile,
  required final bool isSubscribed,
  required final SubscribeToggle onToggleSubscribe,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => CreatorSubscribeButton(
    isSubscribed: isSubscribed,
    onPressed: () => unawaited(onToggleSubscribe(profile)),
  );
}

class const _CreatorAvatar({
  required final CreatorProfile profile,
  required final ColorScheme colorScheme,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final thumbnailUrl = profile.thumbnailUrl;
    final hasThumbnail = thumbnailUrl != null && thumbnailUrl.isNotEmpty;
    final initial = profile.name.isNotEmpty
        ? profile.name[0].toUpperCase()
        : '?';

    return Tooltip(
      message: profile.name,
      child: CircleAvatar(
        radius: 40,
        backgroundColor: colorScheme.primaryContainer,
        backgroundImage: hasThumbnail
            ? ResizeImage.resizeIfNeeded(
                160,
                160,
                CachedNetworkImageProvider(thumbnailUrl),
              )
            : null,
        child: hasThumbnail
            ? null
            : Text(
                initial,
                style: $styles.text.h3.copyWith(
                  color: colorScheme.onPrimaryContainer,
                ),
              ),
      ),
    );
  }
}

String _formatCount(int count, AppLocalizations l10n) =>
    formatCompactCount(count, l10n);
