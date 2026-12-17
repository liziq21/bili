import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';

import '../../database/app_database.dart';

const _unset = Object();

/// 一条 Feed 条目详情页的状态。
@immutable
final class const FeedEntryDetailState({
  /// 本地订阅到的条目；null 表示还在读库，或条目已被清理（见 [missing]）。
  final FeedEntryEntity? entry,

  /// 是否已收藏。由本地资料库的订阅回流，不做本地乐观更新。
  final bool bookmarked = false,

  /// 是否已加入稍后观看/稍后阅读。同样由订阅回流。
  final bool watchLater = false,

  /// 收藏/稍后观看正在写入：避免连点重复写。
  final bool busy = false,

  /// 最近一次写入失败，页面提示一次后由 [FeedEntryDetailCubit.clearSaveFailed] 清除。
  final bool saveFailed = false,

  /// 条目在本地不存在：来源已被清理，或链接指向的条目早已过期。
  final bool missing = false,
}) extends Equatable {
  bool get loading => entry == null && !missing;

  FeedEntryDetailState copyWith({
    Object? entry = _unset,
    bool? bookmarked,
    bool? watchLater,
    bool? busy,
    bool? saveFailed,
    bool? missing,
  }) => FeedEntryDetailState(
    entry: identical(entry, _unset) ? this.entry : entry as FeedEntryEntity?,
    bookmarked: bookmarked ?? this.bookmarked,
    watchLater: watchLater ?? this.watchLater,
    busy: busy ?? this.busy,
    saveFailed: saveFailed ?? this.saveFailed,
    missing: missing ?? this.missing,
  );

  @override
  List<Object?> get props => [
    entry,
    bookmarked,
    watchLater,
    busy,
    saveFailed,
    missing,
  ];
}
