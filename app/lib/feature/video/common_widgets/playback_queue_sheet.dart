import 'dart:async';

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../player/media_playback_controller.dart';

/// Opens the queue as a bottom sheet without making the player page own sheet
/// state.
Future<void> showPlaybackQueueSheet(
  BuildContext context, {
  required MediaPlaybackController controller,
  int unavailableCount = 0,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => PlaybackQueueSheet(
      controller: controller,
      unavailableCount: unavailableCount,
      onClose: () => Navigator.of(sheetContext).pop(),
    ),
  );
}

/// A compact, editable view of the current playback queue.
///
/// Tapping an item starts it immediately. Non-current items can be removed or
/// reordered with the drag handle; the current item stays in the queue so the
/// player always has a visible source of truth for what is playing.
///
/// Two hosts use it: a modal bottom sheet ([showPlaybackQueueSheet]) and an
/// in-page pane. [embedded] switches off the sheet chrome (height cap, rounded
/// top) because a pane already has a bounded height and is not a sheet. The
/// close button only appears when [onClose] is supplied, so embedding it never
/// leaves a control that pops the video route.
class const PlaybackQueueSheet({
  required final MediaPlaybackController controller,
  final bool embedded = false,

  /// 请求进入队列但没能解析成可播地址的条目数。
  ///
  /// 这些条目进不了播放层，却仍属于用户请求的队列：面板把它们计入总数并
  /// 单独说明。少了这一步，「播放全部」时全部解流失败会显示成空队列，用户
  /// 会以为播放列表根本没打开。
  final int unavailableCount = 0,
  final VoidCallback? onClose,
  super.key,
}) extends StatefulWidget {
  @override
  State<PlaybackQueueSheet> createState() => _PlaybackQueueSheetState();
}

class _PlaybackQueueSheetState() extends State<PlaybackQueueSheet> {
  late List<PlaybackQueueItem> _items;
  PlaybackState _playbackState = _initialState();
  StreamSubscription<List<PlaybackQueueItem>>? _queueSubscription;
  StreamSubscription<(PlaybackQueueMode, int)>? _stateSubscription;

  static PlaybackState _initialState() => PlaybackState(
    isPlaying: false,
    isBuffering: false,
    position: Duration.zero,
    duration: Duration.zero,
  );

  @override
  void initState() {
    super.initState();
    _items = widget.controller.queueItems;
    _playbackState = widget.controller.state;
    _queueSubscription = widget.controller.queueItemStates.listen((items) {
      if (!mounted) return;
      setState(() => _items = items);
    });
    // 只消费循环模式与当前条目；位置 tick 等无关字段变化不应重建弹层列表。
    _stateSubscription = widget.controller.states
        .select((state) => (state.queueMode, state.currentIndex))
        .listen((_) {
          if (!mounted) return;
          setState(() => _playbackState = widget.controller.state);
        });
  }

