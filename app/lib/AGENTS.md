# App Source Architecture Guidelines

本文件约束 `app/lib/` 下的应用源码组织、模块职责和依赖方向。

它是根目录 `AGENTS.md` 与 `app/AGENTS.md` 的补充，不重复定义 SDK、格式化、UI 设计系统、数据库操作和测试命令等规则。

开始修改前，必须先阅读：

- 根目录 [`AGENTS.md`](../../AGENTS.md)
- [`app/AGENTS.md`](../AGENTS.md)
- 涉及共享包时阅读 [`packages/AGENTS.md`](../../packages/AGENTS.md)
- 涉及数据源生命周期和注入时阅读 [`app/docs/source-injection.md`](../docs/source-injection.md)
- 涉及 UI 设计时阅读 [`app/docs/design-system.md`](../docs/design-system.md)

当本文件与更具体的规范发生冲突时，先检查其适用范围和实际实现，不得自行猜测。

---

## 1. 架构概览

bili 使用模块化 Flutter 应用架构。

应用由以下主要部分组成：

| 模块 | 目录 | 职责 |
|---|---|---|
| Application | `app/lib/` 根目录 | 应用入口、应用状态及顶层组装 |
| Feature | `feature/` | 页面功能、用户交互和功能状态 |
| Shared UI | `ui/` | 跨 Feature 复用的展示组件 |
| Design | `design/` | 主题、颜色、图标、样式和设计 Token |
| Routing | `routing/` | 路由声明、导航和路由级依赖组装 |
| Providers | `providers/` | 应用级及数据源作用域依赖注入 |
| Repository | `data/repository/` | 远端能力与本地数据的协调 |
| Database | `database/` | Drift 数据库、表和 DAO |
| Datastore | `datastore/` | SharedPreferences 等键值持久化 |
| Domain | `domain/` | 应用级 Use Case 和跨模块业务协调 |
| Utils | `utils/` | 无业务归属的通用工具 |
| L10n | `l10n/` | 应用本地化资源及相关工具 |

整体结构：

```text
app/lib/
├── app.dart
├── app_bloc.dart
├── app_scaffold.dart
├── main.dart
│
├── feature/
│   ├── home/
│   ├── search/
│   ├── video/
│   ├── live/
│   ├── space/
│   ├── feed/
│   ├── playlist/
│   ├── media_library/
│   ├── setting/
│   ├── notification/
│   └── not_found/
│
├── ui/
├── design/
├── routing/
├── providers/
├── data/
│   ├── model/
│   └── repository/
├── database/
├── datastore/
├── domain/
├── l10n/
└── utils/
```

目录名称用于表达主要职责，不意味着目录内的所有代码都必须具有相同的类结构。

不要为了符合某种架构模板而机械拆分现有功能。

---

## 2. 依赖方向

### 2.1 基本原则

模块之间必须保持清晰的依赖方向：

- 应用入口负责组装。
- Feature 负责功能行为。
- Shared UI 负责通用展示。
- Repository 负责数据协调。
- Database 和 Datastore 负责本地持久化。
- Design 提供视觉基础能力。
- Routing 负责导航和路由级组装。
- Providers 负责依赖创建和生命周期管理。

依赖方向应由职责决定，而不是由调用方便程度决定。

### 2.2 主要依赖关系

```text
                     main.dart
                         |
             +-----------+-----------+
             |                       |
          Providers                App
             |                       |
             |                    Routing
             |                       |
             |                    Feature
             |                       |
             |                +------+------+
             |                |             |
             |             Shared UI     Design
             |                |             |
             +----------------+-------------+
                              |
                       Data / Model
                              |
                  Repository / Domain
                              |
                   Database / Datastore
```

上图表达主要职责关系，不表示所有模块必须直接依赖所有下层模块。

实际依赖必须结合具体接口和调用场景判断。

### 2.3 禁止的依赖

以下依赖原则必须遵守：

1. `ui/` 不得依赖 `feature/`。
2. `data/repository/` 不得依赖具体平台实现包 `bilibili` 或 `youtube`。
3. Feature 不得直接创建或管理具体平台数据源实例。
4. Feature 不得直接操作 Drift DAO 来绕过已有 Repository。
5. Shared UI 不得依赖某个页面的 Bloc、Repository 或路由实现。
6. Design 不得依赖 Feature、Repository 或具体平台服务。
7. Feature 不得依赖 `router.g.dart` 或路由实现内部细节。
8. 不得通过相互 import 建立循环依赖。
9. 不得为了复用而建立反向依赖。

