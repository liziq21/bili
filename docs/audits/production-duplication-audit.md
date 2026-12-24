# 生产代码重复审计与抽象决策

> 本文件是 #1305 的审计产出。**审计阶段不修改任何生产代码**；下列每个候选都只是「发现重复」与「建议边界」，实施必须按单一领域另开 PR（见 §7）。
>
> 与 [`testing-duplication-audit.md`](testing-duplication-audit.md) 的分工：那份文档治理测试支持层（fixture、fake、widget harness、API 包测试结构），并在 §6 把生产代码重复划为独立工作流；本文档就是那个工作流的输入。

## 1. 结论摘要

本次审计的重点不是「相似代码有多少行」，而是「哪些相似行为由多个所有者各自维护，因而有行为漂移风险」。结论：**大多数看起来重复的生产代码是合理的平台/Feature 适配，真正值得抽象的只有一处「可选能力缺失」的失败语义**；其余候选要么已经由共享原语收敛，要么属于工单明确禁止的抽象（通用分页 Bloc、合并平台 DTO、跨 Feature 查询模型）。

| 编号 | 候选 | 重复证据 | 决策 |
|---|---|---|---|
| C1 | 可选能力缺失时的失败语义（`Current source does not support …`） | 4 个 Repository，7 处 | **候选抽象**（需单独决策 + 契约测试） |
| C2 | 可选能力 null-guard + 委托骨架 | 4 个 Repository，5 处 `if (_x != null)` | 保留 |
| C3 | B 站多个 DTO 的 `VideoModel asModel()` 映射 | `packages/bilibili` 6 处扩展 | 保留（仅 `_parseDuration` 已共享） |
| C4 | 分页消费者状态机（`home_bloc` / `search_result_bloc` 等） | 4 个消费者 | 保留（共享原语已收敛；通用 Bloc 属非目标） |
| C5 | 组合根 DAO provider 样板 | `repo_providers.dart` 9 处 | 保留 |
| C6 | B 站 / YouTube 平台错误投影 | `bili_result.dart` vs `ypi` 来源 | 保留（平台各自映射，中立失败类型已共享） |
| C7 | UI 共享状态/重试组件与 Feature 内联渲染 | 共享组件已被广泛消费 | 保留（逐屏迁移可另议，不强制统一） |
| C8 | 来源 DTO → 中立模型的跨包边界 | `bilibili` / `youtube` 各写各的映射 | 保留（非目标：不合并平台 DTO） |

**净结论**：本仓库的生产代码重复治理大部分**已经做过了**——`RequestGeneration`、`hasNextSourcePage`、`PaginationChainBrokenFailure`、`RateLimitedFailure`、`neutralizeBiliFailure`、`_parseDuration`、能力驱动的组合根、共享 UI 组件都已在位。剩下最值得动的是 C1，且它不是机械重构，而是一个需要先决定「是否引入类型化的能力缺失失败」的小型架构决策。

## 2. 审计范围与方法

- 范围：`app/lib`、`packages/data`、`packages/bilibili`、`packages/youtube` 的生产代码。
- 方法：
  1. 用结构搜索（`grep`/`rg` 按符号、模式、接口实现）枚举候选，而不是按文本相似度。
  2. 对每个候选人工核对调用方、业务语义、模块所有权。
  3. 对照 `docs/architecture-principles.md`、`packages/AGENTS.md`、`app/lib/AGENTS.md`、`app/docs/source-injection.md` 及相关 ADR 判定抽象归属。
- **证据限制（诚实声明）**：本文档是**代表性结构核对**，不是对全仓做的 AST 级全量克隆计数。数字（如「7 处」「5 处」）来自对具体符号的定向检索，可复核；未检索到的相似代码不因此被判定为不存在。判定「保留」的项都给出了反例或非目标依据，而不是「没找到消费者」。

## 3. 仓库现状基线（已共享的生产原语）

这些已经存在并被执行，是后续判断「还需不需要抽象」的基准：

