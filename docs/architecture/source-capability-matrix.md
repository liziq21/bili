# 来源能力支持矩阵

- 状态：Accepted（由 ADR-0006 决策）
- 证据基线：仓库 main，commit `27eb9ed6ec8a6fec5688289c741651d3588dbe73`；能力契约对齐代码见 commit `0ccfef86d6624c791be5a65d1b48a708a4ae8513`（#1340）。
- “支持”指来源代码已装配对应中立能力；不代表每个能力都有 App 产品消费者，也不代表服务端永远可用。

## 1. 当前来源支持矩阵

| 能力 | Bilibili | YouTube | 代码依据/备注 |
|---|---:|---:|---|
| AggregateSearch | 是 | 否 | BiliAggregateSearchRemoteDataSource；YouTube capabilities 未装配 |
| CreatorProfileSearch | 是 | 是 | 两侧独立搜索适配器 |
| CreatorProfile direct lookup | 是 | 否 | BiliCreatorProfileRemoteDataSource；装配在 `creator.profile` |
| LiveRoomSearch | 是 | 否 | BiliLiveRoomSearchRemoteDataSource |
| VideoSearch | 是 | 是 | 各自来源适配器 |
| SearchSuggest | 是 | 是 | 各自来源适配器 |
| VideoDetail | 是 | 是 | 各自详情适配器 |
| MediaStream | 是 | 是 | 各自播放流适配器 |
| VideoComment | 是 | 是 | YouTube 使用 continuation token |
| VideoCommentReplies | 是 | 否 | 当前 YouTube 未装配 |
| VideoDanmaku | 是 | 否 | Bilibili |
| LiveRoomDetail | 是 | 否 | BiliLiveRoomDetailRemoteDataSource；只读详情 |
| LiveRoomStream | 是 | 否 | BiliLiveRoomStreamRemoteDataSource；独立于详情 |
| LiveDanmaku | 是 | 否 | Bilibili 实时流 |
| UserVideos | 是 | 是 | 频道投稿/订阅刷新 |
| UserArticles | 是 | 否 | Bilibili |
| ChannelPlaylists | 是 | 否 | Bilibili |
| PlaylistContent | 是 | 是 | 各自适配 |
| VideoFeed instances | popular, ranking | live, gaming, podcasts | 多实例，实例 ID/标题/分页语义来源所有 |
| LiveRoomFeed instances | live | 无 | Bilibili 推荐直播间 |

## 2. Feed 实例语义

| Source | Kind | feedId | 业务语义 | 分页/行为 |
|---|---|---|---|---|
| Bilibili | videos | popular | 热门视频 | page-based，pageSize 20，noMore 映射可达页上界 |
| Bilibili | videos | ranking | 排行榜 | 单页；不应解释成 sortOption |
| Bilibili | liveRooms | live | 推荐直播间 | 推荐端点单页；不是搜索“直播” |
| YouTube | videos | live | 直播目录 | browse + continuation token |
| YouTube | videos | gaming | 游戏趋势/热门 | browse + continuation token |
| YouTube | videos | podcasts | 热门播客单集 | browse + continuation token |

Feed 的稳定身份为 `(sourceId, feedKind, feedId)`。来源实现持有 continuation 状态时，必须复用同一对象实例；配置过滤不能复制对象。Feed 标题由来源拥有并经 ADR-0001 的本地化机制解析。

## 3. 读表注意事项

- “否”表示当前代码未声明该能力，不是平台 API 永远不支持。
- “是”表示能力对象装配，不保证请求在所有网络/账号/地区条件下成功。
- LiveRoomDetail 与 LiveRoomStream 是两个单元格：来源可以实现详情而不提供播放地址，两者不再由同一接口推断。
- 各搜索能力声明自己的 filters/sortOptions；CreatorProfileSearch 与 LiveRoomSearch 声明空元数据，与只消费 query/pageKey 的实现一致。
- 频道文章支持与 channel_articles 页面已交付是两回事；当前仅部分订阅链消费。
- AggregateSearch 已有底层能力不代表 App 当前暴露综合搜索入口。
- ProductFeature 开关与 Feed 实例开关分别按 ADR-0003 执行。
- 来源能力矩阵必须在新增/移除来源能力的 PR 中更新，并由 capability contract tests 校验。

## 4. 维护规则

每个矩阵单元格必须能追溯到来源装配文件与对应实现类。新增来源时记录：
1. 声明能力的 `SourceCapabilities` 字段；
2. 具体远端数据源实现；
3. 分页/状态/token 所有者；
4. Repository/消费者；
5. 契约测试；
6. 产品功能/开关（若有）。

本矩阵是当前两来源的代码快照，不替代来源官方 API 文档，也不推断未实现能力。