# bpi API 包规范

本文件只记录 `packages/bilibili/bpi` 的平台特有规则。通用 API 子包边界、DTO、fixture 与测试要求以 [`packages/AGENTS.md`](../../AGENTS.md) 为准；本文件仅补充 Bilibili 端点事实和平台差异。发生冲突时，通用规则由父级文档维护，平台特有事实以本文件为准。根目录通用规则见 [`AGENTS.md`](../../../AGENTS.md)。

## 范围与依赖

- `bpi` 是纯 Dart Bilibili Web API 网络包，不依赖任何 workspace 包，也不依赖 Flutter SDK。
- `bpi` 只提供 Bilibili 响应 envelope、平台 DTO、HTTP client、WBI 签名和包级异常；不依赖 `data`、`model`、平台 wrapper 或 UI。
- `lib/bpi.dart` 只导出正式 service、DTO、typed exception、Token/客户端配置；parser、fixture、tool 和测试代码保持内部。
- 现有 API 行为以已保存的真实响应 fixture 和 Bilibili Web 客户端实际请求为准；社区逆向文档只作参考。

## 已确认的来源与端点

| Endpoint | Method / Path | 鉴权/签名 | 来源 | Fixture | 实测日期 |
|---|---|---|---|---|---|
| 搜索建议 | `GET /main/suggest` | 公共请求 | [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/search_suggest.json` | 已有原始 fixture；抓取日期未记录（规则引入前已存在） |
| 全站搜索 | `GET /x/web-interface/wbi/search/all/v2` | WBI | [WBI 文档](https://github.com/pskdje/bilibili-API-collect/blob/main/docs/misc/sign/wbi.md) | `testing/search_all.json` | 已有原始 fixture；抓取日期未记录（规则引入前已存在） |
| 按类型搜索 | `GET /x/web-interface/wbi/search/type` | WBI | [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/search_*.json` | 已有原始 fixture；抓取日期未记录（规则引入前已存在） |
| 视频详情 | `GET /x/web-interface/view` | 公共请求 | [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/video_detail.json` | 已有原始 fixture；抓取日期未记录（规则引入前已存在） |
| 视频关系 | `GET /x/web-interface/archive/relation` | 公共请求 | [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/video_relation.json` | 已有原始 fixture；抓取日期未记录（规则引入前已存在） |
| 相关视频 | `GET /x/web-interface/archive/related` | 公共请求 | [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/related_videos.json` | 已有原始 fixture；抓取日期未记录（规则引入前已存在） |
| 评论 | `GET /x/v2/reply/*` | 公共请求 | [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/reply_*.json` | 已有原始 fixture；抓取日期未记录（规则引入前已存在） |
| 播放地址 | `GET /x/player/wbi/playurl` | WBI + 匿名 `dm_img_*` / `try_look` | Bilibili 实际公开 Web API 响应 / PipePipe / [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/play_url.json` | 2026-11-21 |
| 视频播放器信息/字幕 | `GET /x/player/v2` | 公共请求 | PipePipe / [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/player_v2.json` | 2026-09-25 |
| 热门视频 | `GET /x/web-interface/popular` | 公共请求 | Bilibili 实际公开 Web API 响应 / [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/popular.json` | 2026-09-25 |
| 排行榜 | `GET /x/web-interface/ranking/v2` | 公共请求 | Bilibili 实际公开 Web API 响应 / [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/ranking.json` | 2026-09-25 |
| 直播间详情 | `GET /xlive/web-room/v1/index/getH5InfoByRoom` | 公共请求 | PipePipe / [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/live_room_detail.json` | 2026-09-30 |
| 直播间播放流信息 | `GET /xlive/web-room/v2/index/getRoomPlayInfo` | 公共请求 | PipePipe / [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/live_room_play_info.json` | 2026-10-02 |
| 用户名片/信息 | `GET /x/web-interface/card` | 公共请求 | PipePipe / [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/user_card.json` | 2026-10-03 |
| 用户专栏文章列表 | `GET /x/space/article` | 公共请求 | PipePipe / [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/user_articles.json` | 2026-10-04 |
| 用户投稿视频列表 | `GET /x/space/wbi/arc/search` | WBI | Bilibili 实际公开 Web API 响应 / PipePipe | `testing/space_videos.json` | 2026-10-30 |
| 番剧/剧集详情 | `GET /pgc/view/web/season` | 公共请求 | PipePipe / [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/bangumi_season.json` | 2026-10-05 |
| 番剧/剧集播放地址 | `GET /pgc/player/web/playurl` | 公共请求 | PipePipe / [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/bangumi_play_url.json` | 2026-10-08 |
| 视频弹幕 | `GET /{cid}.xml` | 公共请求 | [Bilibili 公开弹幕 XML endpoint](https://comment.bilibili.com/42164617674.xml) / [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/danmaku.xml` | 2026-10-15 |
| 直播弹幕服务器信息 | `GET /xlive/web-room/v1/index/getDanmuInfo` | 公共请求 | [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | `testing/danmaku_info.json` | 2026-10-30 |
| 直播弹幕 WebSocket 连接 | `WSS /sub` (broadcastlv.chat.bilibili.com) | 公共请求 | Bilibili 实际 WebSocket 协议 / PipePipe | `testing/live_danmaku_frames.json` | 2026-11-04 |
| 播放列表内容 | `GET /x/polymer/web-space/seasons_archives_list?mid&season_id&page_num&page_size&sort_reverse` | WBI | [Bilibili 实际公开 Web API](https://api.bilibili.com/x/polymer/web-space/seasons_archives_list) | `testing/playlist_content.json` | 2026-11-23 |
| 用户合集/系列列表 | `GET /x/polymer/web-space/seasons_series_list?mid&page_num&page_size` | WBI | [Bilibili 实际公开 Web API](https://api.bilibili.com/x/polymer/web-space/seasons_series_list) | `testing/playlist_list.json` | 2026-11-23 |
| 视频分P列表 | `GET /x/player/pagelist?bvid` | 公共请求 | Bilibili 实际公开 Web API 响应 / PipePipe | `testing/video_parts.json` | 2026-11-25 |
| 视频进度条预览图 | `GET /x/player/videoshot?bvid&index` | 公共请求 | Bilibili 实际公开 Web API 响应 / PipePipe | `testing/video_snapshot.json` | 2026-11-25 |
| 视频标签 | `GET /x/web-interface/view/detail/tag?bvid` | 公共请求 | Bilibili 实际公开 Web API 响应 / PipePipe | `testing/video_tags.json` | 2026-11-25 |
| 首页推荐 | `GET /x/web-interface/wbi/index/top/feed/rcmd` | WBI | Bilibili 实际公开 Web API 响应 / PipePipe | `testing/home_feed.json` | 2026-11-25 |
| 用户系列视频列表 | `GET /x/series/archives?mid&series_id&pn&ps` | 公共请求 | Bilibili 实际公开 Web API 响应 / PipePipe | `testing/series_archives.json` | 2026-11-25 |
| 番剧播放地址 v2 | `GET /pgc/player/web/v2/playurl?ep_id&qn&fnval&fourk` | 公共请求 | Bilibili 实际公开 Web API 响应 / PipePipe | `testing/bangumi_play_url_v2.json` | 2026-11-25 |
| 批量直播间基础信息 | `GET /xlive/web-room/v1/index/getRoomBaseInfo?room_ids&req_biz` | 公共请求 | Bilibili 实际公开 Web API 响应 / PipePipe | `testing/live_room_base_info.json` | 2026-11-25 |
| 按 UP 主批量直播状态 | `GET /room/v1/Room/get_status_info_by_uids?uids[]` | 公共请求 | Bilibili 实际公开 Web API 响应 / PipePipe | `testing/live_status_by_uids.json` | 2026-11-25 |
| 推荐直播间列表 | `GET /room/v1/room/get_user_recommend?page_size&platform` | 公共请求 | Bilibili 实际公开 Web API 响应 / PipePipe | `testing/live_recommended_rooms.json` | 2026-11-25 |

`getH5InfoByRoom` 和 `getRoomPlayInfo` 已完成真实请求、fixture 保存和来源记录；实现与测试必须以对应的 fixture 为准。

`seasons_series_list` 的 `page_size` 上限是 20：21 及以上会被服务端回 `code: -400 请求错误`（2026-11-30 实测 21 / 25 / 30 全部失败，20 / 10 正常）。外层桥接按 20 夹取请求值并用同一值换算页码（`bili_channel_playlists_remote_data_source.dart`），不要在调用侧直接传更大的页大小。

### 未移植端点

以下 PipePipe 使用的端点不进入本包。它们要么需要登录 Cookie，要么属于写操作，与「只读匿名客户端」的产品边界冲突；不是抓取失败，也不是待办缺口。

| Endpoint | 不移植原因 |
|---|---|
| `GET /x/polymer/web-dynamic/v1/feed/all`（关注动态） | 需要登录 Cookie |
| `GET /x/web-interface/history/cursor`（观看历史） | 需要登录 Cookie |
| `GET /x/v2/history/toview`（稍后观看） | 需要登录 Cookie |
| `GET /x/v3/fav/folder/created/list-all`、`GET /x/v3/fav/resource/list`（个人收藏夹） | 需要登录 Cookie；公开收藏夹读取尚未接入 |
| `GET /x/relation/followings`（关注列表） | 需要登录 Cookie |
| `GET /x/msgfeed/*`（消息中心） | 需要登录 Cookie |
| `POST /x/v2/reply/add`、`/x/web-interface/archive/like`、`/x/web-interface/archive/coins`、`/x/v3/fav/resource/deal` | 写操作，产品边界禁止 |

PipePipe 中其余公开端点不移植的原因是重复覆盖或属于请求基础设施，而不是 Cookie 依赖：

| Endpoint | 不移植原因 |
|---|---|
| `GET /x/series/recArchivesByKeywords` | WBI + `dm_img_*` 签名的频道视频回退接口；与已接入的 `/x/space/wbi/arc/search` 数据等价 |
| `GET https://app.bilibili.com/x/v2/space/archive/cursor` | App 端 `appkey` 签名接口，PipePipe 用作第三种回退；与 Web 端频道视频接口数据等价 |
| `POST /bapis/bilibili.api.ticket.v1.Ticket/GenWebTicket` | 反爬 ticket，需要 buvid 与签名上下文；不是内容接口 |
| `GET /x/v1/dm/list.so?oid=` | 弹幕内容与已接入的 `GET /{cid}.xml` 等价 |
| `GET /x/player/wbi/v2`、`GET /x/web-interface/wbi/view` | 已接入非 WBI 的同名端点，返回数据一致 |
| `GET https://api.live.bilibili.com/live/getRoundPlayVideo` | 仅直播间处于轮播状态时可用，需要 `room_id` + 时间戳，不是稳定的列表/详情接口 |

`GET /x/frontend/finger/spi` 不是内容端点：`BiliRiskControlInterceptor` 用它获取匿名会话的 `buvid3` / `buvid4`，再连同 `dm_img_*` 一起发给 `/x/space/wbi/arc/search`。缺任一项时该端点返回 -352 / 799「操作过快」（2026-12-02 实测：仅 WBI 签名被拒，补 cookie 仍 -352，cookie + `dm_img_*` 返回 `code: 0`）。

## Bili DTO 与异常

- DTO 保留 Bilibili envelope 和 item 的原始语义及嵌套结构，例如 `code`、`message`、`ttl`、`data`、`owner`、`stat`。
- 现有搜索模型中的 `HtmlTitle`、图片、作者和统计字段是平台字段，不在 `bpi` 内转换为领域模型。
- 稳定 DTO 可以使用 `json_serializable`；对字段类型变化、广告/特殊 item 和不稳定的嵌套结构使用手写容错 `fromJson`。
- 缺少 `bvid`/`aid` 等核心标识的 item 必须跳过；其他缺失字段使用 `null` 或默认值，不让未知字段影响整个响应。
- Bili 错误按包内独立分类表达，至少区分网络错误、HTTP 错误、API 业务错误、JSON 解码错误和 WBI/鉴权错误；不使用跨包异常基类。
- WBI key、Cookie、登录 Token 和请求签名不得写入 fixture、日志或测试输出。

## 抓取与测试

- `play_url.json` 的媒体流 URL 带 `e=`、`uparams`、`equery` 等时效签名参数，必须原样保留，解析测试依赖完整查询串。
- 写盘前脚本按 JSON 键扫描凭据（WBI key、Token、Cookie 等），命中即拒绝写入并非零退出；不做静默改写，因为重编码会改变 fixture 字节。
- 本包当前不登记 negative fixture。
- fixture 文件名：同端点多变体用 `<endpoint>_<variant>.json`（如 `search_<type>.json`、`reply_<variant>.json`）；分页续页单独存 `<endpoint>_continuation.json`。

通用抓取规则（`tool/capture/` 脚本管理、离线测试、四项测试要求、`--force` 覆盖行为等）见 [`packages/AGENTS.md`](../../AGENTS.md) 的「API 子包通用规范」段。

## 新增 endpoint 流程

1. 确认来源：平台 Web 客户端实际请求为最高事实来源，社区逆向文档只作请求格式参考。无来源不实现。
2. 在 `tool/capture/fetch_fixtures.dart` 增加抓取分支与结构校验函数，响应通过校验后才写盘。
3. 在本文件「已确认的来源与端点」表格加一行：Endpoint、Method/Path、鉴权/签名、来源、Fixture、实测日期。
4. 在 `testing/README.md` 的 Fixture 记录表加一行，补齐非敏感请求参数、HTTP status、来源与抓取日期。
5. 实现 service 与 DTO，一个 endpoint 对应一个 service 方法；DTO 用 `Network` 前缀加平台或域标识加端点语义命名（`NetworkBili*` / `NetworkLive*` / `NetworkReply*`）。service 按域拆分为 `NetworkSearchDataSource`、`NetworkVideoDataSource`、`NetworkLiveDataSource`、`NetworkFeedDataSource`。方法签名必须先加在 `lib/src/network_*_data_source.dart` 的接口里：`doc_guardrail_test` 只扫描这些文件，只写在 mixin 里的方法不会进入它的清单。@GET 注解集中在 `lib/src/chopper/bili_api.dart`，实现按域放在 `lib/src/chopper/*_endpoints.dart` 的 mixin，失败统一由 `error_interceptor.dart` 转成包级异常，不要在每个方法里重复 try/catch。
6. 写四项测试：fixture 解析、MockClient 请求形状、失败路径，加 fixture 本身。
7. 在 `test/doc_guardrail_test.dart` 的 `endpointSpecs` 登记新方法：填 `method`、`fixtures`（它的 fixture 文件名）、`docCell`（它在上面两张表里的 Fixture 单元格文本，去反引号与 `testing/` 前缀，通配行写通配）与 `parse`（闭包：把 fixture 解码后用对应 DTO 的 `fromJson` 解析并断言关键字段非空；错误 envelope fixture 断言其 `code`）。该测试强制八条检查：七个一致性（每个公开方法都在表内、每个 fixture 文件都存在、每个 fixture 只被一个方法声明、`AGENTS.md` 端点表与 `testing/README.md` fixture 表逐行记录 spec 表声明的单元格且不多不少、每张表覆盖 `testing/` 下全部 fixture、每个 fixture 都由 `tool/capture/fetch_fixtures.dart` 真正写出、抓取脚本的 map 键确有循环写盘）加一个解析校验（每个 fixture 都能被其 `parse` 闭包解析成该方法的 DTO 且关键字段非空）。漏登记任何一处该测试失败，所以本步必须在第 8 步之前完成。
8. 从包目录跑 `dart test` 与 `dart analyze --fatal-infos --fatal-warnings`，两者全绿。