如果现有实现与上述目标存在差异，先判断是否属于已知的历史实现或需要单独处理的架构问题，不要通过一次普通功能 PR 擅自进行大规模迁移。

---

## 3. Feature 层

目录：`app/lib/feature/`

Feature 是应用功能的主要组织单位。

例如：

- `home/`：首页和推荐内容。
- `search/`：搜索入口、搜索状态和结果展示。
- `video/`：视频详情及播放交互。
- `live/`：直播间和直播播放。
- `space/`：创作者空间。
- `media_library/`：本地媒体库和历史记录。
- `setting/`：应用设置。
- `feed/`：订阅动态。

### 3.1 职责

Feature 负责：

- 用户交互。
- 页面展示。
- Feature 级 Bloc/Cubit。
- Feature 级状态和事件。
- 功能内部的展示辅助逻辑。
- 功能所需的依赖声明和使用。

复杂业务状态变化应放在 Bloc/Cubit 或明确的业务协调对象中，不应堆积在 Widget 的 `build()` 方法里。

### 3.2 数据访问

Feature 可以使用：

- `packages/data` 提供的中立数据模型和能力接口。
- `packages/model` 提供的共享模型。
- `app/lib/data/repository/` 中的应用 Repository。
- `app/lib/domain/` 中的 Use Case。
- 通过 Provider 注入的功能依赖。

Feature 不得为了方便而绕过现有数据抽象。

例如：

- 不要在 Widget 中直接请求网络。
- 不要在 Bloc 中创建 HTTP Client。
- 不要直接创建 Bilibili 或 YouTube 的数据源实例。
- 不要在 Feature 中直接访问数据库表或 DAO，除非现有架构明确允许且有充分理由。

### 3.3 Feature 内部组织

优先按功能组织文件：

```text
feature/<feature>/
├── <feature>_screen.dart
├── bloc/
│   ├── <feature>_bloc.dart
│   ├── <feature>_event.dart
│   └── <feature>_state.dart
└── widgets/
```

这是一种推荐组织方式，不要求所有功能必须具有相同目录结构。

小型功能可以保持简单；复杂功能应按实际职责拆分。

不要为了统一目录而重构无关功能。

### 3.4 Feature 之间的依赖

Feature 之间不应直接依赖对方的内部 Widget、Bloc 或 State。

如果两个 Feature 需要共享展示能力，应优先考虑 `ui/`。

如果需要共享业务逻辑，应判断其是否属于：

- `app/lib/domain/` 的应用级业务协调；
- `app/lib/data/repository/` 的数据协调；
- `packages/data` 或 `packages/model` 的跨模块共享契约。

不要为了消除少量重复代码就创建新的全局抽象。

---

## 4. Shared UI 层

目录：`app/lib/ui/`

Shared UI 只负责跨 Feature 复用的通用展示组件。

例如：

- `VideoCard`
- `MediaSourceSelector`
- `MediaSourceSwitch`
- `MetadataLine`
- 通用播放操作组件

### 4.1 核心边界

**依赖方向固定为 Feature → UI → Design/Foundation。**

`ui/` 不得 import 或 export：

- `feature/` 下的代码。
- 某个 Feature 的 Bloc/Cubit。
- 某个 Feature 的 State/Event。
- Feature 专用 Repository。
- 路由实现和生成文件。

该规则已有 `app/test/ui/ui_layer_imports_test.dart` 作为自动化护栏。

### 4.2 共享组件的输入

共享组件优先使用：

- 明确的构造参数。
- 通用数据模型。
- 简单回调。
- 必要的展示状态。

不要让共享 Widget 自己获取某个 Feature 的 Bloc 或 Repository。

不要将业务流程、数据加载和页面导航塞入通用 UI 组件。

### 4.3 抽取判断

视觉相似不等于业务语义相同。

抽取共享组件前应确认：

1. 是否存在真实的重复实现。
2. 是否具有相同的展示和交互语义。
3. 是否能通过稳定的参数表达差异。
4. 是否会增加不必要的配置项。
5. 是否会引入业务依赖。

不要把所有空态、弹窗、提示和业务组件都提升到共享 UI。

优先采用小粒度、职责明确的复用。

---

## 5. Repository 与 Data 层

目录：`app/lib/data/`

应用 Repository 负责协调远端数据能力和本地数据。

它是 Feature 与具体数据实现之间的重要边界。

### 5.1 Repository 职责

Repository 可以负责：

