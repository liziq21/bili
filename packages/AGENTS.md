# Packages Guidelines

> **Important**: If you are not familiar with the contents of the root [`AGENTS.md`](../AGENTS.md) (such as Primary Constructors guidelines, UI framework constraints, Dart version rules, etc.), you **must** read it first before proceeding.
>
> Primary Constructors 规则见根 AGENTS.md。

This directory contains shared packages and modules (`packages/*`). A directory is a workspace package only when it has its own `pubspec.yaml`; `packages/components/` is reserved and currently empty.

## Packages Overview

- `bilibili/`: Bilibili API wrapper (`bpi`), remote data sources (`BiliVideoSearchRemoteDataSource`, etc.), models, and `BilibiliLocalizations` (l10n).
- `youtube/`: YouTube API wrapper (`ypi`), remote data sources (`YouTubeVideoSearchRemoteDataSource`, etc.), Chopper REST client, the InnerTube search params encoder (`YoutubeSearchParams`) for filter/sort requests, the discovery feed sources (`YouTubeLiveDirectoryVideoFeedRemoteDataSource`, `YouTubeTrendingGamingVideoFeedRemoteDataSource`, `YouTubeTrendingPodcastEpisodesVideoFeedRemoteDataSource`), plus `YoutubeLocalizations` (l10n).
- `data/`: Core canonical models (`VideoModel`, `LiveRoomModel`, `CreatorProfile`, etc.), abstract `RemoteDataSource`, `SearchQuery`, filter/pagination primitives, and optional capability interfaces.
- `model/`: Shared domain models (`UserData` with `ServiceSource` & `ThemeConfig`, `Result<T>`).

## Package Classification & Tooling Commands

| Package | Type | Analysis Command | Test Command | Notes |
|---------|------|------------------|--------------|-------|
| `packages/bilibili` | Flutter | `flutter analyze --fatal-infos --fatal-warnings` | `flutter test` | API client & l10n (imports Flutter SDK) |
| `packages/youtube` | Flutter | `flutter analyze --fatal-infos --fatal-warnings` | `flutter test` | API client (`ypi`), l10n, Chopper & Protobuf encoder |
| `packages/bilibili/bpi` | Dart-only | `dart analyze --fatal-infos --fatal-warnings` | `dart test` | Bilibili Web API client, no Flutter SDK dependency |
| `packages/youtube/ypi` | Dart-only | `dart analyze --fatal-infos --fatal-warnings` | `dart test` | YouTube InnerTube API client, no Flutter SDK dependency |
| `packages/data` | Dart-only | `dart analyze --fatal-infos --fatal-warnings` | `dart test` | Shared models & RemoteDataSource abstraction |
| `packages/model` | Dart-only | `dart analyze --fatal-infos --fatal-warnings` | — (no `test/` currently) | Shared models (`UserData`, `Result<T>`) |

