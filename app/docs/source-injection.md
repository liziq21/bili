# App 源注入规范

本文是 `app/` 数据源目录、路由作用域和源能力 Repository 注入的正式规范。
它约束 `app/lib/data/`、`app/lib/providers/` 和 `app/lib/routing/` 的边界；具体
服务包仍遵守 `packages/AGENTS.md` 及各自的包规范。

能力组合、来源身份与生命周期、实例级依赖注入的目标模型以
[ADR-0002](../../docs/adr/0002-source-architecture.md)（Proposed）为准；该 ADR 获批并
由 #1067 落地前，本文描述的当前注入边界仍是实现依据。迁移由 #1067 实施。

## 1. 术语

- **源目录（catalog）**：当前可用源的不可变定义列表。定义包含规范化 ID、显示名和
  `MediaSource` 工厂，不包含运行中的网络客户端。
- **源实例（source instance）**：某个路由作用域内实际创建的 `MediaSource`。它拥有
  该作用域使用的网络客户端和远程数据源对象。
- **能力（capability）**：`packages/data` 中的可选接口，例如
  `VideoSearchRemoteDataSource`、`VideoDetailRemoteDataSource` 和
  `VideoCommentRemoteDataSource`、`DanmakuRemoteDataSource`。
- **有效能力（effective capability）**：来源技术能力、App 产品功能目录与用户配置
  的不可变投影；业务与 UI 只读它，不读原始 `capabilities`。
- **源作用域（source scope）**：由 `ServiceSourceProviders` 创建的子树。它拥有一个
  源实例，并向子树注入由该实例有效能力派生的 Repository。

## 2. 依赖边界

- `app/lib/data/repository/` 可以依赖 `packages/data` 的中立能力接口、`packages/model`、app 的 `database/` / `datastore/` 本地持久化层，以及 app 内部通用接口。
- `app/lib/data/` **不得**导入 `package:bilibili`、`package:youtube` 或其他具体服务包，也不得使用带平台名称的远程数据源类型。
- 具体服务包只允许由 app 的组合根导入。组合根是 `app/lib/providers/`：
  `media_sources_provider.dart` 登记源定义和工厂，并持有按 `sourceId` 注册的
  `SourceLocalizationRegistry`（Adapter 与其 `LocalizationsDelegate` 一起登记）；
  `search_label_provider.dart` 为共享搜索控件提供按源分发的本地化标签
  （`SearchLabelResolver`）；`feed_title_provider.dart` 为首页 Feed 标题提供按源
  分发的本地化解析（`FeedTitleResolver`）；`source_name_provider.dart` 按源解析
  来源名称（`SourceNameResolver`）。解析器只查注册表，不按来源类型分支，控件无需
  导入来源包。该边界由 `app/test/providers/media_sources_provider_test.dart` 的
  import 扫描断言执行。
- 模块依赖方向、来源文案所有权、稳定标识与本地化注册/fallback 原则以
  [`docs/architecture-principles.md`](../../docs/architecture-principles.md) 为准。
  来源本地化由组合根按 `sourceId` 注册/适配，共享 UI 只消费解析后的文案；新增来源
  需在 `defaultMediaSourceCatalog` 登记源定义，并在
  `defaultSourceLocalizationRegistrations` 同时登记 Adapter 与其
  `LocalizationsDelegate`，不修改既有解析器分支。
- app Repository 必须面向能力接口编程。平台差异先在
  `packages/<service>/` 适配到 `packages/data` 的中立接口，再进入 app。
- 若 app 需要的请求参数无法由中立接口表达，应先扩展 `packages/data` 的接口；不得
  在 app 中对具体平台类型做 downcast。
- app 功能是否实现不以所有服务源都支持该能力为前提。某个源缺少可选能力只影响该源
  的运行时可用状态，不改变 app 的功能范围；app 必须通过中立接口处理可用与不可用状态，
  不得按服务源名称分支。

## 3. 源目录与客户端注入

- 根 Provider 注入的是 `MediaSourceCatalog`，不是活跃的 `List<MediaSource>` 实例。
- 应用根用 `createSourceClients()` 创建一次 `SourceClients`（每个来源一个
  `http.Client`），再由 `createDefaultMediaSourceCatalog(clients)` 把对应客户端
  绑定到各来源工厂。来源实例只通过构造参数接收客户端，不读取任何可变全局字段。
