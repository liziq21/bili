# 生产代码重复审计与抽象决策

- 审计基线：`main`，commit `f910b943599cdd91e263a11337355f016dbb00a5`
- 审计日期：2026-12-24
- 范围：`app/lib`、`packages/data`、`packages/bilibili`、`packages/youtube`
- 性质：静态仓库审查、结构检索与代表性实现交叉核对；未修改生产代码，未运行应用或测试
- 目的：识别维护成本真实且语义可证明一致的重复；本报告不是代码相似度百分比，也不以减少 LOC 为目标

## 1. 结论摘要

本次没有发现足以支持建立 `BaseRepository`、通用分页 Bloc、跨平台 DTO 基类或新的通用 UI 层的证据。当前架构已经具备若干可复用的中立契约和专用协调器，优先复用这些能力，不应以“看起来相似”为由再造平行抽象。

审计结论分为三类：

1. **明确保留**：Bilibili / YouTube 的协议 DTO、请求映射、平台字段解析；Feed、搜索、历史、播放列表等不同消费场景的状态与生命周期；来源组合根中的平台装配差异。
2. **已有抽象，禁止重复建设**：中立分页结果 `Page<T>`、来源能力接口 `SourceCapabilities`、播放列表全页抓取 `fetchFullPlaylist`、请求世代 `RequestGeneration`、来源分页上界判断 `hasNextSourcePage`、共享 UI 准入与依赖护栏。
3. **可独立评估的窄候选**：未实现能力的统一 typed failure；YouTube 中立模型映射是否值得按模型类型局部提取；少量 Repository 透传适配是否有必要继续保留。它们都不是本次直接重构的理由，必须先核对全部消费者和错误/字段语义。

**总体决策：本 Issue 的审计阶段不建议直接抽取生产代码。** 对于候选项，先按 §7 建立单一领域的后续实施任务；没有可验证收益的项目明确保留现状。

## 2. 审计方法与限制

### 2.1 方法

- 以默认分支固定 commit 为审计基线，检查根规范、架构原则、App 模块边界、来源注入契约及共享 UI 边界。
- 对 Repository、Domain 协调器、`packages/data` 契约和来源组合根进行目录盘点。
- 使用结构化代码检索定位缓存、分页、错误构造、能力接口和中立模型映射，再阅读代表性实现及其调用边界。
- 对每个候选区分“文本/形状相似”与“行为语义一致”，并记录反例。

### 2.2 限制

- 本次没有执行 AST clone detector，也没有生成全仓重复率；因此不报告重复率、clone 数或节省行数。
- 静态检索与代表性文件核对不等于每个调用路径的动态行为验证。涉及并发、关闭、缓存失效或请求时序的判断，必须由后续契约测试验证。
- 未运行 Flutter/Dart 测试、analyze、应用或真实网络请求；本报告不声称运行时验证通过。
- 审计结论只对上述 commit 成立。实施前必须以最新默认分支重新核对文件与消费者。

## 3. 候选清单与逐项决策

### 3.1 Repository 缓存、分页与错误转换

