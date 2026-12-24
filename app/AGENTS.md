# App Layer Guidelines

本文件约束 `app/` Flutter 应用层。仓库通用规则入口见根目录 [`AGENTS.md` 索引](../AGENTS.md)；语言、Dart 语法、生成文件、静态分析与格式见 [development guide](../docs/development-guide.md)，测试见 [testing guidelines](../docs/testing-guidelines.md)，贡献与 PR 流程见 [`CONTRIBUTING.md`](../CONTRIBUTING.md)。

应用源码的模块职责和依赖方向以 [`lib/AGENTS.md`](lib/AGENTS.md) 为准；本文件只保留应用层特有的事实与约定。

## 目录与职责

- `lib/`: 应用入口、Feature、路由、依赖组装、Repository、数据库和 UI。详细边界见 [`lib/AGENTS.md`](lib/AGENTS.md)。
- `lib/ui/`: 跨 Feature 共享 UI；准入标准、依赖盘点和例外清单见 [`docs/ui-boundaries.md`](docs/ui-boundaries.md)。
- `android/`、`ios/`、`linux/`、`web/`: 平台工程。
- `test/`: 应用单元、Widget、Golden、契约和集成测试；分类以 `test/TEST_MATRIX.md` 为准。

不要仅为符合目录模板而移动代码。新增功能优先放入对应 Feature；跨应用复用的中立能力再考虑共享包。

## 产品边界

bili 是只读客户端：不登录，不向平台发送评论、回复、弹幕、点赞、投币等写操作，也不编辑平台侧收藏、订阅或播放列表。

本地收藏、历史、设置和播放进度等本地个性化数据允许写入。

完整且唯一的产品边界事实源是 [`docs/product-boundary.md`](../docs/product-boundary.md)。新增功能、Issue 评估和 Review 前先检查该文件；不要在本文件复制完整清单。

## 设计系统

- 全局样式入口为 `$styles`，定义于 `lib/main.dart`；使用现有颜色、间距、圆角、文字和主题 Token，不创建局部的平行样式体系。
- 图标统一使用 `AppIcons`，从 `package:app/design/design.dart` 引入。除 `lib/design/app_icons.dart` 外，不得直接使用 `Icons.*`。
- 应用自有用户可见文案必须进入应用 ARB 并通过 `AppLocalizations` 读取；日志和错误诊断文案按根规范处理。平台来源专属的文案（搜索筛选/排序标签、来源名称、Feed/分区标题）由来源包本地化，不得移入应用 ARB 或硬编码：其中搜索筛选/排序标签经组合根的 `SearchLabelResolver` 解析，Feed/分区标题经 `FeedTitleResolver` 解析；来源名称同样归来源包，由组合根的 `SourceNameResolver` 按 `sourceId` 解析，未注册来源回退到 `MediaSourceDefinition.fallbackName`。文案所有权与本地化边界以 [`docs/architecture-principles.md`](../docs/architecture-principles.md) 和 [ADR-0001](../docs/adr/0001-source-module-localization.md) 为准。
- 新增或修改颜色、图标、主题、Token、对比度时，必须先阅读 [`docs/design-system.md`](docs/design-system.md)。该文件拥有所有设计系统细节，不在此重复色值白名单和图标规则。
- 新增 Widget 前优先使用仓库提供的 `material_ui` 组件；禁止直接导入 `flutter/material.dart` 或 `flutter/cupertino.dart`。

## 平台判断

App 运行时的平台分类只有一个入口：`lib/utils/platfrom_info.dart` 的 `PlatformInfo`。不要在业务代码里重新拼 `kIsWeb` 与 `defaultTargetPlatform`——`kIsWeb` 为真时 `defaultTargetPlatform` 仍是宿主系统值，手写的组合容易把 Web 误判成原生 OS。

- `PlatformInfo.isWeb` / `isDesktop` / `isMobile` / `isDesktopOrWeb` 与五个单系统谓词只表达「运行环境 + Flutter UI 目标平台」。
- 功能能力（通知、窗口尺寸）由各自的适配器声明，不等同于平台名称。
- 以下场景保留直接使用 `kIsWeb`：数据库后端选择（`lib/database/app_database.dart`）、Web 初始化（`lib/main.dart`）、来源包的播放器流协议能力（`browserPlayer`），以及测试与 CLI 基础设施。
- 纯分类逻辑在 `PlatformTraits`，它把两个输入显式化，因此 Web 分支可以在 VM 测试里覆盖。

## 数据源与依赖注入

完整数据源生命周期契约见 [`docs/source-injection.md`](docs/source-injection.md)；模块依赖方向、能力优先、来源文案所有权、稳定标识与本地化注册/fallback 原则见 [`docs/architecture-principles.md`](../docs/architecture-principles.md)。

必须保持以下事实：

- `providers/media_sources_provider.dart` 是具体平台 wrapper 的组合入口，注册数据源定义与工厂。
- HTTP 客户端由应用根创建并注入来源工厂（`createSourceClients` →
  `createDefaultMediaSourceCatalog`）；来源包不得保留可变全局客户端字段。
