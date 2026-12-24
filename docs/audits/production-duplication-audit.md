# 生产代码重复审计与抽象决策

> 本文件是 #1305 的审计产出。**审计阶段不修改任何生产代码**；下列每个候选都只是「发现重复」与「建议边界」，实施必须按单一领域另开 PR（见 §7）。
>
> 与 [`testing-duplication-audit.md`](testing-duplication-audit.md) 的分工：那份文档治理测试支持层，并在 §6 把生产代码重复划为独立工作流；本文档就是那个工作流的输入。

## 1. 结论摘要

审计的问题不是「相似代码有多少行」，而是「哪些相似行为由多个所有者各自维护、因而会漂移」。结论：**大部分生产重复已被共享原语收敛；真正值得抽象的是少数「可选能力缺失」的失败语义与两处小型并发/生命周期原语**；其余要么是合理的平台/Feature 适配，要么属于工单明确禁止的抽象（通用分页 Bloc、合并平台 DTO、跨 Feature 查询模型）。

| 编号 | 候选 | 重复证据 | 决策 |
|---|---|---|---|
| C1 | 可选能力缺失时的失败语义 | 4 个 Repository，7 处；其中 4 处因条件注册在应用内不可达 | **候选抽象（范围缩小）+ 死分支清理** |
| C2 | 可选能力 null-guard + 委托骨架 | 4 个 Repository，5 处可选能力 null-guard | 保留 |
| C3 | B 站多个 DTO 的 `VideoModel asModel()` | `packages/bilibili` 6 处扩展，`_parseDuration` 复用 4 处 | 保留（`_parseDuration` 已共享） |
| C4 | 分页消费者状态机 | 4 个消费者：分页世代 2/4、断链失败 4/4 | 保留（通用 Bloc 属非目标） |
| C5 | 组合根 DAO provider 样板 | `repo_providers.dart` 8 处 | 保留 |
| C6 | B 站 / YouTube 平台错误投影 | `bili_result.dart` vs `ypi` 来源 | 保留（平台各自映射） |
| C7 | UI 共享状态/重试组件与 Feature 内联渲染 | 共享组件已被广泛消费 | 保留（逐屏可另议） |
| C8 | 来源 DTO → 中立模型的跨包边界 | `bilibili` / `youtube` 各写各的映射 | 保留（非目标） |
| C9 | 进行中请求合并（in-flight coalescing） | 4 套实现，3 种协调形态（按 id / 按 sourceId / 单槽） | **候选抽象（小型原语）** |
| C10 | 来源关闭生命周期 | 2 处 `MediaSource.close()` 错误处理 | **候选抽象（小型 helper）** |

已核对、**未发现重复**的范围见 §4.11（Repository 缓存、`packages/data` canonical models、capability interfaces）。

**净结论**：`RequestGeneration`、`hasNextSourcePage`、`PaginationChainBrokenFailure`、`RateLimitedFailure`、`neutralizeBiliFailure`、`_parseDuration`、能力驱动的组合根、共享 UI 组件都已在位。C1 的真实改动面比「7 处」小得多——条件注册让其中 4 处成为不可达分支；真正用户可见的「不支持却给重试」发生在 Widget 层。C9/C10 是两个低风险的小原语，可合并到一个「并发与生命周期原语」PR。

## 2. 审计范围与方法

- 范围：`app/lib`、`packages/data`、`packages/bilibili`、`packages/youtube` 的生产代码，覆盖 #1305 的六个重点范围（Repository 缓存/分页/刷新/错误转换、`paged_request` 与分页消费者、`packages/data` canonical/capability/来源映射、Bili/YouTube DTO→中立模型、UI 共享组件准入、组合根/来源注入/生命周期）。
- 方法：
  1. 结构搜索（`grep`/`rg` 按符号、模式、接口实现）枚举候选，而非按文本相似度。
  2. 对每个候选人工核对调用方、业务语义、模块所有权，并**核对装配是否让分支可达**（例如条件注册会让「不支持」分支成为死代码）。
  3. 对照 `docs/architecture-principles.md`、`packages/AGENTS.md`、`app/lib/AGENTS.md`、`app/docs/source-injection.md` 及相关 ADR 判定抽象归属。
