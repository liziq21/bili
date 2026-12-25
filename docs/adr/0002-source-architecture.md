# ADR-0002: 面向数十个数据源的能力契约、注册与生命周期架构

- **状态**：Proposed（待 Review 批准；批准后由 #1067 实施）
- **规范地位**：Proposed 阶段不改变当前运行契约；当前实现仍以 `app/docs/source-injection.md` 和 `docs/architecture-principles.md` 为准。获批并由 #1067 落地后，本文的目标模型才成为后续来源的强制约束。
- **日期**：2026-12-14
- **决策范围**：内置数据源的能力契约与聚合方式、来源定义与静态注册、内容身份、来源隔离与生命周期、契约测试、AI-first 可开发性
- **相关规范**：`AGENTS.md`、`docs/architecture-principles.md`、`packages/AGENTS.md`、`app/AGENTS.md`、`app/lib/AGENTS.md`、`app/docs/source-injection.md`
- **关联决策**：[ADR-0001](0001-source-module-localization.md)（来源文案本地化，继续有效）
- **关联工单**：#1065（本 ADR）、#1067（按本 ADR 重整数据源底座）、#1068（AI-first DSDK）、#995（模块化数据源与本地化原则）、#962（Feature 依赖边界）
- **证据快照日期**：2026-12-14（默认分支）

## 1. 背景与问题

bili 预计接入数十个媒体数据源，且项目主要由 AI Agent 快速开发。现有代码已经具备来源模块化、中立能力接口、App 组合根静态装配、路由作用域生命周期和 `sourceId` 命名空间隔离等基础。但这些基础目前只足以支撑少量来源：

1. `MediaSource` 用不断增加的 nullable getter 承担全部能力目录。每新增一种能力，都要扩展这个中心类、每个来源实现、App 注入映射和测试。
2. Feature 直接读取聚合对象 `MediaSource`，既读取来源身份，也探测能力是否存在。能力缺失的判定散落在 UI 中，而不是由注入层统一表达。
3. 来源客户端仍通过静态可变字段配置（`Bili.client`、`YouTube.client`），新增来源和测试容易被全局状态影响。
4. 能力实例的生命周期没有契约。哪些能力必须跨请求保持同一实例（Feed continuation、直播弹幕流、评论续页令牌）只能靠实现者记忆。
5. 缺少按能力组合运行的契约测试，也没有把来源包测试纳入 PR 快速反馈的 CI 路径。
6. 新增来源需要阅读大量无关代码并自行推断约定，不符合 AI-first 的可开发性目标。

本 ADR 基于当前仓库代码确定目标架构，供 #1067 实施、#1068 在其上建设 DSDK。目标不是一次性重构全部 Feature，也不是兼容旧接口；来源数量尚少，应优先建立正确底座。

## 2. 决策目标与非目标

### 2.1 目标

- 用 Dart 类型表达能力组合与能力缺失，避免中心万能接口、空实现和来源类型分支。
- 来源身份、能力实现、配置、认证、网络状态、缓存和生命周期有明确所有权。
- 新增来源只新增来源包、能力实现、注册项和测试，不修改共享 Feature 或已有 Repository 装配逻辑。
- 内容身份以 `sourceId` 命名空间隔离，持久化、缓存、路由和序列化路径一致。
- 契约测试可按来源实际能力组合执行，CI 不访问真实网络或依赖个人凭据。
- Agent 能以最小上下文完成新增来源，并能通过确定性命令验证。

### 2.2 非目标

- 不实现运行时动态插件加载、反射、远程代码下载或第三方插件市场。
- 不要求所有来源实现相同能力。
- 不在本 ADR 内实现代码重构；实施由 #1067 负责。
- 不重新设计 ADR-0001 已确定的来源文案本地化边界。
- 不引入独立机器可读 manifest，除非 Dart 注册/类型无法表达且有一致性校验（见 §5.9）。
- 不要求把所有来源特有字段塞进共享模型，也不要求所有模型立即统一。

## 3. 现状盘点（代码证据）

### 3.1 模块与依赖方向

当前 workspace 与依赖方向已经由 [`docs/architecture-principles.md`](../architecture-principles.md) §1.1 固定：

```text
app ──► bilibili ──► bpi
    ├──► youtube  ──► ypi
    ├──► data ──► model
    └──► model

bilibili ──► data, model
youtube  ──► data, model
```

关键事实：

- `packages/data` 只依赖 `packages/model`，保持纯 Dart（`packages/data/pubspec.yaml`、`packages/data/lib/src/remote_data_source.dart`）。
- 具体来源包只实现中立能力接口，不依赖 App 或其他来源包（`packages/bilibili/pubspec.yaml`、`packages/youtube/pubspec.yaml`）。
- App 中只有 `app/lib/providers/` 允许 import 具体来源包；该边界由 `app/test/providers/media_sources_provider_test.dart` 的 import 扫描断言执行。

### 3.2 中立能力接口

`packages/data/lib/src/remote_data_source.dart` 已按业务语义拆出以下能力接口（均为 `abstract class const ... extends RemoteDataSource`）：

| 业务域 | 接口 | 职责 |
|---|---|---|
| 搜索 | `AggregateSearchRemoteDataSource` | 综合搜索分页 |
| 搜索 | `CreatorProfileSearchRemoteDataSource` | 创作者搜索分页 |
| 搜索 | `CreatorProfileRemoteDataSource` | 按 ID 精确取创作者资料 |
| 搜索 | `LiveRoomSearchRemoteDataSource` | 直播间搜索分页 |
| 搜索 | `VideoSearchRemoteDataSource` | 视频搜索分页 |
| 搜索 | `SearchSuggestRemoteDataSource` | 搜索联想 |
| 视频 | `VideoDetailRemoteDataSource` | 视频详情；点赞/收藏/关注方法为历史只读接缝，平台写操作被产品边界禁止 |
| 视频 | `VideoCommentRemoteDataSource` | 顶层评论分页 |
| 视频 | `VideoCommentRepliesRemoteDataSource` | 二级回复分页 |
| 视频 | `DanmakuRemoteDataSource` | 视频弹幕一次性加载 |
| 视频 | `MediaStreamRemoteDataSource` | 媒体播放地址解析 |
| 直播 | `LiveRoomDetailRemoteDataSource` | 直播间详情与直播流地址 |
| 直播 | `LiveDanmakuRemoteDataSource` | 直播弹幕流 |
| 频道 | `UserVideosRemoteDataSource` | 频道投稿视频分页 |
| 频道 | `UserArticlesRemoteDataSource` | 频道专栏文章分页 |
| 频道 | `ChannelPlaylistsRemoteDataSource` | 频道合集列表 |
| 播放列表 | `PlaylistContentRemoteDataSource` | 远端播放列表内容分页 |
| Feed | `VideoFeedRemoteDataSource` | 视频推荐 Feed |
| Feed | `LiveRoomFeedRemoteDataSource` | 直播推荐 Feed |

