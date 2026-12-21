# Shared UI Boundary Inventory

本文件记录 `app/lib/ui/` 的依赖盘点、准入标准、历史例外和自动化护栏。规范性规则以 [`app/lib/AGENTS.md`](../lib/AGENTS.md) §2.3/§4 为准；本文件提供证据、清单和操作说明，不复制完整的层级规则。

## 1. 依赖方向

```text
Feature ──► Shared UI ──► Design / l10n / utils
   │                         └──► package:data / data/model neutral models
   ├──► App Repository ──► Database / Datastore / packages:data capabilities
   ├──► Domain
   └──► Routing (composition)

Routing ──► Feature
Providers ──► App Repository
```

共享 UI 的禁止方向：

```text
Shared UI ──✕──► Feature
Shared UI ──✕──► data/repository
Shared UI ──✕──► database
Shared UI ──✕──► datastore
Shared UI ──✕──► routing
Shared UI ──✕──► providers
```

共享 UI 允许以下依赖，未列出的外部包、`dart:` 库或 `lib/` 路径都会失败：

- Flutter / UI 基础包：`package:flutter/`（但 `package:flutter/material.dart` 与 `package:flutter/cupertino.dart` 禁止，必须用 `package:material_ui/`）、`package:material_ui/`、`package:cached_network_image_ce/`、`package:flutter_animate/`。
- 展示层绑定包：`package:provider/`、`package:flutter_bloc/`、`package:logging/`；包本身允许，但不得通过它们读取 Feature 状态或 Repository/DAO。
- 中立模型 / 工具包：`package:data/`、`package:equatable/`、`package:meta/`、`package:collection/`、`package:intl/`。
- 应用内：`design/`、`l10n/`、`utils/`、`ui/`（共享 UI 内部复用）、`data/model/`（必须保持无 Drift、Datastore、Repository 依赖）、`main.dart`、`app_scaffold.dart`。
- Dart 库：`dart:async`、`dart:collection`、`dart:convert`、`dart:math`、`dart:typed_data`、`dart:ui`。

## 2. 层职责

| 层 | 职责 | 不应承担 |
|---|---|---|
| Feature | 页面编排、页面状态、业务决策、Feature 私有 Widget | 被共享 UI 反向依赖 |
| Shared UI | 跨 Feature 的通用展示组件、交互外观、无业务归属的 UI 原语 | 业务流程、Repository/DAO 访问、持久化、导航决策 |
| Design / Foundation | 设计 Token、主题、图标、样式、本地化辅助和通用工具 | Feature 业务语义 |
| Data / Repository | 远端能力协调、本地持久化、模型转换、分页和缓存 | Widget、BuildContext、SnackBar、导航 |
| Domain | 有明确业务语义的 Use Case / 协调逻辑 | UI、Routing |
| Routing / App composition | 路由声明、参数解析、依赖装配、应用级协调 | 被 Feature 反向依赖内部实现 |

## 3. 共享 UI 准入标准

一个组件进入 `app/lib/ui/` 前，至少满足以下条件：

1. 已被两个或更多 Feature 使用；或虽只有一个现有调用方，但它是已稳定的跨 Feature UI 原语，并已明确会被其他 Feature 复用。
2. 公共 API 业务中立：只接收展示模型、基础类型、`Widget` 或回调。
3. 不读取 Feature Bloc/Cubit、Repository、DAO、Database、Datastore、Provider 或 Routing 实现。`provider` / `flutter_bloc` 作为展示层依赖本身允许，但共享 UI 不得通过它们读取 Feature 状态或数据访问对象；例外登记规则见 5。
4. 名称和参数不携带某个 Feature 的专属概念。
5. 可以用普通 Widget 测试覆盖，不需要搭建某个 Feature 的 Repository/Bloc。
6. 除第 1 条允许的稳定跨 Feature 原语外，如果只有一个 Feature 使用，保留在该 Feature 内；不要为了目录整洁提前提升。

视觉相似不代表业务语义相同。空态、错误态、消息和输入弹窗只有在交互语义、错误处理和提交行为都能保持中立时才适合共享。

## 4. 当前盘点

### 4.1 违规盘点（当前无例外）

`lib/ui/` 当前没有违规依赖，也没有登记例外：

- `ui/video_actions_sheet.dart` 只接收展示模型与回调；稍后观看的订阅和写入由 Feature 层注入（#992）。
- `ui/media_source_selector.dart` 使用 `data/model/media_source_definition.dart` 的中立值类型，不再导入 `providers/`（#992）。

例外如何登记与到期见第 5 节。

### 4.2 允许依赖（已确认）

以下依赖经盘点确认不违反共享 UI 边界：