| 候选 / 证据 | 当前语义与消费者 | 决策 | 理由、风险与后续验证 |
|---|---|---|---|
| 创作者资料缓存：`app/lib/data/repository/creator_profile_repository.dart` | `AppCreatorProfileRepository` 按 sourceId + creator ID 读写 DAO 缓存；同 ID 的并发请求通过 `_inFlight` 合并；优先精确资料能力，受限时不退回搜索，再以搜索结果兜底。 | **保留为专用 Repository** | 缓存命中、限流、搜索回退与并发合并是该领域特有语义。抽成通用 CacheRepository 会把 DAO、来源身份、fallback 和错误策略参数化，增加隐式行为。验证重点：并发同 ID、不同 sourceId、直接接口限流、缓存写入失败。 |
| Feed 增量同步：`app/lib/data/repository/feed_repository.dart` | 订阅 Feed 按频道拉取视频/文章，按本地边界停止，限制每频道页数，分别处理能力缺失、部分失败和事务回滚；与首页远端推荐 Feed 不同。 | **明确保留** | 它是同步/落库工作流，不是普通分页列表。不能与 `ChannelVideosRepository` 或首页 Feed 共享一个“通用缓存分页 Repository”。验证沿用 Feed 专项工单，重点检查部分失败回滚与订阅边界。 |
| 搜索 Repository 适配：`search_contents_repository.dart`、`search/app_video_search_repository.dart`、`app_creator_profile_search_repository.dart`、`app_live_room_search_repository.dart` | 泛型 `SearchContentsRepository<T>` 已统一 App 侧形状；各适配器分别把中立 SearchQuery 转成对应 RemoteDataSource 调用。视频搜索接收完整 SearchQuery，创作者/直播间目前只消费 query 与 pageKey。 | **保留现有薄适配器；不再引入基类** | 这些类几乎只做透传，抽象收益有限；不同能力的参数表达也不完全相同。若未来搜索接口增加共同横切行为，再以真实重复为准。 |
| 明确的可选能力缺失：`video_detail_repository.dart`、`video_comment_repository.dart`、`danmaku_repository.dart`、`playlist_content_repository.dart` 中的 capability-null 分支 | 七个分支在能力未注入时构造普通 `Exception`，其中 `AppPlaylistContentRepository.fetchAll()` 是独立于分页读取的额外缺失能力分支，表达“当前来源不支持该能力”。 | **窄候选：评估中立 typed failure** | 仓库已有中立 typed failure 先例：`RateLimitedFailure`、`CommentsClosedFailure`、`PaginationChainBrokenFailure`，均由来源包适配、App 按类型消费。后续任务应沿用这一机制，并核对所有 UI/Bloc 消费者、文案归属和兼容性；不得在本次审计中直接替换。 |
| 限流重试：`app/lib/data/repository/channel_videos_repository.dart` | 只对 `RateLimitedFailure` 退避一次，随后将结果交给页面冷却逻辑。 | **保留局部策略** | 这是经验证的频道页特殊限流策略，不等同所有请求都应自动重试。不能抽成默认 Repository retry middleware。 |
| 创作者资料查询错误：`app/lib/data/repository/creator_profile_repository.dart` | `Creator profile source unavailable` 既可能表示能力未注入，也可能表示精确资料请求失败且没有搜索 fallback；`Creator profile not found` 表示按 ID 查无结果。 | **与 capability-unavailable 分开处理** | `not found` 绝不能归类为“来源不支持能力”；`source unavailable` 也不能仅凭异常文字推断为 capability-null。后续 typed failure 任务必须排除 not-found，并先区分能力缺失、上游失败与 fallback 不可用。 |

### 3.2 分页、刷新与过期响应

| 候选 / 证据 | 当前语义与消费者 | 决策 | 理由、风险与后续验证 |
|---|---|---|---|
| `packages/data/lib/src/model/paged_result.dart` | `Page<T>` / `PagedResult<T>` 是来源分页结果中立契约；`totalPages` 表示已知可达页上界，来源可根据服务端总数、`numPages`、`noMore` 或 continuation token 适配。 | **继续复用** | 不新增 App 私有的平行分页结果模型；不得把 `totalPages` 当成精确总数展示。 |
| `packages/data/lib/src/playlist/full_playlist_fetcher.dart` 与 `app/lib/data/repository/playlist_content_repository.dart` | 全页抓取算法位于 data 包，App Repository 将平台播放列表页映射为通用 VideoModel 页，再调用共享抓取器。 | **已有抽象，继续复用** | 这是跨层复用的真实案例。新增“抓取所有页”逻辑应评估复用该函数，而不是复制循环；播放列表页转模型仍由 App 适配层负责。 |
| `app/lib/domain/paged_request.dart` | `RequestGeneration` 保护刷新/查询后的旧请求写回；`hasNextSourcePage` 统一解释来源可达页上界。 | **已有抽象，继续复用** | 两者是纯逻辑小契约，不拥有 UI 状态、来源 token 或请求调度。不得再复制同语义的 generation counter / page-boundary helper。 |
| `app/lib/domain/feed_load_manager.dart` | `FeedLoadCoordinator` 按 sourceId 合并不同 manager 的同源在途订阅同步；`FeedLoadManager` 还负责通知阈值和持久化基线。 | **保留专用协调器** | 它协调的是有落库副作用的订阅同步，不是所有分页请求的通用锁。不要将其改造成全局请求管理器。 |
| `app/lib/feature/feed/feed_cubit.dart` | `loadMore()` 以 `FeedCursor(publishedAt, internalId)` 调用 `getEntriesPage(after: cursor, limit: pageSize)`，使用 keyset 游标追加；表变更触发的 `_reload()` 才按 `pageSize × 已加载页数` 扩大读取窗口。 | **明确保留场景实现** | 本地 keyset 游标、Drift watch stream 与表变更重读是三个相关但不同的机制；不能将本地 keyset 游标、远端页码/continuation 合并成一个分页 Bloc。
| 搜索、发现 Feed、频道列表、历史记录 | 搜索/发现持有来源会话或 continuation；频道列表为远端页码；历史是 DAO offset + 表更新监听；相关推荐可能没有分页能力。 | **按消费者边界保留** | 可共享经过证明的纯逻辑和中立契约，不共享整个状态机。#1266–#1269 的分页工作应以现有 #1266/#1267 契约为上游，逐个消费者验证，不能从审计报告推断这些 Issue 已完成。 |