能力缺失当前用“getter 返回 `null`”表达；`MediaSource` 位于 `packages/data/lib/src/media_source.dart`，通过 nullable getter 和两个 Feed 列表聚合全部能力：

```dart
abstract class const MediaSource() {
  String get id;
  String get name;

  AggregateSearchRemoteDataSource? get aggregateSearchDataSource => null;
  // ... 每个能力一个 nullable getter
  List<VideoFeedRemoteDataSource> get videoFeedDataSources => const [];
  List<LiveRoomFeedRemoteDataSource> get liveRoomFeedDataSources => const [];

  Future<void> close() async {}
}
```

### 3.3 来源能力矩阵

以当前 `packages/bilibili/lib/src/bili.dart` 与 `packages/youtube/lib/src/youtube.dart` 的实际 getter 为准：

| 能力 | Bilibili | YouTube | 说明 |
|---|---|---|---|
| 综合搜索 | 支持 | 不支持 | YouTube 没有 `aggregateSearchDataSource` |
| 创作者搜索 | 支持 | 支持 | |
| 创作者资料（按 ID） | 支持 | 不支持 | YouTube 只有搜索端点 |
| 直播间搜索 | 支持 | 不支持 | |
| 视频搜索 | 支持 | 支持 | |
| 搜索联想 | 支持 | 支持 | |
| 视频详情 | 支持 | 支持 | |
| 视频评论 | 支持 | 支持 | YouTube 用 continuation token，实例持有 `_continuationTokens` |
| 评论二级回复 | 支持 | 不支持 | YouTube 无回复 fixture，按 endpoint 规则不实现 |
| 视频弹幕 | 支持 | 不支持 | |
| 直播弹幕 | 支持 | 不支持 | |
| 媒体流 | 支持 | 支持 | |
| 直播间详情 | 支持 | 不支持 | |
| 频道投稿视频 | 支持 | 支持 | |
| 频道专栏文章 | 支持 | 不支持 | |
| 远端播放列表 | 支持 | 支持 | |
| 频道合集列表 | 支持 | 不支持 | |
| 视频 Feed | 支持（`popular`、`ranking`） | 支持（`live`、`gaming`、`podcasts`） | 多实例能力 |
| 直播 Feed | 支持（`live`） | 不支持 | 多实例能力 |

结论：能力组合差异真实存在，任何“所有来源实现同一接口”的设计都会迫使 YouTube 提供空实现或运行时失败。

### 3.4 注册、装配与生命周期

- `app/lib/data/model/media_source_definition.dart` 的 `MediaSourceDefinition` 只保存 `id`、`name` 和 `MediaSource Function()` 工厂，不持有运行中的来源实例。
- `app/lib/providers/media_sources_provider.dart` 的 `MediaSourceCatalog` 校验 ID 非空、规范化且唯一；`defaultMediaSourceCatalog` 静态登记 `bilibili` 与 `youtube`。
- `ServiceSourceProviders`（`app/lib/providers/service_source_providers.dart`）按路由作用域创建一个来源实例：
  - 校验 source ID 规范化、已注册、工厂返回的 ID 与定义一致；
  - 拒绝嵌套来源作用域；
  - 在 `dispose` 中调用一次 `close()`；
  - 依据 nullable capability getter 是否为非空，注册对应 Repository。
- Repository 不拥有也不关闭来源实例（`app/docs/source-injection.md` §4）。

### 3.5 内容身份与持久化

- `sourceId` 是来源级身份的 canonical key；`normalizeMediaSourceId` 在 App 边界做 trim + lower-case（`app/lib/providers/media_sources_provider.dart`）。
- 媒体表唯一键已包含来源维度：`media` 表为 `{sourceId, type, originalId}`（`app/lib/database/table/media.dart`）。
- 本地库表同样按来源隔离：订阅、历史、收藏、播放列表等唯一键包含 `sourceId`（`app/lib/database/table/local_library.dart`）。
- 频道 Feed entry 去重键为 `{sourceId, channelId, entryId}`（`app/lib/database/table/local_library.dart`）。
- `RemoteDataSource.sourceId` 由来源 mixin 提供：`BiliRemoteDataSource` 固定返回 `'bilibili'`，`YouTubeRemoteDataSource` 固定返回 `'youtube'`。

### 3.6 已确认的耦合与风险点