- **证据限制（诚实声明）**：本文档是**代表性结构核对**，不是全仓 AST 级全量克隆计数。数字来自对具体符号的定向检索，可复核；未检索到的相似代码不因此被判定为不存在。判定「保留」的项都给出反例或非目标依据，而非「没找到消费者」。

## 3. 仓库现状基线（已共享的生产原语）

| 原语 | 位置 | 消费者 |
|---|---|---|
| 分页世代 `RequestGeneration`、`hasNextSourcePage` | `app/lib/domain/paged_request.dart` | `home_bloc`、`search_result_bloc`（2 个） |
| `PaginationChainBrokenFailure` | `packages/data/lib/src/pagination_chain_broken_failure.dart` | `home_bloc`、`search_result_bloc`、`channel_videos_cubit`、`video_comment_bloc`、多个 `youtube` 来源（4 个 app 消费者） |
| 中立失败类型 `RateLimitedFailure` / `CommentsClosedFailure` | `packages/data/lib/src/rate_limited_failure.dart`、`comments_closed_failure.dart` | 多个 Repository、`video_failure_panel`、`loading_error_views` |
| B 站平台异常投影 `neutralizeBiliFailure` | `packages/bilibili/lib/src/data/source/bili_result.dart` | B 站走 `toBiliResult()` 或自行 catch 的来源 |
| `_parseDuration`（`mm:ss` / 秒） | `packages/bilibili/lib/src/data/model/video_model.dart:81` | 同文件 4 个映射（`:16`、`:30`、`:57`、`:74`）；`NetworkBiliPopularVideoX` 直接用整数 `duration`，不经过它 |
| 能力驱动的组合根 | `app/lib/providers/service_source_providers.dart`（`ServiceSourceProviders` / `_SourceScope`） | 所有来源路由 |
| 共享状态/重试 UI | `app/lib/ui/common/feed_status_view.dart`、`rate_limit_retry.dart`、`empty_state.dart`、`loading_list_scaffold.dart` | 见 §4 C7 |

## 4. 候选重复模式与逐项决策

每项按 #1305 要求记录：文件、调用方、重复行为、差异、维护风险、收益、抽象边界、反例、决策。

### C1. 可选能力缺失时的失败语义 —— 候选抽象（范围缩小）+ 死分支清理

- **文件 / 站点**（`Current source does not support …`）：
  - `app/lib/data/repository/danmaku_repository.dart:34`
  - `app/lib/data/repository/video_comment_repository.dart:56`、`:75`
  - `app/lib/data/repository/video_detail_repository.dart:54`、`:74`
  - `app/lib/data/repository/playlist_content_repository.dart:50`、`:67`
- **关键事实：条件注册让部分分支不可达。** `app/lib/providers/service_source_providers.dart` 只在能力存在时注册对应 Repository：
  - `DanmakuRepository` 仅当 `capabilities.video.danmaku != null`（`:181–186`）→ `danmaku_repository.dart:34` **应用内不可达**（缺能力时 `danmaku_overlay` 读到的 provider 为 null）。
  - `PlaylistContentRepository` 仅当 `capabilities.playlist.content != null`（`:190–195`）→ `playlist_content_repository.dart:50`、`:67` **不可达**。
  - `VideoDetailRepository` 仅当 `capabilities.video.detail != null`（`:167–173`）→ `video_detail_repository.dart:54`（详情）**不可达**；但同一 Repository 的 `mediaStreamDataSource` 可为 null，故 `:74`（播放地址）**可达**。
  - `VideoCommentRepository` 在「评论能力或回复能力任一存在」时注册（`:174–180`）→ `:56`（评论）与 `:75`（回复）在「只有其一」的组合下**各自可达**。
  - 因此 7 处中约 **4 处不可达**（死分支），真正可达的是 `video_comment:56/:75` 与 `video_detail:74`。
