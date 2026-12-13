import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/repository/local_library_repository.dart';
import '../../../database/app_database.dart';
import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../routing/navigation_callbacks.dart';
import 'library_leading.dart';

class const PlaylistItemsView({
  super.key,
  required final LocalLibraryRepository repository,
  required final int playlistId,
  required final String sourceId,
  final MediaLibraryVideoNavCallback? onVideoTap,
  final PlayPlaylistCallback? onPlayPlaylist,
  required final VoidCallback onRetry,
  required final bool busy,
  required final Future<void> Function(LocalPlaylistItemEntity item)
  onRemoveItem,
  required final Future<void> Function(
    LocalPlaylistItemEntity item,
    int fromIndex,
    int toIndex,
  )
  onMoveItem,
}) extends StatefulWidget {
  @override
  State<PlaylistItemsView> createState() => _PlaylistItemsViewState();
}

class _PlaylistItemsViewState()
    extends State<PlaylistItemsView>
    with AutomaticKeepAliveClientMixin {
  late final Stream<List<LocalPlaylistItemEntity>> _items;
  final TextEditingController _searchController = TextEditingController();
  bool _isEditing = false;
  final Set<int> _selectedItems = <int>{};

  /// 外层列表会回收视口外的卡片。正在搜索或编辑的卡片必须保活，
  /// 否则滚回来时搜索词、编辑态和勾选会丢失；未交互的卡片照常回收。
  @override
  bool get wantKeepAlive =>
      _isEditing ||
      _selectedItems.isNotEmpty ||
      _searchController.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _items = widget.repository.watchPlaylistItems(widget.playlistId);
    _searchController.addListener(() {
      setState(() {});
      updateKeepAlive();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleItem(int itemId) {
    setState(() {
      if (_selectedItems.contains(itemId)) {
        _selectedItems.remove(itemId);
      } else {
        _selectedItems.add(itemId);
      }
    });
    updateKeepAlive();
  }

  /// 从第一条开始播放整个播放列表。
  ///
  /// 排序依据是数据库的 `position`，即用户在列表里看到的顺序；解析与打开
  /// 队列交给路由回调，页面只交出 id 序列。
  void _playAll(List<LocalPlaylistItemEntity> items) {
    final callback = widget.onPlayPlaylist;
    if (callback == null || items.isEmpty) return;
    HapticFeedback.lightImpact();
    callback(widget.sourceId, [
      for (final item in items) item.originalId,
    ], startIndex: 0);
  }

  Future<void> _deleteSelected() async {
    if (_selectedItems.isEmpty) return;
    final count = _selectedItems.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return AlertDialog(
          title: Text(l10n.batchDeleteConfirm),
          content: Text(l10n.batchDeleteNote(count)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.delete),
            ),
          ],
        );
      },
    );
    if (!mounted || confirmed != true) return;
    await widget.repository.deletePlaylistItems(
      playlistId: widget.playlistId,
      itemIds: _selectedItems.toList(),
    );
    // The delete can outlive the row that started it; setState after dispose throws.
    if (!mounted) return;
    setState(() {
      _selectedItems.clear();
      _isEditing = false;
    });
    updateKeepAlive();
  }

  /// 搜索过滤后的顺序不是用户的播放列表顺序，批量编辑时点击用于勾选，
  /// 因此这两种状态下不挂拖拽，避免把过滤结果或误触写回 `position`。
  bool get _canReorder =>
      !_isEditing && !widget.busy && _searchController.text.trim().isEmpty;

  /// 条目区最大高度：超出后卡片内独立滚动。
  ///
  /// 内层列表必须是有限高度：无界的 shrinkWrap 视口会一次性布局全部条目，
  /// 回到全量构建；有界时只构建视口与 cache extent 内的行。
  static const double _itemsViewportMaxHeight = 480;

  Widget _list({
    required List<LocalPlaylistItemEntity> allItems,
    required List<LocalPlaylistItemEntity> items,
  }) {
    // 每行都要用它在完整列表里的下标来算上移/下移目标，逐行 indexWhere 会让
    // 构建一次列表变成 O(N²)；这里先算一次 {internalId: 下标}。
    final indexById = {
      for (var i = 0; i < allItems.length; i++) allItems[i].internalId: i,
    };
    final Widget list;
    if (!_canReorder) {
      list = ListView.builder(
        shrinkWrap: true,
        itemCount: items.length,
        itemBuilder: (context, index) => _row(
          items: items,
          index: index,
          actualIndex: indexById[items[index].internalId] ?? -1,
        ),
      );
    } else {
      list = ReorderableListView.builder(
        shrinkWrap: true,
        buildDefaultDragHandles: false,
        itemCount: items.length,
        onReorderItem: (oldIndex, newIndex) => _reorder(
          allItems: allItems,
          items: items,
          oldIndex: oldIndex,
          newIndex: newIndex,
        ),
        itemBuilder: (context, index) => _row(
          items: items,
          index: index,
          actualIndex: indexById[items[index].internalId] ?? -1,
          dragIndex: index,
        ),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: _itemsViewportMaxHeight),
      child: list,
    );
  }

  Widget _row({
    required List<LocalPlaylistItemEntity> items,
    required int index,
    required int actualIndex,
    int? dragIndex,
  }) {
    final item = items[index];
    return _PlaylistItemRow(
      key: ValueKey(item.internalId),
      item: item,
      isFirst: index == 0,
      isLast: index == items.length - 1,
      busy: widget.busy,
      onTap: () => widget.onVideoTap?.call(item.sourceId, item.originalId),
      onRemove: widget.busy ? null : () => widget.onRemoveItem(item),
      onMoveUp: index == 0 || actualIndex < 0
          ? null
          : () {
              if (!widget.busy) {
                widget.onMoveItem(item, actualIndex, actualIndex - 1);
              }
            },
      onMoveDown: index == items.length - 1 || actualIndex < 0
          ? null
          : () {
              if (!widget.busy) {
                widget.onMoveItem(item, actualIndex, actualIndex + 1);
              }
            },
      dragHandle: dragIndex == null
          ? null
          : ReorderableDragStartListener(
              index: dragIndex,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: $styles.insets.xs),
                child: Icon(
                  AppIcons.dragHandle,
                  color: $styles.colors.onSurfaceVariant,
                ),
              ),
            ),
      isSelected: _selectedItems.contains(item.internalId),
      onToggleSelect: _isEditing ? () => _toggleItem(item.internalId) : null,
    );
  }

  /// [ReorderableListView.onReorderItem] 已经把「移除前的插入位」换算成
  /// 「移除后的最终下标」，因此 [newIndex] 可以直接作为落库目标位置。
  void _reorder({
    required List<LocalPlaylistItemEntity> allItems,
    required List<LocalPlaylistItemEntity> items,
    required int oldIndex,
    required int newIndex,
  }) {
    if (widget.busy || oldIndex == newIndex) return;
    final moved = items[oldIndex];
    final anchor = items[newIndex.clamp(0, items.length - 1)];
    final fromIndex = allItems.indexWhere(
      (item) => item.internalId == moved.internalId,
    );
    final toIndex = allItems.indexWhere(
      (item) => item.internalId == anchor.internalId,
    );
    if (fromIndex < 0 || toIndex < 0 || fromIndex == toIndex) return;
    HapticFeedback.selectionClick();
    widget.onMoveItem(moved, fromIndex, toIndex);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            $styles.insets.sm,
            $styles.insets.xs,
            $styles.insets.sm,
            $styles.insets.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: l10n.itemsSearchHint,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              SizedBox(width: $styles.insets.xs),
              if (_isEditing) ...[
                TextButton(
                  onPressed: () {
                    setState(() {
                      _isEditing = false;
                      _selectedItems.clear();
                    });
                    updateKeepAlive();
                  },
                  child: Text(l10n.done),
                ),
                if (_selectedItems.isNotEmpty)
                  FilledButton(
                    onPressed: _deleteSelected,
                    child: Text(l10n.deleteSelected),
                  ),
              ] else
                OutlinedButton(
                  onPressed: () {
                    setState(() => _isEditing = true);
                    updateKeepAlive();
                  },
                  child: Text(l10n.editMode),
                ),
            ],
          ),
        ),
        StreamBuilder<List<LocalPlaylistItemEntity>>(
          stream: _items,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError) {
              return Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.all($styles.insets.sm),
                      child: Text(
                        l10n.itemsLoadFailed,
                        style: $styles.text.bodySmall.copyWith(
                          color: $styles.colors.errorText,
                        ),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: widget.onRetry,
                    child: Text(l10n.retry),
                  ),
                ],
              );
            }
            final allItems = snapshot.data ?? const <LocalPlaylistItemEntity>[];
            final searchText = _searchController.text.trim().toLowerCase();
            final items = allItems
                .where((item) => item.sourceId == widget.sourceId)
                .where(
                  (item) =>
                      searchText.isEmpty ||
                      item.title.toLowerCase().contains(searchText),
                )
                .toList(growable: false);
            if (items.isEmpty) {
              return Padding(
                padding: EdgeInsets.fromLTRB(
                  $styles.insets.sm,
                  0,
                  $styles.insets.sm,
                  $styles.insets.xs,
                ),
                child: Text(
                  l10n.listEmpty,
                  style: $styles.text.bodySmall.copyWith(
                    color: $styles.colors.onSurfaceVariant,
                  ),
                ),
              );
            }
            return Column(
              children: [
                // 「播放全部」按播放列表的存储顺序起播，不受搜索框过滤影响：
                // 过滤是找条目用的，截断后的列表不是用户的播放列表。
                if (widget.onPlayPlaylist != null && !_isEditing)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        $styles.insets.sm,
                        0,
                        $styles.insets.sm,
                        $styles.insets.xs,
                      ),
                      child: TextButton.icon(
                        onPressed: () => _playAll(
                          allItems
                              .where((item) => item.sourceId == widget.sourceId)
                              .toList(growable: false),
                        ),
                        icon: const Icon(AppIcons.playCircle),
                        label: Text(l10n.playPlaylist),
                      ),
                    ),
                  ),
                _list(allItems: allItems, items: items),
              ],
            );
          },
        ),
      ],
    );
  }
}