| # | 事实 | 证据 |
|---|---|---|
| 1 | `MediaSource` 通过 nullable getter 聚合全部能力，能力增长时中心类持续膨胀 | `packages/data/lib/src/media_source.dart` |
| 2 | Feature 直接读取聚合 `MediaSource`，包括能力探测 | `app/lib/feature/home/bloc/home_bloc.dart`、`app/lib/feature/home/home_config.dart`、`app/lib/feature/video/common_widgets/info/action_buttons_section.dart`、`app/lib/routing/router.dart` |
| 3 | 来源客户端通过静态可变字段配置 | `packages/bilibili/lib/src/bili.dart`（`static Client? client`）、`packages/youtube/lib/src/youtube.dart`（`static http.Client? client`）、`app/lib/providers/media_sources_provider.dart`（`configureMediaSourceClients`）、`app/lib/main.dart` |
| 4 | 能力实例稳定性未定义：Bilibili 每次 getter 返回新 adapter；YouTube Feed 显式缓存，评论续页令牌存在实例字段 | `packages/bilibili/lib/src/bili.dart`、`packages/youtube/lib/src/youtube.dart`、`packages/youtube/lib/src/data/source/youtube_video_comment_remote_data_source.dart` |
| 5 | 来源实例只校验自身 ID，未校验能力对象携带的 `sourceId` 与所属来源一致 | `app/lib/providers/service_source_providers.dart` |
| 6 | 契约测试尚未按能力组合组织；PR CI 只跑 App 测试，来源包完整矩阵仅在 push 到 `main` 时运行 | `.github/workflows/ci-test.yml`、`packages/AGENTS.md` |
| 7 | 新增来源需要同时修改 workspace、App 依赖、源目录、本地化注册、测试与文档 | `pubspec.yaml`、`app/lib/providers/media_sources_provider.dart`、`app/docs/source-injection.md` |
| 8 | 中立直播接口使用 `int roomId`，页面把路由字符串 `int.tryParse(...) ?? 0`，非数字房间 ID 会变成 `0` | `packages/data/lib/src/remote_data_source.dart`、`app/lib/feature/live/live_screen.dart` |
| 9 | YouTube 搜索能力把 continuation token 存在 `static final Map`，跨来源实例/测试共享可变状态 | `packages/youtube/lib/src/data/source/search/youtube_video_search_remote_data_source.dart`、`packages/youtube/lib/src/data/source/search/youtube_creator_profile_search_remote_data_source.dart` |

## 4. 方案比较

| 方案 | 扩展成本 | 类型安全 | 多实例能力 | 依赖方向 | 测试性 | Agent 可操作性 | 可诊断性 | 迁移风险 | 结论 |
|---|---|---|---|---|---|---|---|---|---|
| A. 继续扩展 `MediaSource` nullable getter | 每个新能力都改中心类、每个来源、注入映射和测试 | 字段类型安全，但能力集合隐式增长 | Feed 用独立列表表达 | Feature 直接读聚合对象，能力探测散落 | 现有测试可复用，新能力测试随来源增长 | 中心类持续膨胀，需理解全量 getter | 缺失能力是 `null`，易漏判 | 最低 | 拒绝作为长期目标 |
| B. 单一万能接口 | 所有来源被迫实现全部能力 | 类型安全但语义错误 | 需要列表方法 | Feature 依赖全能力接口 | 需为不支持能力写空实现测试 | 无法区分支持与不支持 | 空实现掩盖缺失 | 高 | 拒绝 |
| C. `Map<String, dynamic>` / 字符串能力名注册表 | 注册简单 | 无编译期约束 | 需额外约定 | 依赖隐式字符串约定 | 只能运行时验证 | 拼写错误风险高 | 拼写错误运行时才暴露 | 中 | 拒绝 |
| D. 类型化 capability registry（`Map<Type, Object>`） | 新增能力不改聚合类 | 查找返回 `T?`，依赖运行时 cast | 需额外多值键或独立列表 | 组合根依赖类型键，Feature 仍按类型查找 | 可测注册，但类型错误运行时暴露 | 能力集合不可枚举，需知道类型名 | 重复注册/错误类型/缺失都只能运行时发现 | 中 | 评估后不选（见 §4.1） |
| E. 业务域强类型 capability bundle | 新增能力改对应业务域 bundle 一处 | 编译期字段、可空即缺失 | Feed 用强类型列表表达 | Feature/Repository 依赖窄接口或域 bundle | 可按域构造 fake，编译期校验 | 能力集合可枚举，新增能力定位明确 | 能力集合可静态枚举 | 中低（机械迁移） | **选中** |

### 4.1 为什么评估类型化 capability registry 后选择 bundle

类型化 registry 的吸引力是“新增能力不需要改聚合类”。在当前 Dart 类型系统与仓库约束下，它不能兑现关键收益：

1. **查找仍是运行时 cast。** `T? capability<T>()` 无法在编译期证明某个来源提供了某能力；错误只能在运行时暴露。
2. **同类型多实例不自然。** Feed 需要有序、稳定 ID、可去重的多个实例；registry 要么退化成 `Map<Type, List<Object>>`，要么另设 Feed 列表，最终形成两套机制。
3. **能力集合不可静态枚举。** 组合根仍要维护“能力类型 → Repository”的显式列表；Agent 和静态工具也无法从一个强类型对象读出完整能力集合，诊断和文档生成更弱。
4. **重复注册与一致性校验只能在运行时做。** 相比 bundle 的编译期字段，错误发现更晚。

强类型 bundle 的代价是新增能力要改对应业务域的 bundle。这个增长是**按业务域有界的**，不是回到一个持续膨胀的中心万能接口；而且新增能力本来就需要在组合根新增一次“能力 → Repository”映射，bundle 只是把同一件事放进类型系统。

**重新评估条件**：如果 Dart 未来提供类型安全的能力键/联合类型，或出现“第三方来源在不修改 `packages/data` 的前提下扩展能力”的真实需求，再评估 registry 或开放扩展机制。

## 5. 核心决策

### 5.1 能力优先，按业务域聚合成强类型 bundle

- 保留 `packages/data` 中按业务语义拆分的纯 Dart capability interfaces。
- `MediaSource` 不再为每个能力提供 nullable getter，而是暴露一个强类型 `SourceCapabilities`，按业务域分组：

