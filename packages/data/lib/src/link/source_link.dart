import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';

/// 站内可导航目标：一种内容类型加来源自己的内容 ID。
///
/// 目标刻意不带 `sourceId`，也不带路由路径：来源由静态注册它的
/// `MediaSourceDefinition` 决定，解析器无法把链接导向另一个来源（ADR-0002）。
@immutable
sealed class const SourceLinkTarget(
  /// 来源内的内容 ID（BV 号、创作者 mid、房间号、播放列表 ID），非空。
  final String id,
) extends Equatable {
  this : assert(id != '', 'a link target id must not be empty');

  @override
  List<Object?> get props => [id];
}

/// 站内视频，可带定位意图。
///
/// 定位意图是源中立的：[pageIndex] 只表示「这条视频的第几个分 P」（1 起算），
/// [startAtSeconds] 只表示「从第几秒起播」。平台自己的参数名（B 站 `p`、
/// YouTube `t` / `start`）由各来源解析器翻译成这两项，不进入本模型。
final class const VideoLinkTarget(
  super.id, {

  /// 分 P 序号，1 起算；null 表示链接没有指定分 P。
  final int? pageIndex,

  /// 起播位置的秒数；null 表示链接没有指定起播位置。
  final int? startAtSeconds,
}) extends SourceLinkTarget {
  this
    : assert(
        pageIndex == null || pageIndex >= 1,
        'a page index is 1-based and must be positive',
      ),
      assert(
        startAtSeconds == null || startAtSeconds >= 0,
        'a start position must not be negative',
      );

  @override
  List<Object?> get props => [id, pageIndex, startAtSeconds];
}

/// 创作者 / 频道主页。
final class const CreatorLinkTarget(super.id) extends SourceLinkTarget;

/// 直播间。
final class const LiveRoomLinkTarget(super.id) extends SourceLinkTarget;

/// 远端播放列表。
final class const PlaylistLinkTarget(super.id) extends SourceLinkTarget;

/// 把一个来源自己的 URL 解析成 [SourceLinkTarget]。
///
/// 契约：
///
/// - 纯函数：同步、无状态、可重复调用；不持有资源，不需要 `close`。
/// - 不发网络请求、不跟随短链重定向、不依赖 Flutter。
/// - 对不支持的输入返回 `null`；「未匹配」不是异常，只有真正不可预料的失败
///   才抛错，由调用方隔离。
/// - 只返回本来源的内容类型与 ID，不返回路由路径、名称或 `sourceId`。
abstract interface class SourceLinkResolver() {
  SourceLinkTarget? resolve(Uri uri);
}
