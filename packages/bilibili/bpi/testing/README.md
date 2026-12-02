# bpi 测试 fixture

`testing/` 中的 JSON 是 Bilibili API 的原始 HTTP response body，用于离线解析测试和接口结构回归。fixture 不包含 headers、Cookie、Token、WBI key 或其他凭据。

## Fixture 记录

| Fixture | Endpoint | Method | 请求参数 | HTTP status | 来源 | 鉴权 | 抓取日期 |
|---|---|---|---|---|---|---|---|
| `search_suggest.json` | `/main/suggest` | GET | 未保留（原始记录未保留） | 未记录 | [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | 公共 | 原始抓取日期未保留 |
| `search_all.json` | `/x/web-interface/wbi/search/all/v2` | GET | 未保留（原始记录未保留） | 未记录 | [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | WBI | 原始抓取日期未保留 |
| `search_*.json` | `/x/web-interface/wbi/search/type` | GET | 未保留（原始记录未保留） | 未记录 | [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | WBI | 原始抓取日期未保留 |
| `video_detail.json` | `/x/web-interface/view` | GET | 未保留（原始记录未保留） | 未记录 | [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | 公共 | 原始抓取日期未保留 |
| `video_relation.json` | `/x/web-interface/archive/relation` | GET | 未保留（原始记录未保留） | 未记录 | [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | 公共 | 原始抓取日期未保留 |
| `related_videos.json` | `/x/web-interface/archive/related` | GET | 未保留（原始记录未保留） | 未记录 | [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | 公共 | 原始抓取日期未保留 |
| `reply_*.json` | `/x/v2/reply/*` | GET | 未保留（原始记录未保留） | 未记录 | [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | 公共 | 原始抓取日期未保留 |
| `play_url.json` | `/x/player/wbi/playurl` | GET | `bvid=BV1Deht6rEpZ&cid=42164617674&qn=80&fnver=0&fnval=4048&fourk=1&try_look=1&web_location=1315873&dm_img_list=[]&dm_img_str=<base64>&dm_cover_img_str=<base64>&dm_img_inter=<json>` | 200 | Bilibili 实际公开 Web API 响应 / PipePipe | WBI | 2026-11-21 |
| `player_v2.json` | `/x/player/v2` | GET | `bvid=BV1GJ411x7vy&cid=137646676` | 未记录 | Bilibili 实际公开 Web API 响应 / PipePipe | 公共请求 | 2026-09-25 |
| `popular.json` | `/x/web-interface/popular` | GET | `pn=1&ps=20` | 未记录 | Bilibili 实际公开 Web API 响应 / [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | 公共请求 | 2026-09-25 |
| `ranking.json` | `/x/web-interface/ranking/v2` | GET | `rid=0&type=all` | 未记录 | Bilibili 实际公开 Web API 响应 / [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | 公共请求 | 2026-09-25 |
| `live_room_detail.json` | `/xlive/web-room/v1/index/getH5InfoByRoom` | GET | `room_id=21144080` | 未记录 | Bilibili 实际公开 Web API 响应 / PipePipe | 公共请求 | 2026-09-30 |
| `live_room_play_info.json` | `/xlive/web-room/v2/index/getRoomPlayInfo` | GET | `room_id=21144080&protocol=0,1&format=0,1,2&codec=0,1&qn=10000&platform=web&ptype=8` | 200 | Bilibili 实际公开 Web API 响应 / PipePipe | 公共请求 | 2026-10-02 |
| `user_card.json` | `/x/web-interface/card` | GET | `mid=2` | 200 | Bilibili 实际公开 Web API 响应 / PipePipe | 公共请求 | 2026-10-03 |
| `user_articles.json` | `/x/space/article` | GET | `mid=353840826&pn=1&ps=30` | 200 | Bilibili 实际公开 Web API 响应 / PipePipe | 公共请求 | 2026-10-04 |
| `space_videos.json` | `/x/space/wbi/arc/search` | GET | `mid=353840826&pn=1&ps=30&order=pubdate` | 200 | Bilibili 实际公开 Web API 响应 / PipePipe | WBI + `buvid3`/`buvid4` cookie + `dm_img_*` | 2026-10-30 |
| `bangumi_season.json` | `/pgc/view/web/season` | GET | `season_id=28800` | 200 | Bilibili 实际公开 Web API 响应 / PipePipe | 公共请求 | 2026-10-05 |
| `bangumi_play_url.json` | `/pgc/player/web/playurl` | GET | `ep_id=326233&qn=80&fnval=4048&fourk=1` | 200 | Bilibili 实际公开 Web API 响应 / PipePipe | 公共请求 | 2026-10-08 |
| `danmaku.xml` | `/{cid}.xml` | GET | `cid=42164617674` | 200 | [Bilibili 公开弹幕 XML endpoint](https://comment.bilibili.com/42164617674.xml) / [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | 公共请求 | 2026-10-15 |
| `danmaku_info.json` | `/xlive/web-room/v1/index/getDanmuInfo` | GET | `id=21144080` | 200 | [Bilibili API Collect](https://github.com/SocialSisterYi/bilibili-API-collect) | 公共请求 | 2026-10-30 |
| `live_danmaku_frames.json` | `wss://broadcastlv.chat.bilibili.com/sub` | WSS | `room_id=21144080&token=xxx` | 101 | Bilibili 实际 WebSocket 协议 / PipePipe | 公共请求 | 2026-11-04 |
| `playlist_content.json` | `/x/polymer/web-space/seasons_archives_list` | GET | `mid=946974&season_id=2046621&page_num=1&page_size=5&sort_reverse=false` | 200 | Bilibili 实际公开 Web API 响应 | WBI | 2026-11-23 |
| `playlist_list.json` | `/x/polymer/web-space/seasons_series_list` | GET | `mid=517327498&page_num=1&page_size=10` | 200 | Bilibili 实际公开 Web API 响应 | WBI | 2026-11-23 |
| `video_parts.json` | `/x/player/pagelist` | GET | `bvid=BV1GJ411x7vy` | 200 | Bilibili 实际公开 Web API 响应 / PipePipe | 公共请求 | 2026-11-25 |
| `video_snapshot.json` | `/x/player/videoshot` | GET | `bvid=BV1GJ411x7vy&index=1` | 200 | Bilibili 实际公开 Web API 响应 / PipePipe | 公共请求 | 2026-11-25 |
| `video_tags.json` | `/x/web-interface/view/detail/tag` | GET | `bvid=BV1GJ411x7vy` | 200 | Bilibili 实际公开 Web API 响应 / PipePipe | 公共请求 | 2026-11-25 |
| `home_feed.json` | `/x/web-interface/wbi/index/top/feed/rcmd` | GET | `fresh_type=3&ps=12&version=1&feed_version=V8` | 200 | Bilibili 实际公开 Web API 响应 / PipePipe | WBI | 2026-11-25 |
| `series_archives.json` | `/x/series/archives` | GET | `mid=517327498&series_id=2229877&only_normal=true&sort=desc&pn=1&ps=30` | 200 | Bilibili 实际公开 Web API 响应 / PipePipe | 公共请求 | 2026-11-25 |
| `bangumi_play_url_v2.json` | `/pgc/player/web/v2/playurl` | GET | `ep_id=326233&qn=80&fnval=4048&fourk=1` | 200 | Bilibili 实际公开 Web API 响应 / PipePipe | 公共请求 | 2026-11-25 |
| `live_room_base_info.json` | `/xlive/web-room/v1/index/getRoomBaseInfo` | GET | `room_ids=21144080&room_ids=21452505&req_biz=web` | 200 | Bilibili 实际公开 Web API 响应 / PipePipe | 公共请求 | 2026-11-25 |
| `live_status_by_uids.json` | `/room/v1/Room/get_status_info_by_uids` | GET | `uids[]=8739477&uids[]=3546687211572101` | 200 | Bilibili 实际公开 Web API 响应 / PipePipe | 公共请求 | 2026-11-25 |
| `live_recommended_rooms.json` | `/room/v1/room/get_user_recommend` | GET | `page_size=30&platform=web` | 200 | Bilibili 实际公开 Web API 响应 / PipePipe | 公共请求 | 2026-11-25 |

## 抓取规则

- 抓取脚本放在 `tool/capture/`，只手动执行，不进入 CI。
- 新 fixture 写入 `testing/<endpoint>.json` 前必须确认响应为成功响应且结构可识别，并在本文件记录实际非敏感请求参数。
- 失败响应不得写入或覆盖已有 fixture。
- 抓取遇到非 2xx、Bilibili 业务失败或无法识别结构时，不得写入或覆盖 fixture，并返回非零状态。
- 原始 response body 之外不保存 headers、Cookie、Token、带凭据 URL 或追踪凭据。
- 新增 endpoint 必须同步更新本文件和包级 `AGENTS.md` 的来源记录。
