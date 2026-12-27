# 查询模型矩阵

- 状态：Accepted（由 ADR-0006 决策）
- 目标：明确查询入口、查询参数和分页协议的边界；不是统一所有来源的 API 参数。

## 1. 查询入口分类

| 入口语义 | 典型调用 | 当前实现/接口 | 与其他入口的区别 |
|---|---|---|---|
| 发现（Discovery） | 无需指定目标对象即可获取一组内容 | VideoFeed / LiveRoomFeed | 推荐、热门、趋势、排行榜、目录等来源定义入口；不是关键词搜索 |
| 搜索（Search） | 由用户提供关键词定位结果 | VideoSearch、CreatorProfileSearch、LiveRoomSearch、AggregateSearch | query 是必要语义；来源可有独立 filters/sort |
| 精确读取（Lookup） | 按已知来源 ID 获取对象 | CreatorProfile、VideoDetail、LiveRoomDetail | 不要求关键词，不应放进 Search 语义 |
| 播放资源解析（Stream resolution） | 按已知媒体/房间 ID 获取时效播放地址 | MediaStream、LiveRoomStream | 目标对象必须存在，但读取独立于详情；失败只影响播放 |
| 频道内容（Channel listing） | 指定频道/创作者 ID 获取其投稿 | UserVideos、UserArticles、ChannelPlaylists | 是归属对象内容列表，不是发现，也不是搜索 |
| 播放列表内容（Collection listing） | 指定 playlist ID 获取内容 | PlaylistContent | 目标集合明确，分页属于集合内容 |
| 订阅同步（Subscription sync） | 对本地订阅集合刷新动态 | FeedRepository + UserVideos/UserArticles + DB | App 本地工作流；不是来源 Discovery Feed，也不是普通频道页查询 |

## 2. Discovery 语义

Discovery 是业务/产品查询语义，不应仅按接口名称或 endpoint 名称定义。

- 推荐、热门、最新、趋势、排行榜、直播目录等无需调用者指定关键词或目标频道即可获取的集合，属于发现入口候选。
- 这些入口可以细分为推荐、热门/趋势、排行榜、主题/类别目录等；细分必须由产品呈现与来源端点行为证明，不能只靠标题字符串。
- Bilibili 当前有 `popular`、`ranking`、`live` 三个 Feed 实例；热门和排行榜是不同来源端点/分页行为，不能改写为一个 sortOption。
- YouTube 当前有 `live`、`gaming`、`podcasts` 三个发现 Feed 实例，均通过 browse + continuation token 分页。
- FeedCapabilities 是当前技术契约名称，承载有状态的 Feed 实例；Discovery 是更高层的入口语义。不得因本文件使用 Discovery 一词，就直接把 FeedCapabilities 改名。
- “最新”可能是专用发现入口，也可能是搜索排序选项，必须根据具体来源 API、调用场景和产品呈现确定；不能预设它必然属于某一类。

## 3. SearchQuery 与参数边界

当前中立查询对象：

```dart
class const SearchQuery({
  required final String query,
  final int pageKey = 1,
  final SortOption? sortOption,
  final List<FilterGroup> filters = const [],
});
```

- `query`：搜索词；不应被发现 Feed 或精确读取强行复用。
- `pageKey`：当前抽象中的分页请求键，默认从 1 开始；不能等同所有来源的底层页码。
- `sortOption`：可选排序选择。SortOption 是参数抽象，不是业务入口。
- `filters`：可选过滤条件；FilterGroup 由稳定 key 和稳定 option value 表达。
- `parameters` 仅将排序和过滤映射为来源请求参数；来源实现仍负责参数解释与验证。

当前 SearchRemoteDataSource 暴露 filters / sortOptions 元数据，但不同搜索能力并不保证消费所有 SearchQuery 字段。审查结果（#1340）：