- `ui/live_room_card.dart` 使用 `ui/live/live_cover_badges.dart`，属于 UI 内部复用，不是 Feature 依赖。
- `ui/common/rate_limit_retry.dart`、`ui/video_card.dart`、`ui/live_room_card.dart`、`ui/search/creator_profile_item.dart` 使用 `package:data/data.dart` 的中立模型/失败类型，属于允许依赖。
- `data/model/` 是应用内中立展示模型的允许位置；该目录不得 import `database/`、`datastore/`、`data/repository/`、`feature/` 或 `providers/`，护栏会扫描 `lib/data/model`。
- `ui/common/utils/duration_utils.dart`、`ui/creator_subscribe_button.dart`、`ui/live_room_card.dart`、`ui/video_card.dart`、`ui/media_source_selector.dart` 等为 `$styles` 读取 `main.dart`；这是现有全局样式入口约定，不属于 Feature 反向依赖。
- `ui/common/scroll_safe_center.dart` 只接收 `Widget` 与内边距，提供「放得下居中、放不下可滚动」的布局原语，被 playlist / space / not_found 三个 Feature 复用（#1027）。
- `ui/common/empty_state.dart` 只接收图标、文案、可选操作与加载标志，负责空态排版；滚动、触感反馈、加载时机等 Feature 交互保留在调用点的包装组件里（#972）。
- `ui/common/name_input_dialog.dart` 只接收标题、标签、长度、空值语义与确认文案，负责命名输入对话框的共同骨架；带来源选择的 `_CreatePlaylistDialog` 仍留在 media_library，避免把业务字段下沉（#972）。
- `ui/common/feed_status_view.dart` 是 home 与 feed 共用的加载失败 / 空结果 / 功能占位视图，只依赖 Design、l10n、`$styles` 与共享的限流重试组件（#962）。
- `ui/common/setting_tiles.dart` 是 setting 与 home 配置编辑器共用的设置条目组件，只依赖 Design 与 `$styles`（#962）。
- `ui/common/sleep_timer_duration_dialog.dart` 是 video 与 setting 共用的纯输入对话框，只依赖 Flutter / `material_ui`（#962）。
- `AppNavigationShell`（原 `ui/common/app_navigation_shell.dart`）已移至 `app/lib/routing/app_navigation_shell.dart`；它接收 `StatefulNavigationShell` 并调用 `goBranch`，属于应用级导航协调，不是共享展示组件。护栏禁止 `lib/ui` 引入 `package:go_router`。

### 4.3 需要业务判断

当前没有待定项。

### 4.4 仅结构复杂但不违反边界

Feature 之间的横向依赖由 #962 单独跟踪，不在本工单重复修复。

原 `video/common_widgets/info/action_buttons_section.dart` → `media_library/playlist_picker.dart` 的例外已消除：选择器仍归媒体库 Feature（依赖 `LocalLibraryRepository` 与数据库实体，不能上移到共享层），由路由层在 `video_route_data.dart` 组装成 `AddVideoToPlaylistCallback` 注入视频页，`action_buttons_section` 不再 import 媒体库实现。`feature_dependency_allowlist.txt` 当前为空。

`domain/feed_update_notifier.dart` 与 `domain/sleep_timer_notifier.dart` 定义中立的通知接口。两个接口的平台实现留在 `feature/notification/`，`setting`、`video` 与 `domain/feed_load_manager.dart` 通过契约使用通知能力。

`live → video` 的播放/弹幕边已由 `app/lib/player/` 消除：播放控制器、队列、错误映射、弹幕绘制与弹幕设置面板是跨 Feature 的共享能力，`live` 与 `video` 都只依赖该模块。

### 4.5 循环依赖与隐式边界

- 循环依赖：`ui/` 不得 import Feature，因此 Shared UI 与 Feature 之间不存在反向环。`setting ↔ video` 2-cycle 已通过把 `app_settings` 下沉到 `domain/`、把 `sleep_timer_duration_dialog` 上移到 `ui/common/` 消除；`setting → video` 也随弹幕设置面板移入 `player/` 一并消除；弹幕设置入口已从高级设置移除，`feature/setting/` 不再 import `player/`，目前不存在 `setting ↔ video` 边。
- 原单向横向边 `video → media_library` 已由路由层回调注入消除，`lib/feature/` 之间不再有内部 import。`feed → home`、`home → setting`、`space → setting`、`video → setting`、`live → video`、`video → notification` 与 `setting → notification` 已分别通过共享 UI、`domain/app_settings.dart`、`player/` 和 `domain/` 通知契约消除。
- 隐式边界：`$styles` 经 `main.dart` / `app_scaffold.dart` 的入口约定；`package:data` / `data/model` 的中立模型；`AppNavigationShell` 已移到 `routing/`；`MediaSourceDefinition` 已移到 `data/model/`，共享 UI 不再从 `providers/` 导入。
- `domain/app_settings.dart` 是应用级设置模型与读写协调逻辑，被 setting / video / space 等 Feature 依赖；它不属于 `ui/` 的允许依赖，共享 UI 不得导入。
- `player/` 是跨 Feature 的播放与弹幕能力模块，不属于 `ui/`：它可以依赖 `ui/`、Design、l10n、`datastore/`、`main.dart` 与中立模型，`ui/` 不得反向依赖 `player/`。与 `app/lib/AGENTS.md` 的允许清单保持一致，护栏见 `test/architecture/shared_module_dependency_test.dart`。

