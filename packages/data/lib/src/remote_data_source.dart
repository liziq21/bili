import 'package:model/model.dart';

import 'search_query.dart';

import 'model/article_model.dart';
import 'model/creator_profile_model.dart';
import 'model/danmaku.dart';
import 'model/live_room_detail.dart';
import 'model/filter_group.dart';
import 'model/live_room_model.dart';
import 'model/media_stream.dart';
import 'model/paged_result.dart';
import 'model/playlist_detail.dart';
import 'model/search_results.dart';
import 'model/sort_option.dart';
import 'model/video_comment_model.dart';
import 'model/video_detail_model.dart';
import 'model/video_model.dart';

/// 远程数据源基础抽象接口
///
/// 定义数据源的基本属性标识 [sourceId]。
abstract class const RemoteDataSource() {
  /// 数据源的唯一标识符（如 'bilibili', 'youtube'）
  String get sourceId;
}

/// 具备搜索功能的远程数据源基类
abstract class const SearchRemoteDataSource() extends RemoteDataSource {
  /// 当前数据源支持的筛选条件列表
  List<FilterGroup> get filters => const [];

  /// 当前数据源支持的排序选项列表
  List<SortOption> get sortOptions => const [];
}

/// 综合搜索远程数据源能力接口
abstract class const AggregateSearchRemoteDataSource()
    extends SearchRemoteDataSource {
  /// 执行综合搜索并返回聚合搜索结果页面
  Future<Result<AggregateSearchPage, Exception>> searchAll(
    String query, {
    int? pageKey,
  });
}

/// UP主/创作者搜索远程数据源能力接口
abstract class const CreatorProfileSearchRemoteDataSource()
    extends SearchRemoteDataSource {
  /// 分页搜索创作者个人信息
  Future<Result<Page<CreatorProfile>, Exception>> searchCreatorProfile(
    String query, {
    int? pageKey,
  });
}

/// 创作者资料远程数据源能力接口
///
/// 按 ID 精确取资料，不经过搜索端点：搜索端点与搜索页共用风控额度，且需要
/// 从结果里挑出同 ID 的条目，查不到就只剩一个笼统的失败。
abstract class const CreatorProfileRemoteDataSource() extends RemoteDataSource {
  /// 按来源内 ID 获取创作者资料
  Future<Result<CreatorProfile, Exception>> getProfile(String id);
}

/// 直播间搜索远程数据源能力接口
abstract class const LiveRoomSearchRemoteDataSource()
    extends SearchRemoteDataSource {
  /// 分页搜索直播间信息
  Future<Result<Page<LiveRoomModel>, Exception>> searchLiveRoom(
    String query, {
    int? pageKey,
  });
}

/// 视频搜索远程数据源能力接口
abstract class const VideoSearchRemoteDataSource()
    extends SearchRemoteDataSource {
  /// 分页搜索视频
  ///
  /// The source owns the interpretation of the neutral [SearchQuery] filters
  /// and sort option. Unsupported options are not an app-layer concern.
  Future<Result<Page<VideoModel>, Exception>> searchVideo(SearchQuery query);
}

/// 搜索联想/建议远程数据源能力接口
abstract class const SearchSuggestRemoteDataSource() extends RemoteDataSource {
  /// 获取搜索关键词补全/联想建议列表
  Future<Result<List<String>, Exception>> getSuggests(String query);
}

/// 视频详情远程数据源能力接口
///
/// 只读能力：点赞、平台侧收藏与关注属于对平台的写操作，不在产品范围内
/// （见 `docs/product-boundary.md` §3），因此这里不提供对应的写方法。
abstract class const VideoDetailRemoteDataSource() extends RemoteDataSource {
  /// 获取指定 ID 视频的详细信息
  ///
  /// [pageIndex] 为 1 起算的分 P 序号，null 表示默认（第一）分 P。它只决定
  /// 分 P 专属的附属数据（如 B 站的章节）取哪一集，主详情与分 P 无关。
  ///
  /// 序号超出实际分 P 数量时不得静默退回第一分 P 的附属数据。源没有分 P
  /// 概念时返回错误而不是忽略它——调用方明确要求了某一集，忽略等于把别的
  /// 内容当成它（与 [MediaStreamRemoteDataSource.getMediaStream] 一致）。
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  });
}

