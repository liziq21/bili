# 架构原则：模块边界、数据源与本地化

状态：生效（2026-12-10）

本文件是「数据源模块边界、依赖方向、文案所有权、稳定标识、注册与 fallback」的**唯一长期事实源**。根目录 [`AGENTS.md`](../AGENTS.md)、[`packages/AGENTS.md`](../packages/AGENTS.md)、[`app/AGENTS.md`](../app/AGENTS.md)、[`app/lib/AGENTS.md`](../app/lib/AGENTS.md) 和 [`app/docs/source-injection.md`](../app/docs/source-injection.md) 只保留各自适用范围内的短规则，并链接到本文件；它们不重复定义这里的架构事实。

本文件落实 [ADR-0001](adr/0001-source-module-localization.md)；[ADR-0002](adr/0002-source-architecture.md) 当前为 Proposed，其目标模型在获批并由 #1067 落地后生效，在此之前不改变现有运行契约。分工固定：

- **本文件**：模块依赖方向、能力优先、模块所有权、本地化边界、稳定标识、Locale 动态性、注册方式、fallback 原则、文档事实源。
- **ADR-0001**：本地化决策的背景、方案对比，以及来源注册、delegate/Locale 回退和 fallback 顺序的完整规则（§4.1–§4.6）。本文件不重述这些实现规则，需要逐条判定时以 ADR-0001 为准。
- **ADR-0002**（Proposed）：数据源能力组合的目标形态（业务域强类型 bundle）、来源身份与生命周期、实例级依赖注入、隔离与错误语义、契约测试和 AI-first 可开发性的完整决策。本文件只固定能力优先与依赖方向；ADR-0002 获批并由 #1067 落地前，现有实现仍以当前规范和 `app/docs/source-injection.md` 为准。
- **`docs/product-boundary.md`**：产品定位与产品边界（无需登录、只读平台、本地订阅、个人数据边界及产品层面的来源接入原则）。
- **`docs/product-roadmap.md`**：产品阶段、优先级、用户旅程验收标准与明确非目标；不替代产品边界，也不定义架构原则。
- **`packages/AGENTS.md`**：package 分类、命令、中立 Data 契约和 API 子包通用规范。
- **`app/lib/AGENTS.md`**：`app/lib` 内部模块职责与依赖边界。
- **`app/docs/source-injection.md`**：数据源目录、路由作用域、能力驱动注入与生命周期。
- **`app/docs/ui-boundaries.md`**：共享 UI 的准入标准、依赖盘点与历史例外。

出现冲突时：可执行配置（`.fvmrc`、`pubspec.yaml`、`analysis_options.yaml`、workflow 文件）优先于文档；同一层文档之间，本文件拥有架构原则，其他文件拥有各自领域细节。若本文件与其他文档不一致，修复文档使其一致，不要同时保留两套互相矛盾的规范。

## 1. 模块地图与依赖方向

### 1.1 Workspace 模块

| 模块 | 类型 | 依赖方向 | 职责 |
|---|---|---|---|
| `packages/model` | 纯 Dart | 不依赖任何 workspace package | 跨包共享应用模型（`UserData`、`ThemeConfig`、`Result<T, E>` 等） |
| `packages/data` | 纯 Dart | 只依赖 `model` | 中立媒体模型、`RemoteDataSource`、搜索/分页原语、可选 capability interfaces |
| `packages/bilibili/bpi` | 纯 Dart | 不依赖 workspace package 或 Flutter | Bilibili Web API 网络包 |
| `packages/youtube/ypi` | 纯 Dart | 不依赖 workspace package 或 Flutter | YouTube InnerTube 网络包 |
| `packages/bilibili` | Flutter | 依赖 `data`、`model`、`bpi` | Bilibili 平台 wrapper、远端数据源实现、平台本地化 |
| `packages/youtube` | Flutter | 依赖 `data`、`model`、`ypi` | YouTube 平台 wrapper、远端数据源实现、平台本地化 |
| `app` | Flutter | 依赖 `data`、`model`、`bilibili`、`youtube` | 应用、Feature、路由、组合根、Repository、数据库、共享 UI |

下图箭头 `──►` 表示「依赖」：

