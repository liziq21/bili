# Packages Guidelines

本文件约束 `packages/` 下的 workspace packages。仓库通用规则入口见根目录 [`AGENTS.md` 索引](../AGENTS.md)；语言、Dart 语法、生成文件、静态分析与格式见 [development guide](../docs/development-guide.md)，测试见 [testing guidelines](../docs/testing-guidelines.md)，贡献与 PR 流程见 [`CONTRIBUTING.md`](../CONTRIBUTING.md)。

目录只有在包含自己的 `pubspec.yaml` 时才是 workspace package；`packages/components/` 当前是预留目录，不是 workspace package。

## Package Map

| Package | 职责 |
|---|---|
| `model` | 跨包共享的应用模型，如 `UserData`、`ThemeConfig`、`Result<T, E>` |
| `data` | 中立媒体模型、`RemoteDataSource`、搜索/分页原语和可选 capability interfaces |
| `bilibili` | Bilibili 平台 wrapper、远端数据源实现和平台本地化 |
| `youtube` | YouTube 平台 wrapper、远端数据源实现、InnerTube 参数编码和平台本地化 |
| `bilibili/bpi` | 纯 Dart Bilibili Web API 网络包 |
| `youtube/ypi` | 纯 Dart YouTube InnerTube 网络包 |

依赖边界以 [`docs/architecture-principles.md` §1.1](../docs/architecture-principles.md) 为准，不在本表重复。模块依赖方向、能力优先、来源包文案所有权与本地化边界以该文件为唯一事实源，本地化决策与 fallback 依据见 [ADR-0001](../docs/adr/0001-source-module-localization.md)；本文件只保留 package 层面的强制规则和命令。App 源码的职责和依赖边界见 [`app/lib/AGENTS.md`](../app/lib/AGENTS.md)。

## Package Type 与命令

| Package | 类型 | Analyze | Test |
|---|---|---|---|
| `packages/model` | Dart-only | `dart analyze --fatal-infos --fatal-warnings` | 当前无 test 目录 |
| `packages/data` | Dart-only | `dart analyze --fatal-infos --fatal-warnings` | `dart test` |
| `packages/bilibili` | Flutter | `flutter analyze --fatal-infos --fatal-warnings` | `flutter test` |
| `packages/bilibili/bpi` | Dart-only | `dart analyze --fatal-infos --fatal-warnings` | `dart test` |
| `packages/youtube` | Flutter | `flutter analyze --fatal-infos --fatal-warnings` | `flutter test` |
| `packages/youtube/ypi` | Dart-only | `dart analyze --fatal-infos --fatal-warnings` | `dart test` |

从对应包目录运行命令。执行前先按根规范确认 SDK 与 `.fvmrc` 一致。根目录 workspace analyze 是全仓静态分析最终范围；包级命令用于缩小反馈范围。

CI 测试范围以 [`.github/workflows/ci-test.yml`](../.github/workflows/ci-test.yml) 为准：Package 测试由固定版本 `flutter_plugin_tools 0.14.4+1` 发现和执行，PR 使用 `--run-on-changed-packages` 选择受影响包，push 到 `main` 执行完整 Package 测试。根目录 [`.repo_tool_config.yaml`](../.repo_tool_config.yaml) 为官方工具的 `validate` 命令声明仓库标识与最低 Flutter SDK；当前 CI 只调用 `dart-test`，该命令不读取此配置，因此仅修改该文件不触发 Package 测试矩阵。`app/` 位于 Package 测试目录之外，由独立的 `Run Flutter Test` job 运行。CI 范围适配器从 PR base 与 head 的 Git tree 动态读取 `packages/**/pubspec.yaml`，不再维护 Package 根目录白名单；普通新增 Package manifest 会触发完整矩阵，后续文件变更由官方工具选择受影响包；新增嵌套 Package 还必须加入最近一层 Dart workspace 的 `workspace:` 成员声明。无法归属到已发现 Package 的 `packages/` 路径仍触发完整矩阵。`data`、`model` 是显式共享基础包，其生产代码变更触发完整 Package 矩阵和 App 测试；新增共享包时必须先明确其消费者验证策略。Package 文档契约文件变更运行完整 Package 矩阵，但不运行 App 测试或 runtime build。Package 测试代码/fixture 变更只运行受影响 Package 测试。runtime build 只在 App/Package 生产代码或运行时依赖/SDK 配置变化时执行；测试、文档、CI 和工具脚本变更跳过 runtime build。`model` 当前无测试目录，属于明确的现状例外；静态分析仍覆盖它，新增无测试 Package 会被 `tool/test_matrix.py --check` 拦截，除非在 `PACKAGE_TEST_EXCEPTIONS` 中添加带理由的明确豁免。App 测试分类清单 `tool/test_matrix.py` 不包含 Package 测试；新增 Package 测试无需修改 App 分类矩阵。`tool/test_matrix.py --check` 会自动发现 Package manifest 并要求每个 Package 有测试套件或显式豁免。

API 子包必须保持纯 Dart：不得在 `pubspec.yaml` 中添加 Flutter SDK 环境约束或 Flutter 依赖。

## 中立 Data 契约

