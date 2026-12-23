# ADR-0004: 综合搜索（Aggregate Search）的 App 消费链边界

- **状态**：Proposed（#1205 的评估产出；等待维护者确认，确认前不改变任何实现）
- **日期**：2026-12-23
- **决策范围**：`search.aggregate` 能力在 App 侧是否需要消费链，以及综合结果的建模、分页、失败与导航语义；在「补齐消费链 / 保留能力但暂缓接入 / 删除未使用能力」之间的取舍
- **相关决策**：[ADR-0002](0002-source-architecture.md)（来源能力契约与注册）、[ADR-0003](0003-user-configurable-source-features.md)（V1 功能目录不含综合搜索）
- **关联工单**：#1205（本评估）、#1199（父工单）、#1265（决策依据，已关闭）

## 1. 背景

Bilibili 来源在 `SourceCapabilities.search.aggregate` 上声明了综合搜索能力，data 层有 `AggregateSearchRemoteDataSource` 契约，bpi 侧也已按 `/x/web-interface/wbi/search/all/v2` 的响应结构建模。但 App 内没有该能力的 Repository 实现、注入点、Bloc、路由与界面：这是「来源声明了一个技术能力」与「App 交付了一个产品功能」之间的差额。

[ADR-0003 §3.3 约束 7](0003-user-configurable-source-features.md) 已经把它排除在 V1 用户可配置功能目录之外，并说明这是**证据不足下的延后**，不是「已经可用」。本 ADR 负责补上这项证据评估：是否存在明确用户场景、真实来源能力是否可用、消费路径是否可行，并给出一个推荐结论。

非商业项目的前提也一并固定：结论不按收入或商业回报衡量，只看具体用户场景、现有体验的缺口、技术可行性与长期维护成本。

## 2. 现状（已验证事实，默认分支 `a48edea`）

| 层 | 位置 | 现状 |
|---|---|---|
| 能力契约 | `packages/data/lib/src/remote_data_source.dart:38-45` | `AggregateSearchRemoteDataSource extends SearchRemoteDataSource`，唯一方法 `searchAll(query, {pageKey})` |
| 能力声明 | `packages/data/lib/src/source_capabilities.dart:27` | `SearchCapabilities.aggregate` |
| 来源实现 | `packages/bilibili/lib/src/bili.dart:87` | `aggregate: BiliAggregateSearchRemoteDataSource(network: _searchApi)` |
| 来源适配 | `packages/bilibili/lib/src/data/source/search/bili_aggregate_search_remote_data_source.dart` | 清洗控制字符、空查询短路；`filters` / `sortOptions` 均为空列表 |
| bpi 网络模型 | `packages/bilibili/bpi/lib/src/search_result_type.dart`、`model/search/network_search_result_wrapper.dart`、`model/search/common/network_page_info.dart` | 识别 7 类结果（article、biliUser、mediaBangumi、mediaFt、liveRoom、liveUser、video），并解析每类 `pageinfo`（total / numResults / pages） |
| data 模型 | `packages/data/lib/src/model/search_results.dart:5-11` | `AggregateSearchPage extends Page<VideoModel>`，另带 `creatorProfile`、`creatorProfileVideos` |
| 来源→data 映射 | `packages/bilibili/lib/src/data/model/search_results.dart:8-18` | `asModel()` 只映射 `result.video` 与第一个 `result.biliUser`；**article / liveRoom / liveUser / mediaBangumi / mediaFt 全部丢弃**；`pageinfo` 不上抛 |
| App 类型别名 | `app/lib/data/repository/search_contents_repository.dart:17-18` | `typedef AggregateSearchRepository = SearchContentsRepository<AggregateSearchPage>`，全仓无实现 |
| App 注入 | `app/lib/providers/service_source_providers.dart:139-166` | 只注册 `VideoSearchRepository` / `CreatorProfileSearchRepository` / `LiveRoomSearchRepository` / `SearchSuggestRepository`，**没有 `aggregate` 分支** |
| App 路由与 Bloc | `app/lib/routing/route_data/search_result_route_data.dart:50-72` | 只按视频 / 创作者 / 直播三个能力创建 `SearchResultBloc` |
| App 界面 | `app/lib/feature/search/search_result_screen.dart:207-218` | tab 依次为视频 / 创作者 / 直播；`SearchResultType.all` 的文案存在但没有任何 tab 使用它 |
| 文案 | `app/lib/feature/search/search_result_type.dart:8-22` | 枚举含 `all`、`playlist`，后者注释说明「保留以便将来接入」，两者都不产生 tab |
| 测试 | `packages/bilibili/test/bili_search_remote_data_sources_test.dart:187-211` | 只覆盖控制字符清洗与空查询短路；没有页面、分页、分组或导航测试 |