- 调用远端数据能力接口。
- 读取和写入本地数据库。
- 协调多个数据来源。
- 数据映射和适配。
- 缓存策略。
- 分页与数据合并。
- 处理数据访问失败。
- 提供适合应用使用的结果。

Repository 不应承担无关 UI 展示职责。

不要在 Repository 中直接操作 Widget、BuildContext、SnackBar 或页面导航。

错误如何向用户展示，由 Feature 根据业务语义决定。

### 5.2 依赖规则

`app/lib/data/repository/`：

允许依赖：

- `package:data` 的中立接口和模型。
- `package:model` 的共享模型。
- `database/` 中的 DAO 和数据库。
- `datastore/` 中的持久化能力。
- 必要的通用 Dart 依赖。

禁止依赖：

- `package:bilibili`。
- `package:youtube`。
- `feature/`。
- `ui/`。
- `routing/`。

具体平台差异必须在平台适配层解决，不能渗透到通用 Repository。

### 5.3 缓存策略

遵循 `app/AGENTS.md` 已定义的缓存约定：

- 持久化列表优先使用本地数据库流，远端更新后写入 SQLite。
- 时效性数据优先请求网络，成功后更新缓存，失败时按业务要求回退缓存。

不要在每个 Repository 中重复实现不同版本的缓存机制。

新增缓存策略时必须明确数据新鲜度、失败行为和一致性要求。

---

## 6. 数据源与平台适配

平台数据源由以下共享包和平台包协作提供：

```text
packages/
├── model/
├── data/
├── bilibili/
│   └── bpi/
└── youtube/
    └── ypi/
```

### 6.1 职责划分

**packages/model**

提供跨模块共享模型，例如用户设置和主题配置。

**packages/data**

提供中立的领域数据模型、RemoteDataSource 抽象和可选能力接口。

**packages/bilibili**

实现 Bilibili 平台适配和远端数据源。

**packages/youtube**

实现 YouTube 平台适配和远端数据源。

**bpi / ypi**

分别负责平台 API 请求、响应 DTO 和 API 解析，不承担 App 业务职责。

具体包规则以 `packages/AGENTS.md` 及对应子包规范为准。

### 6.2 中立接口

App 应依赖 `packages/data` 中的中立能力接口，而不是具体平台实现。

例如：

- `VideoSearchRemoteDataSource`
- `VideoDetailRemoteDataSource`
- `VideoCommentRemoteDataSource`
- `DanmakuRemoteDataSource`
- `VideoFeedRemoteDataSource`

平台实现可以支持不同的能力组合。

缺少某项能力是一个合法的运行时状态，不得假设所有平台都支持全部功能。

### 6.3 禁止平台名称分支

App 的通用业务逻辑不得通过 source ID 判断平台类型后调用平台专用 API。

应通过能力接口表达行为。

不要将平台名称、平台 DTO 或平台专用异常泄漏到通用 Feature 和 Repository 中。

---

## 7. Providers 与依赖注入

目录：`app/lib/providers/`

Providers 是应用依赖组装和生命周期管理的组成部分。

### 7.1 应用级依赖

`main.dart` 是应用入口和顶层组装位置。

应用级依赖通过 Provider、RepositoryProvider 和 BlocProvider 注入。

不要在任意 Widget 或业务类中创建全局单例来绕过依赖注入。

### 7.2 平台源目录

`media_sources_provider.dart` 是具体平台包的组合入口。

只有该组合根负责：

- 导入具体平台包。
- 注册平台数据源定义。
- 创建数据源工厂。
- 提供平台本地化委托。
- 配置平台 HTTP Client。

其他 App 模块应使用中立 `MediaSource` 和能力接口。

### 7.3 路由级数据源作用域

`ServiceSourceProviders` 负责：

- 根据 source ID 查找数据源定义。
- 创建当前路由作用域的数据源实例。
- 从数据源能力构建对应 Repository。
- 将实例和 Repository 注入子树。
- 在作用域销毁时关闭数据源实例。

必须遵守：

- 数据源实例由作用域拥有。
- Repository 不负责关闭数据源实例。
- 同一作用域的 Repository 使用同一个数据源实例。
- 能力是否存在决定是否注入对应 Repository。
- 不得用平台名称 switch 替代能力判断。
- 不得通过嵌套作用域继承另一个数据源的能力。
- 不得在 Feature 中创建具体数据源。

完整规则见 `app/docs/source-injection.md`。

---

## 8. Routing 层

目录：`app/lib/routing/`

Routing 负责：