- **调用方（按类型区分，不都是 Bloc）**：
  - `VideoDetailRepository`、`VideoCommentRepository` → 由 Cubit/Bloc 消费（`video_state`、`video_comment_state`）。
  - `DanmakuRepository` → 由 Widget（`danmaku_overlay`）直接读取。
  - `PlaylistContentRepository` → 由 Widget（`PlaylistScreen._loadDetail()`）直接读取；**Repository 缺失时它自行返回 `Exception('Playlist content source unavailable')` 并仍给出 `onRetry`**——这才是用户可见的「不支持却给重试」，但它不在上述 7 处之内。
- **重复行为**：可选能力接口为 null 时返回泛型 `Exception('Current source does not support <能力>')`（`playlist_content.fetchAll` 塞进 `FullPlaylistFetchResult.error`）。
- **差异**：仅文案不同；但**可达性不同**——有的分支是活代码，有的是条件注册后的死分支。
- **维护风险**：可达分支用泛型 `Exception`，UI 无法区分「能力缺失（不可重试）」与「暂时失败（可重试）」——与 `video_comment_repository.supportsReplies` 已修复的是同一类问题。死分支则误导读者以为需要处理。
- **收益**：对**可达**分支引入类型化 `CapabilityUnavailableFailure(String capability)`（放 `packages/data`，与 `RateLimitedFailure` 同级），让 UI 识别为不可重试、文案单一来源；对**不可达**分支单独做「死分支清理」，让装配方式（条件注册 vs 总是注册后返回不支持）一致。
- **抽象边界**：`CapabilityUnavailableFailure` 归 `packages/data`；由 `app/lib/data/repository/*` 生产、`app/lib/ui`/Feature 消费；**不**放来源包（避免 App 依赖平台）。
- **反例 / 反模式警告**：这不是「把相似字符串抽成常量」的机械重构——它改变错误**类型**，进而可能改变 UI 错误态分支，必须单独决策 + 契约测试。若维护者决定保留泛型 `Exception`，也应在本文档记录为「有意保留」，避免下个审计反复重提。另外，真正该修的用户可见问题在 `PlaylistScreen._loadDetail` 这类 Widget 层，需要单独核对，**不在**本 7 处范围内。
- **决策**：**候选抽象（范围缩小到可达分支）+ 死分支清理（独立小 PR）**。前置：维护者确认「能力缺失应不可重试」；契约测试锁定每个 Repository 在能力为 null 时的返回类型与 UI 分支。

### C2. 可选能力 null-guard + 委托骨架 —— 保留

- **文件**：C1 的 4 个 Repository 中 5 处可选能力 null-guard（变量包括 `_remoteDataSource`、`_repliesDataSource`、`_mediaStreamDataSource`，以及 `playlist_content.fetchAll` 里的局部 `remoteDataSource` 反向检查）。
- **重复行为**：`if (ds != null) return ds.method(args); else <失败>`。
- **差异**：每个委托方法的签名/参数都不同。
- **决策**：**保留**。可共享的只有「失败那一行」（C1 覆盖）与一个 null 判断；抽 `forwardCapability(ds, call)` 只把签名差异藏进闭包，不消除行为重复，反而增加间接层。符合「不以减少行数为抽象理由」。

### C3. B 站多个 DTO 的 `VideoModel asModel()` 映射 —— 保留

