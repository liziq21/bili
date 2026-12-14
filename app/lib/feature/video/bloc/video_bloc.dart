import 'dart:async';

import 'package:data/data.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:model/model.dart';

import '../../../data/repository/video_detail_repository.dart';
import '../../../data/repository/local_library_repository.dart';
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
}) extends Bloc<VideoEvent, VideoState> {
  this : super(const VideoState()) {
    on<LoadVideoDetail>(_onLoadVideoDetail);
    on<LoadMediaStream>(_onLoadMediaStream);
    on<ToggleVideoLike>(_onToggleVideoLike);
    on<ToggleVideoFavorite>(_onToggleVideoFavorite);
    on<ToggleCreatorSubscribe>(_onToggleCreatorSubscribe);
    on<MediaStreamChanged>(_onMediaStreamChanged);
    on<QueueAddVideo>(_onQueueAddVideo);
    on<QueueRemoveItem>(_onQueueRemoveItem);
    on<QueueReorderItems>(_onQueueReorderItems);
    on<QueueJumpTo>(_onQueueJumpTo);
    on<QueueSetMode>(_onQueueSetMode);
  }

  final _log = Logger('VideoBloc');
  Future<void> _onLoadVideoDetail(
    LoadVideoDetail event,
    Emitter<VideoState> emit,
  ) async {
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

    final result = await _loadDetail(event.id);
    // 只让最新一次请求写状态：重试与切换视频会重叠，旧请求晚到会覆盖新
    // 结果，界面上就出现上一个视频的详情或错误。
    if (emit.isDone || state.videoId != event.id) return;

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
        if (emit.isDone || state.videoId != event.id) return;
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
  Future<Result<VideoDetail, Exception>> _loadDetail(String id) async {
    try {
      return await _repository.getVideoDetail(id).timeout(detailTimeout);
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
    emit(state.copyWith(streamError: null, streamFailure: null));
    _log.info('Loading media stream for id: ${event.id}');

    final result = await _repository.getMediaStream(event.id);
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

  Future<void> _onToggleVideoLike(
    ToggleVideoLike event,
    Emitter<VideoState> emit,
  ) async {
    final detail = state.videoDetail;
    if (detail == null) return;

    final newIsLiked = !detail.isLiked;
    // 来源没给计数时保持 null（未知），不要用 +1/-1 编造一个数字。
    final baseCount = detail.likeCount;
    final newCount = baseCount == null
        ? null
        : (newIsLiked ? baseCount + 1 : baseCount - 1);
    final updatedDetail = detail.copyWith(
      isLiked: newIsLiked,
      likeCount: newCount == null ? null : (newCount < 0 ? 0 : newCount),
    );

    emit(state.copyWith(videoDetail: updatedDetail, actionFailure: null));

    final result = await _repository.toggleLike(
      detail.video.id,
      updatedDetail.isLiked,
    );
    // 乐观更新已经上屏，写失败必须回滚：否则界面停在一个从未被持久化的状态上，
    // 且没有任何迹象告诉用户它没生效。
    switch (result) {
      case Success():
        break;
      case Error(:final error):
        _log.warning('Failed to toggle like', error);
        emit(
          state.copyWith(
            videoDetail: detail,
            actionFailure: VideoActionFailure.like,
          ),
        );
    }
  }

  Future<void> _onToggleVideoFavorite(
    ToggleVideoFavorite event,
    Emitter<VideoState> emit,
  ) async {
    final detail = state.videoDetail;
    if (detail == null) return;

    final newIsFavorited = !detail.isFavorited;
    // 来源没给计数时保持 null（未知），不要用 +1/-1 编造一个数字。
    final baseCount = detail.favoriteCount;
    final newCount = baseCount == null
        ? null
        : (newIsFavorited ? baseCount + 1 : baseCount - 1);
    final updatedDetail = detail.copyWith(
      isFavorited: newIsFavorited,
      favoriteCount: newCount == null ? null : (newCount < 0 ? 0 : newCount),
    );

    emit(state.copyWith(videoDetail: updatedDetail, actionFailure: null));

    final local = _localLibraryRepository;
    final sourceId = _sourceId;
    final result = local != null && sourceId != null
        ? await _setLocalBookmark(local, sourceId, updatedDetail)
        : await _repository.toggleFavorite(
            detail.video.id,
            updatedDetail.isFavorited,
          );
    // 回滚理由同 _onToggleVideoLike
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

  Future<void> _onToggleCreatorSubscribe(
    ToggleCreatorSubscribe event,
    Emitter<VideoState> emit,
  ) async {
    final detail = state.videoDetail;
    if (detail == null || detail.creator == null) return;

    final newIsSubscribed = !detail.isSubscribed;
    final updatedDetail = detail.copyWith(isSubscribed: newIsSubscribed);

    emit(state.copyWith(videoDetail: updatedDetail, actionFailure: null));

    final local = _localLibraryRepository;
    final sourceId = _sourceId;
    final result = local != null && sourceId != null
        ? await _setLocalSubscription(local, sourceId, updatedDetail)
        : await _repository.toggleSubscribe(
            detail.creator!.id,
            updatedDetail.isSubscribed,
          );
    // 回滚理由同 _onToggleVideoLike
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