### 3.3 `packages/data` canonical models、capability interfaces 与来源适配

| 候选 / 证据 | 当前语义与消费者 | 决策 | 理由、风险与后续验证 |
|---|---|---|---|
| `packages/data/lib/src/remote_data_source.dart`、`source_capabilities.dart`、`media_source.dart` | 中立能力接口按 Search / Video / Live / Channel / Playlist / Feed 分组；来源只声明实际能力，缺失能力以 null/空集合表达。 | **继续作为唯一能力契约** | 不新增 App 私有能力接口，也不把所有能力压入一个无边界接口。新增能力按业务域扩展并更新来源、组合根和契约测试。 |
| `packages/data/lib/src/model/*` | canonical model 承载跨来源展示/业务所需字段；来源适配层负责协议 DTO 到中立模型转换。 | **保持边界** | `packages/data` 不应依赖具体来源 DTO。不能为消除字段相似而把平台字段塞进中立模型。 |
| App Repository 对 RemoteDataSource 的包装 | Repository 处理 App 数据协调、DAO、偏好、缺失能力等；单纯透传的适配器则保持轻量。 | **按职责保留，不做机械删除** | Repository 作为注入边界和未来本地/远端组合点仍有价值；只有确认无额外职责且所有调用方可直接依赖中立接口时，才考虑删除具体薄包装。当前没有充分证据整体移除。 |

### 3.4 Bilibili / YouTube DTO 到中立模型的映射