  @override
  void dispose() {
    _queueSubscription?.cancel();
    _stateSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final size = MediaQuery.sizeOf(context);
    final maxHeight = size.height * .82;
    final unavailableCount = widget.unavailableCount;

    final content = Column(
      mainAxisSize: MainAxisSize.max,
      children: [
        _QueueHeader(
          title: l10n.playbackQueue,
          // 总数包含解流失败的条目：它们仍是用户请求的队列，只显示能播的
          // 部分会让「播放全部」看起来一条都没进来。
          countLabel: l10n.playbackQueueCount(_items.length + unavailableCount),
          mode: _playbackState.queueMode,
          onModeChanged: _cycleMode,
          onClose: widget.onClose,
        ),
        Divider(
          height: 1,
          color: $styles.colors.outline.withValues(alpha: 0.2),
        ),
        if (_items.isEmpty)
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Center(
                    child: _EmptyQueue(
                      message: unavailableCount > 0
                          ? l10n.queueUnavailableItems(unavailableCount)
                          : l10n.queueEmpty,
                      icon: unavailableCount > 0
                          ? AppIcons.error
                          : AppIcons.queue,
                    ),
                  ),
                ),
              ),
            ),
          )
        else ...[
          Expanded(
            child: ReorderableListView.builder(
              buildDefaultDragHandles: false,
              padding: EdgeInsets.symmetric(vertical: $styles.insets.xs),
              itemCount: _items.length,
              onReorderItem: _reorder,
              itemBuilder: (context, index) {
                final item = _items[index];
                return _QueueItemTile(
                  key: ValueKey('${item.stream.videoUrl}-$index'),
                  index: index,
                  item: item,
                  isCurrent: index == _playbackState.currentIndex,
                  onTap: () => _play(index),
                  onRemove: index == _playbackState.currentIndex
                      ? null
                      : () => _remove(index),
                  dragHandle: ReorderableDragStartListener(
                    index: index,
                    child: Icon(
                      AppIcons.dragHandle,
                      color: $styles.colors.onSurfaceVariant,
                    ),
                  ),
                );
              },
            ),
          ),
          if (unavailableCount > 0) _UnavailableNotice(count: unavailableCount),
        ],
      ],
    );

    return SafeArea(
      top: false,
      child: Material(
        color: $styles.colors.surface,
        borderRadius: widget.embedded
            ? null
            : BorderRadius.vertical(top: Radius.circular($styles.corners.lg)),
        clipBehavior: Clip.antiAlias,
        child: widget.embedded
            ? content
            : ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeight),
                child: content,
              ),
      ),
    );
  }

  void _cycleMode() {
    final nextMode = switch (_playbackState.queueMode) {
      PlaybackQueueMode.none => PlaybackQueueMode.single,
      PlaybackQueueMode.single => PlaybackQueueMode.loop,
      PlaybackQueueMode.loop => PlaybackQueueMode.none,
    };
    HapticFeedback.selectionClick();
    unawaited(widget.controller.setQueueMode(nextMode));
  }

  void _play(int index) {
    HapticFeedback.lightImpact();
    unawaited(widget.controller.jumpTo(index));
  }

  void _remove(int index) {
    HapticFeedback.lightImpact();
    unawaited(widget.controller.removeFromQueue(index));
  }

  void _reorder(int oldIndex, int newIndex) {
    if (oldIndex == newIndex) return;
    HapticFeedback.selectionClick();
    unawaited(widget.controller.moveQueueItem(oldIndex, newIndex));
  }
}

class const _QueueHeader({
  required final String title,
  required final String countLabel,
  required final PlaybackQueueMode mode,
  required final VoidCallback onModeChanged,
  final VoidCallback? onClose,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        $styles.insets.sm,
        $styles.insets.sm,
        $styles.insets.xs,
        $styles.insets.xs,
      ),
      child: Row(
        children: [
          Icon(AppIcons.queue, color: $styles.colors.accentFill),
          SizedBox(width: $styles.insets.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: $styles.text.bodyBold.copyWith(
                    color: $styles.colors.onSurfaceStrong,
                  ),
                ),
                Text(
                  countLabel,
                  style: $styles.text.bodySmall.copyWith(
                    color: $styles.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: _modeTooltip(l10n, mode),
            onPressed: onModeChanged,
            icon: Icon(_modeIcon(mode)),
          ),
          if (onClose != null)
            IconButton(
              tooltip: l10n.cancel,
              onPressed: onClose,
              icon: const Icon(AppIcons.close),
            ),
        ],
      ),
    );
  }

  String _modeTooltip(AppLocalizations l10n, PlaybackQueueMode mode) {
    return switch (mode) {
      PlaybackQueueMode.none => l10n.loopOff,
      PlaybackQueueMode.single => l10n.loopOne,
      PlaybackQueueMode.loop => l10n.loopQueue,
    };
  }

  IconData _modeIcon(PlaybackQueueMode mode) {
    return switch (mode) {
      PlaybackQueueMode.none => AppIcons.repeatOff,
      PlaybackQueueMode.single => AppIcons.repeatOne,
      PlaybackQueueMode.loop => AppIcons.repeatQueue,
    };
  }
}

