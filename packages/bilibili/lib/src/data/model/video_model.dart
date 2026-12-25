import 'package:bpi/bpi.dart';
import 'package:data/data.dart';

import '../../bili_utils.dart';

extension NetworkVideoSearchResultX on NetworkVideoSearchResult {
  VideoModel asModel() => VideoModel(
    id: bvid,
    title: title.parsedTitle(),
    url: normalizeBiliUrl(arcurl) ?? buildBiliWatchUrl(bvid),
    thumbnailUrl: normalizeBiliUrl(pic),
    viewCount: play,
    uploadDate: uploadDateFromEpochSeconds(pubdate),
    publishedAtPrecision: biliUploadPrecision(
      uploadDateFromEpochSeconds(pubdate),
    ),
    // 搜索接口的时长是 `mm:ss` 字符串，`int.tryParse` 会得到 null，
    // 卡片上的时长角标因此从来不显示。
    duration: _parseDuration(duration),
    desc: desc,
    creatorProfileName: author,
  );
}

extension NetworkBiliUserResX on NetworkBiliUserRes {
  VideoModel asModel() => VideoModel(
    id: bvid,
    title: title,
    url: normalizeBiliUrl(arcurl) ?? buildBiliWatchUrl(bvid),
    thumbnailUrl: normalizeBiliUrl(pic),
    viewCount: int.tryParse(play),
    uploadDate: uploadDateFromEpochSeconds(pubdate),
    publishedAtPrecision: biliUploadPrecision(
      uploadDateFromEpochSeconds(pubdate),
    ),
    duration: _parseDuration(duration),
    desc: desc,
  );
}

/// 排行榜与热门接口的 DTO 字段集合相同，映射也完全相同：只保留一份构造，
/// 避免两处随时间漂移。
VideoModel _rankedVideoModel({
  required String bvid,
  required String? title,
  required String? pic,
  required int? viewCount,
  required int? pubdate,
  required int? duration,
  required String? ownerName,
  required int? ownerMid,
}) => VideoModel(
  id: bvid,
  title: title ?? bvid,
  url: buildBiliWatchUrl(bvid),
  thumbnailUrl: normalizeBiliUrl(pic),
  viewCount: viewCount,
  uploadDate: uploadDateFromEpochSeconds(pubdate),
  publishedAtPrecision: biliUploadPrecision(
    uploadDateFromEpochSeconds(pubdate),
  ),
  duration: duration,
  creatorProfileName: ownerName,
  creatorProfileId: ownerMid?.toString(),
);

extension NetworkBiliPopularVideoX on NetworkBiliPopularVideo {
  VideoModel asModel() => _rankedVideoModel(
    bvid: bvid,
    title: title,
    pic: pic,
    viewCount: stat?.view,
    pubdate: pubdate,
    duration: duration,
    ownerName: owner?.name,
    ownerMid: owner?.mid,
  );
}

extension NetworkBiliRankingVideoX on NetworkBiliRankingVideo {
  VideoModel asModel() => _rankedVideoModel(
    bvid: bvid,
    title: title,
    pic: pic,
    viewCount: stat?.view,
    pubdate: pubdate,
    duration: duration,
    ownerName: owner?.name,
    ownerMid: owner?.mid,
  );
}

extension NetworkBiliUserVideoItemX on NetworkBiliUserVideoItem {
  VideoModel asModel() => VideoModel(
    id: bvid,
    title: title ?? bvid,
    url: buildBiliWatchUrl(bvid),
    thumbnailUrl: normalizeBiliUrl(pic),
    viewCount: play,
    uploadDate: uploadDateFromEpochSeconds(created),
    publishedAtPrecision: biliUploadPrecision(
      uploadDateFromEpochSeconds(created),
    ),
    duration: _parseDuration(length),
    desc: description,
    creatorProfileName: author,
    creatorProfileId: mid?.toString(),
  );
}

extension NetworkBiliPlaylistVideoItemX on NetworkBiliPlaylistVideoItem {
  VideoModel asModel() => VideoModel(
    id: bvid,
    title: title ?? bvid,
    url: buildBiliWatchUrl(bvid),
    thumbnailUrl: normalizeBiliUrl(pic),
    // 合集详情端点的条目把播放量放在顶层 `stat.view`，且用秒数 `duration`
    // 而非 `mm:ss` 的 `length`；列表端点则可能给出 `play`/`length`。
    viewCount: play ?? stat?.view ?? meta?.stat?.view,
    uploadDate: uploadDateFromEpochSeconds(pubdate ?? created),
    publishedAtPrecision: biliUploadPrecision(
      uploadDateFromEpochSeconds(pubdate ?? created),
    ),
    duration: _parseDuration(length) ?? duration,
    desc: description,
    creatorProfileName: author,
    creatorProfileId: mid?.toString(),
  );
}

int? _parseDuration(String? value) {
  if (value == null || value.isEmpty) return null;
  final parts = value.split(':');
  if (parts.length == 1) return int.tryParse(value);

  var seconds = 0;
  for (final part in parts) {
    final component = int.tryParse(part);
    if (component == null) return null;
    seconds = seconds * 60 + component;
  }
  return seconds;
}
