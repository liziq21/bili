# 领域能力矩阵

- 状态：Accepted（由 ADR-0006 决策）
- 本文描述能力的业务意图、输入输出和独立性；具体来源是否实现见 [source-capability-matrix.md](source-capability-matrix.md)。

## 1. 能力分层

| 层次 | 负责回答 | 示例 |
|---|---|---|
| 领域对象 | 系统在处理什么 | Video、CreatorProfile、LiveRoom、Playlist |
| 技术能力 | 来源能执行什么远端操作 | 搜索视频、读取详情、解析流、拉取 Feed |
| 产品功能 | 用户能启用什么体验 | video_view、subscription_videos |
| 查询语义 | 用户希望怎样发现/定位内容 | 发现、搜索、按 ID 读取、频道投稿、播放列表 |
| 查询参数 | 本次请求的具体约束 | query、sort、filters、pageKey、continuation |
| 消费者 | 谁编排能力和状态 | Repository、Bloc、Feature、后台任务 |

不得将这些层次压成一个“功能列表”。

## 2. 当前技术能力清单

| 业务域 bundle | 能力接口 | 输入/输出 | 关键独立性 |
|---|---|---|---|
| Search | AggregateSearch | query + page -> AggregateSearchPage | 独立综合搜索入口；不等于多个搜索并发 |
| Search | CreatorProfileSearch | query + page -> Page<CreatorProfile> | 搜索列表 |
| Search | CreatorProfile | creatorId -> CreatorProfile | 精确读取，不经过搜索端点；当前 bundle 归属待重整 |
| Search | LiveRoomSearch | query + page -> Page<LiveRoomModel> | 关键词搜索 |
| Search | VideoSearch | SearchQuery -> Page<VideoModel> | 搜索参数由来源解释 |
| Search | SearchSuggest | query -> suggestions | 联想，不等同搜索结果 |
| Video | VideoDetail | videoId + pageIndex? -> VideoDetail | 详情独立于播放资源 |
| Video | MediaStream | videoId + quality/pageIndex -> MediaStream | 有时效、播放失败独立于详情失败 |
| Video | VideoComment | videoId + page -> comments | 根评论分页 |
| Video | VideoCommentReplies | videoId + rootCommentId + page -> replies | 可独立缺失；依赖产品功能 video_comments |
| Video | Danmaku | videoId + pageIndex? -> timed comments | 一次性/批量视频弹幕 |
| Live | LiveRoomDetail | roomId -> detail + stream | 当前接口把详情与直播流方法放在同一接口，语义与错误边界待拆分评估 |
| Live | LiveDanmaku | roomId -> Stream<DanmakuComment> | 实时流生命周期独立 |
| Channel | UserVideos | channelId + page -> videos | 频道投稿列表；也供订阅刷新消费 |
| Channel | UserArticles | channelId + page -> articles | 频道文章列表；也供订阅刷新消费 |
| Channel | ChannelPlaylists | channelId -> playlist headers | 合集目录 |
| Playlist | PlaylistContent | playlistId + page -> PlaylistDetail | 内容页/分页；可有有界全量抓取用例 |
| Feed | VideoFeed | feed instance + pageKey -> Page<VideoModel> | 发现入口；实例可能持有 continuation 状态 |
| Feed | LiveRoomFeed | feed instance + pageKey -> Page<LiveRoomModel> | 发现入口；不等同直播间搜索 |

## 3. 产品功能映射（当前 ADR-0003）

| ProductFeature | 技术依赖 | 说明 |
|---|---|---|
| video_search | search.videos | 视频关键词搜索 |
| creator_search | search.creatorProfiles | 创作者搜索 |
| creator_profile | search.creatorProfile | 按 ID 读取资料；当前技术 bundle 名称不够准确 |
| live_room_search | search.liveRooms | 直播间关键词搜索 |
| search_suggest | search.suggest | 联想 |
| video_view | video.detail | 详情；stream 是可选子能力 |
| video_comments | video.comments | 根评论 |
| comment_replies | video.comments + video.replies | 回复功能依赖评论父功能 |
| video_danmaku | video.danmaku | 视频弹幕 |
| live_view | live.detail | 当前 live.detail 也包含直播流方法 |
| live_danmaku | live.danmaku | 实时弹幕 |
| channel_videos / channel_articles / channel_playlists | 对应 channel 能力 | 频道内容入口 |
| playlist_content | playlist.content | 播放列表内容 |
| subscription_videos / subscription_articles | channel.videos / channel.articles | 后台订阅同步，与频道页面开关独立 |
| Feed 实例开关 | (sourceId, feedKind, feedId) | 不属于 ProductFeature enum；每个实例独立开关 |

## 4. 能力独立性决策

1. 视频详情、媒体流、评论、评论回复、视频弹幕分别表达不同请求/失败边界，继续保持可独立实现。
2. 直播弹幕是实时流，不与视频弹幕合并成同一传输接口。
3. 直播间搜索与直播推荐 Feed 是不同查询入口，不能用关键词搜索替代推荐。
4. 频道投稿页面与订阅后台刷新可以共享 UserVideos/UserArticles 远端接口，但它们是不同消费者和产品开关。
5. 播放列表目录与播放列表内容是不同能力。
6. SearchSuggest 不等同搜索。
7. CreatorProfile 按 ID 获取不是搜索。将其长期放在 SearchCapabilities 只是当前代码分组，不是领域语义决策；后续能力 bundle 调整应将其归入 Creator/Profile 语义域。
8. LiveRoomDetailRemoteDataSource 当前包含 getLiveRoomStream；详情与流地址是不同请求和错误边界。新能力模型应允许独立注入直播流，不应因来源不支持直播流而丢失房间详情。具体拆分由实施工单确认兼容性与消费者，不在本次文档提交直接改接口。

## 5. 能力组合关系

| 关系 | 例子 | 规则 |
|---|---|---|
| required | comment_replies -> video_comments | 父功能关闭，子功能无效 |
| optional sub-capability | video_view + video.stream | 无流时仍可浏览详情 |
| shared technical capability | channel.videos -> channel page + subscription refresh | 多个消费者共享远端契约，但产品开关独立 |
| alternative/fallback | CreatorProfile direct lookup -> CreatorProfileSearch fallback | 优先直接读取；限流错误不退回搜索 |
| independent | video.danmaku vs live.danmaku | 不互相推导可用性 |
| stateful instance | FeedRemoteDataSource | 必须保留同一实例身份与分页令牌 |
| local orchestration | FeedRepository | 组合远端投稿能力与本地数据库/订阅关系 |

## 6. 实施限制

- 不因技术能力存在就自动创建用户开关；必须有实际消费者和用户可理解的产品语义。
- 不因某产品功能依赖多个接口，就把接口合并为一个大接口。
- 不提供空实现伪装能力存在。
- capability bundle 是类型组织，不等于接口之间的依赖关系。
- 代码拆分前必须同步更新 ProductFeature 映射、EffectiveSourceCapabilities、providers、契约测试和文档。