```text
app ──► bilibili ──► bpi
    ├──► youtube  ──► ypi
    ├──► data ──► model
    └──► model

bilibili ──► data, model
youtube  ──► data, model

bpi / ypi：纯 Dart 网络包，不依赖任何 workspace package 或 Flutter，只被对应来源包使用。
model：纯 Dart，不依赖任何 workspace package。
```

### 1.2 强制依赖规则

1. `model` 不依赖其他 workspace package。
2. `data` 只依赖 `model`，保持纯 Dart：不依赖 Flutter SDK、`BuildContext`、`Localizations`、具体来源包或 App。
3. 具体来源包（`bilibili`、`youtube`）依赖中立契约（`data`、`model`）与各自的 `bpi`/`ypi`；来源包之间不互相依赖。
4. `bpi`、`ypi` 保持纯 Dart，不依赖任何 workspace package 或 Flutter。
5. App 组合根（`app/lib/providers/`）是唯一允许 import `package:bilibili` / `package:youtube` 的位置。`app/lib` 中除 `providers/` 外的任何文件都不得 import 具体来源包。
6. 共享 UI（`app/lib/ui/`）与 Feature 不得 import 具体来源包，也不得按平台名称/类型 switch 决定能力。
7. 不得通过互相 import 形成循环依赖，也不得让低层共享模块反向依赖 Feature。

自动化护栏：`app/test/ui/ui_layer_imports_test.dart` 与 `app/test/providers/media_sources_provider_test.dart` 执行 import 边界断言。边界变化时更新测试和文档，不得通过放宽扫描规则掩盖反向依赖。

## 2. 能力优先

App Repository 与 Feature 依赖 `packages/data` 的 **capability interface**（例如 `VideoSearchRemoteDataSource`、`VideoDetailRemoteDataSource`、`VideoCommentRemoteDataSource`、`DanmakuRemoteDataSource`），不按 source ID 或平台名称判断某个功能是否可用。

- 一个数据源可以实现部分能力；缺少能力是该来源的运行时支持边界，不是让 App 按平台名称分支的理由。
- `ServiceSourceProviders` 依据能力接口是否为非空决定注入哪些 Repository，不使用 source ID 的 `switch`。
- 缺少可选能力时，页面呈现明确的不可用状态或隐藏对应 UI，不用一个隐藏「不支持」行为的通用 Repository 伪装成已注入能力。
- 若 App 需要的请求参数无法由中立接口表达，先扩展 `packages/data` 的接口，不在 App 中对具体平台类型做 downcast。

来源聚合、能力组合与来源生命周期的目标形态以 [ADR-0002](adr/0002-source-architecture.md)（Proposed）§5 为准；获批并由 #1067 落地前仍按当前实现。本文件只固定能力优先与依赖方向。数据源生命周期、作用域和注入细节以 [`app/docs/source-injection.md`](../app/docs/source-injection.md) 为准。

## 3. 模块所有权

所有权按「谁最了解这块内容」划分，不按调用方便划分。

| 内容 | 所有者 | 说明 |
|---|---|---|
| 来源专属 API 适配、端点、请求/响应映射 | 对应来源包 | 平台差异在来源包内适配到 `packages/data` 的中立接口 |
| 来源专属用户可见文案及其翻译资源（来源名称、过滤器组/选项、排序选项、Feed/分区标题） | 对应来源包 | 使用该包自己的 ARB、`LocalizationsDelegate` 和生成类 |
| App 通用用户可见文案（按钮、通用空态、通用错误提示、设置说明） | App ARB | 经 `AppLocalizations` 读取 |
| 中立模型、能力接口、分页原语 | `packages/data` | 不含来源专属文案，不依赖 Flutter |
| 具体来源包的组装、注册与适配 | App 组合根 | 唯一 import 具体来源包的位置 |

- 不得把来源专属文案复制进 App ARB。
- 不得在共享组件里硬编码来源文案。
- 不得把 App 通用文案放进来源包。

