import 'package:data/data.dart';

import '../../database/app_database.dart';

/// 本地库实体 → 领域视频模型。
///
/// 仓库的写入接口按 [VideoModel] 收参，而本地库读到的是 Drift 实体，
/// 所以「从本地库移除收藏 / 稍后观看」需要这两条映射。
VideoModel videoFromWatchLater(LocalWatchLaterEntity entry) => VideoModel(
  id: entry.originalId,
  title: entry.title,
  url: entry.url,
  thumbnailUrl: entry.thumbnailUrl,
  creatorProfileId: entry.creatorProfileId,
  creatorProfileName: entry.creatorProfileName,
);

VideoModel videoFromBookmark(LocalBookmarkEntity bookmark) => VideoModel(
  id: bookmark.originalId,
  title: bookmark.title,
  url: bookmark.url,
  thumbnailUrl: bookmark.thumbnailUrl,
  creatorProfileId: bookmark.creatorProfileId,
  creatorProfileName: bookmark.creatorProfileName,
);
