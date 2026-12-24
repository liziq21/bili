# 全仓重复代码审计与测试支持层设计

- 审计基线：`main`，commit `def1a4749744f7c6419127e1f97a18f22d3b1eb0`
- 审计日期：2026-12-24
- 范围：`app/`、全部 workspace packages，重点为 Dart 测试代码
- 性质：静态仓库审查与代表性文件交叉核对；本次没有修改生产代码或测试实现

## 1. 结论摘要

本仓库确实存在值得治理的重复维护点，但目前证据不支持“建立一个覆盖全仓的通用 TestUtils 包”或“大规模批量抽取测试代码”。

当前已经有一个正在形成的 App 测试支持层：`app/test/helpers/`，其中包含首页测试 harness、数据源 Fake、偏好存储 Fake、测试 SourceClients 和来源本地化包装器；播放器还有跨文件复用的 `FakePlatformPlayer`。这些实现证明项目并非从零开始，后续工作应先盘点、收敛已有工具，而不是另起炉灶。

本次建议的决策：

1. 保留测试按 Feature、数据层和 Package 分区的组织方式；不建立跨 workspace 的测试工具 Package。
2. App 通用测试支持代码以 `app/test/helpers/` 为入口；Feature 专属但跨文件复用的 helper（如播放器 Fake）可留在对应 Feature 目录，不建立无边界的 `test_utils.dart`。
3. Fixture、Builder、Fake、Harness、Matcher 分别管理；抽取准入统一按 §5 执行：默认要求至少两个真实消费者，单一消费者仅在存在明确且有记录的高复杂度或跨文件一致性风险时例外，且重复语义必须一致。
4. API Package 的 fixture、协议请求构造和平台 DTO 测试仍归属各自 Package；不跨 Bilibili 与 YouTube 合并平台差异。
5. 不把相似测试场景强行改造成数据驱动测试，也不抽取只减少少量行数的薄包装。
6. 生产代码重复与测试重复分开审计、分开 PR；生产代码抽象必须有独立的架构理由和行为测试。

## 2. 仓库现状基线

按审计基线的递归 Git tree 统计：

| 范围 | Dart 测试文件 |
|---|---:|
| 全仓 | 269 |
| `app/` | 191 |
| `packages/bilibili/bpi/` | 42 |
| `packages/bilibili/test/`（不含同级 Package `packages/bilibili/bpi/`；包含其自身 `link/`、`network/` 等子目录） | 21 |
| `packages/youtube/ypi/` | 5 |
| `packages/youtube/test/`（不含同级 Package `packages/youtube/ypi/`；包含其自身 `link/` 等子目录） | 5 |
| `packages/data/` | 5 |

App 的 `app/test/TEST_MATRIX.md` 记录了 269 个全仓测试文件的分类总数（该矩阵由脚本生成）：

| 分类 | 文件数 |
|---|---:|
| unit | 138 |
| widget | 101 |
| golden | 8 |
| contract | 20 |
| integration | 2 |
| performance | 0 |

矩阵分类总数与全仓文件总数一致。测试文件数量只能说明维护规模，不能直接推导重复率或重构收益。

### 2.1 已存在的测试支持设施

已确认以下共享支持代码：

| 路径 | 已有职责 | 审计判断 |
|---|---|---|
| `app/test/helpers/home_screen_harness.dart` | 首页 Screen 测试依赖组装、Fake UserDataRepository/MediaSource/VideoFeed、视频数据构造 | 保留；这是有明确消费者场景的 Feature harness |
| `app/test/helpers/media_source_fakes.dart` | TestMediaSource、Recording/Throwing/Deferred UserDataRepository | 保留；不同 Fake 对应不同失败与并发语义 |
| `app/test/helpers/preferences_fakes.dart` | 内存偏好 Fake、读写记录、失败与延迟控制 | 保留；避免各测试重写状态机 |
| `app/test/helpers/source_clients.dart` | 禁止测试误触真实网络的 SourceClients | 保留；属于安全边界工具 |
| `app/test/helpers/source_localization.dart` | 为 Widget 测试注册来源文案 resolver | 保留；属于应用组合环境 |
| `app/test/helpers/clipboard.dart` | 拦截并记录剪贴板写入，支持延迟/失败注入 | 保留；已有多个测试消费者，属于可复用的行为测试工具 |
| `app/test/feature/video/fake_platform_player.dart` | 可控制的 PlatformPlayer 替身，记录播放器命令 | 保留；目前跨播放器测试复用，暂不为目录对称而移动 |