| 搜索能力 | filters / sortOptions | 实际消费的参数 |
|---|---|---|
| VideoSearch | 声明来源真实支持的排序与过滤 | query、pageKey、sortOption、filters |
| CreatorProfileSearch | 均为空 | query、pageKey |
| LiveRoomSearch | 均为空 | query、pageKey |
| AggregateSearch | 均为空 | query、pageKey |

`AppCreatorProfileSearchRepository` 与 `AppLiveRoomSearchRepository` 只转发 query 与 pageKey，与来源声明一致；空元数据表示“该能力不接受排序/过滤”，不是“尚未接线”。不得仅因共用 `SearchContentsRepository<T>` 就推断所有搜索类型有相同参数能力；新增搜索能力必须同时给出元数据与实际消费字段，并由来源级测试锁定。

## 4. 排序与过滤决策

1. SortOption 是可复用值对象抽象，不是“推荐/热门/最新”等业务语义的统一容器。
2. 具体排序选项、稳定 value、请求参数映射由来源包与具体搜索能力定义。
3. FilterGroup 的 key/value 是稳定机器标识，label 是显示 fallback；选项集和组合规则可随能力而异。
4. 单选、多选、日期范围是当前中立过滤结构，不意味着所有来源/搜索端点都支持三种。
5. 过滤和排序能力应按“来源 × 查询入口/能力”记录，不设来源全局能力假设。
6. 不支持的参数不能静默伪装成已应用；接口元数据应与实现实际消费保持一致。
7. 本地内容过滤（#1268，`ContentFilterRules`）是客户端展示层规则，不是 `SearchQuery` 的 `FilterGroup`，也不映射为来源请求参数；它只隐藏已加载的可见条目，原始页与分页游标不因过滤而改变（见 [architecture-principles.md §11](../architecture-principles.md#11-本地内容过滤与可见分页管线)）。

## 5. 分页协议矩阵

| 协议 | 代表实现 | 外部抽象 | 状态所有者 |
|---|---|---|---|
| 页码 + 页大小 | Bilibili popular、搜索、频道投稿等 | pageKey / page / Page<T> | 请求调用方/来源 |
| 单页无后续 | Bilibili ranking、推荐直播间 | Page.totalPages = 1 | 来源 |
| continuation token | YouTube discovery、YouTube comments 等 | Page.number + 可达页上界 | 来源实例保存 token |
| 有状态 Feed 实例 | FeedCapabilities 中的 Feed 对象 | fetchFeed(pageKey) | 来源实例；必须稳定复用 |
| App keyset pagination | 本地订阅 Feed 历史 | 本地 DAO cursor | 数据库/DAO |

### Page<T> 语义

- `number` 是当前页号（从 1 起）。
- `totalPages` 是已知可达页上界，不保证是精确总页数。
- 消费方不得将 totalPages 作为精确总量展示。
- 没有 continuation token 时不得省略 token 后回退请求首屏。
- 对并发刷新导致的旧分页链，来源应丢弃过期 token/响应并返回可识别失败。

## 6. 当前需跟踪的接口风险

- SearchContentsRepository<T> 的统一 filters/sortOptions/search(SearchQuery) 表面契约，比部分搜索端点真实支持的参数更宽。当前决定：保留共享接口，以“能力接口的元数据声明 + 只转发已声明字段”保证一致；不为每种搜索复制一套 Repository。改为按能力拆分参数契约需重新评估消费者与 UI。
- SearchQuery 的 pageKey 名称/类型不能表达所有 continuation 协议，但 token 当前由来源实例管理；不要为“统一”把 token 上移 App。
- LiveRoomFeed、VideoFeed、Search Page、本地 keyset cursor 不应被强行收敛成一个底层分页实现。
- AggregateSearchPage 的聚合结果分页应单独审查，不能当成普通单类型 Page 的别名。

## 7. 验收与更新

新增查询入口时必须说明：调用者是否需要 query/目标 ID、数据集合语义、排序/过滤元数据、分页协议、token 所有者、错误/刷新边界、实际消费者。