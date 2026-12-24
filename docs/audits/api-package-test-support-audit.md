# API Packages 测试支持层审计（2026-12-25）

## 1. 范围与方法

本审计覆盖四个独立 Package 的测试支持代码：

- `packages/bilibili/bpi`
- `packages/youtube/ypi`
- `packages/bilibili`
- `packages/youtube`

依据为当前 `main` 分支文件树、测试源码、fixture 路径和全仓引用搜索。只评估测试代码，不修改生产 API、DTO、请求行为或来源能力。文件数量是本次审计时的快照，新增测试后应重新统计。

| Package | `*_test.dart` 数量 | Package 内 `testing/` fixture 文件 | 已有测试支持文件 |
|---|---:|---:|---|
| `bilibili/bpi` | 43 | 43 | `test/support/fixtures.dart` |
| `youtube/ypi` | 5 | 18 | 无 |
| `bilibili` | 21 | 使用 `bpi/testing/` | 无 |
| `youtube` | 5 | 使用 `ypi/testing/` | 无 |

## 2. 各 Package 现状与候选

### 2.1 `packages/bilibili/bpi`

**现状**
- 已有 `test/support/fixtures.dart`，提供 `loadJsonFixture(fileName)`，统一从 Package 工作目录的 `testing/<name>` 读取 JSON，并对缺失文件给出明确失败信息。
- 该 helper 的消费者（23 个测试文件）为：`play_url_test.dart`、`from_json_test.dart`、`player_v2_test.dart`、`video_tags_test.dart`、`video_parts_test.dart`、`video_snapshot_test.dart`、`bangumi_season_test.dart`、`popular_feed_test.dart`、`series_archives_test.dart`、`video_data_models_test.dart`、`bangumi_play_url_test.dart`、`playlist_list_test.dart`、`bangumi_play_url_v2_test.dart`、`live_status_by_uids_test.dart`、`live_room_base_info_test.dart`、`ranking_feed_test.dart`、`user_card_test.dart`、`live_recommended_rooms_test.dart`、`playlist_content_test.dart`、`live_room_detail_test.dart`、`user_articles_test.dart`、`home_feed_test.dart`、`live_room_play_info_test.dart`；另有 `support/fixtures_test.dart` 验证 helper 自身。
- `support/fixtures_test.dart` 已覆盖正常加载和缺失文件错误。
- `danmaku_test.dart` 的 XML fixture loader 读取 `testing/danmaku.xml`，并服务于 XML 解析/HTTP 响应测试。

**决策**
- JSON loader 已完成包内收敛，不再新增第二套 fixture helper。
- XML loader 与 JSON Map loader 的格式、返回类型和解析职责不同，保留在 `danmaku_test.dart`；不为目录对称而抽象成通用文本/JSON fixture 框架。
- 多个 endpoint 中的 `MockClient`、请求记录和 service close 虽然语法相似，但 endpoint 的 headers、请求体、流式响应、认证/风控初始化、错误断言和客户端所有权并不一致。继续将 method/path/query/错误断言留在 endpoint 测试中，不抽取隐藏契约的万能 client helper。

### 2.2 `packages/youtube/ypi`

**现状**
- 5 个测试文件、18 个 JSON fixture，没有共享测试支持文件。
- `from_json_test.dart` 定义 `loadFixtureMap(name)`；`youtube_extra_endpoints_test.dart` 定义 `_loadFixture(name)`。两者都从 `testing/<name>` 读取文件、检查存在性并 decode 为 `Map<String, dynamic>`，语义一致。
- 其余测试主要验证 service 配置、端点参数和错误处理，不存在可据此建立通用 service/mock 基类的共同语义。

**候选与决策**
- 建议在 `ypi/test/support/fixtures.dart` 提供包私有 `loadJsonFixture(name)`，由上述两个真实消费者使用；调用点仍显式保留具体 fixture 名和 DTO `fromJson` 调用。
- 不把 `bpi` 的 helper 跨 Package 引入；两者保持独立的 Package 测试所有权。
- 这是低风险测试代码抽取，不改变生产 API；应作为测试支持层变更单独交付并运行完整 `ypi` 测试与 analyze。

### 2.3 `packages/bilibili`

**现状**
- 21 个测试文件；来源 DTO fixture 存放在依赖 Package 的 `bpi/testing/`。
- 多个 wrapper/source 测试在本地重复 `File('bpi/testing/<name>')`、存在性断言、JSON decode 的准备步骤。已确认的 7 个直接路径消费者为：
  - `bili_live_feed_test.dart`
  - `bili_popular_feed_test.dart`
  - `bili_creator_profile_remote_data_source_test.dart`
  - `bili_user_videos_remote_data_source_test.dart`
  - `bili_user_articles_remote_data_source_test.dart`
  - `bili_channel_playlists_remote_data_source_test.dart`
  - `bili_playlist_content_remote_data_source_test.dart`
