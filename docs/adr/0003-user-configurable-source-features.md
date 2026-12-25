# ADR-0003: 用户可配置的数据源与产品功能

- **状态**：Accepted（2026-12-25 修订；本次修订统一 #1199 / #1200 的产品功能目录与 Feed 持久化身份）
- **原始日期**：2026-12-20
- **最近修订**：2026-12-25
- **决策范围**：来源启用状态、来源产品功能开关、Feed 实例开关、有效能力边界、持久化与运行时更新
- **相关决策**：[ADR-0002](0002-source-architecture.md)（来源能力契约、注册与生命周期）
- **相关实现**：#1067（数据源底座重整；本 ADR 的实现应建立在稳定的来源能力模型之上）

## 1. 背景

当前来源通过 `SourceCapabilities` 声明技术能力，App 的 `ServiceSourceProviders` 根据能力创建 Repository。Feature 仍有直接读取原始 `MediaSource.capabilities` 的路径；`CrossSourceFeedLoader` 还会直接从 `MediaSourceCatalog` 创建来源并读取频道能力。

技术能力并不等于用户理解的产品功能。例如视频详情可在没有播放流的来源上独立提供，播放流只是启动播放的可选子能力；评论回复依赖评论入口；视频弹幕和直播弹幕虽共享 App Repository，却是不同体验；Feed 能力则由多个有独立 ID 且可能持有分页状态的实例组成。

现有 `HomeConfig`、`ChannelTabVisibility` 主要管理界面展示，不代表禁止远端请求。因此不能将其复用为来源功能启用配置。

本 ADR 确定用户配置模型和运行时约束，不在本文件中改变底层 capability interface。

## 2. 决策目标

- 用户能够禁用整个来源，或仅禁用该来源的某些产品功能。
- 产品开关按用户可理解的功能划分，不直接暴露每个底层接口/endpoint。
- 所有远端请求入口遵守同一有效配置，包括路由页面、首页 Feed 和后台订阅刷新。
- 禁用功能不破坏历史内容、来源身份、静态元数据和外部链接识别。
- 配置升级安全；新增来源或功能不会因旧配置缺少键而意外关闭。
- 不引入动态插件加载、第二套来源注册表或独立数据库。

## 3. 决策

### 3.1 分离来源目录、原始能力和用户配置

保留以下职责分层：

```text
MediaSourceCatalog (all compiled-in definitions and static link resolvers)
          |
          v
MediaSource (runtime source identity + lifecycle + raw capabilities)
          |
          +-------------------+
          |                   |
          v                   v
Product Feature Definitions  Persisted User Configuration
          |                   |
          +---------+---------+
                    v
             Effective Source
                    |
          +---------+----------+
          |         |          |
      Repository   Home     Background jobs
          |         |          |
          +---------+----------+
                    v
                 Features
```

- `MediaSourceCatalog` 始终保留所有编译集成的来源定义。用户禁用来源不得从目录删除定义。
- `SourceCapabilities` 只表达来源原生实现的技术能力，不加入用户偏好字段。
- App 层定义稳定的产品功能 ID，以及每项功能需要的 capability 依赖。
- 用户配置与来源实现分离；组合根根据原始能力和用户配置计算有效能力。
- Feature 和后台任务只能使用有效能力/由其构建的 Repository，不得以原始能力作为远端请求许可依据。

### 3.2 来源级开关

每个已注册来源有一个 `enabled` 开关。

- 默认值为 **启用**，保持现有安装和新来源的行为。
- 关闭来源时，该来源所有远端产品功能均不可用，不创建其远端 Repository，不启动其 Feed 拉取或订阅刷新。
- 再次启用来源时，恢复其之前保存的各项功能开关，不重置子项。
- 来源关闭不影响：历史记录/本地缓存读取、sourceId、来源名称解析、静态链接解析、已保存内容的展示和迁移。
- 禁用不是卸载，不删除用户数据，不移除静态注册项。

### 3.3 产品功能目录与 capability 映射