- **文件**：`packages/bilibili/lib/src/data/model/video_model.dart`（5 个 `asModel`：`NetworkVideoSearchResultX`、`NetworkBiliUserResX`、`NetworkBiliPopularVideoX`、`NetworkBiliUserVideoItemX`、`NetworkBiliPlaylistVideoItemX`）；`bili_ranking_video_feed_remote_data_source.dart:36`（`NetworkBiliRankingVideoX`）。
- **重复行为**：把不同 DTO 的字段拼成 `VideoModel`。
- **差异（即「不是重复」的理由，已逐行核对）**：
  - title：`parsedTitle()`（去 `<em>`）**只有搜索端点**（`video_model.dart:9`）；裸 `title` **只有用户搜索结果** `NetworkBiliUserResX`（`:25`）；`title ?? bvid` 有 4 个端点（`:38` 热门、`:52` 用户投稿、`:67` 合集，及排行榜）。
  - url：搜索/用户列表用 `normalizeBiliUrl(arcurl) ?? buildBiliWatchUrl(bvid)`，热门/排行榜只用 `buildBiliWatchUrl(bvid)`。
  - viewCount：`play`、`int.tryParse(play)`、`stat?.view`、`play ?? stat?.view ?? meta?.stat?.view` 四种来源。
  - uploadDate：`pubdate` / `created` / `pubdate ?? created`。
  - duration：`_parseDuration` 复用 **4 处**（`:16`、`:30`、`:57`、`:74`）；热门直接用整数 `duration`（`:38` 起）。
  - 创作者字段：`owner?.name` vs `author`，`owner?.mid` vs `mid`。
- **维护风险**：这些差异是各端点的真实契约；合并成带 10+ 可选参数的「通用映射」就是 universal-configurable 反模式，易把搜索的 `mm:ss`、合集的 `stat.view` 改错。
- **收益**：低。已共享的 `_parseDuration` 已抽好。
- **决策**：**保留**逐 DTO 适配；不合并 DTO（非目标）。

### C4. 分页消费者状态机 —— 保留（区分「世代」与「断链」）

- **文件**：`app/lib/feature/home/bloc/home_bloc.dart`（429 行）、`app/lib/feature/search/bloc/search_result_bloc.dart`（234 行）、`app/lib/feature/space/bloc/channel_videos_cubit.dart`、`app/lib/feature/video/bloc/video_comment_bloc.dart`。
- **收敛程度（分开陈述，避免自相矛盾）**：
  - **分页世代 / 上界判定**（`RequestGeneration` + `hasNextSourcePage`）：**只有 2/4** 使用——`home_bloc`、`search_result_bloc`。
  - **断链失败语义**（`PaginationChainBrokenFailure`）：**4/4** 使用。
  - `channel_videos_cubit.dart:39` 直接 `hasNextPage: nextPage < success.totalPages`；`video_comment_bloc.dart:79`、`:121` 直接比较页码与 `totalPages`——它们共享断链语义，但**没有**复用世代替换/上界原语。
- **差异**：`home_bloc` 按 `(HomeFilterKind, feedId)` 维护多张世代表并同时跑视频与直播；`search_result_bloc` 单查询单世代；两个 Cubit 直接比较页码。
- **决策**：**保留**。把编排抽成公共控制器就是 #1305 禁止的「通用分页 Bloc」。若后续要收，只能是**原语**（如纯函数），不得是基类 Bloc；可考虑让两个 Cubit 也复用 `hasNextSourcePage` 以统一上界语义（低风险，单独评估）。

### C5. 组合根 DAO provider 样板 —— 保留

- **文件**：`app/lib/providers/repo_providers.dart:45–66`，**8 处** `RepositoryProvider<XDao>(create: (c) => c.read<AppDatabase>().xDao)`（`RecentSearchQueryDao`、`MediaHistoryDao`、`BookmarksDao`、`WatchLaterDao`、`SubscriptionsDao`、`PlaylistsDao`、`CreatorProfileDao`、`FeedDao`）。
- **不计入**：`:30` 的 `RepositoryProvider<AppDatabase>` 负责数据库创建与 `close()`，是有独立生命周期的另一种 provider，不属于 DAO 读取样板。
- **决策**：**保留**。抽 `_daoProvider<T>(T Function(AppDatabase))` 只能省约 8 行，却牺牲类型推断可读性；这是「样板」不是「重复行为」，无漂移风险。