这些 helper 并不意味着应该继续把所有 Fake 都集中到单文件。应以职责和消费者关系决定归属，避免形成单个巨大 helpers 文件。

### 2.2 规范与实际代码存在的偏差

`.agents/skills/testing/SKILL.md` 要求使用 `test/helpers/pump_app.dart` 中的 `pumpApp`，并禁止直接内联 `pumpWidget(MaterialApp(...))`。但审计基线的 Git tree 中不存在 `app/test/helpers/pump_app.dart` 或同名 `pumpApp` 实现；实际 Widget 测试仍广泛使用不同配置的 `MaterialApp` / `Scaffold` 包装。

这不是简单地给所有测试添加一个通用 wrapper 就能解决的问题：部分测试需要 Material UI fork 的本地化、特定 Locale、Theme、Provider、Bloc、路由或可控视口。应先把 skill 改为引用真实存在的 harness，并明确哪些环境可以复用，哪些测试应显式搭建差异化环境。规范不得要求调用不存在的 API。

此外，`.agents/skills/testing/SKILL.md` 要求所有 `setUp/tearDown` 必须位于 group 内；当前多个测试文件的生命周期结构与该规则不一致。应先确认这是否是本仓的强制约定，再统一规则与代码，不应在本次审计中机械移动所有 setup。

## 3. 代表性重复模式与处置

本节列出通过代表性文件核对确认的重复模式。它们是进一步治理的候选，不是已经完成 AST 级全量计数的重复代码报告。

### 3.1 Drift 内存数据库初始化

代表文件包括：

- `app/test/database/bookmarks_dao_test.dart`
- `app/test/database/feed_dao_test.dart`
- `app/test/database/watch_later_dao_test.dart`
- `app/test/database/subscriptions_dao_test.dart`
- `app/test/database/playlists_dao_test.dart`
- `app/test/database/app_database_test.dart`

多个 DAO 测试重复创建 `AppDatabase(NativeDatabase.memory())`，并在 teardown 关闭数据库。每个 suite 又分别选择不同 DAO、表 companion 和业务断言。

**决策：暂不抽取通用 DatabaseTestHarness。** 初始化语句短、资源所有权清晰；包装后若自动注册 teardown，可能隐藏关闭时机，若仅返回数据库则收益有限。只有后续统计发现复杂的数据库配置/迁移 setup 在多个 suite 重复时，再抽取具名 factory，并保留测试对 `db.close()` 的显式所有权。

### 3.2 Widget 测试宿主重复

代表文件包括：

- `app/test/ui/common/empty_state_test.dart`
- `app/test/feature/home/live_feed_section_test.dart`
- `app/test/feature/filter_bar_test.dart`
- `app/test/feature/home/home_screen_app_bar_test.dart`

可见重复包括 `MaterialApp`、`Scaffold`、`pumpWidget`。但测试的依赖并不一致：有的只需基础 Material 宿主，有的需要 Material UI fork 的 localization，有的需要 Theme、Provider、Bloc、滚动视口、网络图片或语义环境。

**决策：不创建一个强制所有测试使用的单一 `pumpApp`。** 后续如有收益，先提供小而显式的组合函数，例如基础宿主与带 App 本地化的宿主；调用点必须能看出测试环境，不在 helper 中隐式注入业务依赖。先修正规范对不存在的 `pumpApp` 的引用。

