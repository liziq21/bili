part of 'video_bloc.dart';

/// 本地写操作失败的类别。
///
/// 存类别而不是文案：面向用户的提示必须来自 ARB，由 UI 层用
/// `AppLocalizations` 渲染。把 `String` 换成枚举也让「写一段
/// 英文再原样渲染」在类型上不再可能。
enum VideoActionFailure() {
  favorite,
  follow,

  /// 没有可写的本地仓库（或来源标识）：收藏/关注无处落地，操作未执行。
  localLibraryUnavailable,
}

/// 区分「不传」与「显式置空」：详情、播放地址与写操作各自 emit，
/// 任何一次 emit 都不该顺手清掉另一方刚记下的失败原因。
class const _VideoErrorSentinel();

const _keepError = _VideoErrorSentinel();
const _keepVideoDetail = _VideoErrorSentinel();
const _keepMediaStream = _VideoErrorSentinel();
const _keepActionFailure = _VideoErrorSentinel();
const _keepStreamError = _VideoErrorSentinel();
const _keepDetailFailure = _VideoErrorSentinel();
const _keepStreamFailure = _VideoErrorSentinel();

class const VideoState({
  final bool isLoading = false,

  /// 当前请求的视频 id。
  ///
  /// 失败态里 [videoDetail] 仍是 null，重试按钮只能靠它重新发起
  /// [LoadVideoDetail]；没有它，错误态就是一个无法自救的死角。
  final String videoId = '',

  /// 加载视频详情失败的原因。渲染侧据此把整页换成「加载失败，请重试」
  final String? error,

  /// 详情加载失败的原始异常对象。
  ///
  /// [error] 是脱敏后的展示来源，`toString()` 之后类型已丢失；界面要区分
  /// 风控/限流与普通失败时只能看这个字段（见 `RateLimitedFailure`）。
  final Exception? detailFailure,

  /// 收藏/关注本地写失败的类别。
  ///
  /// 与 [error] 分开是因为二者的渲染后果不同：加载失败页面上还没有任何内容可
  /// 展示，整页替换合理；写失败时详情已在屏上，把它并入 [error] 会把整页顶掉，
  /// 用户看到的是「视频加载失败」——与刚发生的写操作毫无关系。写失败只回滚本次
  /// 乐观更新并提示一句，详情继续留在屏上。
  final VideoActionFailure? actionFailure,

  final VideoDetail? videoDetail,

  /// 当前视频的可播放地址。
  ///
  /// 与 [videoDetail] 分开：详情可以无地址（某些源只给元信息），地址也可以
  /// 在详情之后单独到达。null 表示尚未取得，不区分原因——失败原因在
  /// [streamError] 里。
  final MediaStream? mediaStream,

  /// 解析播放地址失败的原因。
  ///
  /// 与 [error] 分开，理由同 [actionFailure]：播放地址失败只该影响播放器区域，
  /// 并入 [error] 会把已加载成功的简介与评论一起顶掉。
  final String? streamError,

  /// 播放地址解析失败的原始异常对象，用途同 [detailFailure]。
  final Exception? streamFailure,

  /// 本地内容过滤规则，用于计算相关推荐的可见条目（#1268）。
  final ContentFilterRules contentFilterRules = ContentFilterRules.empty,
}) extends Equatable {
  VideoState copyWith({
    bool? isLoading,
    String? videoId,
    Object? error = _keepError,
    Object? detailFailure = _keepDetailFailure,
    Object? actionFailure = _keepActionFailure,
    Object? videoDetail = _keepVideoDetail,
    Object? mediaStream = _keepMediaStream,
    Object? streamError = _keepStreamError,
    Object? streamFailure = _keepStreamFailure,
    ContentFilterRules? contentFilterRules,
  }) {
    return VideoState(
      isLoading: isLoading ?? this.isLoading,
      videoId: videoId ?? this.videoId,
      error: identical(error, _keepError) ? this.error : error as String?,
      detailFailure: identical(detailFailure, _keepDetailFailure)
          ? this.detailFailure
          : detailFailure as Exception?,
      actionFailure: identical(actionFailure, _keepActionFailure)
          ? this.actionFailure
          : actionFailure as VideoActionFailure?,
      videoDetail: identical(videoDetail, _keepVideoDetail)
          ? this.videoDetail
          : videoDetail as VideoDetail?,
      mediaStream: identical(mediaStream, _keepMediaStream)
          ? this.mediaStream
          : mediaStream as MediaStream?,
      streamError: identical(streamError, _keepStreamError)
          ? this.streamError
          : streamError as String?,
      streamFailure: identical(streamFailure, _keepStreamFailure)
          ? this.streamFailure
          : streamFailure as Exception?,
      contentFilterRules: contentFilterRules ?? this.contentFilterRules,
    );
  }

  @override
  List<Object?> get props => [
    isLoading,
    videoId,
    error,
    detailFailure,
    actionFailure,
    videoDetail,
    mediaStream,
    streamError,
    streamFailure,
    contentFilterRules,
  ];
}
