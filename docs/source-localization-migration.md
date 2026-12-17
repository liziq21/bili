# 来源专属文案与稳定标识迁移清单（#996）

状态：历史基线——盘点于 2026-12-10（#997 实现之前），作为 #997 / #998 / #999 / #1000 的输入

> 实现进度：#997 已把搜索标签与来源名称的解析改为按 `sourceId` 注册的
> `SourceLocalizationRegistry`（`app/lib/providers/media_sources_provider.dart`），
> 并新增 `SourceNameResolver`。下文记录的调用点、类型分支与「组标题无 ARB key」
> 等事实反映的是 #997 之前的代码；阅读时以当前源码与
> [`architecture-principles.md`](architecture-principles.md) 为准。
>
> #998 已统一中立模型的 `label` 语义：`FilterOption.label`、
> `FilterGroup.label`、`SortOption.label` 现在只承担「可显示的中立 fallback」，
> 不再被用作翻译 key、API token 或稳定标识。YouTube duration 的 `value` 已与
> `label` 解耦（序列化值保持 `under4Minutes` 等旧写法），Bilibili duration 请求
> 参数改为按 `FilterOption.value` 映射，避免中立副本丢失筛选。下文 §3–§5 中
> 「当前 label 语义」列与 §11 的 fallback 表反映 #998 之前的代码，保留为历史基线。
>
> #999 的 Feed/分区标题已由 #793（#778）与 #997 落地：Bilibili/YouTube 的静态
> Feed 标题使用稳定 `feedId` 在来源 ARB 中解析，`FeedTitleResolver` 通过
> `SourceLocalizationRegistry` 分发；动态 API 标题与未知 `feedId` 原样回退。
> §6 保留为 #997 之前的 Feed 标题盘点：§6.1 的稳定 ID / ARB 映射仍有效，
> §6.2 的字符串分发与 §6.4 的 delegate 崩溃 / 双注册结论已被 #997 的
> `SourceLocalizationRegistry` + Adapter 取代，当前行为以
> [`architecture-principles.md`](architecture-principles.md) 为准。

本文件是 [ADR-0001](adr/0001-source-module-localization.md) 阶段 1「盘点和语义统一」的产出。
它记录**当前代码事实**，不是目标形态；目标形态与 fallback 顺序由 ADR-0001 拥有，
架构原则由 [`architecture-principles.md`](architecture-principles.md) 拥有。三者冲突时，
原则与规则以那两份文件为准，本文件只负责「现在是什么」。

盘点范围按 Issue #996 列出：`MediaSource` / `MediaSourceDefinition`、`FilterOption`、
`FilterGroup`、`SortOption`、Feed/分区标题、来源 ARB、本地化调用者、持久化/恢复路径、
Locale 切换行为。

## 0. 方法与证据边界

- 结论来自对当前 `main` 的源码、ARB、生成代码和测试的逐文件阅读；下文每个结论都带
  精确路径与行号，行号对应本文件创建时的 `main`。
- 检索不只依赖 Issue 给出的「已知入口」清单：对每个 `FilterOption` / `FilterGroup` /
  `SortOption` 实现都反向搜索了类型名，确认是否有数据源暴露、是否有 UI 调用。
- **本次改动只改文档，没有运行任何 Dart/Flutter 测试**（当前环境没有安装 `.fvmrc` 声明的
  SDK）。所有「测试覆盖」结论都是阅读测试源码得出的，不是执行结果。
- 标注为「推断」的内容在文中显式写出；没有代码证据的行为不写成事实。

## 1. 当前实现地图

| 关注点 | 当前实现 | 位置 | 注册方式 |
|---|---|---|---|
| 来源目录（ID + 显示名 + 工厂） | `MediaSourceCatalog` / `MediaSourceDefinition` / `defaultMediaSourceCatalog` | `app/lib/providers/media_sources_provider.dart` | `Provider<MediaSourceCatalog>`（`app/lib/main.dart:48`） |
| 来源显示名 | `MediaSource.name`（静态字符串）+ 来源包 ARB `sourceName` + 未使用的 `localizedSourceName` extension | `packages/bilibili/lib/src/bili.dart:82`、`packages/youtube/lib/src/youtube.dart:31`、两个来源包的 localizations extensions | 无解析入口 |
| 搜索过滤器/排序文案 | `SearchLabelResolver` 接口 + `MediaSourceSearchLabelResolver` 实现 | `app/lib/feature/search/search_label_resolver.dart`、`app/lib/providers/search_label_provider.dart` | `Provider<SearchLabelResolver>`（`app/lib/main.dart:50`） |
| Feed 标题 | `FeedTitleResolver` 接口 + `MediaSourceFeedTitleResolver` 实现 | `app/lib/feature/home/feed_title_resolver.dart`、`app/lib/providers/feed_title_provider.dart` | 构造函数默认值 + 路由显式传入（`app/lib/routing/router.dart:301,340`），**不是** Provider |
| 来源 Localizations delegates | `sourceLocalizationsDelegates` | `app/lib/providers/media_sources_provider.dart:79` | `MaterialApp.router.localizationsDelegates`（`app/lib/app.dart:76`） |

两个 resolver 的注册方式不一致：`SearchLabelResolver` 走 Provider，`FeedTitleResolver`
走构造函数注入。这是 ADR-0001 §4.4「注册/配置必须同时覆盖 Adapter 与 delegate」需要收敛的
现实约束之一（见 §12）。

## 2. 来源定义与来源名称

### 2.1 定义

| 字段 | 所属 package | 稳定值 / 当前值 | 语义 | 翻译资源 | 当前 resolver | 使用 UI | 持久化/请求用途 | 迁移风险 |
|---|---|---|---|---|---|---|---|---|
| `MediaSource.id`（Bili） | `packages/bilibili` | `'bilibili'` | 稳定机器标识 | 无 | 无 | 路由、目录匹配 | 路由参数、`PreferencesKey.sourceId` | 低：必须保持不变 |
| `MediaSource.id`（YouTube） | `packages/youtube` | `'youtube'` | 稳定机器标识 | 无 | 无 | 同上 | 同上 | 低：必须保持不变 |
| `MediaSource.name`（Bili） | `packages/bilibili` | `'Bilibili'`（硬编码英文） | 用户可见显示名 | `bilibili_zh.arb` `sourceName` = `哔哩哔哩`；`bilibili_en.arb` = `Bilibili` | 无（直接渲染） | `app/lib/feature/home/home_screen.dart:116`（空态插值） | 不持久化 | 中：中文界面当前显示英文名 |
| `MediaSource.name`（YouTube） | `packages/youtube` | `'YouTube'` | 用户可见显示名 | 两个 ARB 都是 `YouTube` | 无 | 同上 | 不持久化 | 低 |
| `MediaSourceDefinition.id` | app | `'bilibili'` / `'youtube'` | 稳定机器标识 | 无 | `MediaSourceCatalog.find` / `resolvePersisted` | 选择器、库页、配置页 | `PreferencesKey.sourceId` | 低 |
| `MediaSourceDefinition.name` | app | `'Bilibili'` / `'YouTube'`（硬编码） | 用户可见显示名 | 无（与来源包 ARB 重复） | 无 | 见 §2.2 | 不持久化 | 中：与 `MediaSource.name`、ARB `sourceName` 三份事实源 |
| `MediaSourceDefinition.create` | app | 工厂 | 实例化 | 无 | 无 | `ServiceSourceProviders` | 不持久化 | 低 |