来源名称的所有权归来源包，并按 `sourceId` 经组合根的 `SourceNameResolver` 解析（契约在 `app/lib/l10n/source_name_resolver.dart`，实现在 `app/lib/providers/source_name_provider.dart`）；未注册的来源回退到调用方传入的显示名（目录名或 App 通用占位），而不是借用其他来源的翻译，也不直接把内部 `sourceId` 展示给用户。

## 4. 本地化边界

- `packages/data` 与 `packages/model` 保持纯 Dart，不依赖 Flutter、`BuildContext`、`Localizations`、生成的本地化类或 App；不得把 Flutter 本地化契约放进这两个包。
- 来源包拥有并导出自己的本地化资源/API；来源 Adapter 与其 `LocalizationsDelegate` 必须配套注册。
- App 组合根按 `sourceId` 注册/适配来源本地化能力。
- 共享 UI 只消费解析后的 `String`，不导入具体来源包，不读取具体来源类型。

来源注册、delegate 与 Locale 回退的详细约束见 [ADR-0001 §4.1、§4.3、§4.4](adr/0001-source-module-localization.md)；本文件只固定边界原则。

## 5. 稳定标识与显示文案分离

以下字段是**稳定机器标识**，用于比较、请求参数、持久化、恢复选择和解析分发：

- `MediaSourceDefinition.id`、`MediaSource.id`、`sourceId`
- `FilterOption.value`
- `FilterGroup.key`
- `SortOption.value`
- `feedId`

规则：

- 稳定标识不得随 Locale 变化，也不得使用翻译后的字符串替代。
- 不得把翻译文案作为 ID、持久化值或 API 请求参数。
- 来源专属用户可见文案只由来源本地化解析器在当前 Locale 下生成，不作为业务身份；App 通用文案仍由 App ARB 提供。

`FilterOption.label` / `FilterGroup.label` / `SortOption.label` 只作为可显示的中立 fallback：不得作为翻译 key、API token 或稳定标识。`FilterGroup` 转换/复制后必须保留 `key`，来源作用域由调用方传递；详细规则见 [ADR-0001 §4.2、§4.6](adr/0001-source-module-localization.md)，本文件不重复。

## 6. Locale 动态性

- 本地化文案必须在当前 `BuildContext`/Locale 下解析。
- 不得在数据源实例构造时把文案缓存成固定字符串。
- 切换 Locale 后，同一个 `sourceId`/`option`/`group`/`sort`/`feedId` 应显示新 Locale 的文案，无需重建数据源实例。

## 7. 注册与静态链接

- 当前 Flutter 来源注册是**编译期静态注册**：新增来源要在 App 依赖和组合根显式登记，不声称支持运行时动态发现、反射加载、热插拔或远程下载。
- 注册键使用规范化 `sourceId`；`filter`/`group`/`sort`/`feed` 的查找限定在当前来源命名空间内，不得跨来源复用翻译。
- 目标是新增来源只新增该来源的翻译资源、适配声明和组合根注册，不修改既有来源 Adapter 的内部逻辑；新增来源只需在 `defaultSourceLocalizationRegistrations` 中登记一条 Adapter 与其 `LocalizationsDelegate`，解析器本身不再按来源增加分支。能力可按小型接口拆分，避免空实现泛滥。

注册唯一性、命名空间与 delegate 配套的细节见 [ADR-0001 §4.4](adr/0001-source-module-localization.md)。来源定义、能力 bundle 与工厂注册的目标模型见 [ADR-0002 §5.3](adr/0002-source-architecture.md)（Proposed，获批并由 #1067 落地后生效）。

## 8. Fallback

- 未知来源、未知选项/组/排序/Feed、缺失翻译必须走**明确、可测试**的 fallback。
- 不得借用其他来源的翻译器。
- 不得把内部 key、空字符串或 `null` 直接展示给用户。
- fallback 的逐条判定顺序（当前 Locale → 来源配置的备用 Locale → 中立 fallback → App 通用占位）以 [ADR-0001 §4.5](adr/0001-source-module-localization.md) 为准；本文件只要求该顺序被实现、被测试且两条接入路径（delegate 回退与解析层显式回退）对用户产生一致结果。

## 9. 文档事实源与变更流程

