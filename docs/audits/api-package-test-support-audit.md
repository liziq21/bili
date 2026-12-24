# API Package 测试支持层审计

- 审计基线：main，commit f910b943599cdd91e263a11337355f016dbb00a5
- 审计日期：2026-12-24
- 范围：packages/bilibili/bpi、packages/youtube/ypi、packages/bilibili、packages/youtube 的测试与 fixture 支持代码
- 性质：静态消费者盘点与代表性测试核对；本次仅修改测试支持代码，不修改生产 Dart 实现或 API 行为

## 1. 结论

四个 Package 的测试支持代码不应合并成跨 Package 工具。当前有三处达到包内抽取门槛的重复：

1. BPI 已有包内 JSON fixture loader，消费者为 24 个测试文件（包括 helper 自身的 fixtures_test.dart）；继续复用，不再增加第二层 abstraction。
2. packages/bilibili/test 中共有 13 个测试文件读取 bpi/testing/ 下的 fixture。原先 7 个直接调用 helper，另有 6 个文件各自实现等价的路径解析；本次统一到该 Package 私有 fixture resolver。
3. YPI 自身有两个测试文件持有等价 fixture loader；本次抽取到 packages/youtube/ypi/test/support/fixtures.dart。
4. packages/youtube wrapper 有三个消费者使用相同的 JSON HTTP response 契约；本次统一 raw-string 与 object-body 两种入口。

其余 MockClient 回调、请求断言、Fake、错误路径和资源关闭虽然结构相似，但 endpoint 契约、调用记录字段、失败注入及资源所有权不同；保留在各测试文件，不抽取万能客户端工厂或 Fake 基类。

## 2. 测试规模与消费者清单

| Package | 测试文件数 | MockClient 使用文件数 | 客户端关闭 | Fake/Builder 定义 | fixture / response 支持现状 |
|---|---:|---:|---|---|---|
| packages/bilibili/bpi | 43 | 27 | 23 个文件 `addTearDown(network.close)`（80 处）；`addTearDown(client.close)` 3 处、`addTearDown(client.dispose)` 1 处；2 个 WebSocket/port 测试直接 `close()` | 3 个 Fake：`FakeChain`、`_FakeChannel`、`_FakeSink`；0 Builder | 已有 test/support/fixtures.dart；24 个测试文件使用 |
| packages/youtube/ypi | 5 | 2 | 2 个文件 `addTearDown(service.close)`（24 处）；测试内直接 `service.close()` 22 处（另有 `networkService`/`jsonService`/`innerTubeService`/`httpService` 各 2 处） | 0 Fake；0 Builder | 两个测试文件使用相同 fixture loader；本次新增包内 helper |
| packages/bilibili | 21 | 7 | 7 个文件 `addTearDown(*.close)`；直接 `controller.close()` 1 处 | 9 处 Fake 定义（7 个不重复类名，均实现 `Network*DataSource` 或 `LiveDanmakuWsClient`）；0 Builder | 13 个文件读取 BPI fixture；本次统一包内 helper |
| packages/youtube | 5 | 4 | 2 个文件 `addTearDown(*.close)`；直接 `youtube.close()` 等 64 处 | 0 Fake；0 Builder | 2 个文件使用 YPI wrapper fixture loader；3 个文件使用 JSON response builder |

统计口径：按 `*_test.dart` 与 `test/` 下源码的静态检索计数；`Fake/Builder` 只统计测试文件内声明的类，不统计 `package:*` 提供的实现。四个 Package 都没有名为 `*Builder` 的测试数据构建类，数据准备仍以内联 JSON 字面量和局部 helper 函数为主。

### 2.1 packages/bilibili/bpi

packages/bilibili/bpi/test/support/fixtures.dart 提供 loadJsonFixture(fileName)，从 testing/<fileName> 读取 JSON。其 24 个消费者为：

- play_url_test.dart
- from_json_test.dart
- player_v2_test.dart
- video_tags_test.dart
- video_parts_test.dart
- video_snapshot_test.dart
- bangumi_season_test.dart
- popular_feed_test.dart
- series_archives_test.dart
- video_data_models_test.dart
- bangumi_play_url_test.dart
- playlist_list_test.dart
- bangumi_play_url_v2_test.dart
- live_status_by_uids_test.dart
- live_room_base_info_test.dart
- ranking_feed_test.dart
- user_card_test.dart
- live_recommended_rooms_test.dart
- playlist_content_test.dart
- live_room_detail_test.dart
- user_articles_test.dart
- home_feed_test.dart
- live_room_play_info_test.dart
- support/fixtures_test.dart

**决策：保留现有 helper，不再增加第二层 fixture abstraction。** 文件名仍在测试调用点可见，DTO 解析和 endpoint 断言仍由测试负责。

### 2.2 packages/youtube/ypi

原先以下两个文件分别实现相同的 testing/<name> 文件读取、存在性断言和 JSON Map decode：