/// 媒体流可选能力接口
///
/// 提供「把一个媒体标识解析为可播放地址」的能力。各源在此消解自身对
/// 地址、清晰度与鉴权头的差异，返回中立的 [MediaStream]；播放层不认识
/// 具体服务。
abstract class const MediaStreamRemoteDataSource() extends RemoteDataSource {
  /// 解析指定媒体的播放地址
  ///
  /// [videoId] 为该源体系内的媒体标识。[preferStreamId] 为记住的清晰度 id，
  /// 源按它精确匹配，取不到时退回 [preferHeight] 就近选取；两者都为 null 时
  /// 由源取默认档。
  ///
  /// [pageIndex] 为 1 起算的分 P 序号，null 表示取默认（第一）分 P。把序号
  /// 映射成源内的播放标识（如 B 站的 cid）属于来源的视频详情数据，因此由源
  /// 自己完成，调用方不解析也不传平台标识。序号超出实际分 P 数量时返回错误，
  /// 不得静默退回第一分 P；源没有分 P 概念时也应返回错误而不是忽略它。
  Future<Result<MediaStream, Exception>> getMediaStream(
    String videoId, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  });
}

/// 直播间详情可选能力接口。
///
/// 只负责房间详情（标题/主播/在线数）。直播流地址是独立的
/// [LiveRoomStreamRemoteDataSource]：两者是不同请求，失败语义不同——详情
/// 失败整页换错误态，流地址失败只影响播放器区域。
abstract class const LiveRoomDetailRemoteDataSource() extends RemoteDataSource {
  /// 获取直播间详情。
  Future<Result<LiveRoomDetail, Exception>> getLiveRoomDetail(int roomId);
}

/// 直播流地址可选能力接口。
///
/// 与 [LiveRoomDetailRemoteDataSource] 分离：来源可以只提供房间详情而无法
/// 提供播放地址，此时详情页仍应正常工作，播放器显示明确的不可用状态。
abstract class const LiveRoomStreamRemoteDataSource() extends RemoteDataSource {
  /// 获取直播间播放流地址（HLS/FLV）。
  ///
  /// [preferQn] 为记住的清晰度编号（B 站直播的 qn），源按它请求对应档的
  /// 流地址；为 null 时由源取默认档。
  Future<Result<MediaStream, Exception>> getLiveRoomStream(
    int roomId, {
    int? preferQn,
  });
}

/// 视频评论可选能力接口
abstract class const VideoCommentRemoteDataSource() extends RemoteDataSource {
  /// 分页获取指定视频的评论列表
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  });
}

/// 视频评论回复可选能力接口。
///
/// 服务源可以独立实现评论列表和评论回复；app 只依赖这个中立能力接口，
/// 不通过具体服务源类型判断回复是否可用。
abstract class const VideoCommentRepliesRemoteDataSource()
    extends RemoteDataSource {
  /// 分页获取指定视频评论的二级回复列表
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  });
}

/// Timed danmaku capability.
abstract class const DanmakuRemoteDataSource() extends RemoteDataSource {
  /// Gets comments for the source-specific video identifier.
  ///
  /// [pageIndex] 为 1 起算的分 P 序号，null 表示默认（第一）分 P；非默认
  /// 分 P 的弹幕属于另一段内容，不能拿第一分 P 的顶上。序号超出实际分 P
  /// 数量时返回错误，不得静默退回第一分 P；源没有分 P 概念时也返回错误，
  /// 而不是忽略它。
  Future<Result<List<DanmakuComment>, Exception>> getDanmaku(
    String videoId, {
    int? pageIndex,
  });
}

