final class const LiveRoomModel({
  required final int id,
  required final String title,
  required final String url,
  required final bool isLive,
  final String? thumbnailUrl,
  final String? creatorProfileName,
  final String? creatorProfileId,

  /// 当前观看人数，来自推荐接口的 `online`；搜索等不返回该值的来源为 null。
  final int? viewerCount,
});