产品功能 ID 是稳定机器标识，不使用显示文案、类名或 endpoint 名称作为持久化键。功能目录由 App 组合根维护，显示文案进入 App 本地化资源；来源专属的 Feed 名称继续遵循 ADR-0001/既有来源本地化规则。

初始产品功能映射如下：

| 产品功能 ID | 底层能力依赖 | 说明 |
|---|---|---|
| `video_search` | `search.videos` | 视频搜索 |
| `creator_search` | `search.creatorProfiles` | 创作者搜索 |
| `creator_profile` | `search.creatorProfile` | 创作者资料页；不依赖创作者搜索 |
| `live_room_search` | `search.liveRooms` | 直播间搜索 |
| `search_suggest` | `search.suggest` | 搜索联想 |
| `video_view` | `video.detail` | 视频详情；`video.stream` 是播放操作的可选子能力，不决定详情功能是否可用 |
| `video_comments` | `video.comments` | 一级评论 |
| `comment_replies` | `video.comments` + `video.replies` | 回复；依赖评论功能开启 |
| `video_danmaku` | `video.danmaku` | 视频弹幕 |
| `live_view` | `live.detail` | 直播间详情与观看入口；按实际能力决定可用的观看操作 |
| `live_danmaku` | `live.danmaku` | 直播实时弹幕；与视频弹幕独立 |
| `channel_videos` | `channel.videos` | 创作者投稿视频页面 |
| `channel_articles` | `channel.articles` | 创作者专栏页面 |
| `channel_playlists` | `channel.playlists` | 创作者合集列表 |
| `playlist_content` | `playlist.content` | 远端合集内容 |
| `subscription_videos` | `channel.videos` | 后台订阅视频动态刷新；与频道投稿页面独立控制 |
| `subscription_articles` | `channel.articles` | 后台订阅文章动态刷新；与频道专栏页面独立控制 |

约束：

1. 功能只有在来源实际声明了全部必需 capability 且用户启用时才有效。`video_view` 只要求 `video.detail`；若来源没有 `video.stream`，仍可提供详情，播放入口则不可用。
2. 用户配置不能让来源获得其未实现的能力。
3. `comment_replies` 是 `video_comments` 的子功能；关闭评论时回复自动无效。保留其单独偏好值，以便重新启用评论后恢复。
4. `video_view` 是详情产品功能；`video.stream` 是该功能下播放操作的可选技术子能力，不另设独立的用户产品开关。来源没有 stream 时仍可浏览详情，但不能启动播放。点赞/收藏等现有操作属于 VideoDetail 能力的既有接口面，不另建独立设置。
5. `creator_profile` 与 `creator_search` 独立；按 ID 打开创作者页不要求用户启用创作者搜索。
6. 频道视频和频道文章页面分别控制；`subscription_videos` / `subscription_articles` 是独立的后台订阅刷新功能，不能因关闭频道页面功能而自动关闭，也不能把订阅刷新开关当成频道页面可见性。
7. 暂不提供“综合搜索”设置项。虽然 `search.aggregate` 已在 Bilibili 声明，但当前 App 未建立对应 Repository/Feature 消费链。保留底层能力声明，不将其视为已交付产品功能；后续若补齐消费链，再通过 ADR/功能目录变更加入。
8. 不为当前不存在独立用户价值的技术能力创建开关。新增 capability 必须先定义用户可理解的产品语义及消费者，再决定是否加入目录。

### 3.4 Feed 按具体实例 ID 控制

Feed 不是单个布尔能力。每个 Feed 实例独立开关；`feedId` 由来源包定义，并在同一来源的同一 `feedKind` 内稳定、机器可读。同一来源的 `videos` 与 `liveRooms` 可以复用相同 `feedId`，因此完整配置/运行时身份必须包含 kind。此三元组用于区分 Feed 实例和持久化开关，不改变当前来源本地化契约：静态、可本地化的 `feedId` 仍须在同一 `sourceId` 下全局唯一，因为现有 `FeedTitleResolver` / 来源 Adapter 按 `(sourceId, feedId)` 解析标题；若两个 kind 使用相同 ID，来源不得为该歧义 ID 提供静态标题映射，调用方回退到 Feed 自身标题。