| 原语 | 位置 | 消费者 |
|---|---|---|
| 分页世代 `RequestGeneration`、`hasNextSourcePage` | `app/lib/domain/paged_request.dart` | `home_bloc`、`search_result_bloc` |
| `PaginationChainBrokenFailure` | `packages/data/lib/src/pagination_chain_broken_failure.dart` | `home_bloc`、`search_result_bloc`、`channel_videos_cubit`、`video_comment_bloc`、多个 `youtube` 来源 |
| 中立失败类型 `RateLimitedFailure` / `CommentsClosedFailure` | `packages/data/lib/src/rate_limited_failure.dart`、`comments_closed_failure.dart` | 多个 Repository、`video_failure_panel`、`loading_error_views` |
| B 站平台异常投影 `neutralizeBiliFailure` | `packages/bilibili/lib/src/data/source/bili_result.dart` | B 站全部走 `toBiliResult()` 或自行 catch 的来源 |
| `_parseDuration`（`mm:ss` / 秒） | `packages/bilibili/lib/src/data/model/video_model.dart` | `video_model.dart` 内 5 个映射 |
| 能力驱动的组合根 | `app/lib/providers/service_source_providers.dart`（`ServiceSourceProviders` / `_SourceScope`） | 所有来源路由 |
| 共享状态/重试 UI | `app/lib/ui/common/feed_status_view.dart`、`rate_limit_retry.dart`、`empty_state.dart`、`loading_list_scaffold.dart` | 见 §4 C7 的计数 |

> 结论：本仓库并不缺「共享层」，缺的是对「还有哪些重复值得再收」的明确边界——这正是本文档要回答的。

## 4. 候选重复模式与逐项决策

每项按 #1305 要求记录：文件、调用方、重复行为、差异、维护风险、收益、抽象边界、反例、决策。

### C1. 可选能力缺失时的失败语义 —— 候选抽象

- **文件 / 站点**（`Current source does not support …`）：
  - `app/lib/data/repository/danmaku_repository.dart:34`
  - `app/lib/data/repository/video_comment_repository.dart:56`、`:75`
  - `app/lib/data/repository/video_detail_repository.dart:54`、`:74`
  - `app/lib/data/repository/playlist_content_repository.dart:50`、`:67`
- **调用方**：上述 4 个 Repository 的接口被对应 Feature 的 Cubit/Bloc 消费；错误态最终进入 `video_failure_panel`、`feed_status_view`、`loading_error_views` 等。
- **重复行为**：可选能力接口为 `null` 时，返回 `Result.error(Exception('Current source does not support <能力>'))`（`playlist_content` 的 `fetchAll` 则把同一句塞进 `FullPlaylistFetchResult.error`）。
- **差异**：仅错误文案不同（danmaku / comments / comment replies / video details / playback URLs / playlist content）；控制流一致。
- **维护风险**：这些错误当前都是**泛型 `Exception`**，UI 无法把它和「暂时失败」区分，于是会显示一个注定失败的重试入口——这正是 `video_comment_repository.dart` 里 `supportsReplies` 已经修复过的同一类问题（用能力探测避免把确定性缺失显示成可重试失败）。文案散落 7 处也意味着改一处漏六处。
- **收益**：一个类型化的 `CapabilityUnavailableFailure(String capability)`（放 `packages/data`，与 `RateLimitedFailure` / `PaginationChainBrokenFailure` 同级）让「能力缺失」可被 UI 识别为**不可重试**，并让文案只有一个来源。
- **抽象边界**：归属 `packages/data`（中立失败类型的所有者），由 `app/lib/data/repository/*` 生产，由 `app/lib/ui` / Feature 消费。**不**放到具体来源包（那会让 App 依赖平台）。
- **反例 / 反模式警告**：这**不是**「把相似字符串抽成常量」的机械重构——它改变的是错误**类型**，进而可能改变 UI 的错误态分支。因此它必须是一次单独决策 + 契约测试，而不是顺手改。若维护者决定「能力缺失继续用泛型 Exception」，则本项也应明确记录为「有意保留」，避免下个审计反复重提。
- **决策**：**候选抽象，待决策**。建议另开「`data`: 引入 `CapabilityUnavailableFailure` 并迁移 4 个 Repository」单一领域 PR，前置条件见 §7。