### C6. B 站 / YouTube 平台错误投影 —— 保留

- **文件**：`packages/bilibili/lib/src/data/source/bili_result.dart`（`neutralizeBiliFailure`：风控 → `RateLimitedFailure`；`12061` 评论关闭 → `CommentsClosedFailure`）。YouTube 侧无同名函数，来源在 `catch` 中直接 `Result.error(...)`。
- **差异**：B 站有风控码与业务码；YouTube（`ypi`）失败面不同。
- **决策**：**保留**平台本地映射。中立失败类型已在 `packages/data` 共享；**不要**造跨平台 `neutralizeFailure` 分发器（会让 App/`data` 认识平台类型，违反依赖方向）。

### C7. UI 共享状态/重试组件与 Feature 内联渲染 —— 保留（逐屏迁移可另议）

- **现状（抽象成功）**：`FeedStatusView` 5 个非 ui 文件、`EmptyState` 7、`LoadingListScaffold` 7、`VideoCard` 12、`LiveRoomCard` 2、`MetadataLine` 3；`ui/common/rate_limit_retry.dart` 被 10+ Feature 文件 import。
- **残留**：22 个 `app/lib/feature` 文件直接构造 `CircularProgressIndicator`，多为按钮级/局部 spinner（提交中、缓冲），本就不该用页面级 `FeedStatusView`；少数页面级加载态可复用 `LoadingListScaffold`/`FeedStatusView`，但 sliver vs box、重试接线逐屏不同。
- **决策**：**保留**，不强制统一。若要收，只能逐屏按 widget 测试迁移，且**不得**造「万能页面状态组件」。按钮级 spinner 保持内联是正确用法。

### C8. 来源 DTO → 中立模型的跨包边界 —— 保留

- **事实**：`packages/bilibili` 的 `asModel` 与 `packages/youtube` 的 `asFeedModel` 都产出 `model` 的 `VideoModel`，但映射各写各的。
- **决策**：**保留**。这正是架构边界：来源包拥有自己的 DTO 与映射，App 只认 `data`/`model` 的中立契约。合并或让 App 依赖平台 DTO 都是非目标。

### C9. 进行中请求合并（in-flight coalescing）—— 候选抽象（小型原语）

- **4 套实现（已核对）**：
  1. `app/lib/data/repository/creator_profile_repository.dart:19–26`：`Map<String, Future<...>>` 按 id 去重（`??=` + `whenComplete` 移除）。
  2. `app/lib/domain/feed_load_manager.dart:16–30`（`FeedLoadCoordinator`）：`Map<String, Future<FeedLoadResult>>` 按 sourceId 去重，`identical` 校验后移除。
  3. `app/lib/domain/feed_load_manager.dart:49–64`（`FeedLoadManager._inFlight`）：单槽 Future（无 coordinator 时的回退）。
  4. `app/lib/feature/feed/feed_cubit.dart:75`、`:391–399`（`_inFlightRefresh`）：单槽 Future 的刷新去重。
  - （`search_bloc.dart` 的 `_inFlightSuggests` 是计数器，不是合并，不计入。）
- **重复行为**：同一键/同一槽位的并发调用复用同一个 Future，完成后清理。
- **差异**：键粒度（按 id / 按 sourceId / 单槽）与归属层（Repository / domain manager / Cubit）不同；`FeedLoadCoordinator` 还带 `identical` 防止旧 Future 清理新槽位。
- **维护风险**：4 套「移除时机」逻辑，任何一套漏 `whenComplete` 就会让失败结果被永久缓存；`identical` 这类细节只在其中一处出现。
- **收益**：一个极小的纯 Dart 原语（如 `MapKeyedSingleFlight<K,V>` 与 `SingleFlight<V>`）可统一「复用 + 清理 + 旧 Future 不覆盖新槽位」，并集中测试。
- **抽象边界**：纯逻辑，归 `app/lib/domain/`（或 `packages/data` 的 utility），**不**是 BaseRepository；它只合并「进行中 Future」，不碰缓存策略或错误语义。
- **反例**：`creator_profile_repository` 的键是「实体 id」，`FeedLoadCoordinator` 的键是「来源 id」，`feed_cubit` 是「单槽」——三者生命周期不同，不能强行用同一个实例；但**去重+清理算法**相同，适合抽算法而非抽状态。
- **决策**：**候选抽象（低风险）**。建议与 C10 合并为一个「并发与生命周期原语」PR，先补 `MapKeyedSingleFlight`/`SingleFlight` 的单测，再逐处替换。