- 每条原则只在一个地方完整定义；其他 AGENTS/文档以短规则和链接引用，不复制全文。
- 修改本文件涉及的原则时，同步检查并更新引用它的 AGENTS 文件和领域文档，避免规则漂移。
- 文档与可执行配置冲突时，以可执行配置为准，并在同一次改动中修复文档。
- 新增来源、修改本地化边界、改变稳定标识或 fallback 顺序，属于架构变更：必须引用 [ADR-0001](adr/0001-source-module-localization.md)，必要时新增或更新 ADR。
- 普通功能 PR 不应顺手做大规模架构迁移；发现额外问题时记录为独立 Issue，不擅自扩大当前 PR。

## 10. 分页消费会话

- 当前已接入共享契约的列表消费（首页 Feed、搜索结果）拥有自己的分页游标与请求世代；其他列表（如频道视频、视频评论、播放列表）各自持有游标，不得跨页面、跨 tab 或跨来源共享可变分页链。频道视频与播放列表没有消费方请求世代，改用来源侧的「过期响应报链断裂」兜底（见下文两条），而不是让过期响应伪装成最后一页。
- 来源的 `Page.totalPages` 是「已知可达页上界」，不是保证存在的总页数；消费方用 `hasNextSourcePage` 判断是否还有下一页，不把它当作精确总数展示，也不以「没有下一页」为由重新请求首屏。
- 所有基于 continuation token 的来源共用一条规则：翻页请求（第 2 页及以后）没有本页专属的续页令牌时（换了查询/排序、刷新替换了分页链、换了来源实例），返回 `PaginationChainBrokenFailure`（`packages/data`，字段为稳定资源标识与请求页码），不得省略令牌去请求首屏、把第一页结果当成第 N 页返回，也不得以空成功页表示「链断了」——空成功页只表示真实的「没有更多数据」。当前落点：YouTube 视频搜索、创作者搜索、发现页 Feed、视频评论、频道视频、播放列表内容。首屏缺少续页令牌仍是正常业务结果（结束列表；评论首屏无令牌表示评论区关闭/没有评论），非法页码仍是输入错误，都不转成本失败类型。
- 消费方收到 `PaginationChainBrokenFailure` 必须：保留已加载的页面与条目，把当前分页会话标记为终止（`hasNextPage` / `hasMore` = false），不提供对同一页无效的重试入口，也不把它当作可重试的网络失败展示；用户主动刷新或重建查询时请求第 1 页，由来源重建分页链。日志记录资源标识与页码，不记录原始搜索词、鉴权信息或完整 continuation token。
- 来源侧的分页链按资源身份隔离（查询 + 参数、`videoId`、`channelId`、`playlistId` 或来源实例自身），并用 epoch/会话标识保护异步写回：首屏刷新先推进该资源的 epoch 并清理旧令牌，响应返回后只有 epoch 仍是当前值才允许写回令牌。过期响应（链已被刷新替换）一律返回 `PaginationChainBrokenFailure`，不得伪装成 `totalPages = page` 的「最后一页」——那会让消费方静默停止翻页或把被截断的播放列表判为已抓完；也不得把令牌写回新链。
- epoch 保护的是「刷新替换链」这一类竞态：只有当前 epoch 的响应可以改令牌表，其余响应只报告链断裂。同一 epoch 内的并发请求不由来源排序，消费方必须串行化同一分页会话的请求（仓库内四个消费者都如此），否则后完成的前页响应会裁掉后页刚写入的令牌。
- 刷新首屏必须开启新的请求世代（`RequestGeneration`）；旧世代返回的结果无论成功还是失败都要丢弃，不能写进新条件的状态。
- 会话身份必须包含来源与类型：同一个 `feedId` 在视频流与直播流之间是两条独立会话，不得只按 id 共享状态。
- 搜索查询身份由 `app/lib/domain/search_query_identity.dart` 的 `SearchQueryIdentity` 定义，字段固定为 `sourceId + searchKind + normalizedQuery + sortValue + filterValues`：`pageKey` 是分页位置、continuation token 是来源游标，两者都不属于查询身份；关键词只做首尾空白处理，大小写折叠必须由来源契约证明；排序用稳定的 `SortOption.value`（无排序为 null）；筛选用 `FilterGroup.key` 与稳定 option/wire value，按 key 稳定排序，不使用 label、本地化文案、Map 插入顺序或 runtimeType。身份值不可变，构造时复制并规范化筛选值。
- 搜索结果状态区分 `desiredQueryIdentity`（用户当前选择与下一次请求目标）与 `displayedQueryIdentity`（现有 pages 实际所属查询）。两者不等时可以暂时保留旧 pages，但界面必须标出「旧结果 / 刷新中」的可访问状态，不得把旧结果冒充成当前选择的结果；只有新查询首屏成功后才在同一状态里原子提交 pages 与 displayed 身份；首屏失败保留旧 pages 与旧 displayed 身份，错误归属 desired 身份。旧查询首屏或续页的迟到响应（成功或失败）都不得改写 pages、身份、错误或分页游标。
- 续页令牌归来源包所有：YouTube 发现页 Feed 按 Feed 实例（live/gaming/podcasts）持有自己的令牌表与 epoch，搜索按「查询 + 参数」或「关键词 + 页码」再加实例隔离；令牌不进入 App 状态、App 查询身份、日志或通用分页协调器。切换 tab、刷新替换链、来源实例替换与旧响应晚到时，只有当前 epoch 的响应可以写回令牌。
- 共享分页实现位于 `app/lib/domain/paged_request.dart`，由首页（`HomeBloc`）与搜索（`SearchResultBloc`）共用；搜索查询身份位于 `app/lib/domain/search_query_identity.dart`，只由搜索结果的 Bloc 与状态使用。搜索与 Feed 各自保留自己的 Bloc、状态与 UI，不引入通用 QueryBloc/PagingBloc，也不按来源 ID 或平台名称分支。来源专属的游标与续页令牌仍留在来源包内，不进入共享组件。