| 候选 / 证据 | 当前语义与消费者 | 决策 | 理由、风险与后续验证 |
|---|---|---|---|
| Bilibili 视频映射：`packages/bilibili/lib/src/data/model/video_model.dart` | 多个 BPI DTO 通过扩展映射为 `VideoModel`；字段来源不同：搜索、用户投稿、热门、合集条目的播放量、时长、作者信息和日期字段并不一致。 | **保留各 DTO 映射；不合并为单一 mapper** | 例如合集优先读取 `play/stat/meta.stat`，日期在 `pubdate/created` 间回退，时长在 `length/duration` 间回退；这些差异是协议事实。可共享的 URL/日期/时长纯函数继续局部复用。 |
| Bilibili 创作者映射：`packages/bilibili/lib/src/data/model/creator_profile.dart` | 搜索结果、直播用户、用户卡片分别构造 CreatorProfile；直播状态、简介和统计字段的可用性不同。 | **保留多个 mapper** | 用户卡片不返回直播状态，不能把缺失值伪造成 false；不同 DTO 的字段和可信度不同。 |
| YouTube 视频映射：`youtube_video_search_remote_data_source.dart`、`youtube_discovery_video_feed_remote_data_source.dart`、`youtube_user_videos_remote_data_source.dart`、`youtube_playlist_content_remote_data_source.dart`、`youtube_video_detail_remote_data_source.dart` | 多个响应类型各自构造 VideoModel；详情、搜索、发现、频道和播放列表数据结构不同，日期/播放量/缩略图/作者字段来源不同。 | **窄候选：按稳定 DTO 家族评估局部 mapper** | 不应为了平台对称而把 Bilibili 与 YouTube 合并。只有两个以上消费者对同一 YouTube DTO 类型重复完全相同的字段映射时，才提取该 DTO 专属 extension；不得创建参数众多的万能 mapper。实施前用调用方与字段映射对照表证明等价。 |
| 搜索结果聚合 | Bilibili 的 `NetworkSearchResult` 同时映射聚合结果、直播间页、创作者页和视频页。 | **保留聚合/分页映射** | 多个视图来自同一个响应但保留不同结果形态；把它们合并成一张扁平模型会丢失 creatorProfile 与 creatorProfileVideos 等扩展信息。 |
| YouTube continuation 提取 | `youtube_network_search_mapper.dart` 对视频与频道响应提取 renderer/token，代码结构相似。 | **候选仅限协议 mapper 内部复用** | 两种响应的外层结构目前相近，但类型与后续变化风险不同；先补同一 mapper 内部共享遍历函数（当前已有 `_sections`）即可，不把视频/频道 renderer 合并成动态类型。 |

### 3.5 UI 共享组件准入与 Feature 内部实现

| 证据 | 当前语义 | 决策 | 风险与后续验证 |
|---|---|---|---|
| `app/docs/ui-boundaries.md` §3–§6 | 已定义 Shared UI 准入、允许依赖、禁止依赖、例外登记和自动化护栏；当前盘点声明无待定违规项。 | **沿用既有准入规则，不新增抽象层** | UI 审计应先看该文件与 `app/lib/AGENTS.md`，不能仅凭两个 Widget 视觉相似就上移。若发现新候选，补消费者、输入契约和依赖证据，再决定。 |
| Feature 私有 Widget / 跨 Feature 能力 | `player/` 已承担跨 Feature 播放与弹幕能力；`ui/` 只承担中立展示；Feature 之间不应互相导入内部实现。 | **保留当前分层** | 不把播放业务移入 Shared UI，也不把所有跨 Feature 代码搬进 Domain。按已有目录所有权和依赖测试决策。 |

### 3.6 组合根、来源能力注入与生命周期

| 证据 | 当前语义 | 决策 | 风险与后续验证 |
|---|---|---|---|
| `packages/bilibili/lib/src/bili.dart` 与 `packages/youtube/lib/src/youtube.dart` | 两个 wrapper 都实现 MediaSource，构造 SourceCapabilities 并在 close 时释放内部服务；具体能力集合、客户端所有权、探测客户端、服务实例与 Feed 实例稳定性不同。 | **明确保留各自组合根** | 结构相似不代表生命周期相同。Bili 的 client 由 App 拥有且探测客户端独立；YouTube 构造/关闭 YoutubeService；Feed 实例需要稳定以保存 continuation。抽象基类会模糊资源所有权与差异。 |
| App Source Directory / SourceScope | 由 App 组合根注册来源、校验 sourceId、创建作用域、注入同一来源实例的能力并负责关闭。 | **继续复用现有注入机制** | 不允许 Feature 自行 new 来源，不允许 App 普通业务文件导入具体平台 wrapper。所有权与关闭次数必须继续由 SourceScope 测试保障。 |
| 能力字段缺失 | capability bundle 用 null 表示可选能力缺失，Feed 使用空集合。 | **保持显式缺失语义** | 不创建“空成功”的 no-op datasource；若需要可诊断缺失错误，走 §3.1 typed failure 候选，不要同时引入另一套 capability 状态模型。 |

## 4. 明确保留清单

以下重复/相似结构目前有充分理由保留：

