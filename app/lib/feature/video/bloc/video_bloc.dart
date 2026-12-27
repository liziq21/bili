import 'dart:async';

import 'package:data/data.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:model/model.dart';

import '../../../data/repository/video_detail_repository.dart';
import '../../../data/repository/local_library_repository.dart';
import '../../../domain/content_filter_rules.dart';
import '../../../domain/content_filter_rules_repository.dart';
import '../../../player/media_playback_controller.dart';

part 'video_event.dart';
part 'video_state.dart';

class VideoBloc({
  required final VideoDetailRepository _repository,
  final LocalLibraryRepository? _localLibraryRepository,
  final String? _sourceId,

  /// 详情请求的上限时长。没有它，请求一直挂起时页面会永远停在转圈，
  /// 连重试入口都不会出现。
  final Duration detailTimeout = const Duration(seconds: 30),

  /// 本地内容过滤规则入口；relatedVideos 按当前规则计算可见结果。
  final ContentFilterRulesRepository? contentFilterRulesRepository,
}) extends Bloc<VideoEvent, VideoState> {
  this : super(const VideoState()) {
    on<ContentFilterRulesChanged>(_onContentFilterRulesChanged);
    on<LoadVideoDetail>(_onLoadVideoDetail);
    on<LoadMediaStream>(_onLoadMediaStream);
    on<ToggleVideoFavorite>(_onToggleVideoFavorite);
    on<ToggleCreatorSubscribe>(_onToggleCreatorSubscribe);
    on<MediaStreamChanged>(_onMediaStreamChanged);
    on<QueueAddVideo>(_onQueueAddVideo);
    on<QueueRemoveItem>(_onQueueRemoveItem);
    on<QueueReorderItems>(_onQueueReorderItems);
    on<QueueJumpTo>(_onQueueJumpTo);
    on<QueueSetMode>(_onQueueSetMode);

    _filterSubscription = contentFilterRulesRepository?.watch().listen(
      (rules) => add(ContentFilterRulesChanged(rules)),
    );
  }

  final _log = Logger('VideoBloc');
  StreamSubscription<ContentFilterRules>? _filterSubscription;

  void _onContentFilterRulesChanged(
    ContentFilterRulesChanged event,
    Emitter<VideoState> emit,
  ) {
    if (emit.isDone || event.rules == state.contentFilterRules) return;
    emit(state.copyWith(contentFilterRules: event.rules));
  }

  @override
  Future<void> close() async {
    await _filterSubscription?.cancel();
    return super.close();
  }

  /// 最近一次派发的详情/播放请求。同一视频换分 P 也是两次不同的请求，只认
  /// 最后一次：旧请求晚到会覆盖新分 P 的章节与播放地址（#1291）。
  (String, int?)? _detailRequest;
  (String, int?)? _streamRequest;

  Future<void> _onLoadVideoDetail(
    LoadVideoDetail event,
    Emitter<VideoState> emit,
  ) async {
    final request = (event.id, event.pageIndex);
    _detailRequest = request;
    // 换视频时先清掉上一条的详情与播放地址：新请求回来之前，页头否则会继续
    // 显示上一个视频的标题、播放量与版权。同一 id 的重试保留已加载内容。
    // 用 `videoId` 而不是 `videoDetail` 判断：详情失败时 videoDetail 为 null，
    // 按它比较会把「同一 id 的重试」误判成换视频，连已解析成功的播放地址和
    // 它的错误一起清掉。空串表示还没加载过任何视频，不算换视频。
    final switching = state.videoId.isNotEmpty && state.videoId != event.id;
    emit(
      state.copyWith(
        isLoading: true,
        error: null,
        detailFailure: null,
        videoId: event.id,
        videoDetail: switching ? null : _keepVideoDetail,
        mediaStream: switching ? null : _keepMediaStream,
        streamError: switching ? null : _keepStreamError,
        streamFailure: switching ? null : _keepStreamFailure,
      ),
    );
    _log.info('Loading video detail for id: ${event.id}');

    final result = await _loadDetail(event.id, pageIndex: event.pageIndex);
    // 只让最新一次请求写状态：重试、切换视频与换分 P 会重叠，旧请求晚到会
    // 覆盖新结果，界面上就出现上一个视频（或上一个分 P）的详情或错误。
    if (emit.isDone || _detailRequest != request) return;

    switch (result) {
      case Success(:final success):
        var detail = success;
        final local = _localLibraryRepository;
        final sourceId = _sourceId;
        if (local != null && sourceId != null) {
          final isFavorited = await local.isBookmarked(
            sourceId,
            success.video.id,
          );
          final isSubscribed = success.creator == null
              ? false
              : await local.isSubscribed(sourceId, success.creator!.id);
          detail = success.copyWith(
            isFavorited: isFavorited,
            isSubscribed: isSubscribed,
          );
        }
        if (emit.isDone || _detailRequest != request) return;
        emit(
          state.copyWith(
            isLoading: false,
            error: null,
            detailFailure: null,
            videoDetail: detail,
          ),
        );
      case Error(:final error):
        _log.warning('Failed to load video detail', error);
        emit(
          state.copyWith(
            isLoading: false,
            error: error.toString(),
            detailFailure: error,
          ),
        );
    }
  }

  /// 把挂起的请求转成超时错误，让界面回到可重试的错误态。
  Future<Result<VideoDetail, Exception>> _loadDetail(
    String id, {
    int? pageIndex,
  }) async {
    try {
      return await _repository
          .getVideoDetail(id, pageIndex: pageIndex)
          .timeout(detailTimeout);
    } on TimeoutException {
      _log.warning('Timed out loading video detail for id: $id');
      return Result.error(
        TimeoutException('video detail request timed out', detailTimeout),
      );
    }
  }

  Future<void> _onLoadMediaStream(
    LoadMediaStream event,
    Emitter<VideoState> emit,
  ) async {
    final request = (event.id, event.pageIndex);
    _streamRequest = request;
    emit(state.copyWith(streamError: null, streamFailure: null));
    _log.info('Loading media stream for id: ${event.id}');

    final result = await _repository.getMediaStream(
      event.id,
      pageIndex: event.pageIndex,
    );
    if (emit.isDone || _streamRequest != request) return;
    switch (result) {
      case Success(:final success):
        emit(state.copyWith(mediaStream: success, streamFailure: null));
      case Error(:final error):
        _log.warning('Failed to load media stream', error);
        emit(
          state.copyWith(streamError: error.toString(), streamFailure: error),
        );
    }
  }

  /// 收藏 = 写本地书签，只写本地。
  ///
  /// 平台侧收藏是写操作，不在产品范围内（`docs/product-boundary.md` §3），
  /// 本地收藏与平台收藏不是同一件事。没有本地仓库（或没有来源标识）就没有
  /// 可写的地方：此时不做乐观更新，也不退回远端写——乐观更新后必然失败回滚
  /// 只会让按钮闪一下再变回去；改为上报「本地能力不可用」，让用户知道操作
  /// 没有落地。
  Future<void> _onToggleVideoFavorite(
    ToggleVideoFavorite event,
    Emitter<VideoState> emit,
  ) async {
    final detail = state.videoDetail;
    if (detail == null) return;
    _clearActionFailure(emit);
    final local = _localLibraryRepository;
    final sourceId = _sourceId;
    if (local == null || sourceId == null) {
      _log.warning('Favorite rejected: no local library for this source');
      emit(
        state.copyWith(
          actionFailure: VideoActionFailure.localLibraryUnavailable,
        ),
      );
      return;
    }

    // `favoriteCount` 是来源给出的平台收藏数，本地书签不改变它：跟着 +1 会
    // 把「我在本机收藏了」显示成平台侧的收藏总数变化。
    final updatedDetail = detail.copyWith(isFavorited: !detail.isFavorited);

    emit(state.copyWith(videoDetail: updatedDetail, actionFailure: null));

    final result = await _setLocalBookmark(local, sourceId, updatedDetail);
    // 乐观更新已经上屏，写失败必须回滚：否则界面停在一个从未被持久化的状态上，
    // 且没有任何迹象告诉用户它没生效。
    switch (result) {
      case Success():
        break;
      case Error(:final error):
        _log.warning('Failed to toggle favorite', error);
        emit(
          state.copyWith(
            videoDetail: detail,
            actionFailure: VideoActionFailure.favorite,
          ),
        );
    }
  }

  /// 关注 = 写本地订阅，只写本地。
  ///
  /// 平台侧关注是写操作，不在产品范围内（`docs/product-boundary.md` §3）。
  /// 缺少本地仓库时的处理理由同 [_onToggleVideoFavorite]。
  Future<void> _onToggleCreatorSubscribe(
    ToggleCreatorSubscribe event,
    Emitter<VideoState> emit,
  ) async {
    final detail = state.videoDetail;
    if (detail == null || detail.creator == null) return;
    _clearActionFailure(emit);
    final local = _localLibraryRepository;
    final sourceId = _sourceId;
    if (local == null || sourceId == null) {
      _log.warning('Subscribe rejected: no local library for this source');
      emit(
        state.copyWith(
          actionFailure: VideoActionFailure.localLibraryUnavailable,
        ),
      );
      return;
    }

    final updatedDetail = detail.copyWith(isSubscribed: !detail.isSubscribed);

    emit(state.copyWith(videoDetail: updatedDetail, actionFailure: null));

    final result = await _setLocalSubscription(local, sourceId, updatedDetail);
    // 回滚理由同 [_onToggleVideoFavorite]
    switch (result) {
      case Success():
        break;
      case Error(:final error):
        _log.warning('Failed to toggle subscribe', error);
        emit(
          state.copyWith(
            videoDetail: detail,
            actionFailure: VideoActionFailure.follow,
          ),
        );
    }
  }

  /// 清掉上一次的失败类别，让同类失败连续出现时也能再提示一次。
  ///
  /// [VideoState] 是 Equatable：连续 emit 相同的 `actionFailure` 会被 Cubit 丢弃，
  /// `BlocListener.listenWhen` 因此收不到第二次变化，用户连点两次只看到第一次的
  /// 提示。先清空再上报，第二次点击才有可观察的状态变化。上一次没有失败时这条
  /// emit 与当前状态相等，会被 Cubit 直接丢弃，不产生额外重建。
  void _clearActionFailure(Emitter<VideoState> emit) {
    if (state.actionFailure != null) {
      emit(state.copyWith(actionFailure: null));
    }
  }

  /// 只更新媒体流，不触发解析：解析与续接由持有播放会话的 UI 层完成。
  void _onMediaStreamChanged(
    MediaStreamChanged event,
    Emitter<VideoState> emit,
  ) {
    emit(
      state.copyWith(
        mediaStream: event.stream,
        streamError: null,
        streamFailure: null,
      ),
    );
  }

  Future<Result<void, Exception>> _setLocalBookmark(
    LocalLibraryRepository repository,
    String sourceId,
    VideoDetail updatedDetail,
  ) async {
    try {
      await repository.setBookmark(
        sourceId: sourceId,
        video: updatedDetail.video,
        bookmarked: updatedDetail.isFavorited,
      );
      return const Result.success(null);
    } on Exception catch (error) {
      return Result.error(error);
    }
  }

  Future<Result<void, Exception>> _setLocalSubscription(
    LocalLibraryRepository repository,
    String sourceId,
    VideoDetail updatedDetail,
  ) async {
    try {
      final creator = updatedDetail.creator;
      if (creator == null) return const Result.success(null);
      await repository.setSubscription(
        sourceId: sourceId,
        creator: creator,
        subscribed: updatedDetail.isSubscribed,
      );
      return const Result.success(null);
    } on Exception catch (error) {
      return Result.error(error);
    }
  }

  /// 请求把视频加入播放队列。
  Future<void> _onQueueAddVideo(
    QueueAddVideo event,
    Emitter<VideoState> emit,
  ) async {
    // 解析地址后交给播放层，由 MediaPlaybackController.addToQueue 处理。
    // 这里只负责触发解析；解析结果在 UI 层通过 MediaPlaybackController 回调处理。
    _log.info('Queue add video: ${event.videoId}');
  }

  /// 请求从队列移除指定序号的条目。
  void _onQueueRemoveItem(QueueRemoveItem event, Emitter<VideoState> emit) {
    _log.info('Queue remove item: ${event.index}');
  }

  /// 请求重排队列条目。
  void _onQueueReorderItems(QueueReorderItems event, Emitter<VideoState> emit) {
    _log.info('Queue reorder: ${event.from} -> ${event.to}');
  }

  /// 请求跳转到队列指定序号。
  void _onQueueJumpTo(QueueJumpTo event, Emitter<VideoState> emit) {
    _log.info('Queue jump to: ${event.index}');
  }

  /// 请求切换队列播放模式。
  void _onQueueSetMode(QueueSetMode event, Emitter<VideoState> emit) {
    _log.info('Queue set mode: ${event.mode}');
  }
}