- 源目录只保存工厂；调用工厂之前不得发起请求，来源也不得自行创建客户端。
- 客户端由应用根拥有：来源 `close()` 只关闭自己创建的网络层，不关闭注入的客户端；
  同一来源的多个路由作用域共享该来源的客户端。
- 调试日志客户端、直播流探测客户端等差异通过显式依赖保留：前者由
  `createSourceClients()` 按构建模式包装，后者是来源的构造参数
  （`probeClientFactory`），不退回共享客户端。
- 源 ID 必须唯一、非空，并在边界处规范化为去空格的小写字符串。
- 源目录为空是合法状态。解析没有可用源时返回 `null`，不得用空字符串表示无源。
- 持久化 source ID 是可回退输入：无效或未设置时使用目录首项；目录为空时返回
  `null`。
- 绑定在媒体记录、历史记录或显式路由参数上的 source ID 表示媒体所属源。该值无效
  时不得静默回退到另一源，应显示“数据源不可用”状态。

## 4. 路由作用域和生命周期

- `ServiceSourceProviders` 根据规范化 source ID 从目录找到定义，并创建一个新的源实例。
- 该实例及其派生 Repository 只属于当前作用域；作用域销毁时必须调用源的 `close()`
  且只能调用一次。
- 作用域不创建、不关闭 HTTP 客户端；客户端由应用根注入来源工厂。
- 同一作用域中的所有 Repository 必须由同一个源实例的有效能力快照创建。
- 源作用域不得嵌套：`ServiceSourceProviders` 在子树中检测到外层源实例时必须抛出 `StateError`，不得继承外层作用域的数据源能力或回退到外层 Repository。
- Repository 不拥有也不关闭源实例。
- 需要切换源时，作用域的 key 必须包含规范化 source ID，以便旧作用域先销毁、新
  作用域再创建。
- 未注册 source ID 必须在建树前以 `ArgumentError` 暴露；不能延迟为子树中的
  `ProviderNotFoundException`。

## 5. 有效能力快照与能力驱动注入

### 5.1 有效能力快照

组合根把三样东西组合成唯一的运行时视图：

```text
SourceCapabilities（来源技术声明）
        +
ProductFeature 目录（App 产品功能与依赖）
        +
DataSourceConfig（用户来源 / 功能 / Feed 开关）
        |
        v
EffectiveSourceCapabilities（不可变、按 source scope）
```

`EffectiveSourceCapabilities`
（`app/lib/domain/effective_source_capabilities.dart`）包含：

- `sourceId` 与 `sourceEnabled`；
- `features`：技术能力、来源开关、功能开关与依赖闭包都满足的产品功能集合；
- `videoFeeds` / `liveFeeds`：按 `(sourceId, feedKind, feedId)` 过滤后的原始 Feed
  实例，保持对象身份与分页状态；
- `videoStreamAvailable`：`video_view` 有效且来源提供 `video.stream` 时才为真；
  播放是 `video_view` 的可选子能力，不单独设用户开关；
- `liveStreamAvailable`：`live_view` 有效且来源提供 `live.stream` 时才为真。
  直播流同样是可选子能力：只提供 `live.detail` 的来源仍可进入直播间，播放器显示
  “不支持播放”而不是可重试的加载失败，且不发送流请求。

`live_view` 的功能入口只由 `live.detail` 决定；`live.stream` 不单独设用户开关。

解析器 `resolveEffectiveSourceCapabilities` 是纯函数：不创建来源、不做 I/O、不读
偏好、不依赖 Flutter。`ServiceSourceProviders` 在创建 source scope 时计算一次，
并通过 `RepositoryProvider<EffectiveSourceCapabilities>` 向下提供。配置变更时的热
更新由 #1203 负责重建 scope。

### 5.2 谁能读原始能力

- 只有组合根（`app/lib/providers/`）、诊断与支持信息展示可以读取
  `MediaSource.capabilities`。
- Feature、UI、Bloc 与 Repository 不得用原始能力做启用判断，只能读
  `EffectiveSourceCapabilities` 或由它构建的 Repository。
- 唯一登记的元数据枚举例外是 `HomeConfig`：它读取 Feed 元数据生成首页标签默认值，
  不做运行时启用判断；Feed 是否可用由 `HomeBloc` 通过有效 Feed 列表执行。
- `app/test/architecture/raw_capability_access_test.dart` 扫描 `lib/feature` 与
  `lib/ui` 的 `.capabilities` 访问；例外必须登记理由，例外失效时测试失败。