### 3.3 API endpoint 测试结构重复

代表文件包括：

- `packages/bilibili/bpi/test/popular_feed_test.dart`
- `packages/bilibili/bpi/test/ranking_feed_test.dart`
- `packages/bilibili/bpi/test/video_parts_test.dart`
- `packages/bilibili/bpi/test/video_tags_test.dart`

多个 endpoint 测试重复：加载 JSON fixture、创建 `MockClient`、收集请求、创建 service、注册 close、验证 method/path/query、验证 HTTP/API/JSON/网络错误。

**决策：保留每个 endpoint 的请求与响应断言在各自测试文件。** method/path/query 和平台错误断言是 endpoint 契约，不能藏进一个配置表或通用测试循环。可评估只抽取无业务语义的 fixture 读取小函数，或确有重复时抽取 API 包内部的 client 生命周期 helper；不得把 Bilibili 和 YouTube 的 fixture、DTO 或错误类型合并。

### 3.4 Fake 实现重复与合理差异

仓库已有多种 Fake：简单固定返回、调用记录、失败注入、Completer 控制并发、真实 stream 生命周期模拟等。它们表面上都实现 Repository 或 DataSource，但控制能力和语义不同。

**决策：不要建立通用可配置 Fake 基类。** 以接口为单位复用稳定的基础 Fake；对于记录、失败、延迟、乱序等行为，优先使用命名明确的独立 Fake 或测试内局部实现。不要用几十个 bool/回调参数拼出一个“万能 Fake”。

### 3.5 Fixture 与 Builder

已确认 `home_screen_harness.dart` 中有 `videosFor(count)`，并通过统一构造固定的 VideoModel 列表。其他测试也有自己的模型构造与 fixture 加载方式，但本次未完成所有模型类型的 AST 级构造器聚类。

**决策：先不创建全局 Video/User/Feed Builder 集合。** 仅当相同对象构造在多个测试文件中重复，且测试需要频繁覆盖少数字段时，再抽取 Builder；静态样本优先用命名 Fixture。Builder 应提供清晰默认值和少量字段覆盖，不做反射式 Map builder。

## 4. 推荐目录与依赖边界

当前阶段建议延续既有目录，不新增 workspace package：

```text
app/test/
  helpers/
    home_screen_harness.dart
    media_source_fakes.dart
    preferences_fakes.dart
    source_clients.dart
    source_localization.dart
    clipboard.dart
    # 后续只有真实消费者出现时才新增：
    # app_harness.dart
    # database_factory.dart
    # fixtures/<domain>_fixtures.dart
    # builders/<model>_builder.dart
    # matchers/<contract>_matchers.dart
  feature/
  data/
  database/
  player/

packages/<package>/test/
  # Package 私有测试支持代码；仅在包内出现复用时建立
```

规则：

- `app/test/helpers/` 只承载 App 通用测试支持代码；Feature 专属 helper 可留在 `app/test/feature/<feature>/`，即使被该 Feature 的多个测试文件复用。所有测试 helper 均不得进入 `app/lib` 或成为生产 API。
- Package 测试 helper 留在所属 Package 的 `test/` 或其 `testing/` 目录，不被其他 Package 依赖。
- `packages/data` 是生产中立契约包，不是跨包测试工具包；不得把测试 Fake/Fixture 放进其 `lib/`。
- `bpi`、`ypi` 维持纯 Dart 和各自平台测试边界；不得引入 Flutter 测试依赖或跨平台 DTO 抽象。
- 不为目录对称创建空目录或空 Package。

## 5. 抽取准入标准

本节是全篇共享 helper 抽取准入的唯一事实源；摘要、阶段 B 和后续 Issue 均应引用本节，不得另设不同例外条件。

抽取前必须同时满足并记录：