### 2.2 来源名称的 UI 使用点

| 文件:行 | 用法 | 说明 |
|---|---|---|
| `app/lib/ui/media_source_selector.dart:43` | `source.name` | 顶栏来源下拉项 |
| `app/lib/feature/home/home_screen.dart:116` → `:139` | `activeSource.name` → `l10n.sourceNoRecommendations(sourceName)` | 无首页 Feed 空态文案插值 |
| `app/lib/feature/home/home_config_editor_screen.dart:178` | `source.name` | 首页配置页来源分组标题 |
| `app/lib/feature/media_library/local_library_screen.dart:217` | `definition?.name ?? sourceId` | 库页来源筛选栏；`:197` 经 `l10n.sourceLabel` 显示 |
| `app/lib/feature/media_library/local_library_screen.dart:243` | `definition.name` | 「选择来源」对话框选项 |
| `app/lib/feature/media_library/local_library_screen.dart:1875` | `definition.name` | 「新建播放列表」来源下拉 |
| `app/lib/feature/media_library/media_library_screen.dart:372` | `source.id: source.name` | 历史行来源标签（`:405` 传入，`:481`/`:616` 渲染） |

### 2.3 发现

1. **来源名称没有本地化入口在使用。** `BilibiliSourceX.localizedSourceName`
   （`packages/bilibili/lib/src/extensions/bilibili_localizations_extensions.dart:21`）和
   `YouTubeSourceX` / `YouTubeRemoteDataSourceX.localizedSourceName`
   （`packages/youtube/lib/src/extensions/youtube_localizations_extensions.dart:36,45`）
   在 `app/`、`packages/` 的源码与测试中都没有调用点（全仓库搜索 `localizedSourceName` /
   `localizedName` 只命中定义本身）。中文界面下 Bilibili 仍显示 `Bilibili`。
2. **同一显示名有三份事实源**：`MediaSource.name`、`MediaSourceDefinition.name`、来源包 ARB
   `sourceName`。前两者当前一致（`Bilibili`/`YouTube`），但 Bilibili 的 zh ARB 值是
   `哔哩哔哩`；差异不可见只是因为 ARB 值没有任何调用点（第 1 条），一旦中文名生效，
   未迁移的 UI 会与已迁移 UI 显示不同名字。
3. `local_library_screen.dart:1029` 在找不到定义时直接显示 `playlist.sourceId`
   （内部 ID）给用户，属于 ADR-0001 §4.5 第 6 条禁止的「把内部 key 展示给用户」。
4. `MediaSourceDefinition` 的 `Equatable.props` 含 `name` 和 `create`
   （`app/lib/providers/media_sources_provider.dart:30`）。若把 `name` 换成按 Locale 解析的
   回调，需要同步检查相等语义；当前没有基于该相等的持久化或缓存，风险较低（推断）。

## 3. FilterOption

### 3.1 全部实现

| 类型 | 所属 package | 稳定 `value` | 当前 `label` 语义 | 翻译资源 key | 当前 resolver 分支 | 被数据源暴露？ | UI 渲染点 | 请求/持久化用途 | 迁移风险 |
|---|---|---|---|---|---|---|---|---|---|
| `VideoDurationFilterOption` | `packages/bilibili` | `name`（`allDuration`…`above60Minutes`） | 中文显示文案（`不限`…） | `videoDurationAll`…`videoDurationOver60Min` | `MediaSourceSearchLabelResolver.filterOptionLabel` 的 Bilibili 类型分支（`search_label_provider.dart:17`） | 是：`VideoDurationFilter`（`bili_video_search_remote_data_source.dart:19`） | 过滤器面板 chip、活跃筛选 chip | 持久化按 `value`；请求按枚举类型映射（见 §3.3） | 高：请求映射依赖枚举运行时类型 |
| `UserType` | `packages/bilibili` | `'$index'`（`'0'`…`'3'`） | 中文显示文案（`全部用户`…） | `userTypeAll`…`userTypeVerified` | 同上（`search_label_provider.dart:18`） | 否：没有任何数据源的 `filters` 暴露它 | 无 | 无 | 低：当前是死分支，但 resolver 仍保留 |
| `YoutubeUploadDateFilterOption` | `packages/youtube` | `name`（`lastHour`…`thisYear`） | 稳定标识（英文 token，不是显示文案） | `uploadDateLastHour`…`uploadDateThisYear` | `localizedOptionLabel` 的 YouTube 类型分支（`youtube_localizations_extensions.dart:158`） | 是：`YoutubeUploadDateFilterGroup` | 过滤器面板、活跃 chip | 持久化按 `value`；请求按 `paramValue`（`youtubeFilterOptionFrom`） | 低 |
| `YoutubeContentTypeFilterOption` | `packages/youtube` | `name`（`video`…`movie`） | 稳定标识 | `contentTypeVideo`…`contentTypeMovie` | 同上 | **否**：只用到 `.contentType`，且硬编码为 `video`（`sort.dart:49`） | 无 | 请求固定 `video` | 低：本地化能力当前无用例 |
| `YoutubeDurationFilterOption` | `packages/youtube` | `label`（`under4Minutes`/`fourTo20Minutes`/`over20Minutes`，改名前的值） | 稳定标识 | `durationUnder3Minutes`…`durationOver20Minutes` | 同上 | 是：`YoutubeDurationFilterGroup` | 过滤器面板、活跃 chip | 持久化按 `value`；请求按 `paramValue`（4/5/2） | 中：`value` 与 `name` 不一致是刻意兼容旧持久化值（`search_filter.dart:71-72` 注释） |
| `YoutubeFeatureFilterOption` | `packages/youtube` | `name`（`live`…`hdr`） | 稳定标识 | `featureLive`…`featureHDR` | 同上 | 是：`YoutubeFeatureFilterGroup` | 过滤器面板、活跃 chip | 持久化按 `value`；请求按 `paramValue` | 低 |

### 3.2 实现 `Category` 而非 `FilterOption` 的类型

| 类型 | 所属 package | 稳定值 | 当前 `label` | 翻译资源 key | 被 UI/数据源使用？ |
|---|---|---|---|---|---|
| `ArticleCategory` | `packages/bilibili` | `id`（`0`/`2`/`1`/`28`/`3`/`29`/`16`/`17`） | 无（`Category` 没有 label 字段） | `articleCategoryAll`…`articleCategoryTechnology` | **否**：`ArticleCategoryX` 的 `localizedLabel` / `labelWithL10n` 没有生产调用点，只有 `packages/bilibili/test/l10n_test.dart` 覆盖 |
| `PhotoCategory` | `packages/bilibili` | `index` | 无 | `photoCategoryAll`/`Artists`/`Photography` | **否**：同上，只有来源包 l10n 测试覆盖 |

