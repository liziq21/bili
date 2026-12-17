import 'dart:async';

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../database/app_database.dart';
import '../../design/app_icons.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import '../../routing/source_link_navigation.dart';
import '../../ui/common/feed_status_view.dart';
import '../../ui/metadata_line.dart';
import '../../ui/video_card.dart';
import 'feed_entry_detail_cubit.dart';
import 'feed_entry_type.dart';

/// 一条 Feed 条目的详情页。
///
/// 视频条目在 Feed 里直接进入播放器，这个页面服务的是文章、图文与未知类型：
/// 应用内没有正文接口，页面展示能拿到的标题、作者、摘要与原文链接，并明确
/// 说明「应用内没有全文」，而不是让点击落空或悄悄复制链接。
class const FeedEntryDetailScreen({
  super.key,
  required final VoidCallback onBackClick,

  /// 视频条目（例如从深链进入）在应用内播放。
  final ValueChanged<FeedEntryEntity>? onOpenVideo,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cubit = context.read<FeedEntryDetailCubit>();

    return BlocListener<FeedEntryDetailCubit, FeedEntryDetailState>(
      listenWhen: (previous, current) =>
          current.saveFailed && !previous.saveFailed,
      listener: (context, state) {
        cubit.clearSaveFailed();
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(l10n.feedEntrySaveFailed),
            duration: $styles.snackBarDuration,
          ),
        );
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: () {
              HapticFeedback.lightImpact();
              onBackClick();
            },
            tooltip: l10n.back,
            icon: const Icon(AppIcons.back),
          ),
          title: BlocBuilder<FeedEntryDetailCubit, FeedEntryDetailState>(
            buildWhen: (previous, current) =>
                previous.entry?.entryType != current.entry?.entryType,
            builder: (context, state) {
              final entry = state.entry;
              return Text(
                entry == null
                    ? l10n.feedEntryDetailTitle
                    : FeedEntryKind.fromEntryType(entry.entryType).label(l10n),
              );
            },
          ),
          actions: [
            BlocBuilder<FeedEntryDetailCubit, FeedEntryDetailState>(
              buildWhen: (previous, current) =>
                  previous.entry?.isRead != current.entry?.isRead,
              builder: (context, state) {
                final entry = state.entry;
                if (entry == null || !entry.isRead) {
                  return const SizedBox.shrink();
                }
                return IconButton(
                  onPressed: () => unawaited(cubit.markUnread()),
                  tooltip: l10n.feedMarkEntryUnread,
                  icon: const Icon(AppIcons.radioUnchecked),
                );
              },
            ),
          ],
        ),
        body: BlocBuilder<FeedEntryDetailCubit, FeedEntryDetailState>(
          builder: (context, state) {
            final entry = state.entry;
            if (entry == null) {
              if (state.missing) {
                return Center(
                  child: FeedStatusView(
                    icon: AppIcons.inbox,
                    message: l10n.feedEntryMissing,
                  ),
                );
              }
              return const Center(child: CircularProgressIndicator());
            }
            return _EntryBody(
              entry: entry,
              state: state,
              onOpenVideo: onOpenVideo,
            );
          },
        ),
      ),
    );
  }
}