**Rule**: For Dart-only packages (`model`, `data`, `bilibili/bpi`, `youtube/ypi`), use `dart` commands from the package directory. For Flutter packages (`bilibili`, `youtube`), use `flutter` commands. Every analysis command runs in strict mode with `--fatal-infos --fatal-warnings`; the policy is owned by the root [`AGENTS.md`](../AGENTS.md#静态分析). The two API sub-packages must not declare a Flutter SDK dependency in their `pubspec.yaml`; a new `flutter:` key under `environment` or a `flutter` entry under `dependencies` is the signal the boundary has been broken.

**CI scope**: The CI test step runs `app/` and every workspace package that has tests: `packages/bilibili`, `packages/bilibili/bpi`, `packages/youtube`, `packages/youtube/ypi`, and `packages/data` — see `.github/workflows/ci-test.yml` for the authoritative list. `packages/model` currently has no test files, but remains covered by workspace analysis. Every change to a package with tests must pass its own test command locally before being considered done; packages without a `test/` directory must at least pass analysis. CI uses `flutter test` for Flutter packages and `dart test` for Dart-only packages that have tests; the runner choice does not change a package's dependency boundary.

## Data Layer & Remote Data Source Conventions

- `packages/data` owns domain models, `RemoteDataSource`, and `SearchQuery`.
- **`sourceId` Placement**: Each service module overrides `sourceId` on its `RemoteDataSource` implementation to identify origin — `sourceId` lives on the source, not on model instances.
- **Canonical Models**: Use `VideoModel` / `LiveRoomModel` (avoid deprecated `VideoInfoBase` / `LiveRoom` aliases).
- **Optional Capability Interfaces**: Design specific features as mixins or optional interfaces (e.g. `VideoDetailRemoteDataSource`, `VideoCommentRemoteDataSource`, `VideoFeedRemoteDataSource`, `LiveRoomFeedRemoteDataSource`). Implementations pick and choose supported capabilities; consumers check interface availability before invocation.
- A service source may implement any subset of the capability interfaces. Missing support in one source is a runtime availability boundary for that source, not a boundary on the app feature itself; app code must depend on the neutral interface and must not branch on service names.

## API 子包通用规范

以下规则适用于 `packages/bilibili/bpi` 和 `packages/youtube/ypi`。包级 `AGENTS.md` 只记录平台特有规则，不得复制本节。

### 边界与依赖

- API 子包只负责平台请求、响应 envelope/DTO、网络错误和客户端配置。
- API 子包不得依赖任何 workspace 包，包括 `data`、`model`、平台 wrapper、`app` 或 UI 包。API 子包只允许依赖 Dart 第三方包和自身源码。
- API 子包不得返回或接收 `VideoModel`、`CreatorProfile`、`Page`、`Result` 等外层领域模型，也不得负责外层分页状态。
- `lib/<package>.dart` 的公共导出只包含 service、网络 DTO、包级 typed exception、Token/客户端配置；内部 parser、fixture、tool 和测试代码不导出。

### Endpoint 与来源

- 没有可复核来源和真实响应 fixture 的 endpoint 不得实现。
- 每个 endpoint 必须记录来源 URL、HTTP method、path、请求参数、鉴权/签名要求、实测日期和对应 fixture；记录在包级 `AGENTS.md`，fixture 抓取元数据记录在包级 `testing/README.md`。
- 平台 Web/App 客户端的实际请求是最高事实来源；社区逆向文档和开源实现是参考，不等同于官方稳定性保证。
- 不得使用第三方聚合 API 或抓取服务作为应用运行时数据源。

### DTO 与响应解析

- DTO 使用 `Network` 前缀加平台或域标识加端点语义命名，例如 `NetworkBiliPopularVideo`、`NetworkYouTubeBrowseResponse`；不得强行合并不同平台或不同端点的模型。平台标识可按域拆分：`bpi` 用 `NetworkBili*`（通用端点）、`NetworkLive*`（直播）、`NetworkReply*`（回复），`ypi` 统一用 `NetworkYouTube*`。
- DTO 尽量保持平台 JSON 的语义和层级，包括 envelope、`owner`、`stat` 等嵌套对象；不得在 API 包内提前转换为领域模型。
- DTO 只声明已确认的稳定业务字段，不在 DTO 中保存完整 raw JSON Map；未知字段允许被忽略。
- 稳定且扁平的字段可以使用 `json_serializable`；复杂 renderer、平台嵌套结构和不稳定字段使用手写 `fromJson` factory。生成代码只能由生成命令更新。
- 解析采用宽松策略：缺失或变化的非核心字段返回 `null`/默认值；缺少核心 ID 的 item 丢弃并继续处理；完整 envelope 或 HTTP/API 错误必须由 API 包明确处理。
- API 包的成功结果返回 DTO，失败抛出该包自己的 typed exception；不得把网络失败静默转换成空列表。

### 测试与真实请求

- 单元测试和 CI 不得访问真实网络；使用固定 JSON fixture、fake client 或 `MockClient`。
- 每个新增 endpoint 固定包含四项测试：成功响应 fixture（或明确标记的负面响应 fixture）、MockClient 请求形状测试、fixture 解析测试、失败路径测试。负面 fixture 只用于验证公开的失败/受限响应行为，必须在 `testing/README.md` 标明类型，不能冒充成功路径 fixture。
- 真实请求只能通过 `tool/capture/` 下的抓取脚本手动执行，输出到 `testing/<endpoint>.json`；脚本不得进入 CI。
- 成功 fixture 只保存按包级规则处理后的 HTTP response body，不保存 headers、Cookie、Token 或追踪凭据。媒体流 URL 自带的时效签名参数（`e=`、`uparams`、`equery`）必须原样保留，DASH/durl 的解析测试依赖完整查询串；账号级凭据（WBI key、Cookie、SESSDATA、access_key）仍然禁止。若必须保存负面响应以覆盖失败分支，文件名、表格和测试必须明确标记其 `negative` 用途，且不得替代成功 fixture。
- 抓取遇到非 2xx、业务失败或无法识别的响应结构时不得写入或覆盖成功 fixture，必须返回非零并打印状态；公开失败/受限契约的 negative fixture 只能按显式标记保留，不能混入成功路径。
- 抓取脚本默认跳过已存在的 fixture 并打印跳过清单，`--force` 才覆盖，因此新增 endpoint 时其余 fixture 被跳过而抓取可正常进行。校验通过只代表结构可识别；结构合法但业务无效的响应仍属业务失败，默认不得写入或覆盖。只有包级文档明确登记为公开失败/受限能力边界的 `negative` fixture，才可按其专用校验和测试保存，且不得冒充成功 fixture。
- 抓取脚本写盘前必须拦截凭据字段：B站侧按 JSON 键拒绝写入含 WBI key、Token、Cookie 的响应且不改写响应内容，YouTube 侧递归剔除 `trackingParams`、`clickTrackingParams`、`visitorData` 等追踪字段。
- 抓取元数据、来源和非敏感请求参数记录在包级 `testing/README.md`，不得记录秘密。
