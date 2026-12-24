# App Source Architecture

本文件定义 `app/lib/` 内部的模块职责和依赖方向。它补充根目录与 `app/AGENTS.md`，不重复 SDK、格式化、测试命令、设计 Token、数据库迁移和数据源生命周期的完整规则。

修改前按任务阅读：
- [根目录规则索引](../../AGENTS.md)
- [仓库开发规则](../../docs/development-guide.md)
- [App 层规范](../AGENTS.md)
- [数据源注入契约](../docs/source-injection.md)
- [架构原则](../../docs/architecture-principles.md)（涉及来源包、依赖方向、文案所有权、稳定标识或本地化时）
- [设计系统](../docs/design-system.md)（涉及视觉、主题、颜色、图标时）
- [产品边界](../../docs/product-boundary.md)（新增或评估产品功能时）
- [共享包规范](../../packages/AGENTS.md)（修改 packages 时）

## 1. 当前模块地图

| 路径 | 当前职责 | 说明 |
|---|---|---|
| 根目录文件（如 `main.dart`、`app.dart`） | 应用启动、根状态、顶层组装 | Composition root |
| `feature/` | 页面功能、交互、Feature Bloc/Cubit 和页面私有 Widget | 按功能组织 |
| `ui/` | 跨 Feature 的共享展示组件 | 不承载 Feature 业务 |
| `player/` | 跨 Feature 共享的播放与弹幕能力：播放控制器、队列、错误映射、弹幕绘制与设置 | 不承载 Feature 业务，不依赖 `feature/`、`routing/`、`providers/` |
| `design/` | 主题、颜色、图标、Token 和样式入口 | 视觉基础设施 |
| `routing/` | 路由声明、参数解析、导航和路由级组装 | 可以组装 Feature |
| `providers/` | 应用依赖注册、数据源目录和作用域注入 | Composition root 的一部分 |
| `data/repository/` | 远端能力与本地数据协调 | App Repository |
| `data/model/` | App 内部数据模型 | 不等同于跨包 canonical model |
| `database/` | Drift schema、DAO 和迁移 | 本地关系型持久化 |
| `datastore/` | SharedPreferences 等键值持久化 | 本地设置存储 |
| `domain/` | 有明确业务语义的应用级 Use Case / 协调逻辑与跨 Feature 中立契约 | 不作为默认代码收容目录 |
| `l10n/` | 应用 ARB、格式化辅助和生成的本地化访问 | 生成目录不可手改 |
| `utils/` | 无明确 Feature 归属的通用辅助 | 避免堆积业务逻辑 |

目录是职责边界，不是强制的类模板。新增目录或迁移代码前先说明职责与依赖方向。

## 2. 依赖规则

### 2.1 组合根

应用入口、Providers 和 Routing 承担组装职责。它们可以依赖需要被组装的 Feature、Repository、平台源工厂和 UI。

被组装的业务模块不应反向依赖组装实现。

### 2.2 允许的主要依赖

- Feature 可以依赖中立模型/能力接口、注入的 App Repository、Use Case、共享 UI、`player/` 播放能力和 Design。
- App Repository 可以依赖 `packages/data`、`packages/model`、Database、Datastore 及通用 Dart 库。
- Domain 可以依赖其所协调的 Repository / 中立契约，但不得依赖 UI 或 Routing。
- Shared UI 可以依赖 Design、Flutter 基础能力和中立展示模型。
- Routing 可以依赖 Feature Screen/Bloc 以组装页面。
- Providers 可以依赖具体平台 wrapper，以创建并注入平台数据源。
- Design 不依赖 Feature、Repository、平台 wrapper 或 Routing。

### 2.3 禁止的依赖