这两组 extension 是已实现但无消费方的本地化能力（`bilibili_localizations_extensions.dart:63-88`）。
`docs/architecture-principles.md` 附录 C 没有提到它们；#998 决定 `label` 语义时需要一并决定
是删除还是补上消费方，否则会留下第二套「选项文案」表达。

### 3.3 请求映射对 `label` / 类型的依赖

- Bilibili 时长筛选：`_durationParam` 先按 `filter.key == 'duration'` 找到组，再对
  `filter.selection` 做**枚举类型 switch**（`packages/bilibili/lib/src/data/source/search/bili_video_search_remote_data_source.dart:53-67`）。
  当前选项对象在 `copyWith` 中保持原枚举实例，所以类型 switch 仍能命中。ADR-0001 §4.6 的
  运行时类型限制只约束**过滤器组本地化**，所以这不是合规问题；它是迁移风险：一旦 #998 把
  选项换成中立实例，这里会静默返回 `null`，时长筛选失效。
- YouTube 筛选：按 `key` + `youtubeFilterOptionFrom(value)` 映射到 `paramValue`
  （`packages/youtube/lib/src/data/source/search/youtube_video_search_remote_data_source.dart:56-79`），
  是值驱动的，`copyWith` 之后仍然有效。

结论：#998 若把 `FilterOption` 换成中立副本，必须先让 Bilibili 的时长映射改为按
`FilterOption.value` 查表，否则会静默丢失时长筛选。

## 4. FilterGroup

### 4.1 中立类型

| 类型 | 所属 package | 字段 | 说明 |
|---|---|---|---|
| `FilterGroup`（sealed） | `packages/data` | `key`、`label`、`toQueryParams()`、`copyWith()` | 中立契约，无来源信息 |
| `SingleFilterGroup` | `packages/data` | `options`、`selection` | 单选 |
| `MultiFilterGroup` | `packages/data` | `options`、`selections` | 多选 |
| `DateRangeFilterGroup` | `packages/data` | `range` | 日期区间 |

### 4.2 来源实现

| 类型 | 所属 package | `key` | `label` 当前值 | `label` 语义 | 翻译资源 key | 当前解析路径 |
|---|---|---|---|---|---|---|
| `VideoDurationFilter` | `packages/bilibili` | `'duration'` | `'时长'`（中文硬编码） | 中文显示文案 | **没有**：`bilibili_*.arb` 无任何 `filterGroup*` key | `MediaSourceSearchLabelResolver.filterGroupLabel` → `localizedGroupLabel(group, youtubeL10n)` 的 key 分支（`youtube_localizations_extensions.dart:169`） |
| `YoutubeUploadDateFilterGroup` | `packages/youtube` | `'upload_date'` | `'upload_date'`（默认值 = key） | 稳定标识 | `filterGroupUploadDate` | 同上，key 分支 + 类型分支 |
| `YoutubeDurationFilterGroup` | `packages/youtube` | `'duration'` | `'duration'`（默认值 = key） | 稳定标识 | `filterGroupDuration` | 同上 |
| `YoutubeFeatureFilterGroup` | `packages/youtube` | `'feature'` | `'feature'`（默认值 = key） | 稳定标识 | `filterGroupFeature` | 同上 |
| `DateRangeFilterGroup` | 无来源实现 | — | 由调用方传入 | 中立 | 无 | 类型分支直接渲染 `group.label`；活跃 chip 显示 `YYYY-YYYY`（`active_filter_chips.dart:108`） |

### 4.3 发现

1. **Bilibili 组标题借用 YouTube 翻译器。** `filterGroupLabel` 不区分来源，固定调用
   `localizedGroupLabel(group, context.youtubeL10n)`（`search_label_provider.dart:23-27`）。
   两个来源的时长组都用 `key == 'duration'`，因此 Bilibili 的组标题实际显示 YouTube 的
   `filterGroupDuration`：英文 `Duration`，中文 `视频时长`（Bilibili 自己的 `label` 是 `时长`）。
   ADR-0001 §4.5 已把这个案例列为「删除跨来源默认翻译前必须先补齐」的具体项。
2. **Bilibili 没有自己的组标题资源。** `packages/bilibili/lib/l10n/bilibili_{en,zh}.arb`
   不含任何 `filterGroup*` 键，所以无法在不借用 YouTube 的前提下显示英文组标题。
3. **未知 key 会显示内部标识。** `localizedGroupLabel` 的兜底是 `group.label`
   （`youtube_localizations_extensions.dart:180`），而 YouTube 三个组的 `label` 默认就是
   key（`upload_date`/`duration`/`feature`），`VideoDurationFilter.label` 是中文。
   任何未命中的组会把内部 key 或写死的中文直接渲染给用户。
4. **`filterGroupLabel` 的签名没有 `sourceId`。** 调用方（`FilterGroupSection`）也没有来源
   作用域，因此无法区分同名 key。

### 4.4 FilterGroup 的复制/转换链（完整追踪）

```text
来源数据源 filters
  └─ BiliVideoSearchRemoteDataSource.filters = [VideoDurationFilter()]
  └─ YoutubeVideoSearchRemoteDataSource.filters = [YoutubeUploadDateFilterGroup(),
                                                    YoutubeDurationFilterGroup(),
                                                    YoutubeFeatureFilterGroup()]

SearchResultBloc.state.filters
  └─ 初始为 defaultFilters（即上面的实例）

FilterBar（app/lib/feature/search/common_widgets/filter_bar.dart:32）
  └─ List<FilterGroup>.of(filters)  // 浅拷贝，仍是原实例

FilterGroupSection（filter_group_section.dart:29-40）
  └─ 按 sealed 类型分派到 _SingleFilterView / _MultiFilterView / _DateRangeView

_SingleFilterView（filter_group_section.dart:69）
  └─ group.copyWith(selection: option)
      └─ 调用 SingleFilterGroup.copyWith（packages/data/lib/src/model/filter_group.dart:35）
          └─ 返回 **SingleFilterGroup**（中立），来源子类类型丢失；key、label、options、
             selection 保留（selection 仍是来源枚举实例）

_MultiFilterView（filter_group_section.dart:104）
  └─ filter.copyWith(selections: newSet) → MultiFilterGroup（中立），同上

ActiveFilterChips（active_filter_chips.dart:77-78,93,109）
  └─ group.copyWith(clear: true) / group.copyWith(selections: …) → 中立副本
  └─ DateRangeFilterGroup(key: group.key, label: group.label, range: defaultRange) → 重建

SearchFilterPreferences（search_filter_preferences.dart:135-156）
  └─ _applySingle / _applyMulti → group.copyWith(...) → 中立副本
```

结论：

