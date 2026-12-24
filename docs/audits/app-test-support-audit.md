# App 测试支持层与 Widget 宿主审计

- 审计基线：`main`，commit `f910b943599cdd91e263a11337355f016dbb00a5`
- 审计日期：2026-12-24
- 范围：`app/test/helpers/`、共享播放器 Fake、Widget 测试宿主、setup/teardown 与重复测试替身
- 性质：静态消费者盘点与代表性测试核对；本次只调整测试代码和测试规范，不修改生产实现

## 1. 结论

1. **不建立全局 `pumpApp` / `pumpMaterialApp`。** 当前 191 个 App 测试文件中，代码检索命中 105 个 `MaterialApp(`、74 个 `GlobalMaterialLocalizations.delegates`、15 个 `MaterialApp.router`。这些命中代表不同的宿主能力组合，而非一个可无损统一的壳。仓库中不存在 `pumpApp`。
2. 保留三类宿主边界：最小 `material_ui.MaterialApp`、需要 App 本地化 delegates 的宿主、需要 Router/Provider/Bloc/领域依赖的 Feature harness。测试只选择所需能力，宿主差异继续在目标测试中可见。
3. `app/test/helpers/` 的六个 helper 文件均有多个真实消费者；不需要再创建通用测试工具包。现有 helper 的消费者和所有权见 §2。
4. 发现 SearchAnchor 两个测试文件重复了相同的 `FakePreferencesDataSource`、`FakeSuggestRepository`、`FakeRecentSearchQueryRepository`、`buildBloc` 和 debounce pump。**本次将共同部分迁移到 Feature 私有测试支持文件**，并复用现有 Preferences Fake；两个测试的 UI host wrapper 仍保持本地。
5. 五个测试文件仍有局部 `_FakePlatformPlayer`。它们与共享 `FakePlatformPlayer` 在 PlayerStream 构造上相似，但各自只暴露不同事件/命令（速率、睡眠计时、手势、快捷键、队列控制），且记录字段和事件回发语义不同。共享 Fake 的 `dispose()` 本次改为幂等关闭全部 StreamController；局部 Fake 仍保留各自的最小行为。**不把它们合并成带大量开关的万能播放器 Fake。**
6. setup/teardown 由资源所有者决定；全局 `flutter_test_config.dart` 已负责 path_provider 临时目录和 image cache 清理，不再在每个文件重复安装全局配置。

## 2. 现有 helper 消费者清单

| Helper | 真实消费者 | 决策 |
|---|---|---|
| `app/test/helpers/home_screen_harness.dart` | `golden/home_screen_golden_test.dart`、`feature/home/home_screen_app_bar_test.dart` | 保留。它封装 HomeScreen 专属的 Feed、MediaSource、UserDataRepository 和 Bloc 依赖图，不是通用 Material host。 |
| `app/test/helpers/media_source_fakes.dart` | `domain/media_source_selection_test.dart`、`routing/app_nav_destinations_test.dart`、`feature/video_info_view_test.dart`、`feature/feed/feed_screen_test.dart`、`feature/search/search_screen_test.dart`、`feature/media_library/library_scope_bar_test.dart`、`feature/search/search_result_screen_test.dart` | 保留。不同测试选择 Recording / Throwing / Deferred Fake；这些 Fake 共享接口边界，但分别表达调用记录、失败注入和受控异步，不应压成参数众多的单一 Fake。 |
| `app/test/helpers/preferences_fakes.dart` | `feature/live_bloc_test.dart`、`routing/app_nav_destinations_test.dart`、`player/danmaku_settings_sheet_test.dart`、`feature/search/search_screen_test.dart`；本次再供两个 SearchAnchor 测试使用 | 继续复用。每个测试创建独立实例；SearchAnchor 用例只读取 retentionDays 默认值，不依赖本地 no-op set 的行为，因此与共享 Fake 的读值契约一致。 |
| `app/test/helpers/source_clients.dart` | `routing/route_data_build_test.dart`、`routing/router_resolve_source_test.dart`、`providers/media_sources_provider_test.dart`、`providers/service_source_providers_test.dart`、`providers/source_localization_provider_test.dart` | 保留。它提供 fail-fast MockClient，只用于来源组合/注入测试，不执行网络请求。SourceClients 的 client 由应用根拥有，SourceScope 不关闭这些 client；测试也不关闭或跨测试变更它们。若未来测试要发请求，应创建测试专属 client，不复用该全局哨兵。 |
| `app/test/helpers/source_localization.dart` | `golden/video_info_view_golden_test.dart`、`feature/video_info_view_test.dart`、`feature/space/space_screen_test.dart`、`feature/video/creator_profile_section_test.dart` | 保留。它集中来源文案/本地化测试替身，不承担 UI host。 |
| `app/test/helpers/clipboard.dart` | `feature/video/action_buttons_section_test.dart`、`feature/video/creator_profile_section_test.dart` | 保留。平台通道替身负责记录剪贴板写入，并在测试结束时恢复 handler。 |

### 2.1 共享播放器 Fake

`app/test/feature/video/fake_platform_player.dart` 被以下 5 个测试文件直接导入：

- `feature/video/playback_queue_sheet_test.dart`
- `feature/live/live_screen_test.dart`
- `feature/video/compact_controls_test.dart`
- `feature/video/video_screen_test.dart`
- `feature/video/video_player_test.dart`

