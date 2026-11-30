import 'dart:async';

import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repository/local_library_repository.dart';
import '../database/app_database.dart' show LocalWatchLaterEntity;
import '../design/design.dart';
import '../l10n/localization_file/app_localizations.dart';
import '../main.dart';

/// 视频卡片「更多」按钮打开的操作面板。
///
/// 平台侧的稍后观看要登录并向平台写数据，本项目是只读客户端，所以这里保存的
/// 是本地条目：与收藏分开存放，清空一个不会带走另一个。
class const VideoActionsSheet({
  super.key,
  required final String sourceId,
  required final VideoModel video,
}) extends StatefulWidget {
  /// 打开面板。`sourceId` 决定本地条目的归属来源。
  static Future<void> show(
    BuildContext context, {
    required String sourceId,
    required VideoModel video,
  }) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => VideoActionsSheet(sourceId: sourceId, video: video),
  );

  @override
  State<VideoActionsSheet> createState() => _VideoActionsSheetState();
}

class _VideoActionsSheetState() extends State<VideoActionsSheet> {
  final _log = Logger('VideoActionsSheet');

  StreamSubscription<List<LocalWatchLaterEntity>>? _watchLaterSub;

  /// null 表示还在读本地状态：读出来之前不给点，免得把「已在列表里」显示成
  /// 「保存」。
  bool? _saved;
  bool _busy = false;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  @override
  void dispose() {
    unawaited(_watchLaterSub?.cancel());
    super.dispose();
  }

  /// 订阅整张稍后观看表，让面板在别的页面改动后自动跟随。
  ///
  /// 面板是常驻路由（切换底部 tab 不会关掉它），只在打开时读一次会让它停在旧
  /// 状态：条目在「稍后观看」里被移除后，面板仍显示「从稍后观看移除」，再点一次
  /// 只是重复一次成功的移除并给出假成功提示。改成订阅后，条目被移除时面板会翻转
  /// 成「保存到稍后观看」，不会再对已移除的条目发起移除。
  void _subscribe() {
    final repository = context.read<LocalLibraryRepository>();
    if (_loadFailed) setState(() => _loadFailed = false);
    unawaited(_watchLaterSub?.cancel());
    _watchLaterSub = repository.watchWatchLater().listen(
      (entries) {
        if (!mounted) return;
        final saved = entries.any(
          (entry) =>
              entry.sourceId == widget.sourceId &&
              entry.originalId == widget.video.id,
        );
        setState(() {
          _saved = saved;
          // 流在初次出错后又恢复时，新的数据才是权威状态：清掉重试视图，
          // 否则面板会一直停在「加载失败」上。
          _loadFailed = false;
        });
      },
      onError: (Object error, StackTrace stackTrace) {
        _log.warning('Failed to read watch later', error, stackTrace);
        if (!mounted) return;
        // 已经读到过值时不要因为一次流错误退回重试视图：那样会盖掉当前条目，
        // 写失败时的错误提示也就没机会显示。只有从未读到值才展示重试。
        if (_saved == null) setState(() => _loadFailed = true);
      },
    );
  }

  Future<void> _toggle() async {
    final saved = _saved;
    if (saved == null || _busy) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final repository = context.read<LocalLibraryRepository>();
    setState(() => _busy = true);
    try {
      await repository.setWatchLater(
        sourceId: widget.sourceId,
        video: widget.video,
        saved: !saved,
      );
    } on Object catch (error, stackTrace) {
      _log.warning('Failed to update watch later', error, stackTrace);
      if (mounted) setState(() => _busy = false);
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.operationFailedRetry)),
      );
      return;
    }
    unawaited(HapticFeedback.selectionClick());
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          saved ? l10n.removedFromWatchLater : l10n.savedToWatchLater,
        ),
      ),
    );
    // 面板已被用户关掉时不要再 pop，否则关的是它下面那一层路由。
    if (!mounted) return;
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final saved = _saved;
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: $styles.insets.md),
            child: Text(
              widget.video.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: $styles.text.bodyBold,
            ),
          ),
          SizedBox(height: $styles.insets.sm),
          if (_loadFailed)
            ListTile(
              leading: const Icon(AppIcons.error),
              title: Text(l10n.loadFailedRetryLater),
              trailing: TextButton(
                onPressed: _subscribe,
                child: Text(l10n.retry),
              ),
            )
          else
            ListTile(
              enabled: saved != null && !_busy,
              leading: Icon(
                saved == true
                    ? AppIcons.watchLaterSelected
                    : AppIcons.watchLater,
              ),
              title: Text(
                saved == true
                    ? l10n.removeFromWatchLater
                    : l10n.saveToWatchLater,
              ),
              onTap: _toggle,
            ),
          SizedBox(height: $styles.insets.sm),
        ],
      ),
    );
  }
}