- **第一次选择之后，`FilterGroup` 就只剩 `key` + `label` + 选项值可依赖**，具体来源类型
  不再存在。任何按 Dart 类型解析组标题的实现只对「尚未选择过的默认组」有效。
- 解析组标题的稳定输入必须是 **source scope + `group.key`**，不能是运行时类型。
- 持久化与恢复同样产出中立副本，因此恢复后的组标题也只能靠 key 解析。
- `label` 在中立副本中保留，但它对 YouTube 组是内部 key、对 Bilibili 组是中文文案，
  不能作为 fallback 展示（见 §4.3 第 3 条）。

## 5. SortOption

| 类型 | 所属 package | 稳定 `value` | `label` 当前值/语义 | 翻译资源 key | 当前 resolver 分支 | 被数据源暴露？ | 持久化/请求用途 |
|---|---|---|---|---|---|---|---|
| `PhotoOrVideoSearchSort` | `packages/bilibili` | `name`（`totalrank`…`stow`） | 中文显示文案（`综合`…） | `sortTotalRank`…`sortStow` | Bilibili 类型分支（`search_label_provider.dart:31`） | 是（`bili_video_search_remote_data_source.dart:21`） | 持久化 `value`；请求 `order=value` |
| `ArticleSearchSort` | `packages/bilibili` | `name` | **API token**（`totalrank`…），不是显示文案 | `sortTotalRank`…`sortStow` | Bilibili 类型分支（`:32`） | **否** | 请求 `order=name` |
| `LiveRoomSearchSort` | `packages/bilibili` | `name`（`online`/`liveTime`） | 稳定标识 | `sortOnline`/`sortLiveTime` | Bilibili 类型分支（`:33`） | **否**（`bili_live_room_search_remote_data_source.dart:19` 返回空） | 请求 `order=online`/`live_time` |
| `UserSearchSort` | `packages/bilibili` | `name` | 稳定标识（camelCase） | `sortDefault`…`sortLevelAsc` | Bilibili 类型分支（`:34`） | **否**（创作者搜索 `sortOptions` 为空） | 请求 `order`/`order_sort` |
| `YoutubeSearchSort` | `packages/youtube` | `apiValue`（`relevance`/`uploadDate`/`viewCount`/`rating`） | 稳定标识 | `sortRelevance`…`sortRating` | `localizedSortLabel` 的 YouTube 类型分支 | 是（`youtube_video_search_remote_data_source.dart:26`） | 持久化 `value`；请求 `sort=apiValue` + `sortValue` 编码 |

发现：

- `SortOption.label` 的语义同样不统一：Bilibili 部分类型是中文文案，部分类型是 API token；
  YouTube 全部是稳定标识。
- 未注册 resolver 或直接调用 `localizedSortLabel` 时，fallback 是 `option.label`
  （`youtube_localizations_extensions.dart:188`）。当前 `MediaSourceSearchLabelResolver.sortLabel`
  已为 `ArticleSearchSort` 等所有已知类型提供分支，应用内不会走此 fallback；但新增类型若漏
  注册，`label` 是 API token 的类型（如 `ArticleSearchSort.label`）会把内部标识显示给用户，
  违反 ADR-0001 §4.5 第 6 条。
- `ArticleSearchSort` / `LiveRoomSearchSort` / `UserSearchSort` 当前没有任何数据源暴露，
  resolver 里的三个分支是「为未接入能力预留」的死路径；#998 需要明确是保留还是删除。

## 6. Feed / 分区标题

> 历史盘点（#997 之前）。§6.1 的 `feedId` / ARB 映射仍与当前实现一致；
> §6.2 和 §6.4 的解析实现描述已被 #997 的 `SourceLocalizationRegistry`
> 与来源 Adapter 取代，当前行为见
> [`architecture-principles.md`](architecture-principles.md)。

### 6.1 稳定 ID、数据层标题与翻译资源

| 来源 | `feedId` | 数据层 `title`（中文快照） | 数据源 | ARB key（zh / en） | 解析结果 |
|---|---|---|---|---|---|
| Bilibili | `popular` | `热门视频` | `bili_popular_video_feed_remote_data_source.dart:13,16` | `feedTitlePopular`（热门视频 / Popular） | `BilibiliLocalizations.feedTitle('popular')` |
| Bilibili | `ranking` | `排行榜` | `bili_ranking_video_feed_remote_data_source.dart:13,16` | `feedTitleRanking`（排行榜 / Ranking） | 同上 |
| Bilibili | `live` | `直播` | `bili_feed_remote_data_source.dart:18,21` | `feedTitleLive`（直播 / Live） | 同上 |
| YouTube | `live` | `直播` | `youtube_discovery_video_feed_remote_data_source.dart:83,86` | `feedTitleLive`（直播 / Live） | `YoutubeLocalizations.feedTitle('live')` |
| YouTube | `gaming` | `游戏` | 同上 `:106,109` | `feedTitleGaming`（游戏 / Gaming） | 同上 |
| YouTube | `podcasts` | `播客` | 同上 `:129,132` | `feedTitlePodcasts`（播客 / Podcasts） | 同上 |

### 6.2 解析契约

`FeedTitleResolver.resolve(context, sourceId:, feedId:, fallback:)`
（`app/lib/feature/home/feed_title_resolver.dart:9-16`）：

- （#997 前的实现）组合根按 `sourceId` 字符串分发：`'bilibili'` →
  `biliL10n.feedTitle(feedId)`，`'youtube'` → `youtubeL10n.feedTitle(feedId)`，
  其他来源 → `fallback`（`app/lib/providers/feed_title_provider.dart:14-23`）。
  当前实现改为 `SourceLocalizationRegistry` 按 `sourceId` 查找 Adapter，再由
  Adapter 调用来源包的 `feedTitle(feedId)`。
- 来源包内 `feedTitle(feedId)` 对未知 `feedId` 返回 `null`，由调用方回退到数据层标题
  （`bilibili_localizations_extensions.dart:30-36`、`youtube_localizations_extensions.dart:26-30`）。
- 没有注册解析器时使用 `fallbackFeedTitleResolver`，原样返回数据层标题
  （`feed_title_resolver.dart:19-28`）。

### 6.3 UI 调用点与持久化

| 文件:行 | 用法 |
|---|---|
| `app/lib/feature/home/home_screen.dart:78-86` | 顶栏 Feed tab 标签（`feedId` 取 `filter.rawId`） |
| `app/lib/feature/home/home_screen.dart:185,191` | 区块标题（video / live section） |
| `app/lib/feature/home/home_config_editor_screen.dart:219` | 配置页每一行的标签 |
| `app/lib/routing/router.dart:301,340` | 把 `feedTitleResolver` 注入 `HomeScreen` / `HomeConfigEditorScreen` |
| `app/lib/feature/home/home_config.dart:267,276` | 用 `feed.title` 初始化 `HomeTabConfig.label` |
| `app/lib/feature/home/home_state.dart:134,141` | 无配置时用 `section.title` 生成 tab 标签 |