## 11. 本地内容过滤与可见分页管线

本地内容过滤（#1268）是客户端展示层能力，不是来源查询参数，也不是服务端筛选。规则模型与持久化位于纯 Dart 的 `app/lib/domain/content_filter_rules.dart` 与 `content_filter_rules_repository.dart`，不依赖 Flutter UI、具体 Bloc 或来源实现；`packages/data` 的 `Page<T>`、`PagedResult<T>`、`SearchQuery`、`SourceCapabilities` 与各来源 RemoteDataSource 契约保持不变，不另建平行查询或分页模型。

- **规则与匹配**：规则默认关闭，空关键词等同不筛选；关键词去除首尾空白、大小写不敏感、按字面量匹配（非正则），任一关键词命中即隐藏；空关键词忽略，重复规则合并。缺失或空白标题保留，不把创作者名等字段隐式纳入匹配。配置通过现有偏好存储持久化并带 schema 版本，损坏或不支持的版本回退为空规则（不筛选）；规则设置 UI 属于单独交付。
- **适用范围**：首页发现流（视频与直播 Feed）、搜索结果（视频与直播标题；创作者结果没有标题字段且不得按名称隐式匹配，因此保留）以及视频详情的相关推荐。历史、收藏、稍后观看、订阅管理、创作者主页与播放列表不应用过滤；本能力不删除原始数据、不向来源发送规则、不改变来源 API 参数。
- **原始与可见数据**：过滤位于来源转换和必要去重之后、展示之前。`FeedSectionState` 保留来源原始条目（`rawItems` / `allItems`），`SearchResultState` 保留原始 `pagingState.pages`（去重后）；可见列表与可见分页状态由当前规则从原始缓存投影得到，过滤后的列表不能作为唯一缓存。分页页码、续页令牌、查询身份与请求世代始终以原始页/游标为准。
- **规则更新与迟到响应**：规则变更只从已加载的原始缓存重算可见结果，不重发来源请求；规则删除后可恢复内容。响应到达时按当时的最新规则计算；来源/查询世代变化或在途请求属于旧一代时，响应按既有分页会话规则丢弃。订阅在各自 Bloc/页面释放时取消，不建立跨页面万能 Bloc 或通用表达式引擎。
- **空页、继续与失败**：连续可见结果为空且来源仍有下一页时自动续页，单次最多自动加载 `kMaxConsecutiveEmptyPages = 5` 个来源页；达到上限仍有下一页时显示明确的继续加载入口，不宣告列表结束。失败保留已加载原始结果、游标与可重试位置，重试重复失败的来源页而不是回到首屏。界面区分「来源无结果」「全部被过滤」「仍有后续页」与「失败」。无分页的相关推荐不制造翻页入口。
- **测试落点**：纯规则与仓库测试在 `app/test/domain/content_filter_rules_test.dart`；首页/搜索/相关推荐的状态与 Widget 测试在 `app/test/feature/home/home_content_filter_test.dart`、`app/test/feature/search/search_result_content_filter_test.dart`、`app/test/feature/video/recommendations_content_filter_test.dart`；历史与收藏不被过滤由 `app/test/feature/media_library/local_library_screen_test.dart` 验证。