## 3. 调用链

当前（没有综合搜索）：

```text
Search tab / 深链 /search?keyword= / 结果页顶部搜索框
  → SearchRouteData → ServiceSourceProviders(source 作用域)
      → SearchResultBloc<VideoModel>     → VideoSearchRepository          → search/type?search_type=video
      → SearchResultBloc<CreatorProfile> → CreatorProfileSearchRepository → search/type?search_type=bili_user
      → SearchResultBloc<LiveRoomModel>  → LiveRoomSearchRepository       → search/type?search_type=live_room
  → SearchResultScreen：每个已注册能力一个 tab；tab 首次可见时才发请求
```

若把综合搜索接进来（按现有类型别名的形状）：

```text
search.aggregate → 缺 Repository 实现 → 缺 Provider → 缺 Bloc → 缺 tab
                                    → search/all/v2 → AggregateSearchPage（仅视频 + 第一个创作者）
```

中间三层都不存在，因此「已声明能力」到「用户能看到的结果」之间当前没有任何链路。

## 4. 关键证据

### 4.1 现有结果页已经是按类别分 tab，且请求按可见性惰性发出

用一个临时 widget 测试（计数 fake repository + `SearchResultScreen`，跑完即删除，不进入仓库）在视频 / 创作者两个能力上测得：

| 步骤 | 视频请求次数 | 创作者请求次数 |
|---|---|---|
| 首帧（默认停在第一个 tab） | 1 | 0 |
| 切到创作者 tab | 1 | 1 |
| 切回视频 tab | 1 | 1（不重复请求，状态保留） |

结论：现有多类别结果并没有「一次搜索打三份请求」的成本；用户只有切到某个 tab 时才为那个类别付一次请求。若综合搜索只是新增一个「全部」tab，并且按这类设计的常见做法把「全部」作为默认落点（这一点是设计假设，不是既有实现），请求量会从「按需 1 次」变成「进页面就 1 次综合 + 其余 tab 仍各自 1 次」——是**增加**而不是减少。若「全部」不是默认落点，综合搜索就不提供任何现有 tab 没有的能力，也就没有补齐消费链的理由。

### 4.2 同一个关键词下，综合端点没有返回其他类别

仓库内唯一的综合搜索 fixture 是 `packages/bilibili/bpi/testing/search_all.json`（`packages/bilibili/bpi/tool/capture/fetch_fixtures.dart:309-320` 以关键词 `Flutter` 采集）。解析结果：

- `result` 共 12 个分组：`tips`、`brand_ad`、`esports`、`activity`、`web_game`、`card`、`media_bangumi`、`media_ft`、`bili_user`、`user`、`star`、`video`；
- 只有 `video` 有数据（20 条），其余 11 组为 0 条；
- 但同一响应的 `pageinfo` 声称 `bili_user` 有 228 条 / 12 页、`article` 有 274 条 / 14 页、`video` 1000 条 / 50 页；
- 同关键词的按类别端点 fixture 则实打实返回 20 条：`testing/search_bili_user.json` 20 条、`testing/search_article.json` 20 条、`testing/search_video.json` 20 条。

也就是说：综合端点会**声明**其他类别存在，却不在这一个响应里给出数据；要凑出「全部」tab 的内容仍然得再打按类别的请求。以当前实现采集到的样本看，综合 tab 的内容严格少于按类别 tab。

（范围限定：这是单一关键词、单一采集时刻的 fixture 结论，不宣称所有关键词都如此；但它足以否证「综合端点必然节省请求」这一前提，而该前提正是补齐消费链的主要技术理由。）

### 4.3 分页上界按类别不同，`numPages` 不能跨类别复用

| 端点 | `numPages` |
|---|---|
| `search_video.json` | 50 |
| `search_article.json` | 50 |
| `search_bili_user.json` | 12 |
| `search_live.json` | 1 |
| `search_live_user.json` | 2 |
| `search_media_bangumi.json` | 1 |
| `search_all.json` | 50（且 `pageinfo.article.pages = 14`） |