持久化：`PreferencesKey.homeConfig`（`app/lib/datastore/preferences_data_source.dart:158`）
存 `HomeTabConfig{id,label,isVisible,sortOrder}`（`app/lib/feature/home/home_config.dart:12-49`）。
`label` 是**数据层中文标题的快照**，不跟随 Locale；展示时统一经过 resolver 覆盖
（`home_screen.dart:34-43` 的注释与 `:185`）。这是「稳定 ID 与显示文案分离」已落地的部分。

### 6.4 发现

1. **`feedId` 是稳定标识，标题不是。** 数据层 `title` 与持久化 `label` 都是中文快照；
   英文界面依赖 resolver 覆盖。若某个 Feed 没有 ARB 条目（例如新增 Feed 只加了数据源），
   英文界面会退回中文快照。resolver 级 fallback 已有测试覆盖
   （`feed_title_localization_test.dart` 的 `falls back to the data title for unknown feeds`）；
   未覆盖的是端到端渲染：HomeScreen / 配置页在英文 Locale 下渲染一个「有数据源但无 ARB
   条目」的 Feed。
2. **`FeedTitleResolver` 与 `SearchLabelResolver` 是两套注册机制。** 前者靠构造函数/路由注入，
   后者靠 Provider。ADR-0001 §4.4 要求「不要保留两个互不相干的本地化注册系统」；当前
   两个 facade 可以并存，但底层注册入口需要统一（ADR 允许「是否共享底层 Registry 是实现选择」）。
3. **来源 delegate 缺失会崩溃，不会安全回退。** `biliL10n` / `youtubeL10n` 在
   `Localizations.of` 返回 `null` 时先 `assert` 再 `l10n!`
   （`bilibili_localizations_extensions.dart:10-18`、`youtube_localizations_extensions.dart:11-18`）。
   debug 下断言失败，release 下 `!` 抛 `TypeError`。ADR-0001 §4.3 已把这个缺口列为必须由迁移
   测试覆盖的项。
4. **来源名没有进入 Feed 标题机制。** Feed 标题按 sourceId 分发，来源名却仍渲染静态字符串；
   两者是同一类「来源拥有的用户可见文案」，当前只有一半接入了按来源解析。

现状（#997 后）：Feed 标题、搜索标签与来源名称共用 `SourceLocalizationRegistry`
作为注册入口；来源 delegate 未注册时 `BilibiliLocalizations.of` /
`YoutubeLocalizations.of` 返回 null，Adapter 回退到来源备用 Locale；来源名称由
`SourceNameResolver` 按 `sourceId` 解析。上述第 3–4 条已不再是当前实现；
第 2 条的底层来源注册入口虽已统一到该 Registry，但两个 resolver facade
仍分别通过路由构造注入与 Provider 提供。

## 7. ARB 资源清单

### 7.1 Bilibili（`packages/bilibili/lib/l10n/`）

- `l10n.yaml`：`template-arb-file: bilibili_zh.arb`，`output-class: BilibiliLocalizations`。
  生成类的 `supportedLocales` 是 `en`、`zh`，`isSupported` 只接受这两个 languageCode
  （`lib/l10n/localization_file/bilibili_localizations.dart:96-99,342-343`）。
- 键分组（en/zh 键完全一致）：
  - 来源名称：`sourceName`
  - Feed 标题：`feedTitlePopular`、`feedTitleRanking`、`feedTitleLive`
  - 创作者受众数量：`followersCount`（`{count} 粉丝` / `{count} followers`）
  - 时长选项：`videoDurationAll`、`videoDurationUnder10Min`、`videoDuration10To30Min`、
    `videoDuration30To60Min`、`videoDurationOver60Min`
  - 用户类型：`userTypeAll`、`userTypeUp`、`userTypeNormal`、`userTypeVerified`
  - 专栏分类：`articleCategoryAll/Animation/Games/Movies/Life/Interests/LightNovels/Technology`
  - 相册分类：`photoCategoryAll/Artists/Photography`
  - 排序：`sortTotalRank`、`sortAttention`、`sortClick`、`sortDm`、`sortPubDate`、`sortScores`、
    `sortStow`、`sortOnline`、`sortLiveTime`、`sortDefault`、`sortFansDesc`、`sortFansAsc`、
    `sortLevelDesc`、`sortLevelAsc`
  - **缺失**：任何 `filterGroup*` 组标题键（见 §4.3）。
- `bilibili_en.arb` 只有键值对，没有 `@key` 描述；`bilibili_zh.arb` 有描述。不影响运行时，
  但新增键时两边的描述约定不一致。

### 7.2 YouTube（`packages/youtube/lib/l10n/`）

- `l10n.yaml`：`template-arb-file: youtube_zh.arb`，`output-class: YoutubeLocalizations`。
  生成类 `supportedLocales` 为 `en`、`zh`，`isSupported` 同上
  （`lib/l10n/localization_file/youtube_localizations.dart:96-99,300-301`）。
- 键分组：
  - 来源名称：`sourceName`
  - 组标题：`filterGroupUploadDate`、`filterGroupDuration`、`filterGroupFeature`
  - 排序：`sortRelevance`、`sortUploadDate`、`sortViewCount`、`sortRating`
  - 上传时间：`uploadDateLastHour/Today/ThisWeek/ThisMonth/ThisYear`
  - 时长：`durationUnder3Minutes`、`duration3To20Minutes`、`durationOver20Minutes`
  - 特性：`featureLive/4K/HD/Subtitles/CreativeCommons/3D/360/HDR`
  - 内容类型：`contentTypeVideo/Channel/Playlist/Movie`（当前无 UI 消费，见 §3.1）
  - Feed 标题：`feedTitleLive/Gaming/Podcasts`
  - 创作者受众数量：`subscribersCount`（`{count} 订阅者` / `{count} subscribers`）

### 7.3 App ARB 中的来源相关键

| key | en | zh | 归属判断 |
|---|---|---|---|
| `sourceNoRecommendations` | `No recommendations available from {p1}` | `{p1} 暂无可用推荐` | App 通用句式，`{p1}` 传入的是未本地化的来源名 |
| `sourceLabel` | `Source: {p1}` | `来源：{p1}` | App 通用句式，`{p1}` 传入未本地化来源名 |

受众数量文案曾是这里的越界项：`subscribersCount`（Bilibili 语义）与
`youtubeSubscribersCount` 两个 key 由 `app/lib/l10n/source_labels.dart` 按
`sourceId == 'youtube'` 选择。**#1142 已移除该分支**：两个 key 删除，术语改由来源包拥有
（`bilibili` 的 `followersCount`、`youtube` 的 `subscribersCount`），经
`SourceLocalizationAdapter.audienceCountLabel` 与 `CreatorAudienceCountResolver` 解析；
未注册或未提供该文案的来源只显示格式化数量，不借用任何平台的术语。

## 8. 本地化调用者与渲染路径