- 路由定义。
- 路由参数解析。
- 页面导航。
- 路由级依赖组装。
- 页面及 Bloc 的创建。
- 导航前的数据源和能力验证。

### 8.1 路由组装

路由层可以依赖 Feature 的 Screen、Bloc 和 Provider。

这是路由组装页面的正常依赖方向。

Feature 不应反过来依赖 Router 的具体实现。

### 8.2 Feature 导航

Feature 需要导航能力时，优先使用回调或稳定的导航契约。

不要在 Feature 内部直接依赖：

- `router.dart` 的内部实现。
- `router.g.dart` 的生成细节。
- 路由配置内部对象。
- 其他页面的私有路由参数。

现有 `routing/navigation_callbacks.dart` 是一个导航回调契约入口。不要借此扩展 Feature 对整个 Routing 模块的依赖。

如果发现页面与 Router 之间出现循环依赖，应先调整导航契约和职责边界，而不是增加 import 或转移文件来掩盖循环。

### 8.3 路由参数验证

显式 source ID、媒体 ID 和必要上下文必须在路由边界验证。

不能因为某个 source 不存在就静默切换到另一个 source。

无效或缺少必要能力时，应进入明确的不可用状态。

---

## 9. Domain 层

目录：`app/lib/domain/`

Domain 放置跨 Feature 或需要独立表达的应用业务用例和协调逻辑。

例如：

- 搜索内容用例。
- 最近搜索历史用例。
- Feed 加载协调。

Domain 不应成为所有代码的默认存放位置。

只有当逻辑具有明确业务意义、独立职责或跨模块复用价值时，才考虑放入此处。

简单的数据转换不需要为了分层而强制创建 Use Case。

Domain 不应依赖 UI 或 Routing。

---

## 10. Database、Datastore 与 Design

### Database

目录：`database/`

负责 Drift 数据库、表、DAO 和迁移。

数据库 schema 的变化必须考虑已有用户数据兼容性。

表定义和生成代码必须分开维护，生成文件不得手工修改。

### Datastore

目录：`datastore/`

负责 SharedPreferences 等键值持久化。

不要在 Feature 中重复定义底层持久化访问方式。

### Design

目录：`design/`

负责设计系统，包括：

- 颜色和主题。
- Design Token。
- 图标。
- 样式。
- 对比度。
- 动效。

Design 不得依赖业务 Feature。

具体规则以 `app/docs/design-system.md` 为准。

业务 Widget 应使用 `$styles` 和 `AppIcons` 等现有统一入口。

---

## 11. 产品边界

本应用是只读客户端。

不得新增：

- 登录和账号凭据体系。
- 向平台发送评论或回复。
- 向平台发送弹幕。
- 投币、点赞等平台写操作。
- 平台侧收藏、订阅或播放列表编辑。

允许的数据写入仅限本地个性化数据，例如本地收藏、历史、设置和播放进度。

完整产品边界以 `docs/product-boundary.md` 为唯一事实源。

新增功能、Review 或 Issue 方案与该文件冲突时，以产品边界为准。

---

## 12. 架构变更检查

新增功能或修改模块边界时，必须执行以下检查。

### 修改前

1. 确认代码所属模块。
2. 检查当前 import 方向。
3. 检查是否存在可复用的中立接口。
4. 检查是否需要修改 Repository 或 Provider。
5. 检查是否会让共享模块依赖 Feature。
6. 检查是否引入具体平台依赖。

### 修改后

1. 检查新增 import 和 export。
2. 检查是否出现反向依赖。
3. 检查是否形成循环依赖。
4. 检查是否绕过 Repository 或 Provider。
5. 检查是否破坏数据源作用域生命周期。
6. 检查是否需要更新架构测试。

优先扩展现有架构护栏，而不是只依赖人工 Review。

对于新发现的架构问题，如果不影响当前 Issue 的正确性，应单独记录，不要擅自扩大 PR。

---

## 13. 架构演进原则

bili 当前架构允许渐进式演进，不要求一次性完成所有模块重构。

新增抽象或迁移旧代码时：

- 先明确当前问题。
- 再确定目标边界。
- 保持现有行为兼容。
- 采用小范围迁移。
- 增加针对边界的测试。
- 删除已确认不再使用的旧实现。

不要为了追求形式上的 Clean Architecture 而增加无实际价值的接口、包或抽象层。

不要将复杂度从一个模块简单转移到另一个模块。

**最终判断标准是依赖方向清晰、职责稳定、测试可验证、修改成本可控，而不是目录名称或架构术语是否足够标准。**