```dart
@immutable
class const SourceCapabilities({
  final SearchCapabilities search = const SearchCapabilities(),
  final VideoCapabilities video = const VideoCapabilities(),
  final LiveCapabilities live = const LiveCapabilities(),
  final ChannelCapabilities channel = const ChannelCapabilities(),
  final PlaylistCapabilities playlist = const PlaylistCapabilities(),
  final FeedCapabilities feeds = FeedCapabilities.empty,
});

@immutable
class const SearchCapabilities({
  final AggregateSearchRemoteDataSource? aggregate,
  final CreatorProfileSearchRemoteDataSource? creatorProfiles,
  final CreatorProfileRemoteDataSource? creatorProfile,
  final LiveRoomSearchRemoteDataSource? liveRooms,
  final VideoSearchRemoteDataSource? videos,
  final SearchSuggestRemoteDataSource? suggest,
});

@immutable
class const VideoCapabilities({
  final VideoDetailRemoteDataSource? detail,
  final VideoCommentRemoteDataSource? comments,
  final VideoCommentRepliesRemoteDataSource? replies,
  final DanmakuRemoteDataSource? danmaku,
  final MediaStreamRemoteDataSource? stream,
});

@immutable
class const LiveCapabilities({
  final LiveRoomDetailRemoteDataSource? detail,
  final LiveDanmakuRemoteDataSource? danmaku,
});

@immutable
class const ChannelCapabilities({
  final UserVideosRemoteDataSource? videos,
  final UserArticlesRemoteDataSource? articles,
  final ChannelPlaylistsRemoteDataSource? playlists,
});

@immutable
class const PlaylistCapabilities({
  final PlaylistContentRemoteDataSource? content,
});

@immutable
class const FeedCapabilities._({
  final List<VideoFeedRemoteDataSource> videos = const [],
  final List<LiveRoomFeedRemoteDataSource> liveRooms = const [],
}) {
  factory FeedCapabilities({
    List<VideoFeedRemoteDataSource> videos = const [],
    List<LiveRoomFeedRemoteDataSource> liveRooms = const [],
  }) => FeedCapabilities._(
    videos: List.unmodifiable(videos),
    liveRooms: List.unmodifiable(liveRooms),
  );

  static const empty = FeedCapabilities._();
}
```

- 能力缺失继续表现为“该字段为 `null`”或“列表为空”，不生成空实现、不伪造默认值。
- `FeedCapabilities` 只有一个公开构造入口，它总是复制并冻结输入；私有构造 `FeedCapabilities._` 和 `FeedCapabilities.empty` 只用于内部与 const 默认值，调用方无法绕过复制。
- 契约测试覆盖输入列表和暴露引用的可变性：修改调用方传入的列表或对暴露列表调用 `clear()`，都不得改变已发布的能力集合。
- 不按 endpoint 继续切碎接口；一个接口对应一个业务能力。
- bundle 与 capability interfaces 都位于 `packages/data`，保持纯 Dart，不依赖 Flutter、`BuildContext`、`Localizations` 或 App。

### 5.2 来源身份与生命周期对象

- `MediaSource` 保留为**来源身份 + 生命周期**对象：`id`、`capabilities`、`close()`。
- 运行中的 `MediaSource` 不再承担用户可见显示名；显示名由来源本地化按 `sourceId` 解析，目录保留中立的 `fallbackName` 作为未注册来源的安全回退（ADR-0001）。
- 来源定义目录只保存不可变元数据和工厂，不持有 live source 或有状态 capability：

```dart
@immutable
class const MediaSourceDefinition({
  required final String id,
  required final String fallbackName,
  required final MediaSource Function(SourceClients clients) create,
});
```

- 运行时来源实例由路由作用域创建、拥有并关闭一次；Repository 不拥有、不关闭来源实例。
- 同一作用域内，状态型能力（Feed continuation、直播弹幕流、评论续页令牌等）必须返回稳定实例；无状态 adapter 可以由来源实例按需创建，但必须共享该实例的客户端，且不得持有跨请求可变状态。
- 一个 scope 内同一能力是否共享实例由契约规定，不能依赖 getter 偶然返回同一对象或新对象。

### 5.3 静态注册与依赖装配

- 继续由 App Composition Root 显式静态注册内置来源；不引入 Service Locator、反射或运行时发现。
- `MediaSourceCatalog` 校验 ID 非空、规范化、唯一；未知来源在建树前以 `ArgumentError` 暴露。
- 工厂依赖通过参数显式注入，不再使用静态可变客户端：

```dart
final defaultMediaSourceCatalog = MediaSourceCatalog([
  MediaSourceDefinition(
    id: 'bilibili',
    fallbackName: 'Bilibili',
    create: (clients) => Bili(client: clients.bilibili),
  ),
  MediaSourceDefinition(
    id: 'youtube',
    fallbackName: 'YouTube',
    create: (clients) => YouTube(httpClient: clients.youtube),
  ),
]);
```

```dart
final class Bili({required final http.Client client}) implements MediaSource {
  late final _network = BiliNetworkSearch(client: client);
  // ...
}
```

- `SourceClients` / `SourceDependencies` 由 App 组合根创建并向下提供；允许共享底层连接池，但认证、Cookie、header、限流和缓存命名空间必须按来源实例隔离。
- 清除或封装静态可变 client 入口；现有 `configureMediaSourceClients` 迁移为构造注入。调试日志客户端、直播探测客户端等差异通过显式依赖保留。
- App 组合根集中维护一次“能力字段 → Repository”的映射；新增来源只提供能力，不新增按 `sourceId` / 平台名的分支。只有新增一种业务能力时，才扩展中立契约和 Repository 装配。
- 来源工厂返回的 `MediaSource.id` 必须与定义 ID 一致；能力对象携带的 `sourceId` 必须与所属来源一致，由作用域构建过程校验。
- 跨来源只读元数据（例如首页配置编辑器需要读取所有来源的默认 Feed）不得由 UI 直接调用来源工厂。由组合根提供只读的 Feed 描述服务；若该服务必须创建临时来源实例，它负责读取 `capabilities.feeds` 并关闭实例，不得留下无人负责的 live source。

### 5.4 内容身份与模型边界