### 5.3 Repository 注册

`ServiceSourceProviders` 必须依据有效能力注册 Repository，不得只看原始字段非空，
也不得按 source ID 分支：

```text
产品功能                                   -> Repository
video_search                               -> VideoSearchRepository
creator_search                             -> CreatorProfileSearchRepository
creator_profile                            -> CreatorProfileRepository（搜索 fallback 仅在 creator_search 有效时注入）
creator_search（无 creator_profile）        -> CreatorProfileRepository（仅搜索 fallback）
creator_profile + creator_search           -> CreatorProfileRepository（直接读取 + 搜索 fallback）
search_suggest                             -> SearchSuggestRepository
live_room_search                           -> LiveRoomSearchRepository
video_view                                 -> VideoDetailRepository（stream 仅在 videoStreamAvailable 时注入）
video_comments | comment_replies           -> VideoCommentRepository（按功能分别传可选依赖）
video_danmaku | live_danmaku               -> DanmakuRepository（两侧独立，见下）
live_view                                  -> AppLiveRoomRepository（stream 仅在 liveStreamAvailable 时注入）
playlist_content                           -> PlaylistContentRepository
channel_playlists                          -> ChannelPlaylistsRepository
channel_videos                             -> ChannelVideosRepository
channel_articles                           -> 暂未接入（无 Repository / 消费者）
subscription_videos | subscription_articles -> FeedRepository + FeedLoadManager（按功能分别传可选数据源）
```

`channel_articles` 在 V1 目录里保留，但频道页专栏 tab 尚未实现，也没有 Repository
或 Bloc 消费它；因此当前它不注册任何 Provider，开关不会改变 UI。接入专栏 tab 时
必须先建立 Repository 契约并让该 tab 依赖它，不能新增 raw capability 判断。

- 视频弹幕与直播弹幕共享 `DanmakuRepository`，但必须独立判断：只支持直播弹幕的来源
  仍要注册 Repository；一侧未启用或未实现时，该侧返回明确错误（视频返回
  `Result.error`，直播返回 `Stream.error(UnsupportedError)`），不得用空实现伪装
  成功。直播页面只在 `live_danmaku` 有效时渲染弹幕浮层。
- 关闭来源时仍创建 source 实例（用于支持信息展示、`sourceId` 与生命周期），但不
  注册任何远端 Repository，也不启动 Feed 拉取。
- 关闭某个功能只移除该功能及其依赖的 Repository；其他功能不受影响。
- 缺少可选能力时省略对应 Provider，由页面显示明确的不可用状态或隐藏该能力的 UI。

### 5.4 启动与配置读取

应用根在 `runApp` 前读取一次 `DataSourceConfig` 并提供
`Provider<DataSourceConfig>`；读取失败按“全部启用”的默认配置继续启动。
`ServiceSourceProviders` 在没有该 Provider 的环境（widget 测试、预览）使用默认
配置。热更新与配置编辑 UI 由 #1203 完成。

### 5.5 后台跨来源刷新

`CrossSourceFeedLoader` 不直接读取 raw catalog 或 `MediaSource.capabilities`，而是
通过 `ConfiguredSourceAccess`（`app/lib/providers/configured_source_access.dart`）
取得一次刷新专属的 `ConfiguredSourceSession`：

- `open(sourceId)` 在来源被用户关闭时于 `create()` 之前返回
  `ConfiguredSourceUnavailable`，因此禁用来源不会产生实例、请求或 `close()`；
- 会话用 `EffectiveSourceCapabilities` 暴露 `subscriptionVideos` /
  `subscriptionArticles`，两者独立；两个都关闭时刷新返回 `disabled`，不算失败；
- 来源原始 `channel.videos` / `channel.articles` 都为空时返回 `unsupported`；
  声明了订阅频道但用户关闭全部可用订阅功能时返回 `disabled`；没有订阅行时返回
  `noSubscriptions`；这些结果都不发请求，也不推进“上次成功更新”；
- `CrossSourceFeedLoader` 是后台实例的唯一 owner，`finally` 调用一次
  `ConfiguredSourceSession.close()`；`close()` 自身幂等，路由作用域不共享该实例。

### 5.6 订阅 Feed 的发布时间精度

