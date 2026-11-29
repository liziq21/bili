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
});
