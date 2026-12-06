part of 'video_comment_bloc.dart';

class const _VideoCommentErrorSentinel();

class const _VideoCommentFailureSentinel();

const _keepVideoCommentError = _VideoCommentErrorSentinel();
const _keepVideoCommentReplyError = _VideoCommentErrorSentinel();
const _keepVideoCommentFailure = _VideoCommentFailureSentinel();
const _keepVideoCommentReplyFailure = _VideoCommentFailureSentinel();

@immutable
class const VideoCommentReplyState({
  final List<VideoComment> replies = const [],
  final bool isExpanded = false,
  final bool isLoading = false,
  final bool hasLoaded = false,
  final int currentPage = 0,
  final int totalPages = 1,
  final String? error,

  /// 回复加载失败时的原始异常对象。
  ///
  /// [error] 只保留脱敏后的文案，类型信息在字符串化时丢失；界面要靠这个原始
  /// 对象区分「评论区已关闭」等永久状态，避免给出永远失败的重试。
  final Object? failure,

  /// 永久失败（如评论区被关闭）后不再分页，避免滚动或重新展开触发无效请求。
  final bool isTerminal = false,
}) extends Equatable {
  bool get hasMore => !isTerminal && (!hasLoaded || currentPage < totalPages);

  VideoCommentReplyState copyWith({
    List<VideoComment>? replies,
    bool? isExpanded,
    bool? isLoading,
    bool? hasLoaded,
    int? currentPage,
    int? totalPages,
    Object? error = _keepVideoCommentReplyError,
    Object? failure = _keepVideoCommentReplyFailure,
    bool? isTerminal,
  }) {
    return VideoCommentReplyState(
      replies: replies ?? this.replies,
      isExpanded: isExpanded ?? this.isExpanded,
      isLoading: isLoading ?? this.isLoading,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      currentPage: currentPage ?? this.currentPage,
      totalPages: totalPages ?? this.totalPages,
      error: identical(error, _keepVideoCommentReplyError)
          ? this.error
          : error as String?,
      failure: identical(failure, _keepVideoCommentReplyFailure)
          ? this.failure
          : failure,
      isTerminal: isTerminal ?? this.isTerminal,
    );
  }

  @override
  List<Object?> get props => [
    replies,
    isExpanded,
    isLoading,
    hasLoaded,
    currentPage,
    totalPages,
    error,
    failure,
    isTerminal,
  ];
}

@immutable
class const VideoCommentState({
  final bool isLoading = false,
  final bool isLoadingMore = false,
  final String? error,

  /// 首屏评论加载失败时的原始异常对象。
  ///
  /// [error] 只保留脱敏后的文案，类型信息在字符串化时丢失；界面要靠这个原始
  /// 对象区分「风控/限流」与普通失败（[RateLimitedFailure]），并把它作为冷却
  /// 计数的失败身份。只用于分类与冷却，绝不直接展示。
  final Object? failure,
  final List<VideoComment> comments = const [],
  final int currentPage = 1,
  final int totalPages = 1,
  final bool hasMore = false,
  final String videoId = '',
  final Map<String, VideoCommentReplyState> replyStates = const {},
}) extends Equatable {
  VideoCommentState copyWith({
    bool? isLoading,
    bool? isLoadingMore,
    Object? error = _keepVideoCommentError,
    Object? failure = _keepVideoCommentFailure,
    List<VideoComment>? comments,
    int? currentPage,
    int? totalPages,
    bool? hasMore,
    String? videoId,
    Map<String, VideoCommentReplyState>? replyStates,
  }) {
    return VideoCommentState(
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      error: identical(error, _keepVideoCommentError)
          ? this.error
          : error as String?,
      failure: identical(failure, _keepVideoCommentFailure)
          ? this.failure
          : failure,
      comments: comments ?? this.comments,
      currentPage: currentPage ?? this.currentPage,
      totalPages: totalPages ?? this.totalPages,
      hasMore: hasMore ?? this.hasMore,
      videoId: videoId ?? this.videoId,
      replyStates: replyStates == null
          ? this.replyStates
          : Map.unmodifiable(replyStates),
    );
  }

  @override
  List<Object?> get props => [
    isLoading,
    isLoadingMore,
    error,
    failure,
    comments,
    currentPage,
    totalPages,
    hasMore,
    videoId,
    replyStates,
  ];
}