来源适配层负责声明发布时间语义：`VideoModel` / `ArticleModel` 携带
`publishedAtPrecision`（`packages/data` 的 `PublishedAtPrecision`）。Bilibili 的
秒级时间戳、YouTube 的 ISO 日期标 `exact`；「3 天前」「2 weeks ago」这类相对
文本只能得到估算，即使解析出 `DateTime` 也标 `relative`；无法识别的时间保持
`null`。

订阅边界判定属于 App 侧：`FeedRepository` 用 `LocalSubscription.subscribedAt`
与精度决定新条目初始已读状态，只有 `exact` 且严格晚于订阅时刻的条目进入未读与
通知流程，并且不按 `sourceId` 分支。首次同步预算、订阅世代写入校验与未读聚合
口径见 [ADR-0005](../../docs/adr/0005-subscription-feed-sync-and-notification.md)。

## 6. 站内链接解析注册

链接解析是**静态注册数据**，不是运行时能力：它只做纯计算，不需要来源实例、
HTTP 客户端或登录态，因此写在 `MediaSourceDefinition.linkResolver`，不进
`MediaSource.capabilities`，也不引入第二套 resolver registry。

```dart
// packages/<source>/lib/src/link/<source>_link_resolver.dart
final class const BiliLinkResolver() implements SourceLinkResolver { ... }

// app/lib/providers/media_sources_provider.dart（组合根）
MediaSourceDefinition(
  id: 'bilibili',
  fallbackName: 'Bilibili',
  create: () => Bili(client: clients.bilibili),
  linkResolver: const BiliLinkResolver(),
)
```

`SourceLinkResolver` 与 `SourceLinkTarget` 定义在 `packages/data`
（`lib/src/link/source_link.dart`），来源包实现后从自己的 barrel 导出。

契约：

- `SourceLinkTarget? resolve(Uri uri)` 同步、无状态、可重复调用；不持有资源、
  不需要 `close`，不发网络请求，不跟随短链重定向，不依赖 Flutter。
- 只返回本来源的内容类型与来源内 ID（`VideoLinkTarget` / `CreatorLinkTarget` /
  `LiveRoomLinkTarget` / `PlaylistLinkTarget`）；不返回 `sourceId`、路由路径或
  显示文案，解析器无法把链接导向别的来源。
- host 用精确集合 allowlist 匹配，不做后缀匹配；只接受 `http` / `https` 且
  拒绝带 user-info 的 URL。
- 不支持的输入返回 `null`，不抛异常；来源没有对应能力时不得伪造目标
  （例如 YouTube 没有 Live capability，`/live/<id>` 不解析成 `LiveRoomLinkTarget`）。
- 短链（`b23.tv` 等）需要 HTTP 重定向才能确定目标，保持外部打开。

定位参数（`VideoLinkTarget.pageIndex` / `startAtSeconds`，决策见 issue #1244）：

- 平台参数由来源解析器翻译成**来源中立**字段：B 站 `?p=<n>` → `pageIndex`
  （1 起算），YouTube `?t=`（优先）/ `?start=` → `startAtSeconds`（非负整数
  秒，支持 `90` 与 `1h2m3s` / `2m30s`）。平台参数名不得进入应用路由模型。
- 解析器仍须同步、纯函数、无网络请求：`pageIndex` → 源内播放标识（B 站 cid）
  的映射属于来源视频详情数据，由 `MediaStreamRemoteDataSource.getMediaStream`
  的 `pageIndex` 参数在来源内完成，不在解析器里请求 pagelist。
- 用 `Uri.queryParametersAll` 检测重复参数：同一参数出现多个值时不任选一个。
  非法、空值、负数、溢出或无法解析的受支持参数一律返回 `null`，由下面的
  决策顺序交给系统浏览器——静默退回第一分 P 或 0 秒会打开用户没有要求的内容。
- 不相关查询参数（`spm_id_from`、`vd_source`、`si` 等）继续忽略；没有携带
  受支持定位参数的 URL 行为不变。

应用侧的传递边界：`openSourceLink` 把定位意图原样交给类型化路由
（`VideoRouteData.pageIndex` / `startAtSeconds`），视频页再交给
`VideoDetailRepository.getMediaStream(pageIndex: ...)`。定位意图优先于本地
续播：给了 `startAtSeconds` 就从该位置起播；只给 `pageIndex` 时从该分 P 起点
起播，不套用可能属于其他分 P 的本地进度；都没有时保持原有续播行为。序号超出
详情返回的分 P 数量或该分 P 不可播放时，来源返回错误、由视频页呈现既有的
失败状态，不得静默播放第一分 P。

