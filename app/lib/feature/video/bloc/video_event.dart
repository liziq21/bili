part of 'video_bloc.dart';

sealed class const VideoEvent() extends Equatable {
  @override
  List<Object?> get props => [];
}

/// 请求加载视频详情。
///
/// [pageIndex] 为 1 起算的分 P 序号，null 表示默认（第一）分 P；详情里的
/// 章节属于具体分 P，外链按 `?p=` 打开时必须取同一集的章节（#1291）。
final class const LoadVideoDetail(final String id, {final int? pageIndex})
    extends VideoEvent {
  @override
  List<Object?> get props => [id, pageIndex];
}

/// 请求解析当前视频的可播放地址。
///
/// 与 [LoadVideoDetail] 分开，因为两者的失败后果不同：详情失败整页换错误
/// 态，地址失败只是播放器区域显示错误，简介与评论仍可看。
///
/// [pageIndex] 为 1 起算的分 P 序号，null 表示默认（第一）分 P；它只影响
/// 「解析哪一集的地址」，由来源把序号映射成自己的播放标识。
final class const LoadMediaStream(final String id, {final int? pageIndex})
    extends VideoEvent {
  @override
  List<Object?> get props => [id, pageIndex];
}

/// 收藏/取消收藏当前视频。
///
/// 只写本地书签，不涉及平台侧收藏（`docs/product-boundary.md` §3）。
final class const ToggleVideoFavorite() extends VideoEvent;

/// 关注/取消关注当前视频的 UP 主。
///
/// 只写本地订阅，不涉及平台侧关注。
final class const ToggleCreatorSubscribe() extends VideoEvent;

/// 把已解析好的新媒体流写回状态。
///
/// 画质切换时由 UI 层（持有播放会话）完成解析与续接，本事件只负责
/// 更新状态，使播放器画面与画质列表同步到新档位。
final class const MediaStreamChanged(final MediaStream stream)
    extends VideoEvent {
  @override
  List<Object?> get props => [stream];
}

/// 请求把视频加入播放队列。
///
/// 由相关视频卡片等入口触发，解析地址后交给 [MediaPlaybackController.addToQueue]。
final class const QueueAddVideo(final String videoId) extends VideoEvent {
  @override
  List<Object?> get props => [videoId];
}

/// 请求从队列移除指定序号的条目。
final class const QueueRemoveItem(final int index) extends VideoEvent {
  @override
  List<Object?> get props => [index];
}

/// 请求重排队列条目。
final class const QueueReorderItems(final int from, final int to)
    extends VideoEvent {
  @override
  List<Object?> get props => [from, to];
}

/// 请求跳转到队列指定序号。
final class const QueueJumpTo(final int index) extends VideoEvent {
  @override
  List<Object?> get props => [index];
}

/// 请求切换队列播放模式。
final class const QueueSetMode(final PlaybackQueueMode mode)
    extends VideoEvent {
  @override
  List<Object?> get props => [mode];
}

/// 本地内容过滤规则加载或更新。
final class const ContentFilterRulesChanged(final ContentFilterRules rules)
    extends VideoEvent {
  @override
  List<Object?> get props => [rules];
}