- 配置键采用 `feeds.videos.<feedId>` 和 `feeds.liveRooms.<feedId>` 语义。
- Feed 实例必须保留原始稳定对象和分页状态；过滤结果只改变可用实例集合，不复制或重建 Feed 实例。Feed 的稳定身份由 `(sourceId, feedKind, feedId)` 组成，其中 `feedKind` 为 `videos` 或 `liveRooms`。当前 `SourceCapabilities.feeds` 已按这两类分别存放，且 `app/test/feature/home_bloc_test.dart` 明确覆盖了两类 Feed 使用相同 `feedId` 的情况，因此 `sourceId + feedId` 不足以唯一标识 Feed。
- 未知/已移除 Feed ID 的历史配置保留但忽略，不触发请求。
- 新增 Feed ID 在旧配置中不存在时默认启用。
- 关闭某个 Feed 只停止该 Feed 的远端请求，不影响同来源其他 Feed。
- `HomeConfig` 继续独立负责首页标签排序、当前标签和可见性。HomeConfig 隐藏标签不等于禁用 Feed；Feed 被禁用时，即使 HomeConfig 仍保存该标签，也不得请求数据，并应在有效 Feed 列表中消失或呈现明确不可用状态。

### 3.5 持久化

沿用现有 `PreferencesDataSource` / `PreferencesKey<T>` 体系，不引入新数据库表。

新增一个版本化 JSON 偏好项（具体 key 命名由实现工单遵循现有 key 约定），建议结构：

```json
{
  "version": 1,
  "sources": {
    "bilibili": {
      "enabled": true,
      "features": {
        "video_view": true,
        "video_comments": true,
        "comment_replies": true,
        "video_danmaku": true,
        "subscription_videos": true,
        "subscription_articles": true
      },
      "feeds": {
        "videos": {
          "popular": true,
          "ranking": true
        },
        "liveRooms": {
          "live": true
        }
      }
    }
  }
}
```

语义：

- 来源或功能键缺失：默认启用。
- 配置损坏、类型不符或版本无法识别：安全回退默认配置，不阻塞启动；不得把损坏配置解释成全部禁用。
- 未知 sourceId / featureId / feedKind / feedId：保留可往返的配置数据（若解析模型支持），但不创建运行时能力、不触发请求。
- 不支持的能力对应的偏好可保留；来源升级后重新支持时恢复用户选择。
- 写入必须通过现有偏好抽象完成，不在 Feature 中直接访问 SharedPreferences。

### 3.6 运行时更新与有效能力

- 原始 `MediaSource` 与 `SourceCapabilities` 不可被用户配置原地修改。
- 有效能力是原始能力与配置的不可变投影（snapshot）。
- 修改配置后，组合根发布新配置并重建/更新受影响的 source scope；不得让旧 Repository 或已打开页面继续使用已禁用的能力。
- 对正在执行的请求，采用取消或安全完成策略由具体 Repository/任务生命周期决定；配置变更后不得启动新的禁用功能请求。
- Feed 实例在同一来源 scope 内保持稳定；scope 重建时按来源生命周期规则关闭旧 source，再创建新 source。若必须保留分页状态，应由 Feed 的持久化/恢复契约显式处理，不能偷偷复用已关闭实例。
- UI 展示可用功能时，读取有效能力/功能状态，不读取原始 capability 作为启用判断。

### 3.7 所有请求路径必须遵守配置

至少覆盖：

- `ServiceSourceProviders` 的 Repository 注册。
- `HomeBloc` 对 Feed 的读取和分页。
- `CrossSourceFeedLoader` 对订阅来源的后台刷新。
- 来源选择器、搜索入口、视频/直播/频道/播放列表路由及其操作入口。
- 任何临时调用 `MediaSourceDefinition.create()` 的任务。
- 直接读取 `MediaSource.capabilities` 的 UI/Feature 代码。