| 渲染点 | 文件:行 | 解析入口 | 无 resolver 时的 fallback |
|---|---|---|---|
| 排序下拉 | `app/lib/feature/search/common_widgets/sort_bar.dart:16,24` | `SearchLabelResolver.sortLabel` | `option.label` |
| 过滤器组标题 | `app/lib/feature/search/common_widgets/filter_group_section.dart:17,24` | `filterGroupLabel` | `group.label` |
| 单选选项 | `filter_group_section.dart:55,64` | `filterOptionLabel` | `option.label` |
| 多选选项 | `filter_group_section.dart:85,94` | `filterOptionLabel` | `option.label` |
| 活跃筛选 chip | `app/lib/feature/search/common_widgets/active_filter_chips.dart:57,74,91` | `filterOptionLabel` | `option.label` |
| 首页 Feed tab | `app/lib/feature/home/home_screen.dart:78-86` | `FeedTitleResolver.resolve` | 数据层 `title` |
| 首页区块标题 | `home_screen.dart:185,191` | 同上 | 同上 |
| 配置页 Feed 行 | `home_config_editor_screen.dart:219` | 同上 | 持久化 `label` |
| 来源选择器 | `app/lib/ui/media_source_selector.dart:43` | 无 | 硬编码 `name` |
| 库页来源标签 | `local_library_screen.dart:197,1029,1658`、`media_library_screen.dart:481,616` | 无 | 硬编码 `name` / 内部 `sourceId` |
| 创作者受众数量 | `ui/search/creator_profile_item.dart`、`feature/space/widgets/creator_profile_header.dart`、`feature/video/common_widgets/info/creator_profile_section.dart` | `CreatorAudienceCountResolver.audienceCountLabel` | 格式化数量本身（不带平台术语） |

`context.read<SearchLabelResolver?>()` 允许为 null，所以缺少 Provider 时 UI 不会崩，
而是显示中立 `label`——这掩盖了「未注册来源」与「未注册 resolver」两种情况（推断：
这也意味着 #997 的注册缺失不会以异常形式暴露，只会静默退化成内部 key）。

## 9. 持久化与恢复路径

| 存储 | 键 | 内容 | 是否含翻译文本 |
|---|---|---|---|
| 搜索筛选/排序 | `PreferencesKey.searchFilters`（`SEARCH_FILTERS`，`preferences_data_source.dart:297`） | `{sourceId: {'sort': value, 'filters': {groupKey: optionValue}}}`（`search_filter_preferences.dart:104-118`） | 否：只写 `SortOption.value` / `FilterOption.value` / `FilterGroup.key` |
| 首页配置 | `PreferencesKey.homeConfig`（`HOME_CONFIG`，`:158`） | `sources[sourceId].tabs[{id,label,isVisible,sortOrder}]` | **是（数据层中文快照）**：`label` 是 `feed.title`，不是 resolver 结果 |
| 当前来源 | `PreferencesKey.sourceId`（`SOURCE_ID`，`:150`） | 调用方传入的 source ID（`setSourceId` 原样写入；读取时 `MediaSourceCatalog.find` 才做 trim/lowercase） | 否 |
| 路由参数 | `source` query/route 参数 | source ID | 否 |
| 播放列表/媒体记录 | 本地库表 | `sourceId`、数据层标题 | 否（业务标题，不是 UI 翻译） |

结论与风险：

- 搜索筛选与排序**只持久化稳定标识**，符合 ADR-0001 §4.2。恢复时用
  `group.options` 中的当前选项重新映射（`_applySingle`/`_applyMulti`），服务端换选项不会把
  旧值当合法值。
- 首页 `label` 是中文快照而非翻译结果；它之所以不是「把翻译写进数据库」，是因为显示前
  一定经过 `FeedTitleResolver`。但 schema 要求 `label` 非空
  （`home_config.dart:27-29`），如果 #999 想让标题完全由来源解析，需要决定是保留该字段作为
  中性 fallback，还是做一次数据迁移。**当前没有迁移方案，属于待人工决策项。**
- 恢复路径会产出中立 `FilterGroup` 副本（§4.4），所以恢复后的组标题必须能按 key 解析。

## 10. Locale 行为

- App 的 `supportedLocales` 首位是 `Locale('zh','CN')`，`localeResolutionCallback` 对不支持
  的语言回退到首位（`app/lib/app.dart:86-99`）。因此运行时默认渲染 `app_zh.arb`；系统语言
  为 `en` 时渲染英文。
- 两个来源 delegate 只接受 `en` / `zh`（§7.1、§7.2），而 App 的 resolution 只会产出
  `zh_CN`、`en`、`zh`，所以当前不会出现「来源 delegate 不支持当前 Locale」的情况。
- 所有解析入口都在 build 期从 `BuildContext` 读取：`SortBar`、`FilterGroupSection`、
  `ActiveFilterChips` 每次 build 调 `context.read<SearchLabelResolver?>()` 并立即求值；
  `FeedTitleResolver.resolve` 接收当前 `context`；来源名直接从静态字段读取（**不随 Locale
  变化**，这是缺陷而非缓存问题）。
- 没有发现把本地化字符串缓存在数据源实例、静态字段或 `late final` 中的路径（检索了
  `localizedLabel(`、`labelWithL10n(`、`feedTitle(` 的全部调用点）。
- Locale 相关渲染已有测试覆盖，但每个 Locale 都是独立挂载宿主：
  `app/test/feature/home/feed_title_localization_test.dart`（en/zh 下 Feed tab、配置页、
  resolver 直接调用）、`app/test/providers/media_sources_provider_test.dart`（en/zh 下
  Bilibili/YouTube 搜索标签）。**未覆盖**在保留页面状态与数据源实例的情况下原地切换 Locale
  （ADR-0001 §8 的要求），已列入 §13 缺口。来源名称没有对应测试，因为没有解析入口。

## 11. 未知 / 缺失翻译的现有 fallback 行为

| 场景 | 当前行为 | 位置 | 问题 |
|---|---|---|---|
| 未注册 `SearchLabelResolver` | 显示 `option.label` / `group.label` / `sort.label` | `sort_bar.dart:24`、`filter_group_section.dart:24,64,94`、`active_filter_chips.dart:74,91` | 中立 label 有时是中文、有时是内部 key（§3.1、§4.2、§5） |
| 未知 `FilterOption` 类型 | `option.label` | `youtube_localizations_extensions.dart:164` | 同上 |
| 未知 `FilterGroup` key | `group.label` | `youtube_localizations_extensions.dart:180` | YouTube 组的 label 默认等于 key |
| 未知 `SortOption` 类型（新增类型或直接调用辅助函数） | `option.label` | `youtube_localizations_extensions.dart:188` | 当前所有已知类型都有 resolver 分支；新增类型漏注册时，`label` 是 API token 的类型会泄漏内部标识 |
| Bilibili 组标题 | 借用 YouTube `filterGroupDuration` | `search_label_provider.dart:27` | 跨来源借用翻译；中文文案与 Bilibili 自己的 `时长` 不一致 |
| 未注册来源（Feed 标题） | 调用方 `fallback`（数据层中文标题） | `feed_title_provider.dart:22` | 安全，但英文界面显示中文 |
| 未知 `feedId` | 调用方 `fallback` | 来源包 `feedTitle(feedId)` 返回 `null` | 安全 |
| 来源 delegate 未注册 | `assert` 后 `l10n!`，release 抛 `TypeError` | 两个来源的 `BuildContextX` extension | 不安全，ADR 已列为缺口 |
| 库页找不到来源定义 | 显示内部 `sourceId` | `local_library_screen.dart:1029` | 把机器标识展示给用户 |
| 来源名 | 无 fallback 概念：静态字符串 | `bili.dart:82`、`youtube.dart:31`、`media_sources_provider.dart:85-88` | 不随 Locale 变化 |

