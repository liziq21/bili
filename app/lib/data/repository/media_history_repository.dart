import '../../database/dao/media_history_dao.dart';
import '../../database/table/media.dart';

/// 视频观看历史与播放进度的写入口。
///
/// 页面只依赖这个接口，不直接持有 Drift DAO：DAO 的 schema 与方法变化
/// 收敛在数据层，页面可以用假实现单测「进入读取进度、离开保存进度」。
abstract interface class MediaHistoryRepository() {
  /// 读取某条视频上次保存的播放位置（秒），没有记录时返回 null。
  Future<int?> findProgress({
    required String sourceId,
    required String videoId,
    String type = Media.typeVideo,
  });

  /// 建立或更新历史行，让历史列表带上标题与封面。
  ///
  /// 进度读取先于详情到达，此时只有 id；详情到达后再调用本方法补写元数据。
  Future<void> upsertHistory({
    required String sourceId,
    required String videoId,
    String type = Media.typeVideo,
    String? title,
    String? url,
    String? thumbnailUrl,
    String? creatorProfileName,
    String? creatorProfileId,
    DateTime? uploadDate,
  });

  /// 刷新历史行的「最近观看」时间与元数据，不改播放进度。
  ///
  /// 用于只观看、不记进度的场景：进度按视频记录，非默认分 P 的位置写进去会
  /// 变成其他分 P 的续播点，但历史排序仍要反映这次观看。
  Future<void> touchHistory({
    required String sourceId,
    required String videoId,
    String type = Media.typeVideo,
    String? title,
    String? url,
    String? thumbnailUrl,
    String? creatorProfileName,
    String? creatorProfileId,
    DateTime? uploadDate,
  });

  /// 保存某条视频的播放进度（秒）。
  ///
  /// 可同时带上详情元数据：历史行与进度在同一次 upsert 里完成，避免先
  /// [upsertHistory] 再取一次 id 的重复事务。
  Future<void> saveProgress({
    required String sourceId,
    required String videoId,
    required int progressSeconds,
    String type = Media.typeVideo,
    String? title,
    String? url,
    String? thumbnailUrl,
    String? creatorProfileName,
    String? creatorProfileId,
    DateTime? uploadDate,
  });
}

/// [MediaHistoryRepository] 的 Drift 实现。
class LocalMediaHistoryRepository({required final MediaHistoryDao dao})
    implements MediaHistoryRepository {
  @override
  Future<int?> findProgress({
    required String sourceId,
    required String videoId,
    String type = Media.typeVideo,
  }) async {
    final mediaId = await dao.findMediaId(sourceId, videoId, type);
    if (mediaId == null) return null;
    return dao.getProgressForMedia(mediaId);
  }

  @override
  Future<void> upsertHistory({
    required String sourceId,
    required String videoId,
    String type = Media.typeVideo,
    String? title,
    String? url,
    String? thumbnailUrl,
    String? creatorProfileName,
    String? creatorProfileId,
    DateTime? uploadDate,
  }) async {
    await dao.getOrCreateMediaId(
      sourceId,
      videoId,
      type,
      title: title,
      url: url,
      thumbnailUrl: thumbnailUrl,
      creatorProfileName: creatorProfileName,
      creatorProfileId: creatorProfileId,
      uploadDate: uploadDate,
    );
  }

  @override
  Future<void> touchHistory({
    required String sourceId,
    required String videoId,
    String type = Media.typeVideo,
    String? title,
    String? url,
    String? thumbnailUrl,
    String? creatorProfileName,
    String? creatorProfileId,
    DateTime? uploadDate,
  }) async {
    final mediaId = await dao.getOrCreateMediaId(
      sourceId,
      videoId,
      type,
      title: title,
      url: url,
      thumbnailUrl: thumbnailUrl,
      creatorProfileName: creatorProfileName,
      creatorProfileId: creatorProfileId,
      uploadDate: uploadDate,
    );
    await dao.touchHistory(mediaId);
  }

  @override
  Future<void> saveProgress({
    required String sourceId,
    required String videoId,
    required int progressSeconds,
    String type = Media.typeVideo,
    String? title,
    String? url,
    String? thumbnailUrl,
    String? creatorProfileName,
    String? creatorProfileId,
    DateTime? uploadDate,
  }) async {
    final mediaId = await dao.getOrCreateMediaId(
      sourceId,
      videoId,
      type,
      title: title,
      url: url,
      thumbnailUrl: thumbnailUrl,
      creatorProfileName: creatorProfileName,
      creatorProfileId: creatorProfileId,
      uploadDate: uploadDate,
    );
    await dao.saveProgress(mediaId, progressSeconds);
  }
}