1. Bilibili 与 YouTube 的 API DTO、分页令牌、错误类型、请求参数和响应解析。
2. 同一中立模型由不同平台 DTO 转换时的字段来源差异。
3. 首页发现 Feed、订阅同步 Feed、频道列表、搜索结果、播放列表全页抓取和本地历史的分页/加载状态差异。
4. 不同 Feature 的错误呈现、空态、重试时机和生命周期。
5. 来源组合根中不同客户端创建、服务关闭和有状态 Feed 实例的差异。
6. 仅透传且没有额外策略的 Repository 适配器；在依赖注入边界仍需要它时，不以减少文件数为目标删除。
7. 不同 DTO 的日期、数量、时长、作者、缩略图解析逻辑，除非输入 DTO 与语义已证明完全相同。

## 5. 抽象准入与实施边界

任何后续生产代码抽取都必须同时满足：

- 至少两个真实消费者，或一个具有可记录的高复杂度/跨文件一致性风险的消费者；
- 重复行为语义一致，而非仅文本相似；
- 抽取后调用点更清楚，参数不会膨胀成 flags/callbacks/dynamic/Map；
- 明确模块所有者、依赖方向、错误语义与生命周期；
- 先补行为/契约测试，覆盖正常、失败、并发、刷新、关闭和资源所有权（按候选实际适用范围选择）；
- 不破坏来源 DTO、平台能力、扩展元数据与用户可见错误；
- 分领域、分 PR 实施；不要把多个候选合并成一次“全仓去重”。

本审计不授权重构生产代码，不代表所有候选都应实施。

## 6. 与现有工单的关系

- **#1266 / #1267**：分页与请求世代的实现工单。复用 `Page<T>`、`RequestGeneration` 和已批准的请求会话契约；本报告不替代其测试、消费者迁移或运行验证。
- **#1268 / #1269**：内容过滤与频道/历史/推荐列表边界。遵守各场景的分页与过滤语义，不将本地 offset 与远端页码合并。
- **#1067**：数据源底座、能力注入和生命周期。复用其能力接口与作用域，不另建来源基类；任何未完成的迁移仍由该 Issue 跟踪。
- **#1199–#1204**：用户可配置数据源与功能开关。技术能力缺失与用户主动禁用是不同概念；不要把本审计中的 unsupported capability 与产品功能开关混为一谈。
- **#1157**：订阅 Feed 存储/分页性能基线与治理。FeedRepository 是增量同步，不是通用分页 Repository。

## 7. 建议的后续实施任务

本次审计不直接创建生产代码 PR。建议按独立领域决定是否开以下工单：

1. **P2（候选，先决策后实施）：统一明确的 capability-unavailable typed failure**。仅覆盖 §3.1 列出的七个 capability-null 分支，盘点消费者并沿用 `packages/data` 既有 typed failure 适配机制；明确排除 `Creator profile not found`，并将创作者资料的 `source unavailable` 拆分为能力缺失、上游失败和 fallback 不可用后再决定是否纳入。
2. **P3（候选）：YouTube DTO 专属 mapper 复用评估**。只针对字段结构确实相同的 DTO 家族；先提供逐字段映射差异表，若无两个等价消费者则不实施。
3. **暂不开工单：通用 Repository、通用分页 Bloc、跨平台 DTO 基类、来源组合根基类、全局 UI 组件抽取**。当前证据不支持这些抽象。

如后续发现新的重复，先补充候选证据和反例，再决定是否更新本报告或创建 Issue。

## 8. 参考文件

- `docs/architecture-principles.md`
- `packages/AGENTS.md`
- `app/lib/AGENTS.md`
- `app/docs/source-injection.md`
- `app/docs/ui-boundaries.md`
- `packages/data/lib/src/remote_data_source.dart`
- `packages/data/lib/src/source_capabilities.dart`
- `packages/data/lib/src/model/paged_result.dart`
- `packages/data/lib/src/playlist/full_playlist_fetcher.dart`
- `app/lib/domain/paged_request.dart`
- `app/lib/domain/feed_load_manager.dart`
- `app/lib/data/repository/creator_profile_repository.dart`
- `app/lib/data/repository/feed_repository.dart`
- `packages/bilibili/lib/src/bili.dart`
- `packages/youtube/lib/src/youtube.dart`