- from_json_test.dart
- youtube_extra_endpoints_test.dart

本次新增 packages/youtube/ypi/test/support/fixtures.dart：
- loadYpiFixture(name)：返回解码后的 JSON Map。
- loadYpiFixtureText(name)：返回原始 JSON 文本，供 fromResponse 等需要原始 body 的测试使用。
- 同时支持从 Package cwd 和 workspace root 定位 fixture；缺失时抛出 StateError。

from_json_test.dart 现在使用共享 loader 读取 DTO fixtures 和 search_suggest.json 原始文本；youtube_extra_endpoints_test.dart 的所有 _loadFixture 调用迁移到共享 loader。from_json_test.dart 还增加了缺失 fixture 的 StateError 断言。

**决策：抽取成立。** 两个真实消费者满足默认抽取门槛；youtube_service_test.dart 的大型 InnerTube 响应仍以内联结构表达，以便直接测试特定请求体、client context 和响应 DTO。

### 2.3 packages/bilibili

Bilibili wrapper 共有 13 个测试文件读取 bpi/testing/ 下的 fixture：

原先已使用共享 loader 的 7 个文件：
- bili_live_feed_test.dart — live_recommended_rooms.json
- bili_popular_feed_test.dart — popular.json、ranking.json
- bili_creator_profile_remote_data_source_test.dart — user_card.json
- bili_user_videos_remote_data_source_test.dart — space_videos.json
- bili_user_articles_remote_data_source_test.dart — user_articles.json
- bili_channel_playlists_remote_data_source_test.dart — playlist_list.json
- bili_playlist_content_remote_data_source_test.dart — playlist_content.json

本次补齐此前遗漏的 6 个等价路径消费者：
- bili_live_room_stream_test.dart — live_room_play_info.json
- bili_media_stream_test.dart — video_detail.json、play_url.json
- bili_video_data_sources_test.dart — video detail、relation、related videos 等 fixture
- bili_url_normalization_test.dart — 各 URL normalization model fixture
- network/model/network_search_result_test.dart — search_all.json
- network/model/network_search_suggest_test.dart — search_suggest.json

**本次抽取：** packages/bilibili/test/support/fixtures.dart 提供：
- resolveBpiFixtureFile(fileName)：按 workspace root、Package cwd 和 testing/ 目录三种既有候选路径解析文件；
- loadBpiFixture(fileName)：检查文件存在并 decode 为 JSON Map，缺失时抛出 StateError。

13 个消费者均迁移到该 resolver/loader。bili_url_normalization_test.dart 增加缺失 fixture 的 StateError 测试；既有消费者覆盖真实 fixture 的成功路径。helper 归 packages/bilibili 的测试支持层，不放入生产 lib，也不让其他 Package 依赖它。BPI fixture 的实际格式和来源仍由 packages/bilibili/bpi/testing/README.md 管理。

MockClient 使用文件数修正为 7：除原先统计的 6 个文件外，还包括 l10n_test.dart；bili_live_room_stream_test.dart 使用 MockClient.streaming，也计入 MockClient 使用文件。

另有多处 Fake 实现 NetworkUserDataSource，但每个 Fake 只实现一个被测能力，并记录不同参数（mid/page/order/seasonId）或注入不同错误。其余接口方法显式抛 UnimplementedError。**决策：保留各文件内的 Fake**；抽取共同基类会隐藏哪些方法可用，并迫使 Fake 携带不相关字段或回调。

### 2.4 packages/youtube

以下两个测试文件使用相同的 YPI wrapper fixture 路径查找逻辑，均支持从 Package cwd 或 workspace root 执行：

- youtube_discovery_video_feed_test.dart
- youtube_remote_data_sources_test.dart

JSON HTTP response builder 则有三个消费者：
- youtube_discovery_video_feed_test.dart
- youtube_remote_data_sources_test.dart
- youtube_search_pagination_test.dart

本次统一在 packages/youtube/test/support/test_helpers.dart：
- loadYpiFixture(fileName)：读取 wrapper 消费者使用的 YPI fixture 原始文本。
- jsonResponse(body, statusCode: ...)：从原始 JSON 字符串构造带 application/json; charset=utf-8 header 的 HTTP response。
- jsonResponseFromObject(body, statusCode: ...)：对 Object 执行 jsonEncode，再委托 jsonResponse，供 search pagination 测试使用。

youtube_remote_data_sources_test.dart 增加了 response status、body 和 content-type 的契约测试；youtube_search_pagination_test.dart 移除本地 _jsonResponse 并改用 jsonResponseFromObject。

**所有权：** helper 仅归 YouTube wrapper 测试使用；不放入 ypi/lib、packages/data 或跨平台测试包。

其他 _pageOf、_errorOf、分页链失败转换和构造评论 continuation 响应的 helper 只服务于特定测试文件中的状态断言，消费者与语义并不相同，继续局部保留。

