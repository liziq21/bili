import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/localization_file/app_localizations.dart';
import 'media_history_cubit.dart';

/// 清空全部历史：先确认再删，删除后给出可感知的结果提示
///
/// 清空不可撤销，所以确认对话框是唯一入口，不提供「长按一次就清空」的快捷路径。
Future<void> confirmClearHistory(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final cubit = context.read<MediaHistoryCubit>();
  // 对话框与删除都会让发起调用的 context 退出树（列表清空后整段重建），
  // messenger 必须先取好，否则提示发不出去。
  final messenger = ScaffoldMessenger.of(context);
  unawaited(HapticFeedback.mediumImpact());
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n?.clearWatchHistoryConfirm ?? 'Clear all watch history?'),
      content: Text(
        l10n?.clearWatchHistoryMessage ??
            'This removes every entry from your watch history. '
                'The action cannot be undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n?.cancel ?? 'Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n?.delete ?? 'Delete'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  final cleared = await cubit.clearAll();
  if (!cleared) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(l10n?.watchHistoryCleared ?? 'Watch history cleared'),
      ),
    );
}

/// 删除单条历史：确认后删库并提示
///
/// 长按而不是常驻删除按钮：历史行是回看入口，误触删除的代价比多点一次长按高。
Future<void> confirmDeleteHistoryItem(
  BuildContext context,
  MediaHistoryItem item,
) async {
  final l10n = AppLocalizations.of(context);
  final cubit = context.read<MediaHistoryCubit>();
  // 删除后这一行本身就从树里消失，发起调用的 context 随即失效。
  final messenger = ScaffoldMessenger.of(context);
  unawaited(HapticFeedback.mediumImpact());
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        l10n?.deleteHistoryItemConfirm(item.video.title) ??
            'Delete "${item.video.title}" from history?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n?.cancel ?? 'Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n?.delete ?? 'Delete'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  final removed = await cubit.removeItem(item);
  if (!removed) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(l10n?.historyItemRemoved ?? 'Removed from history'),
      ),
    );
}