- 应用根级注入数据源目录/定义，不创建一个由整个应用共享的 live source 实例。
- `ServiceSourceProviders` 为路由作用域创建并拥有数据源实例；同一作用域的 Repository 使用该实例的能力。
- Repository 是否注入由可选 capability interface 决定，不得用 source ID / 平台名称 switch 代替能力判断。
- `app/lib` 中除 `providers/`（组合根）外，任何文件不得 import `package:bilibili/` 或 `package:youtube/`；`test/providers/media_sources_provider_test.dart` 扫描 import 并在违规时失败。`app/lib/data/repository/` 的远端能力只通过 `packages/data` 的中立能力接口获取，本地持久化使用 `database/` 与 `datastore/`。
- 数据源实例由其作用域负责关闭；Repository 不得重复关闭它。
- 缺少可选能力是合法状态，页面必须明确呈现不可用状态；显式 source ID 不得静默回退到其他平台。

不要在 Feature 或 Widget 中创建具体平台数据源、HTTP Client 或平台 wrapper。

- 打开用户提供的链接（简介、主页、Feed 原文等）一律走 `context.openSourceLink`（`routing/source_link_navigation.dart`）：来源 resolver 认领的链接站内打开，其余 HTTP(S) 交给系统浏览器。不得在页面里自行判断平台域名、拼站内路由或直接调用 `url_launcher`；注册方式与 resolver 契约见 [`docs/source-injection.md`](docs/source-injection.md) §6。

## Repository 与缓存

`app/lib/data/repository/` 协调远端中立能力、本地数据库和应用模型；它不是具体平台 API 的实现层。

- **本地个性化状态**（如订阅、收藏、观看历史）：只写本地，不与平台同步。
- **远端持久化列表**（如订阅 Feed）：优先以本地数据库流作为 UI 数据源，远端增量成功后写入 SQLite。
- **时效性数据**（如推荐内容）：优先请求网络，成功后 upsert 到本地缓存；网络失败时回退到已缓存的数据库记录。若某数据的业务语义不允许回退，应在该数据的契约中明确说明。
- Repository 不负责 Widget、BuildContext、SnackBar 或导航；错误呈现由 Feature 根据用户场景决定。
- 不要在多个 Repository 中复制不同版本的缓存、分页或错误转换机制；先检查已有实现和契约。

## Drift / SQLite

- `Media` 是媒体基表；`Video`、`Article`、`Post` 通过 `mediaId` 外键关联（`onDelete: KeyAction.cascade`），并保持现有类型 CHECK 约束。
- 使用 `Media.typeVideo`、`Media.typeArticle`、`Media.typePost`，不要硬编码类型字符串。
- Upsert 使用显式冲突目标 `[media.sourceId, media.type, media.originalId]`；不要只依赖无目标的 `insertOnConflictUpdate`。
- 外键由 `AppDatabase.migration.beforeOpen` 中的 `PRAGMA foreign_keys = ON` 启用。
- 使用 `autoIncrement()` 的表不要额外覆盖 primary key。
- `customConstraints` 必须使用 const 字符串。
- Schema 变化必须考虑已有用户数据和迁移兼容性；生成文件只能由生成器更新。

## 工具命令

先按根目录规则确认 `.fvmrc` 对应的 Flutter/Dart 工具链，再执行命令。以下命令从 `app/` 目录运行：

| 任务 | 命令 |
|---|---|
| 静态分析 | `flutter analyze --fatal-infos --fatal-warnings` |
| 全部测试 | `flutter test` |
| 单文件测试 | `flutter test test/<path>_test.dart` |
| Drift / build_runner | `dart run build_runner build --build-filter="lib/database/**"` |
| go_router 生成 | `dart run build_runner build --build-filter="lib/routing/**"` |
| 全量生成（仅确有多类生成产物变更时） | `dart run build_runner build --delete-conflicting-outputs` |
| 依赖解析 | `flutter pub get` |

根目录的 workspace analyze 覆盖所有 workspace 包和 `app/test/`，是提交前的最终静态分析范围。包级测试命令见 [`packages/AGENTS.md`](../packages/AGENTS.md)。

生成产物必须与对应源文件一起更新，但不得手工编辑生成文件。优先运行最窄的生成命令，并审查生成 diff。

## 测试补充

- 数据库单元测试位于 `test/database/`，使用 `NativeDatabase.memory()`。
- 同时导入 Drift 与 Flutter test 时，按现有测试约定使用 `import 'package:drift/drift.dart' hide isNotNull;` 避免 matcher 名称冲突。
- Widget 测试涉及图片加载、异步数据库 I/O、全局样式或 Material Localizations 时，遵循根目录测试规则和现有 `flutter_test_config.dart`。
- 新增/移动测试文件时同步更新 `test/TEST_MATRIX.md`（通过仓库脚本维护），不得手工猜测测试分类。