## 12. 推荐解析输入设计（供 #997 使用）

依据 ADR-0001 §4.3–§4.5，最小可行输入是：

```text
resolve(sourceId, capability, stableKey, BuildContext, {fallback})
  capability ∈ { sourceName, filterOption, filterGroup, sort, feedTitle }
  stableKey  ∈ FilterOption.value | FilterGroup.key | SortOption.value | feedId
  filterOption 的 stableKey 必须与 FilterGroup.key 一起传入：选项值只在
  (sourceId, groupKey) 内唯一，跨组不保证（Bilibili `UserType` 用 `'0'`…`'3'`，
  与按序号编码的新组会撞值）
  fallback 仅 feedTitle / sourceName 需要：来源或 feedId 未注册时原样返回
```

要点：

1. **来源作用域显式传入。** 搜索页已经持有 `widget.source`（`search_result_screen.dart:184`），
   但 `SortBar` / `FilterGroupSection` / `ActiveFilterChips` 没有接收它；需要从
   `SearchResultScreen` 逐层传入或通过 InheritedWidget/Provider 注入，不能靠具体类型推断。
2. **组标题用 key，不用类型。** §4.4 证明第一次选择后只剩 key 可用。
3. **FilterOption 的查找限定在 `(sourceId, groupKey)` 命名空间内。** Bilibili 与 YouTube 都有
   `duration` 组，但选项值命名空间不同（Bilibili `below10Minutes`，YouTube `under4Minutes`）；
   同一来源内不同组之间也不保证值唯一，`UserType` 的 `'0'`…`'3'` 就是按序号编码、可能与
   新组撞值的例子。
4. **来源名称与 Feed 标题共用注册入口。** 当前 Feed 标题按 sourceId 分发、来源名没有解析，
   两套入口需要收敛到同一来源注册定义（Adapter + delegate 配套，ADR §4.4）。
5. **fallback 是调用方参数，不是解析器猜测。** Feed 标题在 `sourceId` 或 `feedId` 未注册时
   必须原样返回调用方传入的 `fallback`（当前 `MediaSourceFeedTitleResolver` 已如此）；
   搜索标签没有 fallback 参数，迁移时需要显式决定缺翻译时的返回契约（ADR §4.5 第 6 条）。
6. **fallback 以「单条文案是否取得有效译文」为单位。** 当前实现只判断「组/选项类型是否命中」，
   不判断译文是否为空；迁移时按 ADR §4.5 的 1–7 步实现。
7. **Bilibili 必须先补齐组标题资源**（至少 `filterGroupDuration` 中英文），否则删除
   YouTube 默认翻译器后英文界面会退回中文或 key（ADR §4.5 明确要求）。

## 13. 迁移文件清单（精确路径）

来源包：

- `packages/bilibili/lib/l10n/bilibili_zh.arb`、`bilibili_en.arb`：新增 `filterGroup*`；
  决定 `ArticleCategory` / `PhotoCategory` 键去留。
- `packages/bilibili/lib/src/extensions/bilibili_localizations_extensions.dart`：来源名解析、
  组标题解析、`feedTitle` 契约。
- `packages/bilibili/lib/src/search/search_filter.dart`：`VideoDurationFilterOption.label`、
  `VideoDurationFilter.label`、`UserType.label` 的语义。
- `packages/bilibili/lib/src/search/sort.dart`：`ArticleSearchSort` / `PhotoOrVideoSearchSort` /
  `LiveRoomSearchSort` / `UserSearchSort` 的 `label`。
- `packages/bilibili/lib/src/bili.dart`：`MediaSource.name`。
- `packages/bilibili/lib/src/data/source/search/bili_video_search_remote_data_source.dart`：
  `_durationParam` 的类型 switch（#998 前置）。
- `packages/youtube/lib/l10n/youtube_{zh,en}.arb`、`src/extensions/youtube_localizations_extensions.dart`、
  `src/search/search_filter.dart`、`src/search/sort.dart`、`src/youtube.dart`：同上。

中立模型（只读评估，改动属 #998）：

- `packages/data/lib/src/model/filter_group.dart`：`FilterGroup.label` / `FilterOption.label`
  的语义与 `copyWith` 行为。
- `packages/data/lib/src/model/sort_option.dart`：`SortOption.label`。

App：

- `app/lib/feature/search/search_label_resolver.dart`：接口是否接收 `sourceId`。
- `app/lib/providers/search_label_provider.dart`：改为注册表分发。
- `app/lib/providers/feed_title_provider.dart`、`app/lib/feature/home/feed_title_resolver.dart`：
  统一注册入口与 fallback 顺序。
- `app/lib/providers/media_sources_provider.dart`：`MediaSourceDefinition.name`、
  `sourceLocalizationsDelegates`、来源注册定义。
- `app/lib/main.dart`、`app/lib/routing/router.dart`：注册/注入方式。
- `app/lib/ui/media_source_selector.dart`、`app/lib/feature/home/home_screen.dart`、
  `app/lib/feature/home/home_config_editor_screen.dart`、
  `app/lib/feature/media_library/local_library_screen.dart`、
  `app/lib/feature/media_library/media_library_screen.dart`：来源名渲染点。
- `app/lib/feature/search/common_widgets/{sort_bar,filter_group_section,active_filter_chips}.dart`：
  传入来源作用域。
- `app/lib/l10n/source_labels.dart`、`app/lib/l10n/app_.arb`、`app_zh.arb`：
  `youtubeSubscribersCount` 的去留。
- `app/lib/feature/search/search_filter_preferences.dart`：确认仍只写稳定标识。
- `app/lib/feature/home/home_config.dart`：`HomeTabConfig.label` 的 schema 决策。

测试（供 #1000 使用）：

- `app/test/providers/media_sources_provider_test.dart`（现有：来源标签 en/zh、import 边界）
- `app/test/feature/home/feed_title_localization_test.dart`（现有：Feed 标题 en/zh、未知 feed fallback）
- `app/test/feature/filter_bar_test.dart`、`app/test/feature/search/search_result_screen_filters_test.dart`
  （现有：过滤器交互）
- `packages/bilibili/test/l10n_test.dart`、`packages/youtube/test/youtube_test.dart`
  （现有：来源包逐条 en/zh）