### C2. 可选能力 null-guard + 委托骨架 —— 保留

- **文件**：C1 的 4 个 Repository 中 5 处 `if (_remoteDataSource != null) return …`。
- **重复行为**：`if (ds != null) return ds.method(args); else <失败>`。
- **差异**：每个委托方法的签名/参数都不同（`getVideoComments`、`getMediaStream`、`fetchPlaylistContent`…）。
- **决策**：**保留**。真正可共享的只有「失败那一行」（已由 C1 覆盖）与一个 `null` 判断；抽成 `forwardCapability(ds, call)` 只会把每个方法的签名差异藏进闭包，不消除任何行为重复，反而增加间接层。符合「不以减少行数为抽象理由」。

### C3. B 站多个 DTO 的 `VideoModel asModel()` 映射 —— 保留

- **文件**：`packages/bilibili/lib/src/data/model/video_model.dart`（`NetworkVideoSearchResultX`、`NetworkBiliUserResX`、`NetworkBiliPopularVideoX`、`NetworkBiliUserVideoItemX`、`NetworkBiliPlaylistVideoItemX` 共 5 个 `asModel`）；`bili_ranking_video_feed_remote_data_source.dart:36`（`NetworkBiliRankingVideoX`）。
- **重复行为**：把不同 DTO 的字段拼成 `VideoModel`。
- **差异（即「不是重复」的理由）**：
  - title：搜索用 `parsedTitle()`（去 `<em>`），多数用 `title ?? bvid`，用户投稿列表用原始 `title`。
  - url：搜索/用户列表用 `normalizeBiliUrl(arcurl) ?? buildBiliWatchUrl(bvid)`，热门/排行榜只用 `buildBiliWatchUrl(bvid)`。
  - viewCount：`play`（int）、`int.tryParse(play)`、`stat?.view`、`play ?? stat?.view ?? meta?.stat?.view` 四种来源。
  - uploadDate：`pubdate` / `created` / `pubdate ?? created`。
  - duration：`duration`（秒）/ `_parseDuration(duration)`（`mm:ss`）/ `_parseDuration(length)`。
  - 创作者字段：`owner?.name` vs `author`，`owner?.mid` vs `mid`。
- **维护风险**：这些差异是**平台各端点的真实契约**。合并成一个带 10+ 可选参数的「通用映射」就是经典的 universal-configurable 反模式，且极易把搜索的 `mm:ss` 时长、合集端点的 `stat.view` 等特例改错。
- **收益**：低。**已经共享的部分**（`mm:ss`/秒 的 `_parseDuration`）已抽好。
- **决策**：**保留**逐 DTO 适配；不合并 DTO（非目标）。

### C4. 分页消费者状态机 —— 保留

- **文件**：`app/lib/feature/home/bloc/home_bloc.dart`（429 行）、`app/lib/feature/search/bloc/search_result_bloc.dart`（234 行）、`app/lib/feature/space/bloc/channel_videos_cubit.dart`、`app/lib/feature/video/bloc/video_comment_bloc.dart`。
- **重复行为**：`begin()` 新世代 → 发请求 → 回来时 `isCurrent(generation)` 才落状态 → `hasNextSourcePage` 决定还有没有下一页 → `PaginationChainBrokenFailure` 决定是断链还是最后一页。
- **差异**：`home_bloc` 按 `(HomeFilterKind, feedId)` 维护多张世代表，并同时跑视频与直播两条链；`search_result_bloc` 是单查询单世代；两个 Cubit 的 UI 语义不同。
- **现状**：这套「语义」已经由 `app/lib/domain/paged_request.dart` 的 `RequestGeneration` + `hasNextSourcePage` 和 `PaginationChainBrokenFailure` 收敛；各消费者只剩自己的**编排**（哪个 state 字段、怎么 append、何时 notify）。
- **决策**：**保留**。把编排也抽成公共控制器，就是 #1305 明确禁止的「通用分页 Bloc」。未来若再抽，只能是**原语**（如某个纯函数），不得是基类 Bloc。