- `network/model/network_search_result_test.dart` 与 `network/model/network_search_suggest_test.dart` 的 `findFile` 候选路径列表（`packages/bilibili/bpi/testing`、`bpi/testing`、`testing`）、文件存在性检查和 JSON decode 逻辑一致。
- `bili_url_normalization_test.dart` 的 `loadFake` 与上述两个 network model 测试使用相同的三个候选路径、文件存在性检查和 JSON Map decode；因此它是第三个可复用同一 resolver/loader 的消费者。只抽取 fixture 定位与读取，URL normalization 的输入矩阵和行为断言必须留在本测试文件。`bili_video_data_sources_test.dart`、`bili_media_stream_test.dart`、`bili_live_room_stream_test.dart` 也有 fixture 路径/读取逻辑，但候选路径、文件类型或加载用途并不完全相同，不能只因函数名相似就合并。

**候选与决策**
- 可在 `packages/bilibili/test/support/fixtures.dart` 提供一个 package-local 的 `loadBpiJsonFixture(name)`，统一直接读取 `bpi/testing/<name>` 并返回 JSON Map；上列 7 个直接消费者可以保留各自的 DTO 转换和业务断言。
- 三个消费者（两个 network model 测试与 `bili_url_normalization_test.dart`）可复用同一文件定位器，保留当前候选路径顺序（`packages/bilibili/bpi/testing`、`bpi/testing`、`testing`）。抽取范围只到返回首个存在文件或首个候选路径的 `File`；调用方必须保留各自缺失文件语义：两个 network model 测试继续用 `expect(file.existsSync(), isTrue, reason: ...)`，URL normalization 测试继续抛出带 fixture 名称的 `StateError`。不要把三者统一成同一种失败类型，也不要静默返回空 Map。
- 不把这些 helper 移入 `bpi/lib` 或 `packages/data`，不建立跨 Package 测试工具依赖。
- 各测试中的 `FakeNetwork*` 实现按接口与可观察行为分别记录请求、注入错误或控制参数；没有证据证明其行为完全相同，不抽取统一 Fake 基类。

### 2.4 `packages/youtube`

**现状**
- 5 个测试文件。
- `youtube_discovery_video_feed_test.dart` 与 `youtube_remote_data_sources_test.dart` 各自定义相同的 `_fixture(name)`：按顺序尝试 `ypi/testing/<name>` 与 `packages/youtube/ypi/testing/<name>`，读取文本，缺失时失败。
- 两者读取相同的 YPI fixture 目录，且需要返回原始文本供 JSON response helper 使用。

**候选与决策**
- 可在 `packages/youtube/test/support/fixtures.dart` 提供 `loadYpiFixtureText(name)`，保留当前两种工作目录下的候选路径顺序和缺失时失败语义。
- 不复用 `ypi` 的 JSON Map helper：wrapper tests 需要原始文本，Package 工作目录也不同。可共享同一 fixture 资产，但不应跨 Package 引用测试支持代码。
- YouTube 搜索、发现 Feed 的 MockClient 请求体、continuation token、epoch 和资源隔离断言必须继续留在对应测试中。

## 3. 跨 Package 结论

| 候选模式 | 结论 | 原因 |
|---|---|---|
| BPI JSON fixture loader | 已抽取 | 已有 helper 与大量真实消费者，继续复用 |
| BPI XML fixture loader | 保留局部 | 独立 XML 解析语义，只有一个文件消费者 |
| YPI JSON fixture loader | 候选抽取 | 两个消费者的读取、存在性检查和 decode 语义一致 |
| Bilibili wrapper 的 BPI JSON loader | 候选抽取 | 多个消费者相同的路径和 JSON 读取步骤，DTO 转换留在调用点 |
| Bilibili wrapper 的搜索模型 fixture resolver | 可局部复用 | 三个消费者的路径候选与成功定位语义一致；缺失文件的失败断言/异常类型不同，必须留在调用点 |
| YouTube wrapper 的 YPI 文本 fixture loader | 候选抽取 | 两个消费者的候选路径顺序、返回类型和失败语义一致 |
| MockClient / service lifecycle | 不抽取 | client 所有权、初始化依赖、streaming、认证和 endpoint 契约不同 |
| Fake Network DataSource 基类 | 不抽取 | 接口方法、记录字段、失败/并发语义各异，统一基类会膨胀为可配置框架 |
| Bilibili / YouTube DTO、fixture、错误类型 | 禁止跨平台合并 | 平台协议和数据语义不同 |

## 4. 实施边界与验证

若后续领取候选 helper 抽取任务：

1. 每个 Package 只在自己的 `test/support/`（或其既有测试目录约定）拥有 helper；不新增 workspace Package。
2. helper 只负责 fixture 文件定位、读取和必要的 JSON decode；不负责 DTO 解析、endpoint 请求、MockClient 初始化、service close 或业务断言。
3. 保留 fixture 文件名、method/path/query、解析结果和错误路径断言在具体测试文件中。
4. 对每个候选记录真实消费者、候选路径顺序、返回类型、所有权和迁移前后等价证据。
5. 不修改 `packages/*/lib`、生产 API、DTO、来源能力、请求行为或 fixture 采集工具。
6. 逐个运行受影响测试文件，再运行对应 Package 全量测试与 analyze；任何未运行项在 PR 中明确标注。

本次是静态源码审计与抽取决策记录，没有执行 Flutter/Dart 测试或 analyze，也没有声称这些候选 helper 已实现。