`AggregateSearchPage` 只有一个 `number` / `totalPages`（来自 `data.numPages`），没有按类别的页数，也没有 `pageinfo`。用一个全局页码表示「每类各自还有多少页」在语义上是错的：翻到第 13 页时创作者已经没有下一页，而视频还有。

综合响应的 `pageinfo` 也不能代替按类别端点：同关键词下 `pageinfo.article.pages` = 14 而 `search_article.json` 的 `numPages` = 50，`pageinfo.live_user.pages` = 0 而 `search_live_user.json` 的 `numPages` = 2。拿它设终止条件会截断文章分页、把直播用户整类跳过。

### 4.4 data 层模型丢弃 5/7 类别

`asModel()` 只产出视频列表与第一个创作者；article、liveRoom、liveUser、mediaBangumi、mediaFt 在 bpi 已解析，但离开来源包时被丢弃。`creatorProfileVideos` 字段在 App 内没有任何读取点。

### 4.5 综合能力没有筛选/排序元数据

`BiliAggregateSearchRemoteDataSource.filters` / `sortOptions` 都是空列表，而视频搜索声明了时长筛选（`VideoDurationFilter`）与排序（`PhotoOrVideoSearchSort`）。若综合 tab 复用现有筛选条，要么静默丢掉用户已保存的筛选，要么把视频专用条件套到创作者 / 直播上——两种都是把「来源查询参数」错当成「全局过滤」。

### 4.6 App 侧 `AggregateSearchRepository` 与能力签名不匹配

`SearchContentsRepository<T>` 要求 `Future<Result<Page<T>, Exception>> search(SearchQuery)`；代入 `T = AggregateSearchPage` 后得到 `Result<Page<AggregateSearchPage>>`（页的页），而能力签名是 `Result<AggregateSearchPage>`。

要满足这个 typedef，只能把单个 `AggregateSearchPage` 塞进一个 `Page<AggregateSearchPage>` 里：分页语义变成「页的页」，外层 `Page` 与内层 `AggregateSearchPage` 各自携带一份 `number` / `totalPages`；`SearchResultBloc` 则用 `PagingState` 的 `pages`、`keys`、`hasNextPage` 维护页码推进（`totalPages` 只在请求成功后用来算 `hasNextPage`，不存储），三处分页状态互相重复。全仓没有任何实现，也没有 Provider；这个 typedef 只会误导后来者以为「只差一个 Provider」。

### 4.7 其余类别在 App 内没有展示与导航目标

- `ArticleModel` 只被订阅 Feed 使用（`app/lib/data/repository/feed_repository.dart`），没有文章搜索页或文章详情路由；
- 没有 `mediaBangumi` / `mediaFt` / `liveUser` 的模型；
- 结果导航按类型分开：视频走 `onVideo`、创作者走 `onSpace`、直播走 `onLive`（`search_result_screen.dart` 三个 `_…ResultView`），并依赖当前 `ServiceSourceProviders` 的来源作用域。

因此「综合结果」即使拿到数据，也没有可打开的目标；把无法展示的类别渲染成空列表会直接违反「不支持 ≠ 无结果」。

## 5. 工单决策问题的逐条回答

1. **哪个用户旅程会触发综合搜索？与现有类型选择是否重复？**
   没有找到有证据的独立旅程。用户进入结果页后已经能在视频 / 创作者 / 直播之间切换，且每次只为自己打开的类别付一次请求（§4.1）。综合搜索唯一可能的差异是「一屏同时看到多类」，但 §4.2 显示当前端点给不出这些类别的内容。
2. **实际支持哪些结果类型？分组还是混排？排序证据是什么？**
   bpi 识别 7 类，data 模型只带走视频 + 首个创作者（§4.4）。没有任何排序证据（没有曝光、点击或用户反馈数据），混排缺少依据；按类别分组才与现有 tab 语义一致，但分组后与现有 tab 的差别只剩「一次请求」——而该收益已被 §4.2 否证。
3. **分页是全局、分组还是一次性？**
   来源侧按类别分页（`pageinfo` 实测各不同，§4.3）。全局页码是错的；分组分页需要每组独立游标与终止条件，等于把现有三个 `SearchResultBloc` 的职责在同一个页面里重做一遍。
4. **某一组失败时其余组能否可用？重试语义？**
   现有按 tab 的方案天然满足：一个 tab 失败不影响其他 tab，重试走各自的 `RetryCooldownButton` 与 `scope`（`search_result_screen.dart` 的 `_resultScope`）。综合方案要在单页内实现同等隔离，属于新增复杂度而非复用。