1. 默认至少两个真实消费者；只有一个消费者时，必须证明并记录该 helper 存在实质性的高复杂度维护负担，或明确的跨文件一致性风险。仅仅“可能复用”或代码较长不构成例外。
2. 重复部分的语义一致，而不只是语法相似；单一消费者的复杂度/一致性例外不能豁免语义一致要求。
3. 抽取后调用点更容易理解，参数数量没有明显膨胀。
4. 共享实现有明确所有者和测试。
5. 变更共享实现不会迫使无关测试依赖同一套复杂配置。
6. 测试仍能独立阅读 Arrange / Act / Assert，且失败信息仍指向具体行为。

以下情况默认保留重复：

- 只重复一两行且无维护漂移风险。
- 不同 Feature 的业务规则不同。
- endpoint 的请求参数、响应结构或错误语义不同。
- 测试要通过不同状态/事件顺序验证竞态或生命周期。
- 抽象需要大量 flags、callbacks、dynamic、Map 或继承层次。
- 抽象只是减少代码行数，没有降低变更成本。

## 6. 生产代码重复治理边界

生产代码需另开审计与 PR，不与 Test Support Layer 重构混做。优先检查以下已被项目架构规范明确关注的领域：

| 候选领域 | 审计方向 | 不允许的捷径 |
|---|---|---|
| Repository 缓存与错误转换 | 对照现有 repository 契约，识别重复策略是否语义相同 | 创建包揽所有缓存策略的 BaseRepository |
| 分页、刷新、过期响应 | 对照 `docs/architecture-principles.md` §10 与 `app/lib/domain/paged_request.dart` | 把不同消费者强制改成同一查询模型/Bloc |
| Source capability 与注入 | 对照 `packages/data` 接口、组合根和 `app/docs/source-injection.md` | 按 sourceId/platform switch 或让 App 依赖来源实现 |
| DTO / domain mapping | 区分平台 DTO 与中立 canonical model | 合并 Bilibili / YouTube 平台 DTO |
| UI 状态与组件 | 对照 `app/docs/ui-boundaries.md` 的共享准入标准 | 把 Feature 组件一律提升到共享 UI |
| 错误处理 | 区分网络、平台业务、缓存回退和 UI 呈现 | 用一个通用异常吞掉语义差异 |

生产代码候选在没有逐个核对实现、调用方和现有 ADR 前，不给出“应该抽象”的结论。

## 7. 分阶段执行计划

### 阶段 A：规范校准（低风险，先做）

- 修正 `.agents/skills/testing/SKILL.md` 对不存在的 `pumpApp` 文件/API，以及不存在的 `test/helpers/helpers.dart` 导入示例的引用；改为真实存在的入口，或删除无效示例。
- 明确基础 Widget host、App localization host、Feature harness 的区别。
- 核对 setup/teardown 规则与当前仓库惯例，选择一个事实源。
- 文档应引用真实路径，避免复制第二套规范。

验收：文档引用的 helper 均存在；新测试规范可以由当前项目结构直接执行。

### 阶段 B：App 测试支持层盘点与收敛

- 对所有 `app/test/helpers/` 消费者做引用盘点。
- 找出测试文件内与现有 Fake 重复的实现。
- 只迁移语义完全一致的重复 Fake；保留具有独立竞态/错误语义的实现。
- 检查 `home_screen_harness.dart` 的依赖是否仍最小、是否被不相关测试引用。

验收：每个新增或迁移的共享 helper 均满足 §5 的统一准入标准（默认至少两个真实消费者；单一消费者须有明确记录的高复杂度维护负担或跨文件一致性风险）；所有调用点仍可理解。

### 阶段 C：Widget Harness 候选验证

- 先统计宿主配置组合，而不是统计 `MaterialApp` 字符串出现次数。
- 若存在至少两个完全相同的纯基础宿主，抽取最小 helper。
- App localization、Provider/Bloc、路由、主题、视口等差异通过具名参数或独立 harness 表达。
- 不将所有 Widget 测试迁移到一个 helper。