- `packages/data` 拥有跨平台 canonical models、`RemoteDataSource`、`SearchQuery`、分页原语和可选 capability interfaces。
- `packages/data` 与 `packages/model` 必须保持纯 Dart：不得依赖 Flutter、`BuildContext`、`Localizations`、生成的本地化类或 App。来源专属文案归来源包，中立包不承担来源文案。
- `FilterOption.value`、`FilterGroup.key`、`SortOption.value` 是稳定机器标识；`label` 只能是可显示的中立 fallback，不得作为翻译 key、API token 或业务身份。详细语义见 [`docs/architecture-principles.md` §5](../docs/architecture-principles.md)。
- `sourceId` 属于具体 `RemoteDataSource` 实例，不放在媒体模型实例上。
- 使用 `VideoModel`、`LiveRoomModel` 等 canonical models；不要新增对已弃用 `VideoInfoBase` / `LiveRoom` alias 的依赖。
- 可选能力以接口/mixin 表达，例如 `VideoDetailRemoteDataSource`、`VideoCommentRemoteDataSource`、`VideoFeedRemoteDataSource`、`LiveRoomFeedRemoteDataSource`。
- 一个数据源可以只实现部分能力。消费者必须先检查能力是否存在；缺少能力是该来源的运行时支持边界。
- App 和共享包依赖中立接口，不得通过 source ID 或平台名称分支调用平台专用实现。
- 来源聚合、能力 bundle、实例级依赖注入与生命周期目标模型以 [ADR-0002](../docs/adr/0002-source-architecture.md)（Proposed，获批并由 #1067 落地后生效）为准；本文件只保留 package 层面的强制规则。

## 来源 Feed 与分区标题

- Feed/分区以稳定的 `feedId` 作为机器标识；数据层 `title` 只是创建配置时的快照，作为调用方 fallback，不是展示文案的事实源。
- 来源包新增静态 Feed 时，在来源 ARB 增加 `feedTitle<Name>` 键，并在来源 `feedTitle(feedId)` 扩展中映射该 `feedId`。不得写入 App ARB，也不得在 UI 中按平台 switch。
- API 返回的动态标题属于用户生成内容，保持原样；未知 `feedId` 的 `feedTitle` 必须返回 null，由 `FeedTitleResolver` 回退到调用方标题。
- 测试至少覆盖：同一 `feedId` 在中英文下解析、未知 `feedId` 回退、动态标题不被静态翻译覆盖、来源 delegate 未注册时仍按来源备用 Locale 安全解析。

## API 子包通用规范

以下规则适用于 `packages/bilibili/bpi` 和 `packages/youtube/ypi`。通用边界、DTO、fixture 与测试要求由本节拥有；平台特有端点、字段、fixture 形态和实现细节写在对应子包的 `AGENTS.md`，子包文档只记录平台落地差异，不重新定义通用规则。

### 边界

- API 子包只负责平台请求、响应 envelope/DTO、网络错误和客户端配置。
- 不依赖任何 workspace package（包括 `data`、`model`、平台 wrapper、App 或 UI），也不依赖 Flutter SDK。
- 不接收或返回 `VideoModel`、`CreatorProfile`、`Page`、`Result` 等外层领域模型，不管理外层分页/continuation 状态。
- 公共入口只导出正式 service、网络 DTO、typed exception 和必要客户端配置；parser、fixture、tool、测试保持内部。
- 不使用第三方聚合 API 或抓取服务作为运行时数据源。

### Endpoint 来源与文档

- 没有可复核来源和真实响应 fixture，不实现 endpoint。
- 平台客户端实际请求和响应是首要事实来源；社区逆向文档/开源实现只作请求格式参考，不代表官方稳定性保证。
- 每个 endpoint 在对应平台子包 `AGENTS.md` 记录 method/path、参数、鉴权/签名、来源、fixture 和实测日期；`testing/README.md` 记录 fixture 的非敏感请求元数据。
- 不将 Cookie、Token、签名密钥、追踪 ID 或其他秘密写入 fixture、日志和测试输出。

### DTO、解析与异常

- DTO 使用 `Network` 前缀并包含平台/域/端点语义；不要强行合并不同平台或不同 endpoint 的 JSON 模型。
- 保留平台响应 envelope 和稳定嵌套语义；API 包内不提前映射成 App 领域模型。
- 只声明已确认的稳定业务字段；未知字段允许忽略，不保存完整 raw JSON Map 作为 DTO 的常规字段。
- 稳定扁平结构可使用 `json_serializable`；复杂或不稳定结构使用手写容错解析。生成代码只能由生成器更新。
- 非核心字段缺失时使用 null/合理默认值；缺少核心标识的 item 可丢弃并继续解析。
- 网络、HTTP、平台业务错误、解码和签名/上下文错误必须通过包内明确异常表达；不得把失败静默转换为空列表。
- API 子包各自定义异常类型，不引入跨平台 workspace 异常基类。

### 测试与 fixture

- 单元测试和 CI 不得访问真实网络；使用固定 fixture、fake client 或 `MockClient`。
- 每个新增 endpoint 必须固定包含四项测试：响应 fixture（正常成功响应，或该 endpoint 仅记录的公开失败/受限响应）、MockClient 请求形状、fixture 解析、失败路径。若 endpoint 本身只用于记录公开失败/受限能力边界，可以用明确标记的 negative fixture 作为该边界的响应样本，但不得用它冒充普通成功响应。
- 真实请求只能通过 `tool/capture/` 下的手动抓取脚本执行；脚本不得进入 CI。
- 抓取默认不得覆盖已有 fixture；只有显式 `--force` 才能覆盖。未登记为 negative fixture 的非 2xx、业务失败或未知结构不得写入成功 fixture，并必须以非零退出码和明确状态诊断报告失败；已登记且通过专用校验的 negative fixture 抓取成功不算失败。
- 结构合法不等于业务有效。negative fixture 只有在平台子包文档明确登记公开失败/受限契约时才可保存。
- 写盘前按平台规则剔除或拒绝凭据和追踪字段。媒体流 URL 中用于播放的时效签名参数若为解析契约的一部分，必须按平台子包规则保留；不能与账号级凭据混为一谈。
- 抓取元数据、来源、HTTP 状态和非敏感参数写入对应 `testing/README.md`。