5. **不支持的类别如何表示？**
   必须显式区分「来源不支持该类别」与「该类别无结果」。当前既没有模型也没有入口，任何实现都必须先补这一层，不能渲染空列表。
6. **打开结果时如何保留来源身份？**
   现有实现靠结果页的 `ServiceSourceProviders(effectiveSource)` 作用域 + 按类型回调；综合结果项若只带 `VideoModel` 与一个 `CreatorProfile`，无法为其他类别携带 `(sourceId, kind, originalId)`，跨来源串台风险由缺失的模型直接引入。
7. **当前有哪个具体需求未被满足？综合方案是否更简单可靠？**
   没有证据表明现有搜索流程缺少某个场景。综合端点在样本中更不完整、分页契约更含糊、类型契约与能力签名不匹配、缺少展示与导航目标（§4.2–§4.7）。它不满足「更简单或更可靠」中的任何一条。
8. **各方案的兼容性、测试与维护影响？**
   见 §6。

## 6. 备选方案

| 方案 | 用户可见影响 | 技术改动 | 兼容性与风险 | 测试范围 | 长期维护 |
|---|---|---|---|---|---|
| **A 补齐消费链** | 结果页多一个「全部」tab；按现有端点，该 tab 大概率只显示视频，其余类别缺失或需要额外请求 | data 层新增按类别分组的模型（替换/扩展 `AggregateSearchPage`）、App 新增 Repository 实现 + Provider + Bloc + 路由 + tab + 分组 UI + 空态/部分失败 + ARB 文案；修正 §4.6 的类型别名 | 与现有 tab 语义重复；分页/失败语义需重新定义；`pageinfo` 与按类别端点不一致需要兜底 | 分组、空态、部分失败、未知类别、分页边界、跨来源身份、semantics、限流冷却，全部新增 | 最高：多一套与现有三个 Bloc 平行的状态机，且依赖一个行为不稳定的端点 |
| **B 保留能力，暂不建立 App 消费链**（推荐） | 无变化（保持 V1 现状） | 无 | 无 | 无 | 来源包保留已测试的解析适配；App 侧只需在将来重新评估 |
| **C 删除未使用能力** | 无变化 | 删除 `SearchCapabilities.aggregate`、`AggregateSearchRemoteDataSource`、`AggregateSearchPage`、Bilibili 适配与 bpi fixture 覆盖、ADR-0002 对应行 | 删除当前无消费者的代码，风险低 | 删除相关测试 | 最低，但会丢掉一个已能解析 7 类结果的适配器；若将来需要，重建成本高于保留 |

## 7. 决定（推荐）：B —— 保留能力，暂不建立 App 消费链

理由按证据排序：

1. **没有需求证据**：找不到无法由现有 tabbed 搜索满足的用户场景（§5.1）。
2. **主要技术理由不成立**：综合端点在一个真实样本里没有返回其他类别，而按类别端点返回了；「一次请求拿到全部」的前提没有被数据支持（§4.2）。
3. **接进来要先修契约**：模型丢类别、缺 `pageinfo`、类型别名与能力签名不匹配、缺展示与导航目标（§4.3、§4.4、§4.6、§4.7）。这不是「补一个 Provider」的工作量。
4. **与既有决策一致**：ADR-0003 §3.3 约束 7 已把它排除在 V1 功能目录外，ADR-0003 §7 也已把「综合搜索建立实际消费者」列为重新评估条件；ADR-0002 只把它当作来源侧能力点。
5. **保留比删除更便宜**：现有适配器与 fixture 有测试覆盖，维护成本是「端点变化时更新解析」；删除后若需求出现，需要重建 bpi 解析与 fixture 采集。

因此本 ADR 不推荐实施，也不推荐删除；`SourceCapabilities.search.aggregate`、Bilibili 适配与 bpi 模型保持原样，ADR-0003 的「不暴露为 V1 设置项」继续有效。

## 8. 重新评估的触发条件

出现下列任一证据时，本 ADR 应回到 A / C 之间重新决策，并新开实现或清理工单（不在本工单内改动实现）。这与 ADR-0003 §7 已登记的重新评估条件「综合搜索建立实际消费者」是同一判据：