## 3. 明确保留清单

| 重复模式 | 决策 | 原因 |
|---|---|---|
| 各 endpoint 的 MockClient callback | 保留 | 请求 method/path/query/body、响应结构和失败语义必须在对应测试中可见。 |
| HTTP/API/JSON/网络错误断言 | 保留 | Bilibili 的 BpiHttpException / BiliApiException 与 YouTube 的 InnerTube 错误语义不同。 |
| NetworkUserDataSource Fake | 保留局部实现 | 不同测试只实现不同能力，记录字段与失败注入各不相同；万能 Fake 会扩大配置面并隐藏未实现能力。 |
| addTearDown / close | 保留调用点 | Bili wrapper、YouTube service、BPI network client 的所有权不同；关闭动作应继续显式。 |
| Bilibili 与 YouTube fixture | 分离 | DTO、协议、请求上下文、脱敏规则和 fixture 所有权不同。 |
| endpoint 请求与响应断言 | 保留 | 不转成配置表或循环测试，避免契约细节从测试文件消失。 |

## 4. Fixture 安全与离线边界

- BPI 的 testing/README.md 明确 fixture 不包含 headers、Cookie、Token、WBI key 或其他凭据；抓取规则禁止保存带凭据 URL 和响应头。
- YPI 的 testing/README.md 明确 fixture 已脱敏，不包含 headers、Cookie、Token、client context 凭据或追踪字段；抓取脚本保存前移除 tracking 参数和 visitorData。
- 对 access_token、SESSDATA、csrf、SAPISID 等敏感字段的定向代码检索未在 fixture 目录发现命中；YPI README 中提及 visitorData/cookie 是描述脱敏规则，不代表 fixture 保留了这些值。
- 本次 helper 只读取仓库内 fixture，不发起网络请求；MockClient 回调继续由测试提供。

## 5. 变更边界

本次只新增/复用 Package 私有测试支持代码，并更新测试文件的 fixture 读取调用点：

- 不修改 packages/*/lib 下的生产实现。
- 不改变 BPI / YPI DTO、endpoint 请求、响应解析或错误类型。
- 不建立跨 Package 测试工具包。
- 不将测试 helper 放进生产 lib。
- 不隐藏 endpoint 的 method/path/query/body、DTO 解析和失败断言。
- 不改变 fixture 文件内容或 Golden 基线。
- 未新增 *_test.dart 文件；helper 契约测试加入既有测试文件，因此不需要修改 tool/test_matrix.py 或生成 TEST_MATRIX.md。

## 6. 验证

审计阶段使用默认分支固定 commit 的静态代码检索与代表性测试文件交叉核对。当前 `.github/workflows/ci-test.yml` 的 `test_matrix_report` 仅在 push 到 `main` 时运行；PR CI 不运行 `packages/bilibili`、`packages/youtube`、`packages/youtube/ypi`、`packages/bilibili/bpi` 的完整 Package 测试矩阵。因此本次在合并 `main`、格式化改动文件并修复 analyzer 问题后，于分支上本地执行了受影响 Package 的完整测试与 analyze：

| Package | 测试命令与结果 | analyze 命令与结果 |
|---|---|---|
| `packages/bilibili/bpi` | `dart test` → 298 passed | `dart analyze --fatal-infos --fatal-warnings` → No issues found |
| `packages/youtube/ypi` | `dart test` → 114 passed | `dart analyze --fatal-infos --fatal-warnings` → No issues found |
| `packages/bilibili` | `flutter test` → 221 passed | `dart analyze --fatal-infos --fatal-warnings` → No issues found |
| `packages/youtube` | `flutter test` → 97 passed | `dart analyze --fatal-infos --fatal-warnings` → No issues found |
| workspace 全部包 | — | `flutter analyze --fatal-infos --fatal-warnings`（仓库根）→ No issues found |
| 全仓库 Dart 文件 | — | `dart format --output=none --set-exit-if-changed .` → 840 files, 0 changed |

`packages/bilibili` 与 `packages/youtube` 是 Flutter Package，测试用 `flutter test` 运行；`bpi` 与 `ypi` 是纯 Dart Package，用 `dart test` 运行。以上是分支本地运行结果，不是 CI 结果。PR CI 的 `flutter analyze` 覆盖 workspace 全部包，但不运行 Package 测试矩阵；`main` 的 push CI 会在合并后再次运行完整矩阵。让 PR CI 覆盖 Package 矩阵属于 CI 改动，另见 #1321。

## 7. 依据

- docs/testing-guidelines.md §2、§5、§8
- docs/audits/testing-duplication-audit.md §5、§7.1、§7.4
- packages/bilibili/bpi/test/support/fixtures.dart
- packages/bilibili/bpi/testing/README.md
- packages/youtube/ypi/testing/README.md
- packages/AGENTS.md API 子包测试与 fixture 规范