- `sourceId` 是来源级身份的唯一 canonical key；所有外部边界统一 trim + lower-case。
- 内容身份是 `(sourceId, type, originalId)` 命名空间组合；不得把平台内容 ID 当作全局唯一 ID。
- 平台内容 ID 在来源包内是不透明字符串：App 不解析其格式、不跨来源比较、不假设不同来源的 ID 长度或字符集。路由参数、缓存键和持久化记录必须同时携带 `sourceId` 与 `originalId`。
- 已存在的持久化唯一键（`media`、订阅、历史、收藏、播放列表、Feed entry）继续保持来源维度；#1067 必须逐条审查写入、查询、缓存键、路由参数和序列化路径，不得无证据重做数据模型。若确需 schema 变化，必须单独说明迁移并覆盖旧用户数据。
- 共享领域模型保持中立；来源特有字段放在来源包 DTO/适配层，或放在以稳定 `sourceId` 为命名空间的来源扩展中，不污染公共模型。来源特有数据需要跨页面或持久化保留时，使用有类型的来源扩展或命名空间字段，不使用无约束的 `Map<String, dynamic>` 作为常规通道。
- 模型演进以增量字段和显式迁移为主：共享模型不保存平台原始 JSON；破坏性字段变更必须提供迁移或版本处理；不得为兼容旧结构保留两套长期并行模型。
- 无效或被移除的 source ID 不得静默回退到另一来源；绑定在媒体记录上的 source 应显示“数据源不可用”状态。
- 中立能力接口的 ID 参数必须能承载平台的真实 ID，不得在 App 层强制转换或回退到默认值。直播房间 ID 等当前为 `int` 的参数应在 #1067 迁移为来源作用域内的字符串或类型化 ID，由来源适配器解析；路由、页面和 Repository 原样传递，禁止 `int.tryParse(...) ?? 0` 这类静默替换。

#### 元数据、静态选项、用户内容与配置键的边界

| 内容 | 所有者 | 规则 |
|---|---|---|
| 来源元数据（`sourceId`、`fallbackName`、包名、平台文档链接） | App 源目录 | 不可变、稳定、非本地化；显示名由来源本地化解析（ADR-0001） |
| 来源专属静态选项（FilterGroup/FilterOption、SortOption、静态 Feed） | 来源包 | 稳定机器 ID + 来源本地化资源；不写入 App ARB，不作为配置键 |
| 用户生成内容（API 返回的标题、描述、评论、动态 Feed 标题） | 来源数据本身 | 保持原样，不做静态翻译或覆盖；来源包只做必要清洗，展示与持久化按内容身份 |
| App 配置键（首页配置、设置项、持久化键） | App | 稳定字符串键，不使用本地化文案；来源专属配置以 `sourceId` 命名空间 |
| 能力声明 | `packages/data` + 来源实现 | capability interface / `SourceCapabilities` 是唯一事实源，不另维护能力清单 |

- 来源包不得依赖 App 的偏好存储，也不得自行定义全局配置键；需要用户配置时由 App 提供契约。
- 用户生成内容不得因为与某个静态选项同名就被当作静态文案翻译；静态文案与动态内容必须可区分。

### 5.5 隔离、横切能力与资源释放

- 每个来源实例拥有自己的 API client、认证上下文、Cookie、请求头、限流状态和缓存命名空间；来源之间不得共享可变认证状态。
- 允许复用底层连接池；禁止复用可变认证对象。
- 并发、限流、退避和地区限制由来源适配层决定；App 不假设所有来源共享同一并发模型。地区限制或权限限制必须表现为明确失败或明确空态，不得静默伪装成“没有数据”。
- 超时、取消、重试和错误映射由来源适配层负责，向 App 暴露中立 `Result<T, Exception>`；平台异常不得泄漏到 App。
- 中立错误契约使用 `RateLimitedFailure`、`CommentsClosedFailure`，并补充可重试分类接口；可重试与永久失败必须可区分。
- 直播弹幕等流式能力的取消必须释放底层连接；来源 `close()` 必须释放长生命周期资源，并保证只关闭一次。
- 能力实例生命周期按下表执行（#1067 落地并测试）：

| 能力 | 是否持有跨请求状态 | 所有权与稳定性 |
|---|---|---|
| 搜索（综合/视频/直播/创作者/联想） | 可能（continuation/cursor；YouTube 搜索当前用 `static Map`，必须迁移为实例状态） | 来源作用域必须返回稳定实例 |
| 视频详情、媒体流 | 否 | 来源作用域 |
| 视频评论 / 二级回复 | 可能（continuation） | 来源作用域稳定实例 |
| 频道分页（投稿/专栏/合集） | 可能（continuation） | 来源作用域稳定实例 |
| 播放列表内容 | 可能（continuation） | 来源作用域稳定实例 |
| 视频弹幕 | 否 | 来源作用域 |
| 直播弹幕 | 是（流 / WebSocket） | 来源作用域稳定实例；取消时断开 |
| Feed | 是（continuation） | 来源作用域稳定列表；顺序、ID、去重稳定 |

- 任何使用 continuation、cursor 或令牌的分页能力，不论当前实现是否已持有状态，都必须在 source scope 内返回稳定实例；禁止 `static`/全局令牌表。
- 令牌必须按完整查询上下文（关键词、筛选、排序、目标页）或独立分页会话归属，不能只按关键词和页码。同一 scope 内不同筛选/排序交错翻页时，每个查询必须取回自己的令牌；契约测试覆盖连续翻页、scope 隔离和同 scope 交错查询。

### 5.6 错误语义

- 单次请求能力返回 `Result<T, Exception>`，不抛平台异常；流式能力见下。
- 平台限流/风控适配为 `RateLimitedFailure`（可重试）；评论区关闭适配为 `CommentsClosedFailure`（永久失败）；鉴权失效或权限不足映射为明确的中立失败类型（永久，直到凭据或权限变化）。
- 在 `packages/data` 提供中立可重试分类（例如 `RetryableFailure` / `PermanentFailure` 标记接口），来源异常实现这些接口；App 只读取分类，不解析平台异常，也不根据来源包类型分支。
- 流式能力（直播弹幕）的失败通过 Stream error 事件传递，正常结束与取消必须可区分，不得把建流失败吞掉或伪装成空流。
- 引入流错误事件的同一次迁移必须同步改造消费端（如 `LiveDanmakuOverlay` 和转发流的 Repository）：监听 `onError`、保持视频播放、取消并释放订阅，不能把错误留给未处理的异步错误通道。
- **产品边界优先**：bili 是只读客户端（`docs/product-boundary.md`）。`VideoDetailRemoteDataSource` 的点赞/收藏/关注方法保留为历史接缝，所有来源必须返回失败；新增来源不得声明或实现任何平台写操作。App 的收藏、订阅、历史只写本地库。
- 错误信息不得包含 Cookie、Token、签名或用户敏感数据。

