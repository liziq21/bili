# 领域模型地图

- 状态：Accepted（由 ADR-0006 决策）
- 范围：`packages/data/lib/src/model/` 的中立远端模型，以及与其直接关联的领域关系和资源模型。
- 本文是领域对象分类与语义边界的事实源；不代表所有候选概念都应立即实现。

## 1. 建模原则

1. 模型按业务身份和生命周期分类，不按字段多少或 Dart 文件夹分类。
2. 来源中立模型只表达跨来源可稳定理解的概念；来源原始 DTO 留在来源包。
3. App 本地持久化关系不伪装成平台实体；远端实体也不承担 App 用户状态。
4. 列表/分页响应不是实体本身；当前已加载的条目不代表完整集合。
5. `null` 表示未知/来源未提供，不可擅自解释为 0、false 或空集合。
6. 模型是否有独立页面与是否是独立领域概念是两回事；没有正文详情不意味着 Article 不存在。

## 2. 当前模型分类

| 分类 | 当前模型 | 身份/生命周期 | 边界 |
|---|---|---|---|
| 核心媒体实体 | `VideoModel` | 来源内视频 ID；跨来源身份需结合 sourceId | 视频列表/卡片/投稿 Feed 的中立摘要，不是完整详情 |
| 媒体详情聚合 | `VideoDetail` | 以其 `video` 为主体，按请求读取 | 详情读模型；含创作者、统计、状态、相关视频、章节和合集引用；不是单纯 VideoModel 扩字段 |
| 创作者实体 | `CreatorProfile` | 来源内创作者 ID | 平台公开资料；`handle`、`profileUrl` 可选，不能由 App 拼平台 URL |
| 直播间实体 | `LiveRoomModel` | 当前为 int ID | 搜索/Feed 摘要；观看人数未知时为 null |
| 直播间详情聚合 | `LiveRoomDetail` | roomId | 标题、主播、在线人数、封面、直播状态、分区的读模型 |
| 文章实体/条目 | `ArticleModel` | 来源内文章 ID | 当前只覆盖订阅 Feed 所需摘要；不含正文/阅读页 |
| 远端集合实体 | `PlaylistDetail` | 来源内 playlist ID | 集合头信息 + 当前已加载的一页 VideoModel；不是全量集合快照 |
| 评论实体 | `VideoComment` | 视频范围内的评论 ID | 根评论与回复共用结构；`replies` 仅表示当前嵌入/已加载回复，不承诺完整回复集合 |
| 弹幕值对象 | `DanmakuComment` | 时间点、模式、内容等 | 视频弹幕与直播弹幕在传输/生命周期上不同，模型相同不代表能力相同 |
| 媒体播放资源 | `MediaStream` | 请求时效资源，不是持久实体 | URL、请求头、分段、画质等播放会话数据；不可当作可长期缓存的媒体身份 |
| 播放资源值对象 | `MediaSegment`、`MediaQualityOption` | 隶属某次 MediaStream | 分段与候选画质，不独立于播放资源 |
| 视频时间轴值对象 | `VideoChapter` | 隶属 VideoDetail | 本片相对秒偏移；不是分 P |
| 远端关系引用 | `VideoPlaylistRef` | 来源内 playlist ID | 视频所属合集的引用，不代表已加载合集内容 |
| 评论附属值对象 | `VideoCommentEmote` | 评论内容中的 token | 表情替换元数据 |
| 搜索结果读模型 | `AggregateSearchPage` 等 | 单次查询结果 | 结果分组/分页，不是可持久化实体 |
| 分页容器 | `Page<T>` | 单次请求 | 页码、可达页上界和当前页数据；不表示总量或分页协议统一 |
| 查询值对象 | `SearchQuery`、`SortOption`、`FilterGroup` | 单次搜索条件 | 参数/查询语义，不是领域实体 |

## 3. App 本地领域对象

以下对象由 App 持有，不属于 `packages/data` 远端模型：

- `LocalSubscription`：App 对某来源创作者建立的本地订阅关系，包含本地订阅时间/世代/分组等状态。它不是平台关注关系，也不能折叠成 CreatorProfile 的布尔字段。
- `FeedEntry`：本地持久化的订阅动态记录；身份至少受 sourceId、channelId、entryId 作用域约束。它与实时发现 Feed 不是同一个概念。
- `Media`、播放历史、书签/本地收藏：App 本地资料与用户状态，不等同平台侧点赞、收藏、关注。
- `DataSourceConfig` / `ProductFeature`：配置与产品功能目录，不属于媒体领域实体。

## 4. 重要边界与待验证概念

### 4.1 Video 与 VideoDetail

`VideoModel` 是列表摘要；`VideoDetail` 是按需聚合读模型。不要把详情字段全部塞进列表模型，也不要假设详情请求必然同时提供播放流。视频详情和媒体流已有独立 capability。

### 4.2 CreatorProfile 与 CreatorSubscription

CreatorProfile 描述平台公开资料；LocalSubscription 描述本地用户关系。退订不删除 CreatorProfile 或历史 Feed。订阅时间和世代属于本地关系，不属于平台资料。

### 4.3 ArticleModel

当前 ArticleModel 明确只满足订阅动态展示，打开动作跳转 URL；不应为了“领域完整”提前创建文章正文、阅读能力或详情 Repository。未来增加阅读页时另行定义正文、作者、分页/内容块与来源支持。

### 4.4 Playlist 与 PlaylistItem

当前 PlaylistDetail.items 是 VideoModel 的当前页。不能将 items 当成全量集合，也不能因未来可能存在非视频条目而提前泛化。只有出现真实的跨来源非视频播放列表内容需求，才评估独立 PlaylistItem / MediaItem union。

### 4.5 LiveRoom 与 LiveSession

LiveRoom 表示房间/频道身份，LiveRoomDetail 表示房间当前详情；一次直播场次（LiveSession）可能有独立开始/结束生命周期，但现有模型与消费者尚未证明需要该实体。暂不新增。

直播播放地址是请求时效的 `MediaStream`，不是 LiveRoomDetail 的字段，也不缓存在房间身份上；它与详情是两次独立请求，分别由 `live.detail` 与 `live.stream` 能力提供。来源可以只有详情，此时页面仍展示房间信息，只有播放不可用。

### 4.6 ID 与来源命名空间

Video/Creator/Playlist 多为 String ID，LiveRoomModel/LiveRoomDetail 使用 int。它们都是来源内 ID，不是全局 ID。数据库/缓存/路由等跨来源持久身份必须携带 sourceId。暂不进行全仓 ID 类型统一；任何改动必须先证明收益并覆盖序列化、数据库迁移、路由和来源 API 映射。

## 5. 禁止的建模推断

- 不把播放地址、Cookie、请求头或 continuation token 作为长期领域实体。
- 不把未知统计值转换成 0。
- 不把 Feed 的当前页视为完整历史。
- 不把评论内嵌 replies 视为完整分页回复。
- 不把本地订阅等同平台关注。
- 不为没有实际消费者的候选概念预建空接口/空模型。

## 6. 代码证据

主要位置：
- `packages/data/lib/src/model/*.dart`
- `packages/data/lib/src/search_query.dart`
- `packages/data/lib/src/model/paged_result.dart`
- `app/lib/database/table/local_library.dart`
- `app/lib/data/repository/feed_repository.dart`
- `app/lib/data/repository/video_detail_repository.dart`
- `app/lib/data/repository/playlist_content_repository.dart`

本地图描述当前代码事实；未来模型扩展须更新本文及相关 ADR。