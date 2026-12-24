import 'dart:async';

import 'package:data/data.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:model/model.dart';

import '../../../data/repository/video_comment_repository.dart';

part 'video_comment_event.dart';
part 'video_comment_state.dart';

class VideoCommentBloc({
  required final VideoCommentRepository _repository,

  /// 首屏评论请求的上限时长；挂起的请求否则会让评论区永远停在转圈。
  final Duration loadTimeout = const Duration(seconds: 30),
}) extends Bloc<VideoCommentEvent, VideoCommentState> {
  this : super(const VideoCommentState()) {
    on<LoadVideoComments>(_onLoadVideoComments);
    on<FetchNextCommentPage>(_onFetchNextCommentPage);
    on<ToggleCommentReplies>(_onToggleCommentReplies);
    on<FetchNextCommentRepliesPage>(_onFetchNextCommentRepliesPage);
  }

  final _log = Logger('VideoCommentBloc');
  int _loadGeneration = 0;

  /// 透出仓库的二级回复能力，供评论列表决定是否渲染「查看回复」入口。
  // 只读能力透出，不产生状态变化；改成事件无法把能力同步给 build。
  // ignore: avoid_public_bloc_methods
  bool get supportsReplies => _repository.supportsReplies;

  Future<void> _onLoadVideoComments(
    LoadVideoComments event,
    Emitter<VideoCommentState> emit,
  ) async {
    final generation = ++_loadGeneration;
    emit(
      state.copyWith(
        isLoading: true,
        error: null,
        failure: null,
        videoId: event.videoId,
        currentPage: 1,
        comments: const [],
        replyStates: const {},
      ),
    );

    _log.info('Loading comments for videoId: ${event.videoId}');
    Result<Page<VideoComment>, Exception> result;
    try {
      result = await _repository
          .getVideoComments(event.videoId, page: 1)
          .timeout(loadTimeout);
    } on TimeoutException {
      _log.warning('Timed out loading comments for videoId: ${event.videoId}');
      result = Result.error(
        TimeoutException('comment request timed out', loadTimeout),
      );
    }

    if (generation != _loadGeneration || state.videoId != event.videoId) {
      return;
    }

    switch (result) {
      case Success(:final success):
        emit(
          state.copyWith(
            isLoading: false,
            failure: null,
            comments: success.data,
            currentPage: 1,
            totalPages: success.totalPages,
            hasMore: 1 < success.totalPages,
            replyStates: _replyStatesFor(success.data),
          ),
        );
      case Error(:final error):
        _log.warning('Failed to load comments', error);
        emit(
          state.copyWith(
            isLoading: false,
            error: error.toString(),
            failure: error,
          ),
        );
    }
  }

  Future<void> _onFetchNextCommentPage(
    FetchNextCommentPage event,
    Emitter<VideoCommentState> emit,
  ) async {
    if (state.isLoadingMore || !state.hasMore) return;

    final generation = _loadGeneration;
    final videoId = state.videoId;
    final nextPage = state.currentPage + 1;
    emit(state.copyWith(isLoadingMore: true));

    final result = await _repository.getVideoComments(
      state.videoId,
      page: nextPage,
    );

    if (generation != _loadGeneration || state.videoId != videoId) return;

    switch (result) {
      case Success(:final success):
        emit(
          state.copyWith(
            isLoadingMore: false,
            comments: [...state.comments, ...success.data],
            currentPage: nextPage,
            totalPages: success.totalPages,
            hasMore: nextPage < success.totalPages,
            replyStates: _mergeReplyStates(
              state.replyStates,
              _replyStatesFor(success.data),
            ),
          ),
        );
      case Error(:final error):
        _log.warning('Failed to fetch next comment page', error);
        if (error is PaginationChainBrokenFailure) {
          // 续页令牌已不可达（评论首屏刷新或另一个实例替换了链）：同一页重试
          // 永远不会成功，结束这条链并保留已加载评论，刷新首屏即可重建。
          emit(state.copyWith(isLoadingMore: false, hasMore: false));
        } else if (error is CommentsClosedFailure) {
          // 评论区在分页过程中被关闭：停止继续请求，并切到关闭空态，避免
          // hasMore 仍为 true 时用户再次滚动触发注定失败的请求。
          emit(
            state.copyWith(
              isLoadingMore: false,
              hasMore: false,
              error: error.toString(),
              failure: error,
            ),
          );
        } else {
          emit(state.copyWith(isLoadingMore: false));
        }
    }
  }

  Future<void> _onToggleCommentReplies(
    ToggleCommentReplies event,
    Emitter<VideoCommentState> emit,
  ) async {
    final current = state.replyStates[event.commentId];
    if (current == null) return;

    final isExpanded = !current.isExpanded;
    emit(
      state.copyWith(
        replyStates: {
          ...state.replyStates,
          event.commentId: current.copyWith(isExpanded: isExpanded),
        },
      ),
    );

    if (isExpanded &&
        !current.isLoading &&
        (!current.hasLoaded || current.error != null)) {
      add(FetchNextCommentRepliesPage(event.commentId));
    }
  }

  Future<void> _onFetchNextCommentRepliesPage(
    FetchNextCommentRepliesPage event,
    Emitter<VideoCommentState> emit,
  ) async {
    final current = state.replyStates[event.commentId];
    if (current == null || current.isLoading || !current.hasMore) return;

    final generation = _loadGeneration;
    final videoId = state.videoId;
    final nextPage = current.hasLoaded ? current.currentPage + 1 : 1;
    emit(
      state.copyWith(
        replyStates: {
          ...state.replyStates,
          event.commentId: current.copyWith(
            isExpanded: true,
            isLoading: true,
            error: null,
          ),
        },
      ),
    );

    final result = await _repository.getVideoCommentReplies(
      state.videoId,
      event.commentId,
      page: nextPage,
    );

    if (generation != _loadGeneration || state.videoId != videoId) return;

    switch (result) {
      case Success(:final success):
        final loaded = state.replyStates[event.commentId] ?? current;
        emit(
          state.copyWith(
            replyStates: {
              ...state.replyStates,
              event.commentId: loaded.copyWith(
                isLoading: false,
                hasLoaded: true,
                currentPage: success.number,
                totalPages: success.totalPages,
                replies: _mergeReplies(loaded.replies, success.data),
                error: null,
                failure: null,
                isTerminal: false,
              ),
            },
          ),
        );
      case Error(:final error):
        _log.warning('Failed to fetch comment replies', error);
        final loaded = state.replyStates[event.commentId] ?? current;
        emit(
          state.copyWith(
            replyStates: {
              ...state.replyStates,
              event.commentId: loaded.copyWith(
                isLoading: false,
                error: error.toString(),
                failure: error,
                isTerminal: error is CommentsClosedFailure,
              ),
            },
          ),
        );
    }
  }

  static Map<String, VideoCommentReplyState> _replyStatesFor(
    Iterable<VideoComment> comments,
  ) {
    return {
      for (final comment in comments)
        if (comment.replyCount > 0 || comment.replies.isNotEmpty)
          comment.id: VideoCommentReplyState(replies: comment.replies),
    };
  }

  static Map<String, VideoCommentReplyState> _mergeReplyStates(
    Map<String, VideoCommentReplyState> existing,
    Map<String, VideoCommentReplyState> incoming,
  ) {
    final merged = {...existing};
    for (final entry in incoming.entries) {
      merged.putIfAbsent(entry.key, () => entry.value);
    }
    return merged;
  }

  static List<VideoComment> _mergeReplies(
    List<VideoComment> existing,
    List<VideoComment> incoming,
  ) {
    final merged = <VideoComment>[];
    final seen = <String>{};
    for (final reply in [...existing, ...incoming]) {
      if (seen.add(reply.id)) merged.add(reply);
    }
    return merged;
  }
}