### C10. 来源关闭生命周期 —— 候选抽象（小型 helper）

- **2 处实现**：
  - `app/lib/providers/service_source_providers.dart:100–113`（`_SourceScopeState._closeSource`）：`unawaited(Future.sync(source.close).catchError(log))`，用于 `dispose`/重建（不能阻塞 UI 销毁）。
  - `app/lib/providers/cross_source_feed_loader.dart:171–173`：`await source?.close()` 于 `finally` 中，`catch` 记录日志（后台刷新可等待）。
- **重复行为**：关闭 `MediaSource` 并记录失败日志。
- **差异**：一处 **unawaited**（销毁路径不可阻塞），一处 **awaited**（刷新路径可等待）。这是有意差异，不是疏忽。
- **维护风险**：两处各自写 `catchError`/`try-catch` 日志，措辞与字段不一致；新增关闭点容易漏记日志或错误 await。
- **收益**：一个 `closeSourceQuietly(MediaSource?, {bool await = false})` 之类的小 helper，统一日志与空判断，`await` 由参数表达。
- **抽象边界**：`app/lib/providers/`（或 `domain/`）内的纯 helper；**不**接管来源所有权。
- **决策**：**候选抽象（低风险）**。需保留「销毁不可阻塞 vs 刷新可等待」的差异；若不希望引入参数化 helper，则至少统一日志格式。可与 C9 合并到同一 PR。

### 4.11 已核对但未发现重复的范围

- **Repository 缓存**：目前只有 `AppCreatorProfileRepository`（`creator_profile_repository.dart`）做 DAO + `_inFlight` 缓存；其余 Repository 无缓存。单消费者 → 无重复，保留。
- **`packages/data` canonical models / capability interfaces**：`remote_data_source.dart` 是能力接口的**单一来源**（`abstract class ... RemoteDataSource` 全仓仅此一处定义，跨包 `uniq -d` 无重复名）；`media_source.dart`、`source_capabilities.dart` 同样是唯一契约。无重复，保留。
- **刷新**：刷新去重由 C9 的 4 套 in-flight 实现承担，已在 C9 覆盖。
- **分页上界判定**：`hasNextSourcePage` 已存在但仅 2/4 使用（见 C4）；两个 Cubit 的直接比较是**待评估的统一点**，不是重复抽象，故不单列。

## 5. 明确保留清单（非候选）

- 各 Feature 的查询模型 / Filter / Sort 值对象（语义不同，禁止强行统一）。
- 各平台 DTO 与其到 `model` 的映射（平台所有权，禁止合并）。
- 各 Repository 的构造函数与依赖装配（依赖图不同）。
- 组合根里的 DAO/Repository provider 样板（C5）。
- 每个分页消费者自己的 state 字段与 append 编排（C4）。
- 按钮级加载 spinner、逐屏错误面板（C7）。
- `packages/data` 的 canonical models / capability interfaces（单一来源，§4.11）。
- 单消费者的 Repository 缓存（§4.11）。

## 6. 生产代码抽取准入标准

任何「候选抽象」进入实施前必须全部满足（对应 #1305 要求 2/4/5）：