1. `ui/` 不得 import/export `feature/`、`data/repository/`、`database/`、`datastore/`、`routing/` 或 `providers/`，也不得 import `package:bilibili`、`package:youtube`、`package:go_router`、`package:drift` 或 `package:drift_flutter`；相对导入不得逃出 `lib/`，未列出的 `lib/` 路径同样失败。共享 UI 的允许依赖是 Flutter/UI 基础包（`package:flutter/`，但 `package:flutter/material.dart` 与 `package:flutter/cupertino.dart` 禁止，必须用 `package:material_ui/`；`package:material_ui/`、`package:cached_network_image_ce/`、`package:flutter_animate/`）、展示层绑定包（`package:provider/`、`package:flutter_bloc/`、`package:logging/`）、中立模型/工具包（`package:data/`、`package:equatable/`、`package:meta/`、`package:collection/`、`package:intl/`）、应用内 `design/`、`l10n/`、`utils/`、`ui/`、`data/model/`（无 Drift/Datastore/Repository 依赖）、`main.dart` / `app_scaffold.dart`，以及 `dart:async` / `collection` / `convert` / `math` / `typed_data` / `ui`；只允许相对 URI、`package:` 和 `dart:`，`file:` / `http:` 等绝对 URI、以 `/` 开头的绝对文件路径和反斜杠路径失败，外部 package URI 不得包含 `..` 父段（`package:app/` 会先规范化，再按目标 `lib/` 路径检查）；未列出的外部包、`dart:` 库或 `lib/` 路径失败。护栏按上述禁止项检查，新增依赖类别时同步扩展护栏与 `app/docs/ui-boundaries.md`。历史例外必须登记在 `test/ui/shared_ui_boundary_allowlist.txt`，并有原因、跟踪事项和到期日。
2. `app/lib` 中除 `providers/`（组合根）外，任何文件不得 import `package:bilibili` 或 `package:youtube`；`data/repository/` 的远端能力只通过 `packages/data` 的中立能力接口获取。
3. Feature 不得创建具体平台数据源或 HTTP Client。
4. Feature 不得绕过 Repository 直接操作 Drift DAO；只有已有明确契约的基础设施代码可例外。
5. Feature 不得依赖 `router.g.dart`、Router 私有实现或其他页面内部路由对象。
6. Design 不得依赖业务模块。
7. 不得通过互相 import 形成循环依赖。
8. 不得为了调用方便而让低层共享模块反向依赖 Feature。
9. `player/` 是跨 Feature 的播放与弹幕能力模块，应用内只能依赖 `ui/`、Design、l10n、`datastore/`、`data/model/`、`main.dart` 和中立模型，不得 import `feature/`、`routing/`、`providers/`、`database/`、`data/repository/` 或具体平台来源包。允许清单由 `test/architecture/shared_module_dependency_test.dart` 强制执行。

已存在的历史违规不代表规则失效。普通功能 PR 不应顺手进行大规模迁移；若违规影响当前修改正确性，修复必要范围，否则单独记录架构任务。

## 3. Feature

`feature/<name>/` 是页面功能边界，通常包含 Screen、Bloc/Cubit、状态、事件和页面私有 Widget。

- 复杂交互状态放入 Bloc/Cubit 或明确的协调对象，不堆积在 `build()` 中。
- Widget 不直接发起网络请求，不创建 Client 或具体平台服务。
- Feature 使用注入的 Repository、Use Case 和中立能力接口。
- Feature 之间不直接依赖对方的内部 Screen、Bloc、State 或私有 Widget。
- 小型功能可以保持少量文件；拆分以职责、测试性和可读性为依据，不以文件行数为硬门槛。

## 4. Shared UI

`ui/` 只承载跨 Feature 且语义稳定的展示能力，依赖方向为：

`Feature → Shared UI → Design / neutral presentation contracts`

共享组件优先通过构造参数、通用模型和回调接收输入。它不自行读取某个 Feature 的 Bloc/Repository，不负责业务数据加载或页面导航。

视觉相似不代表交互和业务语义相同。抽取前确认重复是真实的、输入契约稳定、差异可由少量参数表达，且不会把业务逻辑提升到共享层。

共享 UI 的准入标准、当前违规清单和例外见 [`docs/ui-boundaries.md`](../docs/ui-boundaries.md)。`app/test/ui/ui_layer_imports_test.dart` 是该边界的自动化护栏；例外登记在 `app/test/ui/shared_ui_boundary_allowlist.txt`。修改边界时更新测试和文档，不得通过放宽扫描规则掩盖反向依赖。

## 5. Repository、Domain 与本地存储

### Repository

`data/repository/` 是 App 层数据协调边界：可组合远端能力、SQLite、键值存储、映射、分页和缓存。

- 依赖 `packages/data` 的中立 capability interface，而不是具体平台 wrapper。
- 不包含 Widget、BuildContext、SnackBar 或导航行为。
- 不把异常直接转换成 UI 文案；由 Feature 根据用户场景决定呈现。
- 不绕过现有 Repository 直接访问 DAO。

### Domain

`domain/` 中的 Use Case / Manager 应有明确业务语义、独立职责或跨 Feature 协调价值。简单转发或单纯数据映射不必机械包装成 Use Case。

