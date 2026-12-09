# ypi API 包规范

本文件只记录 `packages/youtube/ypi` 的平台特有规则。通用 API 子包边界、DTO、fixture 与测试要求以 [`packages/AGENTS.md`](../../AGENTS.md) 为准；本文件仅补充 YouTube InnerTube 端点事实和平台差异。发生冲突时，通用规则由父级文档维护，平台特有事实以本文件为准。根目录通用规则见 [`AGENTS.md`](../../../AGENTS.md)。

## 范围与依赖

- `ypi` 的目标边界是纯 Dart YouTube InnerTube 网络包，不依赖任何 workspace 包，也不依赖 Flutter SDK。
- `ypi` 不得返回或接收外层领域模型、分页状态或 continuation 状态；这些由 `packages/youtube` 适配层负责。
- `lib/ypi.dart` 只导出正式 service、网络 DTO、typed exception 和客户端配置；parser、fixture、tool 和测试代码保持内部。
- InnerTube 是 YouTube 客户端使用的内部协议，不是官方公开 SDK；来源以实际请求、响应 fixture 和可复核开源实现为准。

## 已确认的来源与端点

| Endpoint | Method / Path | 请求/鉴权 | 来源 | Fixture | 实测日期 |
|---|---|---|---|---|---|
| 视频搜索 | `POST https://www.youtube.com/youtubei/v1/search` | InnerTube client context；当前实现不要求登录 | [InnerTube 开源实现](https://github.com/LuanRT/YouTube.js) | `testing/search_video.json` | 已有原始 fixture；抓取日期未记录 |
| 频道搜索 | `POST https://www.youtube.com/youtubei/v1/search` | InnerTube client context；当前实现不要求登录；频道筛选结果也可能包含 `lockupViewModel` 播放列表条目 | [InnerTube 开源实现](https://github.com/LuanRT/YouTube.js) | `testing/search_channel.json` | 2026-10-11（WEB 2.20230818.00.00；探针与落盘响应统计见 testing/README.md） |
| 播放列表搜索 | `POST https://www.youtube.com/youtubei/v1/search` | InnerTube client context；当前实现不要求登录；结果以 `lockupViewModel` 返回，`contentId` 为 `PL` 前缀 | [PipePipe / InnerTube 开源实现](https://github.com/InfinityLoop1308/PipePipe) | `testing/search_playlist.json` | 2026-09-30 |
| 频道浏览 | `POST https://www.youtube.com/youtubei/v1/browse` | InnerTube client context；当前实现不要求登录；视频 tab 的条目以 `richItemRenderer.content.lockupViewModel` 返回，channel ID 取自 `metadata.channelMetadataRenderer.externalId`，频道句柄取自同一 renderer 的 `vanityChannelUrl` 路径（如 `http://www.youtube.com/@RickAstleyYT`） | [PipePipe / InnerTube 开源实现](https://github.com/InfinityLoop1308/PipePipe) | `testing/browse.json` + `testing/browse_continuation.json` | 2026-10-01 |
| 播放列表浏览 | `POST https://www.youtube.com/youtubei/v1/browse` | InnerTube client context；当前实现不要求登录；使用 `browseId=VL<playlistId>` 请求播放列表页面 | [PipePipe / InnerTube 开源实现](https://github.com/InfinityLoop1308/PipePipe) | `testing/browse_playlist.json` | 2026-09-30 |
| 视频 Watch Next | `POST https://www.youtube.com/youtubei/v1/next` | InnerTube client context；当前实现不要求登录；主信息在 `twoColumnWatchNextResults` 的 `videoPrimaryInfoRenderer` / `videoSecondaryInfoRenderer`，续页条目走 `onResponseReceivedActions[].appendContinuationItemsAction.continuationItems` | [PipePipe / InnerTube 开源实现](https://github.com/InfinityLoop1308/PipePipe) | `testing/watch_next.json`（`videoId=dQw4w9WgXcQ`）+ `testing/watch_next_foreign_cards.json`（`videoId=jNQXAC9IVRw`，简介含其他视频预览卡片） | 2026-10-03（`watch_next.json`）/ 2026-11-30（`watch_next_foreign_cards.json`） |
| 视频评论 | `POST https://www.youtube.com/youtubei/v1/next` | InnerTube client context；当前实现不要求登录；使用 Watch Next 返回的 comment continuation token 请求，评论条目以 `commentThreadRenderer` / `commentViewModel` 返回 | [PipePipe / InnerTube 开源实现](https://github.com/InfinityLoop1308/PipePipe) | `testing/comments.json` | 2026-10-03 |
| 视频 Player 播放器 | `POST https://www.youtube.com/youtubei/v1/player` | InnerTube client context；当前实现不要求登录；player 默认使用 IOS client（`X-YouTube-Client-Name: 5`），`adaptiveFormats` 直接携带 `url`，并返回 `hlsManifestUrl`；WEB client 现在只返回 SABR 元数据 | [PipePipe / InnerTube 开源实现](https://github.com/InfinityLoop1308/PipePipe) | `testing/player.json`（`videoId=dQw4w9WgXcQ`） | 2026-11-21（IOS 20.10.4；`status=OK`，27 条带 `url` 的 adaptive format，含 1080P/2160P） |
| 搜索建议 | `GET https://suggestqueries.google.com/complete/search` | 公共请求 | [Google Suggest](https://suggestqueries.google.com/complete/search) | `testing/search_suggest.json` | 已有原始 fixture；抓取日期未记录 |
| 首页推荐 | `POST https://www.youtube.com/youtubei/v1/browse` | InnerTube client context；**登录门控**：匿名 session 返回 200 但只有 `feedNudgeRenderer`（提示先搜索/观看以生成推荐），无 `videoRenderer` / `gridVideoRenderer`；当前项目不实现登录，该端点实际不可用 | [PipePipe / InnerTube 开源实现](https://github.com/InfinityLoop1308/PipePipe) | `testing/home_feed.json`（negative：匿名空 feed） | 2026-10-04 |
| 链接解析 | `POST https://www.youtube.com/youtubei/v1/navigation/resolve_url` | InnerTube client context；当前实现不要求登录；请求体 `url`（必填），Shorts 走 `reelWatchEndpoint` | [PipePipe / InnerTube 开源实现](https://github.com/InfinityLoop1308/PipePipe) | `testing/resolve_url.json` | 2026-11-25 |
| 直播目录（Live tab） | `POST https://www.youtube.com/youtubei/v1/browse`（`browseId=UC4R8DWoMoI7CAwX8_LjQHig`） | InnerTube client context；当前实现不要求登录；请求体 `browseId`（首页）或 `continuation`（续页）；条目为 `richGridRenderer` → `richItemRenderer` → `videoRenderer`。YouTube 综合 Trending（`FEtrending`）对匿名客户端返回 `INVALID_ARGUMENT`，因此本端点只覆盖直播目录，不冒充综合热门 | [PipePipe / InnerTube 开源实现](https://github.com/InfinityLoop1308/PipePipe) | `testing/live_directory.json` | 2026-11-25 |
| 游戏热门 | `POST https://www.youtube.com/youtubei/v1/browse`（`browseId=UCOpNcN46UbXVtpKMrmU4Abg`，`params=Egh0cmVuZGluZw==`） | InnerTube client context；当前实现不要求登录；请求体 `params` 选择 trending tab，续页只带 `continuation`；条目为 `gridRenderer` → `gridVideoRenderer`，byline 在 `shortBylineText`（不是 `ownerText`） | [PipePipe / InnerTube 开源实现](https://github.com/InfinityLoop1308/PipePipe) | `testing/trending_gaming.json` | 2026-12-01 |
| 热门播客单集 | `POST https://www.youtube.com/youtubei/v1/browse`（`browseId=FEpodcasts_destination`，`params=qgcCCAM=`） | InnerTube client context；当前实现不要求登录；请求体 `params` 选择 popular 页，续页只带 `continuation`；条目为 `richGridRenderer` → `richItemRenderer` → `videoRenderer`，带 `lengthText` | [PipePipe / InnerTube 开源实现](https://github.com/InfinityLoop1308/PipePipe) | `testing/trending_podcasts.json` | 2026-12-01 |
| YouTube Music 搜索建议 | `POST https://music.youtube.com/youtubei/v1/music/get_search_suggestions` | WEB_REMIX（`X-YouTube-Client-Name: 67`）；公共请求；请求体 `input`（必填） | [PipePipe / InnerTube 开源实现](https://github.com/InfinityLoop1308/PipePipe) | `testing/music_suggest.json` | 2026-11-25 |
| YouTube Music 搜索 | `POST https://music.youtube.com/youtubei/v1/search` | WEB_REMIX（`X-YouTube-Client-Name: 67`）；公共请求；请求体 `query`（必填），可选 `params`（筛选 token）或 `continuation`；条目为 `musicResponsiveListItemRenderer` | [PipePipe / InnerTube 开源实现](https://github.com/InfinityLoop1308/PipePipe) | `testing/music_search.json` | 2026-11-25 |

不得使用第三方聚合 API 或抓取服务作为运行时数据源；社区实现只能作为请求格式参考，不能替代本包的实测 fixture。

### 未移植端点

以下 PipePipe / NewPipe 使用的端点不进入本包，原因是需要登录 Cookie、OAuth 或属于写操作：

| Endpoint | 不移植原因 |
|---|---|
| `POST /youtubei/v1/browse`（`browseId=FEsubscriptions`，订阅 feed） | 需要登录 Cookie |
| `POST /youtubei/v1/browse`（`browseId=FEhistory` / `FEplaylist_aggregation`） | 需要登录 Cookie |
| `POST /youtubei/v1/notification/get_notification_menu` | 需要登录 Cookie |
| `POST /youtubei/v1/account/*`（订阅、点赞、稍后观看等写操作） | 写操作，产品边界禁止 |
| 个人播放列表 / 频道自定义（OAuth） | 需要 OAuth |

公开但仍未接入的候选端点（非 Cookie 依赖）：`/youtubei/v1/live_chat/get_live_chat`（直播聊天，需要 `watch_next` 的 continuation）、`/youtubei/v1/music/browse`（音乐首页/榜单，`FEmusic_*` browseId）。接入时按「新增 endpoint 流程」补齐 fixture、DTO、测试与文档。

## ypi DTO、解析与异常

- ypi 不得直接返回 `VideoModel`、`CreatorProfile`、`Page` 或 `Result`；这些属于外层 `packages/youtube` 和 `packages/data`。
- 搜索和 browse 响应应先通过 DTO 表达平台 JSON 的 envelope、renderer、`owner`、统计和 continuation 结构，再由外层转换。
- DTO 使用 `Network` 前缀并按 YouTube 端点区分；复杂 renderer 使用手写 `fromJson`，稳定且扁平的嵌套字段可以使用 `json_serializable`。
- DTO 只声明已确认的稳定业务字段；未知 renderer、tracking、广告和实验字段忽略。缺少视频 ID 的 item 丢弃并继续处理。
- API 错误按包内独立分类表达，至少区分网络错误、HTTP 错误、InnerTube 错误、JSON 解码错误和 client context/鉴权错误；不使用跨包异常基类。
- `YoutubeService` 返回 continuation token，但 token 的查询/feed 状态由外层管理；API 包不保存页面状态。
- InnerTube client context、API key（如需要）、Cookie、Token、`trackingParams`、`clickTrackingParams`、`visitorData` 和其他追踪字段不得写入 fixture、日志或测试输出。

## 抓取与测试

- 写盘前脚本递归剔除 `trackingParams`、`clickTrackingParams`、`visitorData` 等追踪字段。
- 结构合法但业务无效的响应（如失效频道返回的 200 且 `alerts[].alertRenderer.type` 为 `ERROR`）默认仍属业务失败，不得写入，人工确认也不能例外。若该响应是已登记的公开失败/受限能力边界，才可以保存为明确标记的 negative fixture，并只由失败/能力边界测试引用。
- fixture 文件名：同端点多变体用 `<endpoint>_<variant>.json`；分页续页单独存 `<endpoint>_continuation.json`。
- 每个新增 endpoint 必须包含真实成功 fixture；若端点只实现或必须覆盖公开失败/受限形态，可额外保留明确标记的 negative fixture，但不得用它替代成功 fixture。两者都要配套 MockClient 请求形状测试、fixture 解析测试和失败路径测试。

通用抓取规则（`tool/capture/` 脚本管理、离线测试、`--force` 覆盖行为等）见 [`packages/AGENTS.md`](../../AGENTS.md) 的「API 子包通用规范」段。

## 新增 endpoint 流程

1. 确认来源：InnerTube 客户端实际请求为最高事实来源，可复核开源实现只作请求格式参考。无来源不实现。
2. 在 `tool/capture/fetch_fixtures.dart` 增加抓取分支与 `_validate*` 结构校验函数；业务语义无效的 200 响应（如失效频道）必须在校验层拦下。
3. 在本文件「已确认的来源与端点」表格加一行：Endpoint、Method/Path、请求/鉴权、来源、Fixture、实测日期。未实测的端点可登记但标注「尚无 / 未实测」，不实现。
4. 在 `testing/README.md` 的 Fixture 记录表加一行，补齐 HTTP status、非敏感请求参数、client context、来源与抓取日期；成功 fixture 记录成功形态，negative fixture 必须明确写出 `negative` 及用途；响应形态的特殊之处写进该文件的说明段。
5. 实现 service 方法与 DTO，一个 endpoint 对应 `YoutubeService` 上的一个方法；DTO 用 `NetworkYouTube` 前缀加端点或角色语义命名。
6. 写四项测试：成功（或明确标记的 negative）fixture 解析、MockClient 请求形状、失败路径，加 fixture 本身；若成功 fixture 尚未取得，必须在文档中标明 endpoint 尚不可视为完成。
7. 从包目录跑 `dart test` 与 `dart analyze --fatal-infos --fatal-warnings`，两者全绿。