- 缺口：来源名解析、组标题按 sourceId 隔离、重复注册、缺失 delegate 的安全回退、
  组中立副本后的解析、未知 key 不显示内部标识、Feed 无 ARB 条目的端到端渲染（§6.4）、
  保留页面状态与数据源实例时的运行时 Locale 切换（§10）。

## 14. 必须保持兼容的 API / 数据字段

| 类别 | 值 | 证据 |
|---|---|---|
| 来源 ID | `bilibili`、`youtube` | `bili.dart:79`、`youtube.dart:28`、`media_sources_provider.dart:85-88` |
| 组 key | `duration`（两来源共用）、`upload_date`、`feature` | `search_filter.dart:4-7`、`bilibili/.../search_filter.dart:28-29` |
| Bilibili 时长选项值 | `allDuration`、`below10Minutes`、`tenTo30Minutes`、`thirtyTo60Minutes`、`above60Minutes` | `bilibili/.../search_filter.dart:5-9` |
| YouTube 时长选项值 | `under4Minutes`、`fourTo20Minutes`、`over20Minutes`（旧名） | `youtube/.../search_filter.dart:67-83` |
| YouTube 上传时间/特性/内容类型选项值 | 见 §3.1 的 `value` 列 | 同上 |
| 排序值 | Bilibili `name`；YouTube `apiValue` | `bilibili/.../sort.dart`、`youtube/.../sort.dart:23-26` |
| Feed ID | `popular`、`ranking`、`live`、`gaming`、`podcasts` | §6.1 |
| 持久化结构 | `SEARCH_FILTERS` 的 `{sourceId:{sort,filters}}`；`HOME_CONFIG` 的 `tabs[{id,label,...}]`；`SOURCE_ID` | §9 |
| 请求参数 | Bilibili `order`/`duration`；YouTube `sort`/`uploadDate`/`duration`/`features` 编码 | §3.3 |

迁移不得改变上表任何值，也不得把翻译文案写入持久化或请求参数。

## 15. 分阶段建议与依赖

| 阶段 | Issue | 本清单对应的输入 | 依赖 / 阻塞 |
|---|---|---|---|
| A | #998 前置小步 | 补齐 Bilibili `filterGroupDuration`（中英）与测试；把 `_durationParam` 改为按 `FilterOption.value` 查表（不是 ADR 合规要求，而是 #998 替换选项实例时的硬前置）；修正库页 `sourceId` 兜底 | 无（可独立先做） |
| B | #997 注册表 | §2 来源名、§3/§4/§5 稳定标识、§8 调用者、§12 输入设计、§13 文件清单 | 依赖 A 的组标题资源，否则不能删除 YouTube 默认翻译器 |
| C | #998 label 语义 | §3.1、§4.2、§5 的 label 语义表；§4.4 复制链 | 依赖 B 的 sourceId 分发；同时决定 `Category` 类型与死分支去留 |
| D | #999 Feed/分区标题 | §6；§9 的 `HomeTabConfig.label` 决策 | 依赖 B 的注册入口；需要人工确认 schema 方案 |
| E | #1000 护栏 | §11 fallback 表、§13 测试缺口 | 依赖 B/C/D 的接口形态稳定 |

顺序理由：

- A 先做是因为「删除跨来源默认翻译器」的验收要求 Bilibili 先拥有自己的组标题（ADR §4.5），
  而 `_durationParam` 的类型依赖是 #998 中立化的硬前置。
- B 是所有后续阶段的分发基础；来源名与搜索标签共用同一注册入口后，C/D 才有稳定的解析输入。
- C 与 D 可以并行，但都依赖 B；C 会影响 `FilterGroup.label` 的 fallback，D 会影响
  `HomeTabConfig.label` 的 schema，两者都在 §14 的兼容清单内。
- E 最后做，因为护栏要断言 B/C/D 落地后的接口与 fallback 行为。

## 16. 检索范围与「未发现」声明

已检索并确认**没有**其他来源专属文案的路径：

- 在 `app/lib` 全文搜索 `localizedSourceName`、`localizedName`、`localizedLabel`、
  `labelWithL10n`、`localizedOptionLabel`、`localizedGroupLabel`、`localizedSortLabel`、
  `feedTitle(`、`.label`、`MediaSourceDefinition`，逐个核对调用点。
- `app/lib/l10n/app_.arb` / `app_zh.arb` 全部条目（794 个，含 `@` 元数据）扫描 `YouTube|Bilibili|哔哩|B站`：
  只有 `youtubeSubscribersCount` 一个来源专属键（§7.3）。
- 订阅动态页（`app/lib/feature/feed/`）除复用 `MediaSourceSelector`（§2.2 已计入）外，没有额外的
  来源专属文案渲染点；渠道名来自数据层业务字段，不属于本清单。
- `ArticleCategory` / `PhotoCategory` 没有数据源或 UI 消费其本地化 extension；只有
  `packages/bilibili/test/l10n_test.dart` 覆盖（§3.2）。
- `YoutubeContentTypeFilterOption` 的本地化 label 没有 UI 消费；它只作为
  `YoutubeVideoSearchParams` 的固定 `contentType` 使用（§3.1）。
- `DateRangeFilterGroup` 没有来源实现，只有中立 UI 支持（§4.2）。

未覆盖 / 需要人工确认：

- 没有运行测试，无法给出「当前测试是否通过」的结论。
- 没有检查 Flutter 版本升级对 ARB 生成代码的影响（不属于本 Issue）。
- 没有评估把 `youtubeSubscribersCount` 迁回 YouTube 包所需的接口形状；它涉及「受众计数
  单位」这一来源能力，建议单独开 Issue，不在 #997–#999 中顺手做。

## 17. 待人工决策项

1. **Bilibili 中文来源名**：ARB 是 `哔哩哔哩`，当前 UI 显示 `Bilibili`。迁移后中文界面
   会变成 `哔哩哔哩`，需要产品确认这是预期变化。
2. **`HomeTabConfig.label` schema**：保留为中性 fallback（数据层中文快照），还是改为纯
   `feedId` + 解析（需要数据迁移与 `fromJson` 兼容策略）。
3. **`youtubeSubscribersCount` 归属**：迁回 `packages/youtube` 需要定义「受众计数标签」
   能力；若决定保留在 App ARB，需要在 ADR 或 `docs/architecture-principles.md` 登记为例外，
   否则规则与实际实现继续漂移。
4. **死分支去留**：`UserType`、`ArticleSearchSort`、`LiveRoomSearchSort`、`UserSearchSort`、
   `ArticleCategory`、`PhotoCategory`、`YoutubeContentTypeFilterOption` 的本地化能力当前
   无消费方。删除会缩小来源包 API；保留则要求 #998 给它们定义稳定 key 语义。
5. **`FilterGroup.label` / `FilterOption.label` 是否移除**：移除会改动 `packages/data`
   公共模型与 `FilterBar`/`ActiveFilterChips` 的 fallback，需要确认兼容策略。