### 5.7 本地化边界

- 来源名称、筛选/排序标签、Feed 标题继续由来源包拥有，经 App 组合根的 `SourceLocalizationRegistry` 按 `sourceId` 解析（ADR-0001）。
- `MediaSourceDefinition` 保留中立 `fallbackName`，作为未注册来源或已注册来源缺少名称译文时的安全回退；显示名称仍由 `SourceNameResolver` 解析。
- 不把 Flutter Localization 引入 `packages/data` 或 `packages/model`。
- 新增来源只新增自己的 ARB、LocalizationsDelegate 和一条组合根注册，不修改既有 Adapter 分支。

### 5.8 契约测试与架构验证

- 在 `packages/data` 或独立测试支持包中提供按能力组合的契约测试基类/函数；来源只注册自己声明支持的能力。
- 契约测试至少覆盖：
  - 来源 ID 与内容身份隔离；
  - 能力声明与实际实现一致；
  - 注册唯一性、未知来源、能力缺失；
  - 分页、游标、空结果和结束条件；
  - 错误映射、鉴权失效、可重试分类；
  - 请求取消、超时和资源释放；
  - 模型映射、必需字段和来源特有数据保留；
  - 认证、缓存和状态隔离；
  - Feed 列表的防御性复制与不可变性；
  - 连续翻页、两个独立 scope 之间的令牌隔离，且不存在 `static` 令牌表；
  - 同一 scope 内不同筛选/排序交错翻页时各自沿用正确令牌；
  - 流式能力的建流失败、订阅后错误、正常结束与取消，以及消费端对错误事件的处理；
  - 跨来源 Feed 元数据服务在读取后关闭临时来源实例。
- 测试与 CI 一律不访问真实网络、不依赖个人账号或 Cookie；只使用 fake、固定 fixture 和本地响应样本。真实响应只能通过 `tool/capture/` 下的手动脚本获取并固化为 fixture，该脚本不属于测试套件，也不进入 CI；不可自动化验证的事项必须在来源规格和交付报告中明确标注。
- 架构测试至少覆盖：
  - 来源包不依赖 App Feature 或其他来源包；
  - 共享契约不反向依赖来源包；
  - App Repository 不按 `sourceId` / 平台名分支决定能力；
  - 能力对象 `sourceId` 与所属来源一致；
  - 现有 `feature_dependency_test.dart`、`ui_layer_imports_test.dart`、`media_sources_provider_test.dart` 继续通过。
- **CI 门禁决策（实施跟踪：#1328）**：PR 必须执行变更影响范围内的来源 Package 测试，而不能只运行 App 测试。Package 发现、变更包选择和执行以 Flutter 官方 `flutter_plugin_tools` 为基线；App 位于官方工具扫描目录之外，按变更范围单独运行 App 测试。`data`/`model` 等共享包的生产代码变更、Package 文档契约、全局配置、未知仓库级/Package 根路径以及新增/删除 Package manifest 使用全量 Package 矩阵兜底；共享包的测试/fixture-only 变更仍按受影响 Package 选择。App 路径由 App 测试覆盖，不要求额外运行 Package 全量矩阵。push 到 `main` 始终运行完整 Package 矩阵及运行时构建。该门禁的实际落地与验收由 #1328 负责。

### 5.9 AI-first 可开发性与 manifest 决策

- **不引入独立 YAML/JSON manifest。** Dart 的能力接口、`SourceCapabilities` bundle、`MediaSourceDefinition` 注册和 `SourceLocalizationRegistration` 已经是类型系统中的事实源；再维护一份机器清单会产生双份信息。
- Source Specification 先采用 Markdown 模板，记录平台调研、证据、能力支持状态、认证/限流/分页限制和未验证假设。
- 只有 validator 确实无法从 Dart 静态结构可靠读取某项信息时，才增加机器可读字段，并在同一次改动中加入自动一致性校验。
- DSDK（#1068）提供单一入口文档/Skill、确定性 scaffold 和 validator；validator 复用仓库已有工具（workspace 检查、`dart format`、`dart analyze`、来源测试、`tool/test_matrix.py`）。
- 目录、依赖边界、注册入口和验证命令必须稳定、确定；失败信息定位到来源、能力和契约项。

## 6. 目标架构

### 6.1 架构图

```text
┌─────────────────────────────────────────────────────────────┐
│ App Composition Root (app/lib/providers/)                   │
│  - MediaSourceCatalog (definitions + factories)             │
│  - SourceClients / SourceDependencies                       │
│  - capability → Repository mapping (one place)              │
│  - SourceLocalizationRegistry (ADR-0001)                    │
└───────────────┬─────────────────────────────────────────────┘
                │ creates one instance per route scope
                ▼
┌─────────────────────────────────────────────────────────────┐
│ MediaSource (identity + lifecycle)                          │
│  id: String                                                 │
│  capabilities: SourceCapabilities                           │
│  close(): Future<void>                                      │
└───────────────┬─────────────────────────────────────────────┘
                │ SourceCapabilities bundles
                ▼
┌─────────────────────────────────────────────────────────────┐
│ packages/data capability interfaces (pure Dart)             │
│  Search / Video / Live / Channel / Playlist / Feed          │
└───────────────▲─────────────────────────────────────────────┘
                │ implements
┌───────────────┴─────────────────────────────────────────────┐
│ Source package (packages/bilibili, packages/youtube, ...)   │
│  - platform API adaptation                                  │
│  - instance-level client / auth / rate limit                │
│  - source-owned localization (ADR-0001)                     │
└─────────────────────────────────────────────────────────────┘
```

