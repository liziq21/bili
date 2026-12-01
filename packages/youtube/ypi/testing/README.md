# ypi 测试 fixture

`testing/` 中的 JSON 是 YouTube InnerTube API 经过追踪字段脱敏后的 HTTP response body，用于离线解析测试和接口结构回归。fixture 不包含 headers、Cookie、Token、client context 凭据或追踪字段。成功 fixture 用于成功解析回归；明确标记为 `negative` 的 fixture 只用于失败、受限或匿名能力边界回归。

## Fixture 记录

| Fixture | Endpoint | Method | HTTP status | 请求参数 | 来源 | 请求上下文 | 抓取日期 |
|---|---|---|---|---|---|---|---|
| `search_video.json` | `https://www.youtube.com/youtubei/v1/search` | POST | 未知（原始记录未保留） | 未保留（原始记录未保留） | [YouTube.js](https://github.com/LuanRT/YouTube.js) | 视频搜索 | 原始抓取日期未保留 |
| `search_channel.json` | `https://www.youtube.com/youtubei/v1/search` | POST | 200 | query=Flutter, hl=zh-CN, contentType=2（`params=QgIQAg==`） | [YouTube.js](https://github.com/LuanRT/YouTube.js) | WEB 2.20230818.00.00，频道搜索 | 2026-10-11 |
| `search_playlist.json` | `https://www.youtube.com/youtubei/v1/search` | POST | 200 | query=Flutter, hl=zh-CN, contentType=3（`params=QgIQAw==`） | [PipePipe / InnerTube](https://github.com/InfinityLoop1308/PipePipe) | WEB 2.20230818.00.00，播放列表搜索 | 2026-09-30 |
| `search_suggest.json` | `https://suggestqueries.google.com/complete/search` | GET | 未知（原始记录未保留） | 未保留（原始记录未保留） | [Google Suggest](https://suggestqueries.google.com/complete/search) | 公共 | 原始抓取日期未保留 |
| `browse.json` | `https://www.youtube.com/youtubei/v1/browse` | POST | 200 | browseId=`UCuAXFkgsw1L7xaCfnd5JJOw`, params=`EgZ2aWRlb3PyBgQKAjoA`（视频 tab） | [PipePipe / InnerTube](https://github.com/InfinityLoop1308/PipePipe) | WEB 2.20230818.00.00, hl=zh-CN | 2026-10-01 |
| `browse_continuation.json` | `https://www.youtube.com/youtubei/v1/browse` | POST | 200 | continuation=取自 `browse.json` 的 richGrid 续页 token | [PipePipe / InnerTube](https://github.com/InfinityLoop1308/PipePipe) | WEB 2.20230818.00.00, hl=zh-CN | 2026-10-01 |
| `browse_playlist.json` | `https://www.youtube.com/youtubei/v1/browse` | POST | 200 | browseId=`VLPL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ` | [PipePipe / InnerTube](https://github.com/InfinityLoop1308/PipePipe) | WEB 2.20230818.00.00, hl=zh-CN | 2026-09-30 |
| `watch_next.json` | `https://www.youtube.com/youtubei/v1/next` | POST | 200 | videoId=`dQw4w9WgXcQ` | [PipePipe / InnerTube](https://github.com/InfinityLoop1308/PipePipe) | WEB 2.20230818.00.00, hl=zh-CN | 2026-10-02 |
| `watch_next_foreign_cards.json` | `https://www.youtube.com/youtubei/v1/next` | POST | 200 | videoId=`jNQXAC9IVRw` | [PipePipe / InnerTube](https://github.com/InfinityLoop1308/PipePipe) | WEB 2.20230818.00.00, hl=en, gl=US | 2026-11-30（`attributedDescription.content` 混入指向 `0PT5c1z3LL8`、`RRBN_4L09Mg` 的链接预览卡片；用于简介过滤回归） |
| `comments.json` | `https://www.youtube.com/youtubei/v1/next` | POST | 200 | continuation=取自 `watch_next.json` 的 comments-section 续页 token | [PipePipe / InnerTube](https://github.com/InfinityLoop1308/PipePipe) | WEB 2.20230818.00.00, hl=zh-CN | 2026-10-03 |
| `player.json` | `https://www.youtube.com/youtubei/v1/player` | POST | 200 | videoId=`dQw4w9WgXcQ` | [PipePipe / InnerTube](https://github.com/InfinityLoop1308/PipePipe) | IOS 20.10.4（`X-YouTube-Client-Name: 5`），hl=zh-CN，视频播放器与流信息 | 2026-11-21（`status=OK`，27 条 `adaptiveFormats` 带直接 `url`，含 1080P/2160P，并返回 `hlsManifestUrl`） |
| `home_feed.json`（negative） | `https://www.youtube.com/youtubei/v1/browse` | POST | 200 | browseId=`FEwhat_to_watch` | [PipePipe / InnerTube](https://github.com/InfinityLoop1308/PipePipe) | WEB 2.20230818.00.00, hl=zh-CN, 首页推荐 feed | 2026-10-04（匿名 session 登录门控：只有 `feedNudgeRenderer`，无视频条目；仅用于能力边界回归） |
| `resolve_url.json` | `https://www.youtube.com/youtubei/v1/navigation/resolve_url` | POST | 200 | url=`https://www.youtube.com/watch?v=dQw4w9WgXcQ` | [PipePipe / InnerTube](https://github.com/InfinityLoop1308/PipePipe) | WEB 2.20230818.00.00, hl=zh-CN | 2026-11-25（解析为 `watchEndpoint.videoId=dQw4w9WgXcQ`） |
| `live_directory.json` | `https://www.youtube.com/youtubei/v1/browse` | POST | 200 | browseId=`UC4R8DWoMoI7CAwX8_LjQHig`（Live tab；`FEtrending` 对匿名客户端不可用） | [PipePipe / InnerTube](https://github.com/InfinityLoop1308/PipePipe) | WEB 2.20230818.00.00, hl=zh-CN | 2026-11-25（70 条 `videoRenderer`；与频道 grid 的 `lockupViewModel` 不同） |
| `music_suggest.json` | `https://music.youtube.com/youtubei/v1/music/get_search_suggestions` | POST | 200 | input=`flut` | [PipePipe / InnerTube](https://github.com/InfinityLoop1308/PipePipe) | WEB_REMIX 1.20230818.01.00（`X-YouTube-Client-Name: 67`）, hl=zh-CN | 2026-11-25（16 条 `searchSuggestionRenderer`） |
| `trending_gaming.json` | `https://www.youtube.com/youtubei/v1/browse` | POST | 200 | browseId=`UCOpNcN46UbXVtpKMrmU4Abg`, params=`Egh0cmVuZGluZw==`（游戏 trending tab） | [PipePipe / InnerTube](https://github.com/InfinityLoop1308/PipePipe) | WEB 2.20230818.00.00, hl=zh-CN | 2026-12-01（50 条 `gridVideoRenderer`，byline 在 `shortBylineText`） |
| `trending_podcasts.json` | `https://www.youtube.com/youtubei/v1/browse` | POST | 200 | browseId=`FEpodcasts_destination`, params=`qgcCCAM=`（热门播客单集） | [PipePipe / InnerTube](https://github.com/InfinityLoop1308/PipePipe) | WEB 2.20230818.00.00, hl=zh-CN | 2026-12-01（100 条 `videoRenderer`，含 `lengthText`） |
| `music_search.json` | `https://music.youtube.com/youtubei/v1/search` | POST | 200 | query=`Taylor Swift` | [PipePipe / InnerTube](https://github.com/InfinityLoop1308/PipePipe) | WEB_REMIX 1.20230818.01.00（`X-YouTube-Client-Name: 67`）, hl=zh-CN | 2026-11-25（18 条 `musicResponsiveListItemRenderer`；WEB client 对同一查询返回空目录） |

## watch next 简介中的链接预览卡片

`watch_next_foreign_cards.json` 的 `videoSecondaryInfoRenderer.attributedDescription`
不是纯文本：`content` 里混入了指向其他视频的链接预览卡片（`commandRuns[].onTap.innertubeCommand.watchEndpoint.videoId` 不等于本视频），
卡片区段同时带 `decorationRuns[].textDecorator.highlightTextDecorator` 高亮。
解析器只把「目标为其他视频且被高亮」的 run 当作注入卡片：独立成行的卡片连同其标题行删除，
行内预览只删预览区段；作者编写的普通链接（无高亮）保留。详见
`_descriptionBody` 与 `from_json_test.dart` 中对应的解析测试。

## 频道搜索的 renderer 形态

2026-10-11 通过 `tool/capture/fetch_fixtures.dart --probe-channel-lockup` 实抓
`contentType=2` 的频道搜索请求，HTTP 200 响应同时包含 `channelRenderer=2`、
`lockupViewModel=2`，其中 2 个是 `PL` 前缀的播放列表 lockup。随后使用同一抓取
脚本的 `--capture-search-channel --force` 路径写入 `search_channel.json`，并由
`from_json_test.dart` 验证 channel response 中的 playlist lockup。`contentType=3`
的对照请求同样返回 2 个 playlist lockup，但不替代频道搜索 fixture。

探针与抓取是两次独立请求，以上计数不是落盘 fixture 的计数。当前
`search_channel.json` 递归统计为 1 个 `channelRenderer`、14 个
`lockupViewModel`（其中 4 个 `PL` 播放列表、10 个视频）；实时结果可以变化。

该结果确认频道搜索不是只有 `channelRenderer`；共享 `_searchItemFromJson` 的
playlist lockup 分支需要由 `search_channel.json` 覆盖。fixture 写入前仍经过
现有的 HTTP、响应结构和追踪字段脱敏校验。


## 搜索 `params` 的线上格式

`YoutubeSearchParams` 产出的 base64 是 `SearchFilter` protobuf：varint 字段 1 是排序优先级，length-delimited 字段 2 是筛选子消息（上传日期 1、类型 2、时长 3，其后每个特性一个布尔字段）。

2026-11-29 用线上页面校准：`https://www.youtube.com/results?search_query=nasa` 的筛选 chip 自带 `params`，与编码器逐项一致（Videos `EgIQAQ==`、Channels `EgIQAg==`、Playlists `EgIQAw==`、Today `EgIIAg==`、Under 3 minutes `EgIYBA==`、3-20 minutes `EgIYBQ==`、Over 20 minutes `EgIYAg==`、Popularity `CAM=`）。修复前编码器把排序写在根字段 2、筛选子消息写在根字段 8，两者都是 YouTube 的未知字段，请求被静默降级为默认排序且不筛选。同一次实测确认 `CAMSAhAB`（Popularity + Videos）返回播放量递减的视频，`EgIYBA=` 只返回 3 分钟以内的视频。

`search_channel.json` / `search_playlist.json` 的抓取早于该修复，当时发出的 `params`（`QgIQAg==` / `QgIQAw==`）被 YouTube 忽略，所以这两份响应混入了非目标类型条目（见上节频道搜索的 renderer 形态）；fixture 仍可作为响应结构样本，但不能当作「筛选生效」的证据。

## 频道浏览的 renderer 形态

`browseChannel` 解析 `richGridRenderer` 下的 `richItemRenderer.content.lockupViewModel`，不解析 `videoRenderer`。依据是 2026-10-01 的实测：`UCuAXFkgsw1L7xaCfnd5JJOw` 视频 tab 的响应里 30 条条目**全部**是 `lockupViewModel`（`contentType: LOCKUP_CONTENT_TYPE_VIDEO`），`videoRenderer` 出现 0 次。`lockupViewModel` 的 `contentId` 是 `PXC_` 前缀而非 `dQw4w9WgXcQ` 形式的视频 ID，是 YouTube 的内部 ID，不保证等于 watch 页 URL 里的 ID。

header 有两种形态，取决于频道状态。有效频道的 `pageHeaderRenderer` 只有 `pageTitle` 和 `content`，**不含 channel ID**；ID 要从 `metadata.channelMetadataRenderer.externalId` 取。已失效频道返回 `c4TabbedHeaderRenderer` 且 `alerts[].alertRenderer.type` 为 `ERROR`。

失效频道的响应值得单独记一笔：它 HTTP 200、没有顶层 `error` 字段，`contents` 也是对象，只看这两处会把它当成一次成功的空响应。判定必须查 `alerts`。前一版 `browse.json` 存的就是这种响应（`browseId=UCwXdFgeE9KYzlDUR7te5Suq`，已失效），所以 `fetch_fixtures.dart` 现在有 `_validateBrowseResponse` 在写盘前拦它。

续页（`onResponseReceivedActions[].appendContinuationItemsAction.continuationItems`）返回与首屏 rich grid 相同的 `richItemRenderer` 条目，不是 section 结构。实测续页同样是 30 条 `richItemRenderer` + 1 个 `continuationItemRenderer`。

## 视频 Watch Next 的 renderer 形态

`getWatchNext` 解析 `twoColumnWatchNextResults.results.results.contents` 中的 `videoPrimaryInfoRenderer`（主视频标题、播放量、发布时间）和 `videoSecondaryInfoRenderer`（频道作者 ID、频道名称、头像、订阅数、视频简介）。续页响应的条目在 `onResponseReceivedActions[].appendContinuationItemsAction.continuationItems`，解析器两条路径都读。

抛错行为按实现分五种，不要照着文档想当然：

- 顶层有 `error` 字段 → `YpiInnerTubeException`（带 code / continuation / reason）。
- `alerts[].alertRenderer.type` 有值且非 `OK`（如 `ERROR`）→ `YpiInnerTubeException`，`reason` 取 alert 文本（`simpleText` 与 `runs` 两种形态都认；都取不到时退化为 `InnerTube alert: <type>`）。与 `network_youtube_browse.dart` 对失效频道的口径一致。
- `playabilityStatus.status` 有值且非 `OK`（如 `UNPLAYABLE`、`LOGIN_REQUIRED`）→ `YpiInnerTubeException`，`reason` 取 `playabilityStatus.reason`（文本对象或纯字符串两种形态都认；都取不到时退化为 `Player status: <status>`）。仅 player 端点适用，与 browse / watchNext 的口径一致。
- 缺 `videoId` 或缺 `videoPrimaryInfoRenderer` 标题 → `FormatException`。标题是必填项：失效或受限视频会返回 HTTP 200 且 `results.results.contents` 非空，但两个 renderer 循环全程空转，只靠 `videoId` 兜底就会放行一个标题与作者全 null 的「成功」响应。
- `owner` 解析失败（`FormatException`）→ 忽略，`owner` 置 null。播放量、发布时间、视频简介缺失同理，都是可空字段。

## 视频评论的 renderer 形态

`getComments` 解析 `onResponseReceivedEndpoints` / `onResponseReceivedActions` 中的 `reloadContinuationItemsCommand` / `appendContinuationItemsAction` 下的 `continuationItems`。

评论条目存在两种形态：
- `commentThreadRenderer` 包含 `commentViewModel`：作者与文本信息保存在 `frameworkUpdates.entityBatchUpdate.mutations` 的 `commentEntityPayload` 中，通过 `commentKey` / `commentId` 关联。
- `commentThreadRenderer` 包含 `commentRenderer`：经典 InnerTube 结构，直接包含 `authorText`、`authorEndpoint`、`authorThumbnail`、`contentText`、`publishedTimeText` 和 `voteCount`。

解析器同时支持以上两种形态，并可提取 `commentsHeaderRenderer` 中的评论总数文本（如 `"2,458,110"`）及下一页评论的 `continuationItemRenderer` continuation token。

`onResponseReceivedEndpoints` 与 `onResponseReceivedActions` 都取不出 continuation endpoint 时抛 `FormatException`：响应结构变化时端点会整个消失，此时继续走会静默返回空列表，调用方分不清「视频没有评论」与「解析器不认识这个响应」。评论条目本身解析失败按上面的口径忽略。

`watch_next.json` 的 `commentsContinuationToken` 只取自 `itemSectionRenderer` 中 `targetId` 为 `comments-section` 的区段。排在它之前、同样带 `continuationItemRenderer` 的其他区段（如 `related-items-section`）持有的令牌不是评论续页令牌。

## 视频 Player 的响应形态

`getPlayer` 解析 `/youtubei/v1/player` 接口返回的播放器数据，包含 `playabilityStatus`（播放状态与不可播放原因）、`videoDetails`（视频 ID、标题、作者、频道 ID、时长、观看量、描述与缩略图等）、`microformat.playerMicroformatRenderer`（发布时间、分类等）及 `streamingData`（`formats` / `adaptiveFormats` 中的媒体流格式、qualityLabel、mimeType、url、bitrate 等，以及 `hlsManifestUrl` / `dashManifestUrl` / `serverAbrStreamingUrl`）。

若响应中存在顶层 `error`、`alerts` 中的错误信息，或 `playabilityStatus.status` 非 `OK`，按包内规范抛出 `YpiInnerTubeException`。仅当无法取得非空 `videoId` 且未提供非空 `requestedVideoId` 时，才因缺少 `videoId` 抛出 `FormatException`。`getPlayer` 会传入请求中的 `videoId`；`videoDetails` 缺失或其中的 `videoId` 无效时，解析器仍会返回 DTO，且 `videoDetails` 为 `null`。

**Player 请求默认使用 IOS client**（`clientName=IOS`、`clientVersion=20.10.4`、`X-YouTube-Client-Name: 5`）。2026-11-21 实测：同一视频用 WEB client 的 `adaptiveFormats` 只有 SABR 元数据、没有 `url`；用 IOS client 返回 27 条带直接 `url` 的 adaptive format（含 1080P/2160P）和 `hlsManifestUrl`。搜索 / browse / next 仍使用 WEB client，只有 player 走独立的 `playerConfig`；调用方可用 `YoutubeService(playerConfig: ...)` 覆盖。

`player.json` 已是成功响应 fixture（`status=OK`），`from_json_test.dart` 用它断言直接可播放的 adaptive format 与 HLS manifest；失败路径由内联的 `UNPLAYABLE` / `LOGIN_REQUIRED` 用例覆盖。

## 播放列表搜索的 renderer 形态

`searchPlaylists` 解析 `lockupViewModel`，不解析 `playlistRenderer`。依据是实测：`contentType: 3` 的搜索响应里 **`playlistRenderer` 出现 0 次**，播放列表以 `contentId` 带 `PL` 前缀的 `lockupViewModel` 到达。2026-09-30 跨三个 client（WEB 2.20230818.00.00、WEB 2.20240726.00.00、ANDROID 19.09.37）各测一次，结论一致；2026-10-01 用 WEB 2.20230818.00.00 复测，`playlistRenderer` 仍为 0、`lockupViewModel` 为 2、`estimatedResults` 为 3628246（`search_playlist.json` 记录的是 3628154，同期取值，结果数随时间漂移）。

fixture 本身是 `0c11d88` 落盘的：该提交经 `tool/capture/fetch_fixtures.dart` 抓取并写入 `testing/search_playlist.json`，上表的请求方法、client、参数与抓取日期即该提交的记录。

若改回解析 `playlistRenderer`，`from_json_test.dart` 的 fixture 用例仍会全绿而真实响应解析出空列表——这正是 `0c11d88` 之前的缺陷形态：fixture 是按假定结构手写的，而非抓取所得。除查提交记录外，还可在不依赖提交历史的情况下复核：`from_json_test.dart` 中断言的具体 `playlistId`、owner `browseId` 与 `videoCountText` 是否三者自洽，手写数据无法同时对上真实播放列表的这三项。

## 抓取规则

- 抓取脚本放在 `tool/capture/`，只手动执行，不进入 CI。
- 成功 fixture 写入 `testing/<endpoint>.json` 前必须确认响应为成功响应且结构可识别，并在本文件记录实际 HTTP status 和非敏感请求参数。
- 失败或受限响应不得覆盖成功 fixture；只有当失败形态本身是公开契约的一部分时，才允许保留明确标记为 `negative` 的 fixture，并在本文件说明其用途。
- 抓取脚本在保存 response body 前递归移除 `trackingParams`、`clickTrackingParams` 和 `visitorData`；除 response body 外不保存 headers、Cookie、Token、带凭据 URL、client context 凭据或其他追踪字段。
- 新增 endpoint 必须同步更新本文件和包级 `AGENTS.md` 的来源记录。