class const _QueueItemTile({
  required super.key,
  required final int index,
  required final PlaybackQueueItem item,
  required final bool isCurrent,
  required final VoidCallback onTap,
  required final VoidCallback? onRemove,
  required final Widget dragHandle,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final title = item.title ?? l10n.queueItemFallback(index + 1);
    final creator = item.creatorName;
    final semanticLabel = isCurrent
        ? '$title, ${l10n.currentlyPlaying}'
        : title;

    return Semantics(
      button: true,
      selected: isCurrent,
      label: semanticLabel,
      child: ListTile(
        selected: isCurrent,
        selectedTileColor: $styles.colors.accentFill.withValues(alpha: 0.1),
        onTap: onTap,
        leading: _QueueThumbnail(item: item, isCurrent: isCurrent),
        title: Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: $styles.text.bodySmall.copyWith(
            color: isCurrent
                ? $styles.colors.accentText
                : $styles.colors.onSurfaceStrong,
            fontWeight: isCurrent ? FontWeight.w600 : null,
          ),
        ),
        subtitle: creator == null
            ? null
            : Text(
                creator,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: $styles.text.caption.copyWith(
                  color: $styles.colors.onSurfaceVariant,
                ),
              ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onRemove != null)
              IconButton(
                tooltip: l10n.removeFromQueue,
                onPressed: onRemove,
                icon: const Icon(AppIcons.removeCircle),
              ),
            SizedBox(width: 40, child: Center(child: dragHandle)),
          ],
        ),
      ),
    );
  }
}

class const _QueueThumbnail({
  required final PlaybackQueueItem item,
  required final bool isCurrent,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final thumbnailUrl = item.thumbnailUrl;
    final image = thumbnailUrl == null || thumbnailUrl.isEmpty
        ? const Icon(AppIcons.playCircle)
        : CachedNetworkImage(
            imageUrl: thumbnailUrl,
            fit: BoxFit.cover,
            memCacheWidth: 160,
            errorBuilder: (context, url, error) =>
                const Icon(AppIcons.playCircle),
          );

    return ClipRRect(
      borderRadius: BorderRadius.circular($styles.corners.sm),
      child: ColoredBox(
        color: $styles.colors.surfaceContainerHighest,
        child: SizedBox(
          width: 64,
          height: 40,
          child: Stack(
            alignment: Alignment.center,
            children: [
              IconTheme(
                data: IconThemeData(
                  color: isCurrent
                      ? $styles.colors.accentFill
                      : $styles.colors.onSurfaceVariant,
                ),
                child: image,
              ),
              if (isCurrent)
                Positioned(
                  right: 2,
                  bottom: 2,
                  child: Icon(
                    AppIcons.equalizer,
                    size: 14,
                    color: $styles.colors.accentFill,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class const _UnavailableNotice({required final int count})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        $styles.insets.sm,
        $styles.insets.xs,
        $styles.insets.sm,
        $styles.insets.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            AppIcons.error,
            size: 16,
            color: $styles.colors.onSurfaceVariant,
          ),
          SizedBox(width: $styles.insets.xxs),
          Expanded(
            child: Text(
              l10n.queueUnavailableItems(count),
              style: $styles.text.caption.copyWith(
                color: $styles.colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class const _EmptyQueue({
  required final String message,
  final IconData icon = AppIcons.queue,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.all($styles.insets.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: $styles.colors.onSurfaceVariant),
          SizedBox(height: $styles.insets.xs),
          Text(
            message,
            textAlign: TextAlign.center,
            style: $styles.text.body.copyWith(
              color: $styles.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