跨 Feature 的中立契约也放在这里，例如 `domain/feed_update_notifier.dart` 与 `domain/sleep_timer_notifier.dart`；平台实现留在 `feature/notification/`，依赖方只依赖契约。

### Database / Datastore

Database 管理 Drift schema、DAO 和迁移；Datastore 管理键值持久化。具体 schema、upsert、外键和迁移约定见 [`app/AGENTS.md`](../AGENTS.md)。

## 6. 数据源、Providers 与 Routing

### 平台能力边界

- `packages/data` 定义中立模型、RemoteDataSource 和可选 capability interfaces。
- `packages/bilibili` 与 `packages/youtube` 实现各自平台能力。
- 不同数据源可支持不同 capability 子集；缺少能力是运行时可用性边界，不是让 App 按平台名称分支的理由。
- 通用 Feature / Repository 不得泄漏平台 DTO、平台异常或平台专属 API。

### Providers

`providers/media_sources_provider.dart` 是具体平台包的组合入口；`ServiceSourceProviders` 创建路由作用域的数据源实例，并按实例能力注册 Repository。

数据源实例由作用域拥有并关闭；Repository 不拥有、不重复关闭数据源。空数据源目录是合法状态。能力缺失必须呈现明确不可用状态。

嵌套作用域不得继承外层作用域的数据源能力；能力缺失时查找失败必须表现为明确的不可用状态，而不是回退到外层 Repository。

完整创建、解析、生命周期及错误契约见 [`app/docs/source-injection.md`](../docs/source-injection.md)，以该文档和当前实现为准。

### Routing

Routing 负责路由声明、参数解析、导航、路由级依赖组装及 Screen/Bloc 创建。它可以依赖 Feature；Feature 不应依赖 Router 具体实现。

Feature 需要导航时优先使用稳定回调或导航契约。当前入口包括 `routing/navigation_callbacks.dart`；不要为了方便将整个 Router 暴露给 Feature。

路由边界必须验证显式 source ID、媒体 ID 和页面所需上下文及 capability。媒体记录中的 source ID 无效时不得静默切换到其他平台。

## 7. Design 与本地化

- Design 的唯一入口为 `design/design.dart`；业务代码遵循 `$styles`、`AppIcons` 和设计系统文档。
- 颜色/Token/图标/主题的规则由 [`app/docs/design-system.md`](../docs/design-system.md) 管理。
- 应用自有用户可见文案通过应用 ARB 与 `AppLocalizations` 提供；平台来源专属的文案（搜索筛选/排序标签、来源名称、Feed/分区标题）由来源包本地化，不进入应用 ARB：其中搜索筛选/排序标签经组合根的 `SearchLabelResolver` 解析，Feed/分区标题经 `FeedTitleResolver` 解析；来源名称由组合根的 `SourceNameResolver` 按 `sourceId` 解析，未注册来源回退到 `MediaSourceDefinition.fallbackName`。文案所有权、稳定标识与本地化边界以 [`docs/architecture-principles.md`](../../docs/architecture-principles.md) 和 [ADR-0001](../../docs/adr/0001-source-module-localization.md) 为准。根规范拥有 ARB 键、语言回退和字体子集要求。
- 本文件不复制颜色白名单、Token 数值、ARB 细则或 golden 字体配置。

## 8. 架构修改检查

修改前：
1. 定位模块职责和当前调用链。
2. 检查现有中立接口及注入方式。
3. 检查新增依赖是否顺向。
4. 确认是否涉及平台 wrapper、Repository、Routing 或生命周期边界。

修改后：
1. 审查新增 import/export。
2. 检查反向依赖和循环依赖。
3. 确认没有绕过 Repository / Provider。
4. 确认数据源生命周期和可选能力处理正确。
5. 运行相关架构测试；必要时扩展自动化护栏。

一次 Issue 只处理其主要目标。额外架构问题若不影响当前正确性，应单独记录，不擅自扩大 PR。

## 9. 演进原则

bili 采用渐进式模块化架构，不要求机械符合某个 Clean Architecture 模板。

引入抽象前先说明它解决的实际问题、稳定契约和维护收益。避免为少量重复创建层级、接口或全局组件；避免把复杂度从一个模块搬到另一个模块。

判断标准是依赖方向清晰、职责稳定、行为可测试、生命周期明确、修改成本可控。