`CrossSourceFeedLoader` 不得自行绕过有效配置创建可执行所有能力的 source。应通过统一的有效来源工厂/服务入口获取允许的能力；其任务仍需正确关闭自己拥有的来源实例。

架构测试应防止 Feature/后台任务把原始能力当作用户许可，并检查所有来源创建路径均经过明确的配置策略。

**实现状态（2026-12-25）**：#1201 已落地有效能力快照
（`EffectiveSourceCapabilities` + 纯 resolver）、`ServiceSourceProviders` 的按功能
注册、`HomeBloc` / 视频操作栏 / 直播弹幕浮层的迁移，以及
`app/test/architecture/raw_capability_access_test.dart`。配置编辑 UI、运行时热更新
与 `CrossSourceFeedLoader` 的配置化由 #1203 完成。

## 4. 明确不做

- 不从 `MediaSourceCatalog` 删除禁用来源。
- 不将 `SourceCapabilities` 变成用户偏好模型。
- 不将每个 nullable capability 字段机械映射为设置项。
- 不将 `HomeConfig` 或 `ChannelTabVisibility` 当成远端功能开关。
- 不在本 ADR 内设计动态插件、账号登录、认证设置或来源下载。
- 不在综合搜索消费链尚未确定前增加空壳设置。
- 不在本 ADR 内实现管理 UI。

## 5. 方案比较

| 方案 | 优点 | 问题 | 结论 |
|---|---|---|---|
| 只隐藏 UI | 改动小 | 后台请求仍执行，能力仍可访问 | 拒绝 |
| 直接过滤 MediaSourceCatalog | 直观 | 破坏历史来源识别、链接解析及元数据 | 拒绝 |
| 逐个 capability 字段设置开关 | 映射直接 | 技术接口不等于产品功能，容易产生无意义组合 | 拒绝 |
| App 产品功能目录 + 用户配置 + 有效能力投影 | 产品语义清晰、能力不越权、请求边界统一 | 需要覆盖所有来源创建与消费路径 | **采用** |

## 6. 风险与缓解

- **遗漏请求路径**：通过全仓检索来源工厂、原始 capabilities 读取和 Repository 构造点，增加架构测试；重点覆盖后台 Feed loader。
- **动态配置与页面生命周期竞态**：有效能力使用不可变快照，配置更新使受影响 scope 失效/重建；对在途请求制定可测的取消或完成策略。
- **Feed 状态丢失**：同一 scope 内复用原始 Feed 实例；scope 重建不能复用已关闭实例，必要时另行设计明确的 continuation 恢复机制。
- **旧配置缺失新键**：采用缺省启用，避免升级后新功能意外消失。
- **来源被关闭后历史内容不可见**：将本地数据读取与远端能力可用性分离，来源目录与链接解析继续存在。

## 7. 重新评估条件

出现以下情况时重新评估本 ADR：

- 需要来源账号/认证级别的用户配置；
- 单项产品功能必须由多个来源协同提供；
- Feed continuation 需要跨 scope 恢复；
- 新 capability 无法自然映射到现有产品功能目录；
- 综合搜索建立实际消费者；
- 需要按网络、流量或隐私策略自动改变来源启用状态。

## 8. 验收方向

实现必须证明：

- 关闭来源后所有远端请求路径都不再发起该来源请求，而本地历史和静态链接解析正常。
- 每个产品功能只在依赖 capability 齐备且用户启用时可用。
- 评论回复遵循评论父功能；视频/直播弹幕可独立开关。
- Feed 可按稳定 ID 独立禁用，分页状态在同一 scope 内正确。
- 新增功能/Feed 在旧配置下默认启用；损坏配置安全回退。
- HomeConfig 与远端 Feed 启用状态互不混淆。
- ServiceSourceProviders、HomeBloc、CrossSourceFeedLoader 和所有临时 source factory 路径遵守统一策略。
- 配置变更后旧 scope/Repository 不会继续启动已禁用功能的新请求。
- 相关单元、Widget、集成与架构测试通过。