分 P 身份只跟随“这一条路由视频”：

- 重新解析地址的两条路径都必须带上它——换画质（`QualityPickerChip`）与授权
  失败后的重解析（`_VideoSurface._reResolveQueueItem`）。通过相关推荐追加到
  队列的其他视频没有分 P 维度，一律取自己的默认分 P，不得套用路由分 P。
- 同一路径只换定位参数时（Web 上编辑地址栏、将来用 `go`）go_router 复用同一
  个 page，`VideoRouteData.build` 用定位参数做 `VideoScreen` 的 key，让新的
  定位意图重建播放会话。
- 本地进度记录没有分 P 维度：非默认分 P 的播放位置不写进该视频的进度（只补写
  历史元数据），否则下次不带 `p` 打开会从别的分 P 的位置续播。
- 弹幕与章节跟随同一个分 P（#1291）：`DanmakuRemoteDataSource.getDanmaku`
  与 `VideoDetailRemoteDataSource.getVideoDetail` 都带 `pageIndex`，由来源映射到
  分 P 标识（B 站 cid）；null 表示默认取第一分 P，`pageIndex: 1` 也是第一分 P。
  序号越界时弹幕返回错误、章节降级为空，
  都不退回第一分 P 的数据；YouTube 没有分 P，带非空 `pageIndex` 的请求返回错误，
  而不是忽略它。弹幕浮层、详情重试与队列起播项的解流都原样带回路由的分 P，
  队列其余条目仍取各自的默认分 P。

应用侧入口 `context.openSourceLink(rawLink, currentSourceId: ...)`
（`app/lib/routing/source_link_navigation.dart`）按以下顺序决策：

1. 非法 URI、非 HTTP(S)、带 user-info → 拒绝并提示，不导航。
2. 遍历目录中所有 `linkResolver`，收集命中；单个 resolver 抛错只记录该来源 ID，
   不阻断其他来源。
3. 恰好一个命中 → 用注册项绑定的 source ID 走类型化路由
   （`/video`、`/space`、`/live`、`/playlist`）。
4. 多个来源命中 → 只有当前来源是其中之一才采用它，否则拒绝（不按注册顺序取第一个）。
5. 没有命中 → 以 `LaunchMode.externalApplication` 交给系统浏览器；拉起失败提示用户。

`currentSourceId` 只是消歧提示，不是硬限制：同一 BV 链接在 YouTube 视频页点击
仍按注册来源站内打开。

## 7. 测试要求

源注入测试至少覆盖：

- 空目录解析为 `null`，且不创建源实例；
- 自定义源可以通过目录和作用域注入；
- 未注册 source 在建树前抛 `ArgumentError`；
- 嵌套源作用域被拒绝（`StateError`），不会继承外层能力；
- 同一作用域的 Repository 来自同一源实例；
- 作用域卸载时源实例被关闭一次；
- 每个源只注入它实际实现且用户启用的能力；
- 有效能力解析：来源禁用、单功能开关、依赖闭包（关闭评论时回复无效）、
  `video_view` 无 stream、视频/直播弹幕独立、Feed 实例身份与 kind 隔离；
- 视频弹幕 / 直播弹幕的四种组合都注册正确的 `DanmakuRepository`，未实现的一侧
  返回明确错误；
- Feature/UI 不读取原始 `capabilities`（架构测试）；
- `app/lib` 中 `providers/` 以外的文件不导入具体服务包；
- 显式无效 source 不回退到其他源；
- source 切换会使用包含 source ID 的 key 创建新作用域。

链接解析测试至少覆盖：

- 每个来源的 URL 形态各一条命中用例，并与来源包的 URL 构造器互相验证；
- 仿冒 host（`notbilibili.com`、`bilibili.com.evil.example`）、非 HTTP(S) scheme
  （`javascript:` / `file:` / `data:`）与带 user-info 的 URL 全部返回 `null`；
- 非法或缺失的 ID 返回 `null`，来源缺少某项能力时不产生对应目标；
- 应用侧：来源命中走站内路由、未命中走外部 launcher、launcher 失败与非法输入
  各返回统一的 `LinkOpenResult` 并提示用户；跨来源歧义在有/无当前来源时的行为。

测试使用 fake source 和 fake capability，不访问真实网络。需要真实来源时通过
`SourceClients` 注入 fake 客户端；不得修改全局静态客户端或依赖测试执行顺序。