- 有用户侧证据表明搜索场景缺失（例如用户反馈、搜索结果页的 tab 切换与退出行为数据、搜索后无结果率），并指向「一屏概览多类别」这一具体需求；
- 来源侧 `/search/all/v2` 能在单次请求中稳定返回多类别数据，并给出可用的按类别分页信息（需要重新采集 fixture 验证，不能凭端点文档推断）；
- 需要「搜索前的发现入口」（例如空查询页的热门 / 分类概览），且明确不替代现有结果 tab——这与本 ADR 讨论的「结果页综合搜索」是不同的产品形态，应单独评审；
- 决定删除该能力（方案 C）时。

## 9. 若将来实施（方案 A）必须满足的约束

这段不是实现计划，而是把本次评估的结论固化成约束，避免未来实现重复踩同一批坑：

- **分组而非混排**：按类别分组展示，每组独立分页与终止条件；**哪一组的数据来自哪个端点，就以该端点的分页信息为准**。按类别端点取到的是该类别自己的 `numPages`（同关键词下 `search_article.json` = 50、`search_live_user.json` = 2），综合响应的 `pageinfo`（`article.pages` = 14、`live_user.pages` = 0）只描述综合响应自身，**不得**用它给按类别端点设终止条件，否则文章会在第 14 页提前停止、直播用户会被整类跳过。分页信息缺失或冲突时按「端点明确表示结束才停止，否则保留继续加载入口」处理，并用测试锁定该兜底；不得用全局 `numPages` 代表每组页数。
- **失败隔离**：单组失败不得影响其他组；重试沿用 `RateLimitedFailure` + `RetryCooldownButton` 的按端点 `scope` 冷却，不新建第二套重试机制。
- **未知与不支持**：响应中 schema 外的模块（`tips`、`brand_ad`、`esports`、`activity`、`web_game`、`card` 等）显式忽略并记录；来源不支持的类别与新出现的类别都不得渲染成「无结果」。
- **来源身份**：结果项必须携带 `(sourceId, kind, originalId)`，打开时分别复用现有视频 / 创作者 / 直播导航；不得把 Bilibili 结果送进其他来源作用域。
- **不复用视频筛选/排序**：综合能力没有筛选/排序元数据，综合 tab 不显示筛选条，也不改写用户已保存的视频筛选偏好。
- **契约先修**：data 层先给出按类别分组的模型（并决定 `AggregateSearchPage` 的去留），App 侧的类型别名必须与能力签名一致——当前 `AggregateSearchRepository` 只能包成「页的页」，不得在其上直接加 Provider。
- **数据与测试**：以 fixture / fake 来源为准，不访问真实网络；覆盖分组、空态、部分失败、重试、未知类别、分页边界、跨来源身份与 semantics；新增文案同时进 `app_` 与 `app_zh`，并按需更新字体子集清单。
- **性能表述**：只有重新采集 fixture 证明综合端点确实减少请求后，才可以在 PR 里主张请求量收益；不得用静态推断代替实测。

## 10. 本工单不做的事

- 不实现 `AggregateSearchRepository`、Provider、Bloc、路由或 UI；
- 不修改 `SourceCapabilities`、Bilibili 来源代码、bpi 解析或 fixture；
- 不删除现有的综合搜索适配器；
- 不新增或调整 ARB 文案；
- 不改动搜索页现有的 tab、筛选、分页与限流行为。

## 11. 参考

- 能力与模型：`packages/data/lib/src/source_capabilities.dart`、`packages/data/lib/src/remote_data_source.dart`、`packages/data/lib/src/model/search_results.dart`、`packages/data/lib/src/model/paged_result.dart`
- 来源实现：`packages/bilibili/lib/src/bili.dart`、`packages/bilibili/lib/src/data/source/search/`、`packages/bilibili/lib/src/data/model/search_results.dart`
- 网络层：`packages/bilibili/bpi/lib/src/api.dart`（`WbiApiPath.searchAll` / `searchByType`）、`packages/bilibili/bpi/lib/src/model/search/`、`packages/bilibili/bpi/testing/search_*.json`
- App：`app/lib/data/repository/search_contents_repository.dart`、`app/lib/providers/service_source_providers.dart`、`app/lib/routing/route_data/search_result_route_data.dart`、`app/lib/feature/search/`
- 决策上下文：[ADR-0002](0002-source-architecture.md)、[ADR-0003](0003-user-configurable-source-features.md)、[`app/docs/source-injection.md`](../../app/docs/source-injection.md)