### 6.2 来源实现示例

```dart
final class Bili({required final http.Client client}) implements MediaSource {
  late final _network = BiliNetworkSearch(client: client);

  @override
  String get id => 'bilibili';

  @override
  late final SourceCapabilities capabilities = SourceCapabilities(
    search: SearchCapabilities(
      aggregate: BiliAggregateSearchRemoteDataSource(network: _network),
      // ...
    ),
    video: VideoCapabilities(
      detail: BiliVideoDetailRemoteDataSource(network: _network),
      // ...
    ),
    feeds: FeedCapabilities(
      videos: [
        BiliPopularVideoFeedRemoteDataSource(network: _network),
        BiliRankingVideoFeedRemoteDataSource(network: _network),
      ],
    ),
  );

  @override
  Future<void> close() => _network.close();
}
```

### 6.3 能力缺失示例

```dart
// YouTube 不声明直播与弹幕能力：字段保持 null / 列表为空。
@override
late final SourceCapabilities capabilities = SourceCapabilities(
  search: SearchCapabilities(
    aggregate: null,
    creatorProfile: null,
    liveRooms: null,
    // ...
  ),
  live: const LiveCapabilities(),
  feeds: FeedCapabilities(videos: _videoFeedDataSources),
);
```

调用方通过 `capabilities.live.detail == null` 判断不可用；不构造“什么都不做但返回成功”的实现。

### 6.4 组合根映射示例

```dart
List<SingleChildWidget> buildProviders(MediaSource source) {
  final capabilities = source.capabilities;
  return [
    RepositoryProvider<MediaSource>.value(value: source),
    if (capabilities.search.videos case final dataSource?)
      RepositoryProvider<VideoSearchRepository>(
        create: (_) => AppVideoSearchRepository(dataSource),
      ),
    if (capabilities.video.detail case final dataSource?)
      RepositoryProvider<VideoDetailRepository>(
        create: (_) => AppVideoDetailRepository(
          dataSource,
          capabilities.video.stream,
        ),
      ),
    // 每种业务能力只在这里映射一次；新增来源不修改本列表。
  ];
}
```

### 6.5 Feature 的依赖方式

- Feature 可以读取来源身份（`sourceId`）用于路由、持久化和展示。
- Feature 不得为了探测能力而读取聚合 `MediaSource`；能力是否存在由注入的 Repository 或明确的 capability provider 表达。
- 需要 Feed 列表的 Feature 接收 `FeedCapabilities`（或其中需要的 `List<VideoFeedRemoteDataSource>`）而不是整个 `MediaSource`。
- Feature 不 import 具体来源包，不按平台名称/类型分支。

## 7. 新增来源端到端流程

一个新增来源由以下独立部分组成：来源包（平台 API 适配、能力实现、来源本地化资源）、App 组合根注册（定义/工厂、本地化 Adapter 与 Delegate）、来源测试与 fixture、来源规格和交付报告。共享契约与 Repository 装配不因新增来源而修改；只有新增一种业务能力时才扩展它们。

**默认修改白名单**：新来源 package、`app/lib/providers/` 中明确允许的注册文件、相关测试/fixture/文档和必要的 workspace 配置。若需要修改 `packages/data` 中立契约、数据库 schema、共享 Repository 或 Feature，必须先说明原因并扩展任务范围，不得静默跨边界改动。

1. **调研平台 API**：优先官方文档与可验证请求；记录 endpoint、认证、限流、地区限制和错误语义，不凭空推测。
2. **产出 Source Specification**：来源稳定 ID、显示名、包名、平台文档链接、能力矩阵（支持/部分/不支持/未知）、分页方式、平台 ID 规则、来源特有数据和 Mock 策略。
3. **确认能力边界**：未知信息明确标记为未知，不虚构支持能力。
4. **生成模块**（DSDK，#1068）：创建 workspace package、标准目录、导出入口、测试入口和文档模板；不生成猜测的平台实现。
5. **实现能力**：只实现规格声明的只读能力，不得实现平台写操作；DTO/API、认证、映射、错误、分页和来源特有数据在来源包内完成。ID 参数按平台真实规则处理，不在 App 层强制转换。
6. **注册来源**：
   - 在 App 依赖中引入来源包；
   - 在 `defaultMediaSourceCatalog` 登记定义与工厂；
   - 在 `defaultSourceLocalizationRegistrations` 登记 Adapter 与其 `LocalizationsDelegate`；
   - 不修改已有 Repository 装配分支。
7. **补充测试**：成功、空数据、边界、失败、鉴权失效、分页终止、取消、模型映射和来源特有数据保留。
8. **运行 Validator**：workspace/注册/能力一致性/import 方向、`dart format`、`dart analyze`、来源测试、`tool/test_matrix.py --check`。
9. **生成交付报告**：支持能力、未知/不支持能力、改动文件、API 证据、测试命令与退出码、未验证假设、凭据需求（不写入凭据）。

## 8. 迁移与实施拆分

**结论：应立即按本 ADR 重构，不保留旧 API 作为长期并行体系。** 当前来源数量少，继续在 `MediaSource` nullable getter 上叠加来源的边际成本会持续上升。迁移可以分 PR 控制风险，但目标结构不以兼容旧接口为前提。

实施依赖关系：

```text
#1065（本 ADR）
   └──► #1067（能力 bundle、来源生命周期、隔离、契约测试、迁移现有来源）
           └──► #1068（AI-first DSDK：Skill、scaffold、validator、参考实现、端到端演练）
```

契约测试属于 #1067 的交付物，并作为 #1068 validator 的输入；DSDK 不先于稳定契约固化模板。现有工单已经覆盖这三类工作，无需为本 ADR 另建重复工单。

本 ADR 不直接实现代码；按以下阶段由 #1067 交付，DSDK #1068 在稳定后接入。