验收：迁移前后测试行为不变；测试可单独运行；不增加隐式全局状态。

### 阶段 D：API Package 测试重复治理

- 分别审查 `bpi`、`ypi`、`packages/bilibili`、`packages/youtube`。
- 先识别相同的纯工具重复，再决定是否包内抽取。
- endpoint 的请求形状、fixture 解析和错误路径断言保持可见。
- 新增 helper 不得访问真实网络，不得改变 fixture 采集工具。

四个 Package 的当前消费者清单、fixture helper 抽取决策及明确保留项见[API Package 测试支持层审计](api-package-test-support-audit.md)。其中 BPI 已有 loader 继续复用；Bilibili / YouTube wrapper 的两个包内 helper 候选已在 PR #1315 实施。注意：Package 测试矩阵只在 push main 时运行，合并前需独立验证受影响 Package 的完整测试与 analyze。

验收：各包测试独立运行；不引入跨 Package 测试依赖。

### 阶段 E：生产代码重复审计（独立工作流）

- 以 AST/结构搜索产生候选，再人工核对语义、调用方和架构归属。
- 对每个候选形成独立决策记录。
- 高风险的 Repository、分页、Source capability 抽象先补契约测试。
- 按单一领域拆 PR，不与测试 helper 迁移混合。

验收：每个抽象都有消费者清单、边界说明、行为等价证据和回滚范围。

## 8. 验证要求

每个阶段至少执行：

- 受影响测试文件逐个运行，确认独立运行。
- 受影响 Package 的完整测试命令（见 `packages/AGENTS.md`）。
- App 变更运行 `cd app && flutter test`。
- 相关 Dart/Flutter analyze；最终按根目录 workspace analyze 规范执行。
- 对测试支持代码运行随机顺序/并发隔离检查（项目工具链支持时使用随机 seed）。
- 不因 PR CI 仅运行 App 测试而省略受影响 Package 的本地测试；`packages/AGENTS.md` 已明确说明完整 Package matrix 仅在 push main 时运行。

本次为文档审计 PR，没有执行 Flutter/Dart 测试，也没有声称测试通过。

## 9. 风险与明确非目标

- 不追求全仓零重复或最低 LOC。
- 不一次性迁移全部 269 个测试文件。
- 不创建通用 `TestUtils`、跨包测试 Package 或万能 Fake。
- 不将测试 helper 暴露到生产 API。
- 不统一不同平台的 endpoint/DTO/fixture。
- 不以静态文本相似度直接判定代码可抽象。
- 不修改生产逻辑，不改变测试覆盖语义，不重录 Golden。
- 本次代表性核对不是完整 AST 重复率测量；后续若要量化重复率，应先选定工具、忽略规则和人工复核流程，避免将相似断言/fixture 字面量误报为重复实现。

## 10. 主要依据

- `AGENTS.md`：仓库项目地图与规则索引；具体规范以其列出的 owner 文档为准。
- `app/AGENTS.md`：App 测试分类、Widget/数据库测试约定。
- `packages/AGENTS.md`：Package 测试边界、命令和 API fixture 规范。
- `app/test/TEST_MATRIX.md`：当前测试分类清单。
- `docs/audits/app-test-support-audit.md`：App 测试 helper 消费者、Widget 宿主与生命周期的专项审计。
- `.agents/skills/testing/SKILL.md`：测试 Agent 的入口指引；具体测试规则以 `docs/testing-guidelines.md` 为准。Skill 不枚举各 Package 的 helper 路径，也不应据此推断存在统一的 `packages/*/test/support/` 目录约定。
- `.agents/skills/bloc/references/testing.md`：Bloc 测试与 Fake/Mock 使用边界。
- `docs/architecture-principles.md`：生产代码模块边界与 capability-first 原则。
- `app/docs/source-injection.md`：数据源组合根、测试 fake 与客户端注入约定。