## 5. 例外机制

例外登记在 [`app/test/ui/shared_ui_boundary_allowlist.txt`](../test/ui/shared_ui_boundary_allowlist.txt)，格式为：

```text
# path | import | expires | reason | tracking
lib/ui/example.dart | ../data/repository/example.dart | 2027-03-09 | Why this cannot move yet. | #123
```

规则：

- 每条例外必须有原因和跟踪 Issue；跟踪字段必须是 `#<issue-number>`，例如 `#992`，`TODO` 等占位文字会让护栏失败。
- 到期日必须是真实日历日期（`YYYY-MM-DD`），且不得超过今天 + 90 天；`2027-02-30` 这类会被 `DateTime` 自动进位的日期和超窗日期都会让护栏失败。
- 延期必须在同一行更新原因、跟踪事项和到期日，且新到期日同样受 90 天上限约束。
- 已过期、重复键或已不再命中的条目会让护栏失败，必须删除或修复依赖。
- 不得通过放宽扫描规则、删除测试或加入无跟踪事项的例外来让门禁变绿。

## 6. 自动化

```bash
cd app
flutter test test/ui/ui_layer_imports_test.dart
```

护栏检查：

- `lib/ui/**/*.dart` 是否 import/export `feature/`、`data/repository/`、`database/`、`datastore/`、`routing/`、`providers/`，或 `package:bilibili` / `package:youtube` / `package:go_router` / `package:drift` / `package:drift_flutter` / `package:flutter/material.dart` / `package:flutter/cupertino.dart`。
- 相对 URI 不得逃出 `lib/`；跨包依赖必须用 `package:` URI（例如 `../../../packages/bilibili/...` 会被拒绝）。
- 任何未列出的 `lib/` 路径（例如 `lib/domain/`、`lib/app_bloc.dart`）都会被视为未允许的共享 UI 依赖。
- 只允许相对 URI、`package:` 和 `dart:`；`file:` / `http:` 等绝对 URI、以 `/` 开头的绝对文件路径和反斜杠路径都会失败。
- 外部包 URI 是否在允许清单内；未列出的包（例如 `package:shared_preferences`）会失败，包含 `..` 父段的外部 package URI 也会失败（`package:app/` 会先规范化，再按目标 `lib/` 路径检查）。
- `dart:` 仅允许 `async`、`collection`、`convert`、`math`、`typed_data`、`ui`；`dart:io` 等会失败。
- 使用 `package:analyzer` 解析 import/export 指令；注释里的 URI 不会误报，条件分支的 URI 全部检查。
- 相对 URI 先按导入文件所在目录规范化（`.`、`..`、`../ui/../feature`），`package:app/` 中的点路径段同样规范化，再判断层级。
- `lib/data/model` 是否保持中立：不得 import `database/`、`datastore/`、`data/repository/`、`feature/`、`providers/` 或 `package:drift` / `package:drift_flutter`。
- allowlist 条目是否过期、日期是否真实且不超过今天 + 90 天、是否有原因和 `#issue` 跟踪、是否存在重复键或不再命中的陈旧条目。

护栏不检查：

- 允许的中立模型（`package:data`，或已验证无数据访问依赖的 `data/model`）、`design/`、`l10n/`、`utils/`、Flutter 基础能力，以及 `$styles` 的 `main.dart` / `app_scaffold.dart` 入口。
- Feature 之间的横向依赖（由 #962 跟踪）。
- 组件行为、布局或可访问性（由现有 Widget/Golden 测试覆盖）。

## 7. 后续事项

按影响和风险排序：

1. **#992（已完成）**：共享 UI 不再直接依赖 Repository/DAO/Provider；`video_actions_sheet.dart` 改为回调驱动，`MediaSourceDefinition` 移到 `data/model/`。
2. **P3 — #962**：处理 Feature 之间剩余的横向依赖和私有 Widget 引用；`setting ↔ video` 2-cycle 已消除，剩余 `setting → video` 等单向边。结构性问题，不涉及共享 UI 直接数据访问。