另外 5 个测试文件定义自己的 `_FakePlatformPlayer`：`playback_speed_chip_test.dart`、`sleep_timer_chip_test.dart`、`player_gesture_layer_test.dart`、`player_keyboard_shortcuts_test.dart`、`player/media_playback_controller_test.dart`。它们分别只实现被测命令和对应 stream，并具有不同的事件回发与记录行为；controller 测试还记录队列变更、HTTP headers、add gate 和额外调用历史。

**决策：保留局部 Fake。** 不通过大量可选 stream、行为 flag 或 callback 将它们塞进一个通用播放器 Fake。共享 Fake 的 `dispose()` 已改为幂等关闭全部 StreamController；局部 Fake 保留其专用的命令/事件记录。

## 3. SearchAnchor 重复项与本次迁移

`app/test/feature/app_search_anchor_test.dart` 与 `app/test/feature/search/app_search_anchor_history_test.dart` 原本各自定义：

- 同一 `FakePreferencesDataSource`：get 返回 key.defaultValue，set no-op；
- 同一 `FakeSuggestRepository`：记录 query 并返回固定 suggestions；
- 同一 `FakeRecentSearchQueryRepository`：返回空流，写入/删除方法 no-op；
- 同一 `buildBloc`：创建 SearchBloc、GetRecentSearchQueriesUseCase 和 Preferences Fake；
- 同一 `pumpPastDebounce`：先 pump 一帧，再推进 400ms，最后 pumpAndSettle。

本次新增 `app/test/feature/search/search_anchor_test_support.dart`，统一上述共同实现：

- `FakePreferencesDataSource` 直接复用 `app/test/helpers/preferences_fakes.dart`，避免再维护第三个 Preferences Fake；
- `FakeSuggestRepository`、`FakeRecentSearchQueryRepository`、`buildSearchAnchorBloc` 和 `pumpPastSearchDebounce` 由两个测试共享；
- `buildAnchor` 仍保留在各自测试中：第一个测试需要导航/焦点回调，第二个测试需要初始查询、历史列表、删除/清空回调，并另有不带 Bloc 的宿主。合并它们会引入可选参数和条件分支，反而降低测试意图可读性；
- 第一个测试专有的 `GatedSuggestRepository` 与 `RecordingSuggestRepository` 保持局部。

迁移不改变 SearchBloc 行为、debounce 时长或 Widget 宿主；只消除完全一致的测试支持代码。

## 4. Widget 宿主决策

| 宿主类型 | 适用场景 | 是否抽取 |
|---|---|---|
| 最小 `material_ui.MaterialApp` | 只需 Material widgets、Navigator 或 Scaffold 的测试 | 不建立全局 helper；直接在测试内表达。 |
| App localization host | 测试实际读取 App 本地化字符串、日期/数字格式或 locale fallback | 不建立默认全量宿主；按需注册 delegates/locales。 |
| `MaterialApp.router` | 测试 route parsing、deep link、导航、Router lifecycle | 保留路由测试自己的 Router/provider 组合。 |
| Feature harness | 依赖图稳定且至少两个真实消费者，例如 HomeScreen | 保留 Feature 所有权；不提升为全局 App host。 |

`GlobalMaterialLocalizations.delegates` 出现于 74 个测试文件，并不表示所有 74 个测试需要相同的 locale、supportedLocales 或 App provider。宿主抽取准入仍是“多个真实消费者共享同一稳定外壳”，而不是统计到足够多的 `MaterialApp` 就创建 `pumpApp`。

## 5. setup / teardown 与隔离

- `app/test/flutter_test_config.dart` 在测试运行器层统一安装 fake path_provider，为每个测试文件创建独立临时根目录，并在测试结束清理；它还在测试 teardown 时清理 image cache / live images。单个测试文件不得重复安装或重设这套全局配置。
- 每个测试创建的 Bloc、StreamController、MockClient、数据库和平台通道 handler，应在创建后立即注册 `addTearDown` 或在对应 group 的 `tearDown` 中释放。
- Fake 暴露 `disposeStreams` 时，调用者负责调用；仅调用一个 no-op 的 Fake `dispose` 不等于其内部 StreamController 已关闭。
- `SourceClients` 的 fail-fast MockClient 是来源组合测试的外部依赖哨兵，不应在单个测试中发送请求或关闭共享实例。
- 不将有状态 Fake、Bloc、StreamController 或可关闭 client 提升为文件级 singleton。

## 6. Skill 与规范对齐

- `.agents/skills/testing/SKILL.md` 是测试 Agent 的入口指引，具体规范由 `docs/testing-guidelines.md` 维护；它不枚举各 Package 的 helper 路径，也不建立统一的 `packages/*/test/support/` 目录约定。App helper 的真实路径和消费者见本审计；Package helper 路径按各 Package 当前代码分别核对。
- `docs/testing-guidelines.md` §6 明确宿主选择和不创建通用 pump helper；§7 明确资源生命周期与 teardown；§8 继续将 `tool/test_matrix.py` 的 `TEST_MATRIX` 作为唯一事实源。
- 本次没有新增 `*_test.dart` 文件，只更新两个现有测试；不需要修改测试矩阵。

## 7. 验证边界

本报告是静态审计与测试支持代码迁移记录，不声称测试已通过。关联 PR 的 App 测试/分析/格式 CI 必须通过后，才能完成 Issue #1303。生产 `app/lib` 未修改。
