# 能力组合与消费者矩阵

- 状态：Accepted（由 ADR-0006 决策）
- 目的：描述来源技术能力、产品功能、Repository 和消费者之间的映射与依赖；不以 UI 页面名称代替能力。

## 1. 组合路径

```text
MediaSource
  └─ SourceCapabilities（技术能力声明）
       + ProductFeature catalog（App 产品语义）
       + DataSourceConfig（用户开关）
          ↓ resolveEffectiveSourceCapabilities
       EffectiveSourceCapabilities（不可变快照）
          ↓ ServiceSourceProviders
       capability-specific Repositories
          ↓ Bloc / Use case / Feature
```

- 来源声明自己实现的能力；不读用户设置。
- ProductFeature 由 App 定义稳定 ID 与 capability 依赖。
- DataSourceConfig 控制来源、产品功能、Feed 实例。
- EffectiveSourceCapabilities 是唯一运行时许可投影；UI/Bloc/Repository 不探测原始 capabilities。
- Repository 可组合远端接口、本地 DAO 和其他 Repository；它不等于一个远端接口。
- 来源实例、能力对象和有状态 Feed 的生命周期归 source scope。

## 2. 当前主要消费者映射

| 技术能力 | Repository/编排 | 消费者/功能 | 说明 |
|---|---|---|---|
| search.videos | AppVideoSearchRepository | Search Feature | 透传 SearchQuery |
| search.creatorProfiles | AppCreatorProfileSearchRepository | Creator Search | 只转发 query/pageKey；无排序/过滤元数据 |
| creator.profile | AppCreatorProfileRepository + CreatorProfileDao + 可选搜索 fallback | Creator profile route | 直接读取优先；限流不退回搜索 |
| search.liveRooms | AppLiveRoomSearchRepository | Live search | 关键词查询 |
| search.suggest | AppSearchSuggestRepository | Search input | 联想独立 |
| video.detail + optional video.stream | AppVideoDetailRepository | Video detail/player | 详情可用不代表播放可用 |
| video.comments + optional replies | VideoCommentRepository | Comments UI | 回复能力独立注入 |
| video.danmaku | DanmakuRepository | Video player overlay | 与直播弹幕分离 |
| live.detail + optional live.stream | AppLiveRoomRepository | Live viewing | 两个能力独立注入；无流时详情可用、播放明确失败 |
| live.danmaku | DanmakuRepository | Live player overlay | 流式订阅/取消 |
| channel.videos | AppChannelVideosRepository + FeedRepository | Channel page + subscription sync | 两个消费者，不同用户开关 |
| channel.articles | FeedRepository | Subscription sync | channel_articles UI 尚未接入 |
| channel.playlists | ChannelPlaylistsRepository | Creator channel | 目录读取 |
| playlist.content | AppPlaylistContentRepository | Playlist page / full fetch | 全量抓取需有界、可恢复 |
| feeds.videos/liveRooms | HomeBloc / FeedLoadManager | Home discovery tabs | Feed 实例有状态，保留引用 |

## 3. 依赖关系与错误边界

- required：comment_replies 依赖 video_comments；effective projection 负责关闭父功能时禁用子功能。
- optional：video.stream 是 video_view 的可选子能力；详情页仍可显示。
- optional：live.stream 是 live_view 的可选子能力；EffectiveSourceCapabilities 用 `liveStreamAvailable` 单独投影。来源只有 live.detail 时 `AppLiveRoomRepository` 仍被注册，`getLiveBlocProviders` 不发送 `LoadLiveStream`，播放器显示不支持播放且不提供无效重试。
- shared consumer contract：channel.videos 被频道页和订阅后台共用；产品开关不可混同。
- alternative：CreatorProfile direct lookup 可回退搜索，但 RateLimitedFailure 不回退以避免重复消耗共享风控额度。
- stateful lifetime：YouTube discovery Feed 的 continuation token 存在 Feed 实例内；source scope 重建必须同步丢弃旧实例及其 token。
- local orchestration：FeedRepository 的行为还依赖 SubscriptionsDao、FeedDao、订阅世代与通知计数，不能归类为纯远端 Feed API。

## 4. 注入规则

1. ServiceSourceProviders 仅根据 EffectiveSourceCapabilities 注册对应 Repository。
2. Feature/Bloc 不导入具体来源包，不读取 raw capabilities。
3. Repository 缺少必须能力时返回明确失败；不得空成功。
4. 一个 Repository 可依赖多个可选能力，但要明确各方法的独立失败语义。
5. Repository 不拥有/关闭来源实例或应用根拥有的 HTTP client。
6. 有状态能力实例必须在 source scope 内保持稳定身份；过滤 Feed 只能保留原对象引用，不能复制。

## 5. 结构缺口状态

已解决（#1340）：

- CreatorProfile 按 ID 读取已从 SearchCapabilities 移入 `CreatorCapabilities.profile`；`creator_profile` 产品功能只依赖该字段。
- 直播流已从详情接口拆出为 `LiveRoomStreamRemoteDataSource`（`live.stream`）；`live_view` 由 `live.detail` 决定，`live.stream` 是可选子能力，由 `liveStreamAvailable` 单独投影。
- 搜索参数契约已审查：CreatorProfileSearch 与 LiveRoomSearch 声明空 filters/sortOptions 且只消费 query/pageKey；VideoSearch 声明并消费排序/过滤。共享 `SearchContentsRepository<T>` 保留，但新增搜索必须同时声明元数据与实际消费字段。

仍然存在：

- Channel articles 产品功能已在目录中，但当前缺少完整页面 Repository/消费者；ADR-0003 明确暂不视为已交付功能。

剩余缺口不属于 #1340 的交付范围，也不授权在后续 PR 中自行扩大重构；实施前必须逐一检查所有实现、Provider、测试和 ADR。

## 6. 非目标

- 不为每个 UI widget 创建一个 capability。
- 不把 Repository 等同 capability。
- 不创建统一万能 MediaRepository。
- 不将所有可选能力塞入一个详情接口。
- 不将订阅同步与首页发现 Feed 合并。
- 不把技术能力列表直接暴露为用户设置。