/// 直播弹幕流式能力接口。
///
/// 直播弹幕与视频弹幕不同：视频弹幕一次性加载全部，直播弹幕通过
/// WebSocket 实时推送。此接口返回流式弹幕，app 层订阅即可。
abstract class const LiveDanmakuRemoteDataSource() extends RemoteDataSource {
  /// 订阅指定直播间的实时弹幕流。
  ///
  /// 返回的流在取消订阅时停止；实现方应在取消时断开 WebSocket 连接。
  Stream<DanmakuComment> liveDanmaku(int roomId);
}

/// 推荐Feed/流数据源泛型能力接口
abstract class const FeedRemoteDataSource<T>() extends RemoteDataSource {
  /// Feed 流标识
  String get id;

  /// Feed 流标题
  String get title;

  /// 分页拉取 Feed 列表数据
  Future<Result<Page<T>, Exception>> fetchFeed({int? pageKey});
}

/// 视频推荐 Feed 数据源接口
abstract class const VideoFeedRemoteDataSource()
    extends FeedRemoteDataSource<VideoModel> {
  /// 列表是否按名次排列（1 为最高）。
  ///
  /// 为真时界面用列表位置显示名次，而不是没有语义的作者头像占位。
  bool get isRanked => false;
}

/// 直播推荐 Feed 数据源接口
abstract class const LiveRoomFeedRemoteDataSource()
    extends FeedRemoteDataSource<LiveRoomModel>;

/// 频道投稿视频分页数据源（订阅 Feed 消费封装用）。
///
/// [fetchUserVideos] 与 [UserArticlesRemoteDataSource.fetchUserArticles] 的
/// id 在同一频道内必须互不重复：落库后 `feed_entry` 以
/// `(sourceId, channelId, entryId)` 去重，撞 id 会让后写入的条目覆盖前一条。
abstract class const UserVideosRemoteDataSource() extends RemoteDataSource {
  /// 按频道拉取投稿视频分页（新到旧）。
  Future<Result<Page<VideoModel>, Exception>> fetchUserVideos({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  });
}

/// 频道专栏文章分页数据源（订阅 Feed 消费封装用）。
///
/// 与 [UserVideosRemoteDataSource] 分开：一个来源可能只提供投稿视频，
/// 也可能两者都有。订阅 Feed 分别检查这两种能力，不因缺一种就放弃另一种。
/// 两种能力返回的 id 必须在同一频道内互不重复（见
/// [UserVideosRemoteDataSource] 的去重说明）。
abstract class const UserArticlesRemoteDataSource() extends RemoteDataSource {
  /// 按频道拉取专栏文章分页（新到旧）。
  Future<Result<Page<ArticleModel>, Exception>> fetchUserArticles({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  });
}

/// 远端播放列表（合集 / 收藏夹类的平台列表）内容数据源。
///
/// 与本地播放列表无关：这里只读远端。整列表抓取由
/// `fetchFullPlaylist` 基于本接口的分页逐页完成。
abstract class const PlaylistContentRemoteDataSource()
    extends RemoteDataSource {
  /// 拉取播放列表一页内容（含列表信息头）。
  ///
  /// [playlistId] 为平台列表标识；[page] 从 1 开始。
  Future<Result<Page<PlaylistDetail>, Exception>> fetchPlaylistContent({
    required String playlistId,
    int page = 1,
    int pageSize = 30,
  });
}

/// 频道页合集（播放列表）列表能力。
///
/// 返回的 [PlaylistDetail] 只带列表头与条目数，`items` 为空；点开后再由
/// [PlaylistContentRemoteDataSource] 拉取条目。
abstract class const ChannelPlaylistsRemoteDataSource()
    extends RemoteDataSource {
  /// 按频道拉取合集分页。
  Future<Result<Page<PlaylistDetail>, Exception>> fetchChannelPlaylists({
    required String channelId,
    int page = 1,
    int pageSize = 30,
  });
}