| 阶段 | 内容 | 退出条件 |
|---|---|---|
| 1 | 引入 `SourceCapabilities` bundle 与来源身份/生命周期模型；写能力契约测试骨架 | 类型与契约测试先落地，不改变 App 行为 |
| 2 | 迁移 Bilibili / YouTube 到 bundle 与实例级 client 注入；把搜索/分页的 `static` 令牌表迁移为实例状态，并按完整查询上下文隔离令牌 | 两个来源通过现有测试与新增契约测试；静态可变 client 入口被移除或封装；无跨实例令牌状态；交错筛选翻页正确 |
| 3 | 迁移 App Catalog、`ServiceSourceProviders`、Repository 装配和 Feature 读取方式；同步改造直播弹幕消费端的流错误处理 | 新增来源不需要修改共享 Feature；能力探测不再读聚合对象；消费端处理流错误并释放订阅 |
| 4 | 审查 `sourceId` 与平台 ID 在数据库、缓存、路由、序列化、中立接口参数中的全部路径；补架构测试与文档 | 身份隔离有测试；直播房间 ID 等参数不再被 App 强制转换；PR CI 覆盖来源契约测试 |

- 不长期保留新旧两套 API；阶段拆分只为降低 PR 风险。
- 删除被新结构取代的旧接口、重复注册入口和失效抽象。
- #1068 的 scaffold 目标目录、模板边界和验证命令以本 ADR §6、§7 为准。

## 9. 风险、代价与重新评估条件

### 9.1 风险与代价

- **Feature 触点较多**：`MediaSource` 当前被首页、视频、播放列表、路由等读取；迁移必须分 PR，保持行为不变。证据见 §3.6。
- **客户端注入改造**：静态 client 承载了调试日志与直播探测差异，迁移时必须保留 `HttpLogClient`、`probeClientFactory` 等行为。
- **能力实例稳定性**：把 YouTube 评论/搜索续页和 Feed 缓存改为契约要求，可能暴露既有调用点对“每次新实例”的隐式依赖；搜索的 `static` 令牌表迁移为实例状态时需要测试锁定 scope 隔离。
- **ID 参数迁移**：直播房间 ID 从 `int` 改为来源作用域字符串会触及路由、页面、Bloc 和 Repository；必须保持现有数字 ID 行为，并覆盖非数字 ID。
- **CI 范围**：来源包契约测试进入 PR 会增加耗时；应按改动包选择，而不是每次跑全仓库矩阵。
- **数据库兼容**：当前唯一键已含 `sourceId`；若迁移中发现遗漏路径，必须提供明确迁移，不得静默破坏用户数据。
- **bundle 增长**：如果单个业务域的能力持续增长，bundle 可能变成新的“域内万能类”；达到重新评估条件时再拆分。

### 9.2 重新评估触发条件

- Dart 提供类型安全的能力键、联合类型或其他可静态枚举的能力表达方式。
- 出现“第三方来源在不修改 `packages/data` 的前提下扩展能力”的真实需求。
- 单个业务域 bundle 超过约 8 个字段或出现明显无关职责。
- 出现 Feed 之外的同类多实例能力，且现有列表表达不再清晰。
- 平台要求运行时插件加载或远程代码执行（当前明确不在范围内）。

## 10. 决策摘要

| 编号 | 决策 |
|---|---|
| D1 | 保留 capability-first；用业务域强类型 bundle 替代 `MediaSource` nullable getter 集合 |
| D2 | `MediaSource` 只承担身份与生命周期；状态型能力由来源作用域持有稳定实例 |
| D3 | 静态注册 + 构造注入；清除静态可变 client 默认模式；能力到 Repository 的映射集中一处 |
| D4 | `sourceId` 是 canonical 来源身份；内容身份按 `(sourceId, type, originalId)` 命名空间隔离 |
| D5 | 来源级认证、Cookie、header、限流、缓存隔离；允许共享连接池，禁止共享可变认证状态 |
| D6 | 能力失败用中立 `Result` / Stream error 与可重试分类表达，不伪造成功 |
| D7 | 本地化继续遵循 ADR-0001，不重复建立注册体系 |
| D8 | 按能力组合运行契约测试；PR CI 必须覆盖受影响的来源包测试；测试全程离线 |
| D9 | 不引入独立 manifest；Dart 类型与注册是事实源；DSDK 以 Markdown 规格 + 确定性 CLI 落地 |
| D10 | 产品边界只读：不得声明或实现平台写操作；互动方法保持失败，本地收藏/订阅/历史不受影响 |
| D11 | 平台 ID 原样传递；中立接口不得在 App 层强制转换或回退默认值 |

## 附录 A：证据索引

| 主题 | 文件 |
|---|---|
| 能力接口 | `packages/data/lib/src/remote_data_source.dart` |
| 来源聚合 | `packages/data/lib/src/media_source.dart` |
| Bilibili 来源 | `packages/bilibili/lib/src/bili.dart` |
| YouTube 来源 | `packages/youtube/lib/src/youtube.dart` |
| 来源定义与目录 | `app/lib/data/model/media_source_definition.dart`、`app/lib/providers/media_sources_provider.dart` |
| 作用域与注入 | `app/lib/providers/service_source_providers.dart`、`app/docs/source-injection.md` |
| 内容身份 | `app/lib/database/table/media.dart`、`app/lib/database/table/local_library.dart` |
| 中立错误 | `packages/data/lib/src/rate_limited_failure.dart`、`packages/data/lib/src/comments_closed_failure.dart` |
| 产品边界 | `docs/product-boundary.md` |
| 平台 ID 传递 | `app/lib/feature/live/live_screen.dart`、`packages/data/lib/src/remote_data_source.dart` |
| 本地化 | `docs/adr/0001-source-module-localization.md`、`app/lib/providers/media_sources_provider.dart` |
| 架构测试 | `app/test/architecture/feature_dependency_test.dart`、`app/test/ui/ui_layer_imports_test.dart`、`app/test/providers/media_sources_provider_test.dart` |
| CI 测试范围 | `.github/workflows/ci-test.yml`、`packages/AGENTS.md` |