class const _PlaylistItemRow({
  super.key,
  required final LocalPlaylistItemEntity item,
  required final bool isFirst,
  required final bool isLast,
  required final bool busy,
  required final VoidCallback onTap,
  required final VoidCallback? onRemove,
  required final VoidCallback? onMoveUp,
  required final VoidCallback? onMoveDown,
  final Widget? dragHandle,
  final bool isSelected = false,
  final VoidCallback? onToggleSelect,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isEditing = onToggleSelect != null;
    return ListTile(
      dense: true,
      // 同收藏行：多选态写进语义树，读屏才能判断哪些条目被选中（#805）。
      selected: isEditing && isSelected,
      selectedColor: $styles.colors.onSurface,
      leading: isEditing
          ? Icon(
              isSelected ? AppIcons.checkCircle : AppIcons.radioUnchecked,
              color: isSelected
                  ? $styles.colors.accentText
                  : $styles.colors.onSurfaceVariant,
            )
          : const LibraryLeading(icon: AppIcons.play),
      title: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      onTap: () {
        HapticFeedback.lightImpact();
        if (isEditing) {
          onToggleSelect!();
        } else {
          onTap();
        }
      },
      trailing: isEditing
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ?dragHandle,
                PopupMenuButton<_PlaylistItemAction>(
                  enabled: !busy,
                  tooltip: l10n.itemActions,
                  onSelected: (action) {
                    switch (action) {
                      case _PlaylistItemAction.up:
                        onMoveUp?.call();
                      case _PlaylistItemAction.down:
                        onMoveDown?.call();
                      case _PlaylistItemAction.remove:
                        onRemove?.call();
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: _PlaylistItemAction.up,
                      enabled: !isFirst,
                      child: Text(l10n.moveUp),
                    ),
                    PopupMenuItem(
                      value: _PlaylistItemAction.down,
                      enabled: !isLast,
                      child: Text(l10n.moveDown),
                    ),
                    PopupMenuItem(
                      value: _PlaylistItemAction.remove,
                      child: Text(l10n.removeThisEntry),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

enum _PlaylistItemAction() {
  up,
  down,
  remove,
}
