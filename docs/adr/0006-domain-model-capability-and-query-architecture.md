# ADR-0006: 领域模型、能力语义与查询入口架构

- **状态**：Accepted
- **日期**：2026-12-25
- **证据基线**：`main`，commit `27eb9ed6ec8a6fec5688289c741651d3588dbe73`
- **范围**：领域模型分类、技术能力、产品功能、发现/搜索/精确读取/集合查询、排序过滤分页、来源能力矩阵与 Repository 消费者关系。
- **实施工单**：[#1340](https://github.com/liziq21/bili/issues/1340)（能力契约与消费者一致性调整）
- **相关决策**：[ADR-0002](0002-source-architecture.md)、[ADR-0003](0003-user-configurable-source-features.md)、[ADR-0004](0004-aggregate-search-consumer.md)、[ADR-0005](0005-subscription-feed-sync-and-notification.md)、[ADR-0001](0001-source-module-localization.md)。

## 1. 背景

仓库已有中立模型、按业务域组织的 SourceCapabilities、App ProductFeature、EffectiveSourceCapabilities、Repository 与来源适配器。但此前缺少一组相互关联的架构事实源，容易将以下概念混为一谈：

- 领域对象与远端操作能力；
- 技术能力与用户可配置产品功能；
- 发现、搜索、按 ID 精确读取、频道内容和本地订阅同步；
- 查询入口与排序/过滤/分页参数；
- 来源接口、App Repository 和实际消费者。

本 ADR 批准五份架构文档，明确边界并确定后续代码治理方向。本 ADR 不授权一次性统一所有模型、查询参数或分页协议。

## 2. 决策

### D1. 采用分层模型，不将不同维度合并

架构分析与代码设计必须区分：
1. 领域对象；
2. 来源技术能力；
3. App 产品功能；
4. 查询入口语义；
5. 本次查询参数与分页状态；
6. Repository/Use case 编排；
7. UI/后台消费者。

各层通过明确映射关联，不互相替代。

### D2. 五份文档成为领域架构事实源

以下文档获批并纳入维护：

| 文档 | 唯一负责的事实 |
|---|---|
| [domain-model-map.md](../architecture/domain-model-map.md) | 领域对象分类、身份、生命周期、远端/本地边界 |
| [domain-capability-matrix.md](../architecture/domain-capability-matrix.md) | 技术能力语义、独立性、产品功能映射 |
| [query-model-matrix.md](../architecture/query-model-matrix.md) | 查询入口、SearchQuery、排序过滤和分页协议 |
| [capability-composition.md](../architecture/capability-composition.md) | capability → ProductFeature → Repository → consumer 组合 |
| [source-capability-matrix.md](../architecture/source-capability-matrix.md) | 当前来源实际能力声明与 Feed 实例支持情况 |

文档描述当前代码和已批准决策；不能把候选概念写成已实现能力。发生实现变化时，在同一 PR 更新对应文档和测试。

### D3. Discovery 是查询入口语义；FeedCapabilities 是当前技术契约

推荐、热门、最新、趋势、排行榜、目录等无需调用者指定关键词或目标对象即可获取集合的入口，属于发现语义候选。发现入口可以细分，但必须根据真实来源端点、分页行为和产品呈现判定。

当前 FeedCapabilities 承载多个有状态 Feed 实例。Discovery 是上层语义，不是将 FeedCapabilities 立即改名或合并成一个接口的理由。Bilibili popular 与 ranking 是不同 Feed 实例；YouTube live、gaming、podcasts 是不同 browse 入口。

“最新”必须逐端点判断：它可能是独立发现入口，也可能是搜索排序选项。不得预设。

### D4. Search 独立于 Discovery，SortOption 只是参数抽象

Search 需要关键词；精确读取使用已知 ID；频道投稿和播放列表内容需要目标集合/归属 ID；订阅同步是 App 本地工作流。

SortOption 仅表达查询排序参数。热门/推荐/排行榜不能仅因结果看起来有序就被转换成 SortOption。排序选项及请求参数由具体来源和具体搜索能力提供。FilterGroup 同理：稳定 key/value 表示参数身份，不意味着各能力共享一套过滤条件。

### D5. 保留来源差异化分页和状态所有权

Page<T> 的 totalPages 是已知可达页上界，不保证精确总页数。页码、单页、continuation token、有状态 Feed 与本地 keyset cursor 是不同协议。

continuation token 留在来源实例/具体查询会话；不得为了统一将其上移 App。Feed 实例必须保持稳定对象身份；配置过滤必须保留原对象引用。任何分页抽象变化必须先覆盖刷新替换、并发旧响应、缺 token、跨查询/实例隔离。

### D6. 技术能力维持细粒度，产品功能由 App 单独定义

视频详情与播放流、评论与评论回复、视频弹幕与直播弹幕、直播间搜索与直播推荐、频道列表与订阅同步、播放列表目录与内容都保持独立语义。

Repository 可以组合多个能力和本地数据，但不等于一个远端接口。共享一个远端接口的多个消费者可以有独立产品开关。继续遵守 ADR-0003 的有效能力投影和用户配置约束。

### D7. 领域模型按身份与生命周期治理

VideoModel 是摘要，VideoDetail 是聚合读模型；CreatorProfile 与 LocalSubscription 分离；ArticleModel 当前只服务订阅摘要；PlaylistDetail.items 是当前已加载页；VideoComment.replies 不是完整回复集合；MediaStream 是时效播放资源。跨来源持久化身份必须包含 sourceId。

不为潜在概念提前新增空接口/模型；不因字段类型不同贸然全仓统一 ID。

## 3. 现状与明确的代码缺口

以下是 #1340 实施前的基线核验，缺口 1–3 已在 #1340 关闭（见 §6）；第 4 项仍按 ADR-0005 专项追踪。

本次核验确认：
- `CreatorProfileRemoteDataSource.getProfile(id)` 是精确读取，不是搜索；当前放在 `SearchCapabilities.creatorProfile` 只是历史分组，不符合 D1/D6。
- `LiveRoomDetailRemoteDataSource` 同时暴露 `getLiveRoomDetail` 与 `getLiveRoomStream`，但二者请求与错误边界不同；`ProductFeature.liveView` 目前按一个 `live.detail` 判断可用。这与 D6 的细粒度原则不一致。
- `SearchContentsRepository<T>` 对所有搜索类型暴露 filters/sortOptions 与 SearchQuery，但 CreatorProfile 搜索实现当前只转发 query/pageKey；当前 Bilibili Creator Search 的 filters/sortOptions 为空，YouTube Creator Search sortOptions 为空，因此不把现状误报为已暴露可选项的运行时故障。后续应让能力契约表达真实支持范围。
- `FeedRepository` 仍含 `backfillPagesPerChannel = 5` 与基于本地是否有条目判断首次补齐的旧路径；ADR-0005 已明确更严格的首次同步、订阅世代和并发安全规则。此项是 ADR-0005 实施差距，不纳入本次领域模型代码重构，必须按 ADR-0005 专项处理。
- Bilibili popular、ranking、live 与 YouTube live、gaming、podcasts 真实分页协议不同，不能由统一页码语义推断。

## 4. 代码调整决策

**需要调整运行时代码，但不在本次文档提交中直接改动。** 建立一个受控实施工单，至少处理：

1. 将 CreatorProfile 精确读取能力从 SearchCapabilities 迁至独立 Creator/Profile 业务域 bundle（名称由实施者按现有命名约定确定）；同步 Bilibili 装配、ProductFeature、EffectiveSourceCapabilities、ServiceSourceProviders、Repository、测试与来源能力矩阵。
2. 将直播间流地址能力从 LiveRoomDetailRemoteDataSource 拆出独立 LiveRoomStreamRemoteDataSource；直播详情在来源无流能力时仍可独立提供。明确 live_view 的产品语义及 stream 子能力可用性；同步 Repository、Provider、播放器消费、来源适配和测试。
3. 审查 SearchContentsRepository<T> / SearchRemoteDataSource 元数据契约，使每种搜索能力声明的 filters/sortOptions 与真实可消费参数一致；不支持的参数不得静默伪装成已应用。优先最小兼容设计，不要求把所有搜索能力统一成同一参数集合。
4. 完成后更新五份架构矩阵与相关 ADR/注入文档。

工单不得顺手重写 SearchQuery、替换所有分页接口、重命名 FeedCapabilities、统一所有 ID 或重做订阅同步。ADR-0005 的差距单独追踪，避免两个实施范围交叉。

## 5. 非目标

- 不把所有发现入口收敛为一个统一 API。
- 不把推荐/热门/排行榜转换为排序选项。
- 不将来源 continuation token 移至 App。
- 不把订阅同步并入首页发现 Feed。
- 不提前实现文章阅读页、LiveSession、通用 PlaylistItem 或统一全局 ID。
- 不更改平台侧点赞/收藏/关注的产品边界。
- 不将本次文档审查描述成对所有第三方平台 API 的穷尽性验证。

## 6. 后续实施与验收

- 代码工单必须列出所有 SourceCapabilities 声明、来源实现、ProductFeature 映射、EffectiveSourceCapabilities、ServiceSourceProviders、Repository、消费者和测试触点。
- Bilibili/YouTube 及未来来源必须能只声明实际支持的能力；不支持能力不提供空实现。
- 单项能力缺失不应导致无关能力消失。
- 每个能力与查询参数映射必须有来源级测试。
- Feed/分页 token 必须有跨实例、跨查询、刷新并发和缺失 token 测试。
- PR 同步更新本文链接的五份文档、source-injection 规范和能力测试矩阵。

## 7. 实施状态

### #1340（2026-12-25）

§4 的第 1–3 项已落地，代码见 commit `0ccfef86d6624c791be5a65d1b48a708a4ae8513`：

1. `CreatorProfileRemoteDataSource` 已移入独立的 `CreatorCapabilities.profile`；`SearchCapabilities` 只保留 `creatorProfiles` 搜索。`creator_profile` 产品功能只依赖 `creator.profile`。
2. `LiveRoomDetailRemoteDataSource` 只保留 `getLiveRoomDetail`；新增 `LiveRoomStreamRemoteDataSource` 与 `LiveCapabilities.stream`。`live_view` 仍由 `live.detail` 决定，`live.stream` 是可选的子能力，投影为 `EffectiveSourceCapabilities.liveStreamAvailable`；`AppLiveRoomRepository` 在流能力缺失时返回明确失败；`getLiveBlocProviders` 不发送 `LoadLiveStream`，播放器显示“不支持播放”而不是可重试失败，Bilibili 共享同一个 live API client 与探测客户端工厂。
3. 搜索元数据与真实参数已审查：`CreatorProfileSearch`、`LiveRoomSearch`、`AggregateSearch` 声明空 filters/sortOptions 且只消费 query/pageKey；`VideoSearch` 声明并消费排序与时长过滤。共享 `SearchContentsRepository<T>` 保留，新增搜索能力必须同时声明元数据与实际消费字段，并由来源级测试锁定。

五份架构文档、`app/docs/source-injection.md` 与 `packages/data/README.md` 已同步。剩余缺口（频道专栏页消费者、ADR-0005 订阅同步）不在本工单范围。