### C5. 组合根 DAO provider 样板 —— 保留

- **文件**：`app/lib/providers/repo_providers.dart`，9 处 `RepositoryProvider<XDao>(create: (c) => c.read<AppDatabase>().xDao)`。
- **重复行为**：从 `AppDatabase` 取 DAO 并注册。
- **差异**：每个 provider 暴露不同类型（`FeedDao`、`SubscriptionsDao`、`BookmarksDao`…），行为完全相同。
- **决策**：**保留**。抽 `_daoProvider<T>(T Function(AppDatabase))` 只能省约 9 行，却要牺牲类型推断的可读性与 stack trace 清晰度；这是「样板」不是「重复行为」，无漂移风险。

### C6. B 站 / YouTube 平台错误投影 —— 保留

- **文件**：`packages/bilibili/lib/src/data/source/bili_result.dart`（`neutralizeBiliFailure`：风控 → `RateLimitedFailure`；`12061` 评论关闭 → `CommentsClosedFailure`）。YouTube 侧没有同名函数，来源在 `catch` 中直接 `Result.error(...)`。
- **重复行为**：把平台异常投影到 `data` 的中立失败类型。
- **差异**：B 站有风控码与业务码；YouTube（`ypi`）的失败面不同。
- **决策**：**保留**平台本地映射。中立失败类型已在 `packages/data` 共享，每个平台只需把自己的错误码映射过去；**不要**造一个跨平台的 `neutralizeFailure` 分发器——那会让 App 或 `data` 认识平台类型，违反依赖方向。

### C7. UI 共享状态/重试组件与 Feature 内联渲染 —— 保留（逐屏迁移可另议）

- **现状（已被广泛消费，说明抽象成功）**：`FeedStatusView` 5 个非 ui 文件、`EmptyState` 7、`LoadingListScaffold` 7、`VideoCard` 12、`LiveRoomCard` 2、`MetadataLine` 3；`ui/common/rate_limit_retry.dart` 被 10+ Feature 文件 import。
- **残留**：22 个 `app/lib/feature` 文件直接构造 `CircularProgressIndicator`。
- **差异**：其中多数是**按钮级/局部** spinner（提交中、播放缓冲），本就不该用页面级 `FeedStatusView`；少数是页面级加载态，理论上可复用 `LoadingListScaffold`/`FeedStatusView`，但 sliver vs box、重试回调接线逐屏不同。
- **决策**：**保留**，不做强制统一。若后续要收，只能逐屏按 widget 测试迁移，且**不得**再造一个「万能页面状态组件」。按钮级 spinner 保持内联是正确用法。

### C8. 来源 DTO → 中立模型的跨包边界 —— 保留

- **事实**：`packages/bilibili` 的 `asModel` 与 `packages/youtube` 的 `asFeedModel` 都产出 `model` 包的 `VideoModel`，但映射代码各写各的。
- **决策**：**保留**。这正是架构要求的边界：来源包拥有自己的 DTO 与映射，App 只认 `data`/`model` 的中立契约。合并两份映射或让 App 依赖平台 DTO 都是非目标（#1305「不合并 Bilibili 与 YouTube 的平台 DTO」「不让 App 依赖具体来源实现」）。

## 5. 明确保留清单（非候选）

以下**不是**重复，不进入抽象候选：

- 各 Feature 的查询模型 / Filter / Sort 值对象（语义不同，禁止强行统一）。
- 各平台 DTO 与其到 `model` 的映射（平台所有权，禁止合并）。
- 各 Repository 的构造函数与依赖装配（依赖图不同）。
- 组合根里的 DAO/Repository provider 样板（C5）。
- 每个分页消费者自己的 state 字段与 append 编排（C4）。
- 按钮级加载 spinner、逐屏错误面板（C7）。