## 附录 A：术语

- **来源包（source package）**：`packages/bilibili`、`packages/youtube` 等提供具体平台能力的 Flutter 包。
- **组合根（composition root）**：`app/lib/providers/` 等组装具体来源包、注册适配与解析器的位置。
- **来源作用域（source scope）**：由 `ServiceSourceProviders` 创建、拥有一个来源实例的子树。
- **中立（neutral）**：不绑定具体平台、不依赖 Flutter 表现层的契约与模型，位于 `packages/data`。
- **稳定标识（stable identifier）**：不随 Locale 变化、用于比较/持久化/请求/分发的机器标识。
- **Adapter/Resolver**：App 组合根按 `sourceId` 分发到来源包本地化 API 的适配对象。

## 附录 B：允许与禁止示例

允许：

```text
Feature ──► App Repository ──► packages/data capability interface
Routing ──► Feature
Providers（组合根）──► package:bilibili / package:youtube
共享 UI ──► Design / l10n / packages:data 中立模型
来源包 ──► 自己的 ARB / Localizations / Extension
```

禁止：

```text
packages/data / packages/model ──✕──► Flutter / BuildContext / Localizations / App
共享 UI / Feature ──✕──► package:bilibili / package:youtube
App Repository ──✕──► 按 sourceId 或平台名称 switch 决定能力
共享 UI ──✕──► 按具体来源 Dart 类型 switch 解析文案
任意模块 ──✕──► 用翻译文案充当 ID / 持久化值 / API 参数
来源 A ──✕──► 借用来源 B 的翻译器解析来源 A 的 key
```

## 附录 C：当前实现现状（快照，不是目标）

以下描述的是当前代码事实，用于让规范与实现可对照；迁移由关联 Issues 分阶段完成，本文件不把它们固化为目标。