class const _EntryBody({
  required final FeedEntryEntity entry,
  required final FeedEntryDetailState state,
  final ValueChanged<FeedEntryEntity>? onOpenVideo,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final cubit = context.read<FeedEntryDetailCubit>();
    final kind = FeedEntryKind.fromEntryType(entry.entryType);
    final summary = switch (entry.summary?.trim()) {
      final value? when value.isNotEmpty => value,
      _ => null,
    };
    final cover = entry.thumbnailUrl;
    final onOpenVideo = this.onOpenVideo;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        $styles.insets.sm,
        $styles.insets.xs,
        $styles.insets.sm,
        $styles.insets.xl,
      ),
      children: [
        if (cover != null && cover.isNotEmpty) ...[
          _Cover(url: cover, kind: kind),
          SizedBox(height: $styles.insets.sm),
        ],
        _metadata(context, l10n, kind),
        SizedBox(height: $styles.insets.xs),
        Text(
          entry.title,
          style: $styles.text.h3.copyWith(
            color: $styles.colors.onSurfaceStrong,
          ),
        ),
        SizedBox(height: $styles.insets.sm),
        if (summary != null)
          // 摘要就是应用内能拿到的正文；允许选中复制，便于带走引用。
          SelectionArea(
            child: Text(
              summary,
              style: $styles.text.body.copyWith(color: colorScheme.onSurface),
            ),
          )
        else
          Text(
            l10n.feedEntryNoSummary,
            style: $styles.text.bodySmall.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        SizedBox(height: $styles.insets.md),
        Wrap(
          spacing: $styles.insets.xs,
          runSpacing: $styles.insets.xs,
          children: [
            OutlinedButton.icon(
              onPressed: state.busy
                  ? null
                  : () => unawaited(cubit.setBookmarked(!state.bookmarked)),
              icon: Icon(
                state.bookmarked
                    ? AppIcons.bookmarkSelected
                    : AppIcons.bookmark,
              ),
              label: Text(state.bookmarked ? l10n.unfavorite : l10n.favorite),
            ),
            OutlinedButton.icon(
              onPressed: state.busy
                  ? null
                  : () => unawaited(cubit.setWatchLater(!state.watchLater)),
              icon: Icon(
                state.watchLater
                    ? AppIcons.watchLaterSelected
                    : AppIcons.watchLater,
              ),
              label: Text(
                state.watchLater
                    ? l10n.removeFromWatchLater
                    : l10n.saveToWatchLater,
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => unawaited(_openOriginal(context, entry.url)),
              icon: const Icon(AppIcons.openInNew),
              label: Text(l10n.feedEntryOpenOriginal),
            ),
            OutlinedButton.icon(
              onPressed: () => unawaited(_copyLink(context, entry.url)),
              icon: const Icon(AppIcons.copy),
              label: Text(l10n.feedEntryCopyOriginal),
            ),
            if (onOpenVideo != null && kind.opensPlayer)
              FilledButton.icon(
                onPressed: () => onOpenVideo(entry),
                icon: const Icon(AppIcons.play),
                label: Text(l10n.feedEntryPlayInApp),
              ),
          ],
        ),
        if (!kind.opensPlayer) ...[
          SizedBox(height: $styles.insets.md),
          _Notice(
            message: kind == FeedEntryKind.unknown
                ? l10n.feedEntryUnknownType
                : l10n.feedEntryNoInlineContent,
          ),
        ],
      ],
    );
  }

  /// 类型 + 作者 + 发布时间。三者都可缺失，只有类型一定存在。
  Widget _metadata(
    BuildContext context,
    AppLocalizations l10n,
    FeedEntryKind kind,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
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
      style: $styles.text.bodySmall.copyWith(
        color: colorScheme.onSurfaceVariant,
      ),
    );
  }

  /// 打开原文链接：来源 resolver 认识的链接站内打开，其余交给系统浏览器。
  Future<void> _openOriginal(BuildContext context, String url) async {
    await context.openSourceLink(url);
  }

  /// 复制原文链接。链接是这个页面上唯一能到达全文的入口，复制失败必须让
  /// 用户知道，否则会以为链接已经在剪贴板里。
  Future<void> _copyLink(BuildContext context, String url) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await Clipboard.setData(ClipboardData(text: url));
    } on Object {
      messenger?.showSnackBar(
        SnackBar(
          content: Text(l10n.feedEntryCopyFailed),
          duration: $styles.snackBarDuration,
        ),
      );
      return;
    }
    messenger?.showSnackBar(
      SnackBar(
        content: Text(l10n.trackCopiedToClipboard),
        duration: $styles.snackBarDuration,
      ),
    );
  }
}

class const _Cover({
  required final String url,
  required final FeedEntryKind kind,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final fallback = ColoredBox(
      color: colorScheme.surfaceContainerHighest,
      child: Icon(kind.icon, color: colorScheme.onSurfaceVariant),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular($styles.corners.md),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: CachedNetworkImage(
          imageUrl: url,
          fit: BoxFit.cover,
          errorBuilder: (context, url, error) => fallback,
        ),
      ),
    );
  }
}

/// 应用内能力边界说明：说清楚「为什么只能复制链接」，而不是只给一个按钮。
class const _Notice({required final String message}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.all($styles.insets.sm),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular($styles.corners.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            AppIcons.info,
            size: $styles.insets.md,
            color: colorScheme.onSurfaceVariant,
          ),
          SizedBox(width: $styles.insets.xs),
          Expanded(
            child: Text(
              message,
              style: $styles.text.bodySmall.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
