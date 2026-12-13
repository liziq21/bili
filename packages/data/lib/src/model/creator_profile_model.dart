/// 创作者的平台资料。
///
/// [handle] 是来源对外的可读账号名（例如 YouTube 的 `@NASA`）。没有该概念的
/// 来源留空：平台内部 ID（`mid`、`channelId`）不是账号名，不能加 `@` 顶替。
class const CreatorProfile({
  required final String id,
  required final String name,
  final String? thumbnailUrl,
  final String? description,
  final bool? isLive,
  final int? liveRoomId,
  final int? subscribers,
  final int? videos,
  final String? handle,

  /// 创作者主页的公开链接，由来源包按自己的域名构造。
  ///
  /// 模型层不做平台判断：没有主页概念的来源留空，调用方应隐藏「复制主页
  /// 链接」入口，而不是按平台名拼一个可能无效的地址。
  final String? profileUrl,
});