- `SearchLabelResolver` 接口位于 `app/lib/feature/search/search_label_resolver.dart`；组合根实现 `MediaSourceSearchLabelResolver` 位于 `app/lib/providers/search_label_provider.dart`，按规范化 `sourceId` 在 `SourceLocalizationRegistry` 中查找来源 Adapter，不再按来源 Dart 类型分支，也不再以 YouTube Localizations 作为组标题的默认解析器。未注册来源、未知 key 或 Adapter 不拥有该选项时回退到中立 `label`；该 `label` 必须是可显示文案，内部 key 或 API token 不能作为展示 fallback（ADR-0001 §4.5.5–4.5.6）。#998 已把 Bilibili/YouTube 的 `FilterOption` / `FilterGroup` / `SortOption` label 统一为可显示 fallback，并把 YouTube duration 的序列化 `value` 与 label 解耦。
- `SourceLocalizationRegistry` 与各来源 Adapter 位于 `app/lib/providers/media_sources_provider.dart`；`defaultSourceLocalizationRegistrations` 是 Adapter 与其 `LocalizationsDelegate` 的唯一登记处，来源 `LocalizationsDelegate` 与解析器注册表都从它派生（`MaterialApp.localizationsDelegates` 在 `app/lib/app.dart` 中再与 App/Material 的 delegate 合并）。Adapter 先取当前 Locale 的文案，缺失时回退到该来源声明的备用 Locale（当前来源 ARB 模板语言为 `zh`，常量定义在各自 Adapter 内）。
- `SourceNameResolver` 契约位于 `app/lib/l10n/source_name_resolver.dart`；组合根实现 `MediaSourceSourceNameResolver` 位于 `app/lib/providers/source_name_provider.dart`，来源名称按 `sourceId` 解析，未注册来源回退到调用方传入的显示名（目录名或 App 占位 `unknownSource`），不展示内部 `sourceId`。
- `CreatorAudienceCountResolver` 契约位于 `app/lib/l10n/creator_audience_count_resolver.dart`；组合根实现 `MediaSourceCreatorAudienceCountResolver` 位于 `app/lib/providers/creator_audience_count_provider.dart`，经 `SourceLocalizationRegistry` 分发到来源包的受众数量术语（Bilibili `followersCount`、YouTube `subscribersCount`）。未注册来源或来源不提供该文案时只显示格式化数量，不借用其他平台的术语；共享 UI 不再按 `sourceId` 分支（#1142）。
- `FeedTitleResolver` 接口位于 `app/lib/feature/home/feed_title_resolver.dart`；组合根实现 `MediaSourceFeedTitleResolver` 位于 `app/lib/providers/feed_title_provider.dart`，通过 `SourceLocalizationRegistry` 按 `sourceId` 分发到来源包 `feedTitle(feedId)`，并按当前 Locale → 来源备用 Locale → 调用方数据层标题的顺序回退。`feedId` 是稳定机器标识，来源包只映射已知静态 Feed；API 返回的动态标题不进入静态映射。
- 来源专属文案盘点和迁移清单见 [`source-localization-migration.md`](source-localization-migration.md)
  （#996）；#997–#999 的实现应以该清单记录的当前代码事实为输入，不在盘点之外提前做大规模 API 变更。
- 运行时默认语言为中文，由 `app/lib/app.dart` 的 `supportedLocales` 首位决定；该行为属于本文件 §4 的本地化边界；Locale 回退与来源文案解析细节以 [ADR-0001](adr/0001-source-module-localization.md) 为准。

## 附录 D：新增来源检查清单

新增一个数据源模块时，至少确认：

1. 来源包依赖 `data`、`model` 和自身的纯 Dart API 子包，不反向依赖 App 或其他来源包。
2. 来源专属用户可见文案放在来源包自己的 ARB/Localizations，不进入 App ARB。
3. 来源包导出本地化 API（Extension/函数），供组合根调用。
4. 在 App 组合根的源目录中登记源定义与工厂，并在 `defaultSourceLocalizationRegistrations` 中为该来源登记一条 Adapter 与其 `LocalizationsDelegate`；解析器注册表与 `MaterialApp.localizationsDelegates` 都从这一处派生，不需要修改既有解析器分支。
5. 注册键使用规范化 `sourceId`，重复注册显式失败。
6. 为未知来源、未知 key、缺失翻译提供明确、可测试的 fallback。
7. 更新相关 import 边界测试和本地化测试，确保共享 UI 仍不 import 具体来源包。
8. 若引入新架构边界或改变 fallback 顺序，更新 [ADR-0001](adr/0001-source-module-localization.md) 或新增 ADR。


## 8. 领域模型、能力与查询语义

领域对象、技术能力、产品功能、查询入口与查询参数必须分层建模；不得将发现入口、搜索、排序、分页或 App 本地订阅同步混为一谈。该领域的已批准决策见 [ADR-0006](adr/0006-domain-model-capability-and-query-architecture.md)，五份配套事实文档位于以下链接：

- [领域模型地图](architecture/domain-model-map.md)
- [领域能力矩阵](architecture/domain-capability-matrix.md)
- [查询模型矩阵](architecture/query-model-matrix.md)
- [能力组合与消费者矩阵](architecture/capability-composition.md)
- [来源能力支持矩阵](architecture/source-capability-matrix.md)

上述文档分别拥有各自领域事实；本文件继续作为模块边界、依赖方向、能力优先和本地化原则的唯一长期事实源。若代码能力、消费者或分页语义变化，必须在同一 PR 更新对应矩阵、相关 ADR 和测试。ADR-0006 指定的能力接口拆分属于后续受控代码工单，不在文档提交中隐式实施。
