import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:data/data.dart';
import 'package:logging/logging.dart';

import '../../data/repository/local_library_repository.dart';
import '../../database/app_database.dart';
import '../../database/dao/feed_dao.dart';
import 'feed_entry_detail_state.dart';

export 'feed_entry_detail_state.dart';

/// 一条 Feed 条目的详情：本地读状态、收藏与稍后观看。
///
/// 条目按「来源 + 频道 + 条目」三段标识订阅本地库：统一 Feed 里不同来源可能
/// 有相同的原始 id，只用 id 取条目会读到别人的内容。收藏与稍后观看复用本地
/// 资料库的 Repository，与资料库页读写同一份数据，页面因此不需要知道 Drift
/// 实体。
class FeedEntryDetailCubit({
  required final FeedDao feedDao,
  required final LocalLibraryRepository library,
  required final String sourceId,
  required final String channelId,
  required final String entryId,
}) extends Cubit<FeedEntryDetailState> {
  this
    : _feedDao = feedDao,
      _library = library,
      _sourceId = sourceId,
      _channelId = channelId,
      _entryId = entryId,
      super(const FeedEntryDetailState()) {
    _subscriptions = [
      _feedDao
          .watchEntry(_sourceId, _channelId, _entryId)
          .listen(_onEntry, onError: _onStreamError),
      _library
          .watchBookmarked(_sourceId, _entryId)
          .listen(
            (bookmarked) => _emit(bookmarked: bookmarked),
            onError: _onStreamError,
          ),
      _library
          .watchInWatchLater(_sourceId, _entryId)
          .listen((saved) => _emit(watchLater: saved), onError: _onStreamError),
    ];
  }

  final FeedDao _feedDao;
  final LocalLibraryRepository _library;
  final String _sourceId;
  final String _channelId;
  final String _entryId;
  final _log = Logger('FeedEntryDetailCubit');

  /// 自动标记已读只做一次。用户主动改回未读后，条目流的下一帧仍带着新的
  /// 未读状态，若每帧都补标记，手动改回会被立刻撤销。
  bool _autoReadPending = true;

  late final List<StreamSubscription<Object?>> _subscriptions;

  /// 打开详情即按统一规则标记已读：视频由 Feed 页在跳转前标记，文章/图文
  /// 走这里，从深链直接进来也会补上。
  void _onEntry(FeedEntryEntity? entry) {
    if (isClosed) return;
    if (entry == null) {
      emit(state.copyWith(entry: null, missing: true));
      return;
    }
    emit(state.copyWith(entry: entry, missing: false));
    if (!entry.isRead && _autoReadPending) {
      _autoReadPending = false;
      unawaited(_markRead());
    }
  }

  /// 本地查询流报错时页面停在最后一帧已知状态，不让异常冒成未捕获错误。
  /// 首帧就失败时还没有「已知状态」，按条目不可用收尾，否则页面会一直转圈。
  void _onStreamError(Object error, StackTrace stackTrace) {
    _log.warning('Local read failed for $_entryId', error, stackTrace);
    if (state.entry == null && !isClosed) {
      emit(state.copyWith(missing: true));
    }
  }

  Future<void> _markRead() async {
    try {
      await _feedDao.markAsRead(_sourceId, _channelId, _entryId);
    } on Object catch (error, stackTrace) {
      // 读状态写失败只影响未读角标，不影响正在阅读的内容。
      _log.warning('Failed to mark $_entryId read', error, stackTrace);
    }
  }

  /// 手动改回未读：保留与 Feed 条目菜单一致的返回能力。
  Future<void> markUnread() async {
    _autoReadPending = false;
    try {
      await _feedDao.markAsUnread(_sourceId, _channelId, _entryId);
    } on Object catch (error, stackTrace) {
      _log.warning('Failed to mark $_entryId unread', error, stackTrace);
    }
  }

  Future<void> setBookmarked(bool bookmarked) => _write(
    (video) => _library.setBookmark(
      sourceId: _sourceId,
      video: video,
      bookmarked: bookmarked,
    ),
  );

  Future<void> setWatchLater(bool saved) => _write(
    (video) =>
        _library.setWatchLater(sourceId: _sourceId, video: video, saved: saved),
  );

  void clearSaveFailed() => _emit(saveFailed: false);

  /// 写入收藏/稍后观看。成功后状态由资料库的订阅回流，不在这里乐观翻转，
  /// 免得写失败时界面显示成已保存。
  Future<void> _write(Future<void> Function(VideoModel video) action) async {
    final entry = state.entry;
    if (entry == null || state.busy) return;
    emit(state.copyWith(busy: true, saveFailed: false));
    try {
      await action(_videoFor(entry));
    } on Object catch (error, stackTrace) {
      _log.warning('Failed to save $_entryId', error, stackTrace);
      _emit(busy: false, saveFailed: true);
      return;
    }
    _emit(busy: false);
  }

  /// 本地资料库按 `VideoModel` 存储条目快照；Feed 条目字段一一对应。
  VideoModel _videoFor(FeedEntryEntity entry) => VideoModel(
    id: entry.entryId,
    title: entry.title,
    url: entry.url,
    thumbnailUrl: entry.thumbnailUrl,
    creatorProfileId: entry.creatorProfileId ?? entry.channelId,
    creatorProfileName: entry.creatorProfileName,
    uploadDate: entry.publishedAt,
  );

  void _emit({
    bool? bookmarked,
    bool? watchLater,
    bool? busy,
    bool? saveFailed,
  }) {
    if (isClosed) return;
    emit(
      state.copyWith(
        bookmarked: bookmarked,
        watchLater: watchLater,
        busy: busy,
        saveFailed: saveFailed,
      ),
    );
  }

  @override
  Future<void> close() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    return super.close();
  }
}