## 6. 生产代码抽取准入标准

任何「候选抽象」进入实施前必须全部满足（对应 #1305 要求 2/4/5）：

1. **≥2 个真实消费者**，且它们的**行为语义一致**（不是文本相似）。只有一个消费者 → 不抽。
2. 抽出的东西有**明确架构归属**（`packages/data` 的中立契约 / `model` 的值类型 / `app/lib/ui` 的共享组件 / `app/lib/domain` 的纯逻辑），不引入新的跨层依赖，不让 App 认识平台类型。
3. 抽象**不吞掉平台/Feature 的真实差异**；差异以参数或类型表达，且参数数量受控（避免 universal-configurable 反模式）。
4. 有**反例分析**：列出至少一个「看似重复但不该合并」的样本并说明为何不合并。
5. 有**契约测试**覆盖抽取前后的行为等价（错误类型、分页上界、失败分支），且不改动既有断言强度。
6. 不以「减少行数」为理由；收益必须落在**行为一致性 / 可识别性 / 单一事实源**上。

## 7. 分阶段执行计划

审计阶段到此为止；实施按单一领域分批、每批一个 PR：

- **批次 1（唯一推荐先做）**：C1 —— `packages/data` 引入 `CapabilityUnavailableFailure`，迁移 4 个 Repository 的 7 处，更新受影响的 UI 错误态与契约测试。
  - 前置：维护者确认「能力缺失应不可重试」这一语义（与既有 `supportsReplies` 的取向一致）。
  - 契约测试：每个 Repository 在能力接口为 `null` 时返回 `CapabilityUnavailableFailure`；UI 对它的分支不显示「重试」。
  - 回滚面小：只动错误类型，不动请求逻辑。
- **批次 2（可选）**：C7 的页面级加载态逐屏迁移（每屏单独 PR + widget 测试），不做万能组件。
- **不排期**：C2–C6、C8 均判定保留，除非出现新的行为漂移证据再重新评估。

## 8. 验证要求（实施时）

- 受影响包：`dart analyze --fatal-infos --fatal-warnings` / 仓库根 `flutter analyze --fatal-infos --fatal-warnings`。
- 契约测试与 widget 测试按 `docs/testing-guidelines.md` 编写；新增测试文件登记 `tool/test_matrix.py` 并重生成 `TEST_MATRIX.md`。
- 每个批次 PR 必须列出：迁移文件、保留的重复及原因、执行的命令与结果（不得把未执行的检查描述为通过）。

## 9. 风险与明确非目标

- **非目标**（来自 #1305）：不创建 `BaseRepository` 或通用分页 Bloc；不强制统一不同 Feature 的查询模型；不让 App 依赖具体来源或按 `sourceId`/platform 分支；不合并 Bilibili 与 YouTube 的平台 DTO；不以减少代码行数为抽象理由。
- **风险**：C1 若推进，错误类型变化可能改变某些 UI 分支的可见行为；必须由契约测试锁定「不可重试」语义，并逐屏核对错误面板。
- **本文档的局限**：代表性结构核对，非全仓 AST 克隆普查；判定「保留」均附反例或非目标依据，但仍可能存在未被检索到的候选。

## 10. 主要依据

- `docs/architecture-principles.md`（依赖方向、能力优先、来源所有权、稳定标识）。
- `packages/AGENTS.md`、`app/lib/AGENTS.md`、`app/docs/source-injection.md`。
- `docs/audits/testing-duplication-audit.md` §6（生产代码重复为独立工作流）。
- 代码证据：`app/lib/domain/paged_request.dart`、`app/lib/data/repository/*`、`packages/data/lib/src/*failure*.dart`、`packages/bilibili/lib/src/data/source/bili_result.dart`、`packages/bilibili/lib/src/data/model/video_model.dart`、`app/lib/providers/repo_providers.dart`、`app/lib/providers/service_source_providers.dart`、`app/lib/ui/common/*`。