1. **≥2 个真实消费者**，且**行为语义一致**（不是文本相似）；一个消费者 → 不抽。
2. 抽出的东西有**明确架构归属**（`packages/data` 中立契约 / `model` 值类型 / `app/lib/ui` 共享组件 / `app/lib/domain` 纯逻辑），不引入跨层依赖，不让 App 认识平台类型。
3. 抽象**不吞掉平台/Feature 的真实差异**；差异以参数或类型表达，参数数量受控（避免 universal-configurable 反模式）。
4. 有**反例分析**：至少列一个「看似重复但不该合并」的样本并说明。
5. 有**契约测试**覆盖抽取前后的行为等价（错误类型、分页上界、并发去重、关闭 await 语义），不改动既有断言强度。
6. 不以「减少行数」为理由；收益必须落在**行为一致性 / 可识别性 / 单一事实源**上。

## 7. 分阶段执行计划

审计阶段到此为止；实施按单一领域分批、每批一个 PR：

- **批次 1（推荐先做，最小）**：C1 的**死分支清理**——把 `danmaku_repository:34`、`playlist_content_repository:50/:67`、`video_detail_repository:54` 这些条件注册后不可达的分支统一为「注册即保证能力存在」或显式删除，并让装配方式一致。纯清理，不动错误语义。
- **批次 2**：C1 的**可达分支**类型化——`packages/data` 引入 `CapabilityUnavailableFailure`，迁移 `video_comment:56/:75`、`video_detail:74`，更新 UI 错误态 + 契约测试；并核对 `PlaylistScreen._loadDetail` 等 Widget 层的「不支持却给重试」。
- **批次 3（低风险原语）**：C9 + C10 合并——`MapKeyedSingleFlight`/`SingleFlight` 与 `closeSourceQuietly`，先单测再逐处替换。
- **批次 4（可选）**：C7 页面级加载态逐屏迁移（每屏单独 PR + widget 测试），不做万能组件。
- **不排期**：C2–C6、C8 判定保留，除非出现新的行为漂移证据再评估。

## 8. 验证要求（实施时）

- 受影响包：`dart analyze --fatal-infos --fatal-warnings` / 仓库根 `flutter analyze --fatal-infos --fatal-warnings`。
- 契约/单元/widget 测试按 `docs/testing-guidelines.md` 编写；新增测试文件登记 `tool/test_matrix.py` 并重生成 `TEST_MATRIX.md`。
- 每个批次 PR 必须列出：迁移文件、保留的重复及原因、执行的命令与结果（不得把未执行的检查描述为通过）。

## 9. 风险与明确非目标

- **非目标**（来自 #1305）：不创建 `BaseRepository` 或通用分页 Bloc；不强制统一不同 Feature 的查询模型；不让 App 依赖具体来源或按 `sourceId`/platform 分支；不合并 Bilibili 与 YouTube 的平台 DTO；不以减少代码行数为抽象理由。
- **风险**：C1 批次 2 改变错误类型可能改变 UI 分支，须由契约测试锁定「不可重试」语义；C9 替换需保留各实现的键粒度与清理时机；C10 必须保留「销毁不可阻塞 vs 刷新可等待」差异。
- **本文档局限**：代表性结构核对，非全仓 AST 克隆普查；判定「保留」均附反例或非目标依据，仍可能存在未检索到的候选。

## 10. 主要依据

- `docs/architecture-principles.md`（依赖方向、能力优先、来源所有权、稳定标识）。
- `packages/AGENTS.md`、`app/lib/AGENTS.md`、`app/docs/source-injection.md`。
- `docs/audits/testing-duplication-audit.md` §6（生产代码重复为独立工作流）。
- 代码证据：`app/lib/domain/paged_request.dart`、`app/lib/data/repository/*`、`app/lib/domain/feed_load_manager.dart`、`app/lib/feature/feed/feed_cubit.dart`、`app/lib/providers/service_source_providers.dart`、`app/lib/providers/cross_source_feed_loader.dart`、`app/lib/providers/repo_providers.dart`、`packages/data/lib/src/*.dart`、`packages/bilibili/lib/src/data/source/bili_result.dart`、`packages/bilibili/lib/src/data/model/video_model.dart`、`app/lib/ui/common/*`。
