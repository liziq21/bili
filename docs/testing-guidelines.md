# Dart / Flutter 测试质量与复用规范

本文件是 bili 仓库测试设计、测试代码维护和测试验证的唯一规范事实源，适用于 App、workspace packages、纯 Dart API 子包及 AI Agent 的测试新增、修改、审查和重构。

入口：[根 AGENTS](../AGENTS.md) · [测试 Skill](../.agents/skills/testing/SKILL.md) · [测试分类矩阵](../app/test/TEST_MATRIX.md) · [分类脚本](../tool/test_matrix.py) · [贡献指南](../CONTRIBUTING.md) · [CI 测试工作流](../.github/workflows/ci-test.yml)。

官方基础资料（测试 API 与术语以当前锁定 SDK/依赖版本为准）：[Flutter 测试总览](https://docs.flutter.dev/testing/overview) · [Flutter Widget 测试入门](https://docs.flutter.dev/cookbook/testing/widget/introduction) · [Flutter 集成测试](https://docs.flutter.dev/testing/integration-tests) · [Dart 测试指南](https://dart.dev/tools/testing) · [Dart `test` 命令](https://dart.dev/tools/dart-test)。

## 1. 目标与新增测试准入

测试表达独立、可理解、可维护的行为契约。新增前必须确认：目标行为/缺陷是什么；最小有效测试边界是什么；仓库是否已有覆盖同一契约的测试、fixture、fake、builder 或 harness；新用例提供什么独立证据；行为回归时它是否会失败。

测试通过不是正确性的充分条件；测试数量、覆盖率和新增断言数量也不是质量本身。不得为显示工作量机械增加相似测试。

## 2. 重复代码治理（强制）

新增或修改测试时，主动检查同目录、相邻 feature、同类数据源/Repository、相同 Widget/Bloc 和相同测试类型中的既有测试。按真实复用机会扩大范围，不要求无关的全仓扫描。

### 先复用，再抽取

1. 复用现有 helper、fake、fixture、builder、pump harness 和公共测试配置。
2. 同一文件内重复优先抽局部函数/builder。
3. 多个测试文件共享同一稳定契约时，才抽取到该测试层已有的测试支持目录；先检查目标 package 的现有结构，不要假定存在 `test/helpers/` 或 `test/fixtures/`。App 现有支持位于 `app/test/helpers/`；API 响应 fixture 依各 API 子包约定存放于 `packages/*/bpi/testing/` 或 `packages/*/ypi/testing/`，其他包沿用自身已登记的位置。
4. 跨 package 默认保留各包本地适配层；只有输入、行为和维护责任真正一致时才建立跨包共享支持。

允许保留适度重复：数据形状相同但业务语义不同；抽象需要大量参数/回调/分支；helper 会隐藏关键输入；只有一个消费者；隔离要求私有 fake/mock；独立 fixture 代表不同外部契约。目标是降低维护成本和语义漂移，不是追求零重复或最少行数。

### 禁止的反模式

- 复制整套 setUp、mock stubbing、pump 环境、大型 JSON 或断言，只改一两个值。
- 为相似测试创建多个行为相同的 helper。
- 带大量可选参数、布尔开关或分支的万能工厂。
- 抽取只转发一个调用的薄包装。
- 跨文件共享可变 fake/mock 实例，或为去重引入全局状态、执行顺序依赖、共享数据库。
- 重复断言但没有新增输入边界/行为证据。
- 在测试中复制生产算法，再用同一算法验证自身。

抽取后确认：调用方仍清楚呈现关键输入、动作和预期；helper 只封装稳定同义的部分；每个测试仍能独立控制依赖和异常；定制不需要复杂开关；helper 变化不会牵连大量无关测试；失败能定位具体行为。抽象使可读性或独立性变差时，撤销抽象，保留适度重复。

## 3. 测试边界

| 类型 | 主要职责 |
|---|---|
| Unit | 纯逻辑、值对象、状态转换、Repository 协调、错误映射 |
| Widget | 交互、语义、状态呈现和可观察行为 |
| Golden | 指定渲染场景的像素回归 |
| Contract | 模块边界、注册表、稳定 ID、fixture 映射等跨文件约束 |
| Integration | 多层组合后的关键端到端行为 |
| Performance | 固定条件下的性能基准 |

一个行为由最合适的测试负责；只有不同测试层验证不同风险时才多层覆盖。Widget test 不代替 Golden，Golden 不代替交互测试，不能用 Widget 测试耗时推断帧时长/FPS。

## 4. 用例设计

- Given / When / Then；一个测试聚焦一个可观察行为。
- 名称描述条件和结果，避免 works、renders、test case 1。
- 覆盖正常路径及本次风险相关的边界、异常、状态转换、生命周期、并发和兼容性。
- 断言必须有判别力：集合非空后再断言元素；交互验证身份参数、次数和顺序；避免空集合也能通过的宽泛 matcher。
- 条件允许时在修复前运行新测试，确认旧行为失败；无法还原须说明。
- 测外部行为，不直接测试私有方法或只验证实现细节。
- 不得为让测试通过降低断言、删除失败场景或扩大 mock 行为。

## 5. 隔离、替身与数据

- 每个测试可单独运行、任意顺序运行；每个用例新建可变 subject、fake、mock、数据库。
- 不在顶层/static 持有可变测试实例；fake/mock 默认文件私有（`_FakeX` / `_MockX`）。
- 优先手写 fake 和构造函数注入；只有需要验证交互且 fake 无法清晰表达时才用 mock。
- 共享不可变 fixture 或工厂，不共享可变实例。
- 测试及 CI 禁止真实网络；用固定 fixture、fake client 或 MockClient。
- 不依赖真实时间、随机数、机器路径或外部服务；必要时注入 clock、seed、临时目录。
- 正确关闭 StreamSubscription、Bloc/Cubit、Controller、数据库及其他 disposable。
- 大型/跨用例/原始响应数据放入对应 package 已有的 fixture/testing 目录；小型局部数据可内联。不得为了遵循示例而新建平行的 `test/fixtures/` 目录。API 子包 fixture 位置与登记要求见 [packages/AGENTS.md](../packages/AGENTS.md)。fixture 需有明确场景与非敏感来源信息。
- builder 只构造稳定业务对象，不复制生产解析逻辑或隐藏复杂默认值。
- 参数化只用于同一行为契约；不同语义/预期拆成独立测试。

API 子包 endpoint 的 fixture、请求形状、解析和失败路径见 [packages/AGENTS.md](../packages/AGENTS.md)。

## 6. Flutter / Widget 测试

- 当前仓库没有统一的 `MaterialApp` pump helper；现有 Widget 测试通常在各测试文件内使用 `material_ui` fork 的 `MaterialApp`，并按需注册 `GlobalMaterialLocalizations.delegates`。新增测试沿用目标测试附近已验证的写法，不得引用不存在的 helper，也不得为满足去重而批量重构现有测试。
- 只有多个真实消费者确实共享同一稳定外壳时，才另行提出并实现公共 helper；测试特有依赖通过明确参数/局部 wrapper 注入，不建立万能环境 helper。
- 按测试目的选择宿主，不要强行统一：
  - 只需 Material 基础能力时，在测试内使用最小的 `material_ui` `MaterialApp`。
  - 需要断言 App 本地化文案时，再添加项目当前使用的 localization delegates 与 locale 配置；不要让只测行为的 Widget 测试无条件加载整套 App 本地化。
  - 需要路由、Provider/Bloc 注入或多个领域依赖时，使用对应 Feature 的局部 wrapper / harness；仅在多个测试共享完全相同的依赖图时才抽取 Feature harness。
  - `MaterialApp.router` 仅用于实际验证路由解析、导航或 Router 生命周期的测试。
  - 不新增通用 `pumpApp` / `pumpMaterialApp`。MaterialApp、delegates 和 router 的组合差异是测试前置条件，不是可机械去重的重复代码。
- 优先 `find.byType` / `find.text`；仅在语义不唯一时用 Key。
- 断言行为、文案、Semantics、导航、回调；padding、颜色、字号等视觉属性由 Golden 验证。
- 交互后按需 `pump()`；避免无条件 `pumpAndSettle()`，持续动画可能使其无法结束。
- 验证缩略图真实加载时用 `network_image_mock` / `mockNetworkImagesFor`；只测文字/语义无需图片 mock。
- 使用 `material_ui` 的 `MaterialApp` 和项目要求的 `GlobalMaterialLocalizations.delegates`，不用 Flutter 自带 MaterialApp；具体配置按目标测试现有实践选择。
- 访问全局主题/样式时，改变全局状态并断言渲染输出。
- Drift `NativeDatabase.memory()` 仍有真实异步 I/O；按现有实践等待 I/O 后再 pump，假时钟不会推进数据库 Future。
- 删除/清空 Widget 后 context 可能失效；需要 ScaffoldMessenger 时在第一个 await 前获取。
- helper 路径以当前代码为准，不得依据历史示例假设文件存在。

## 7. Bloc、异步与生命周期

- Bloc/Cubit 状态序列优先 `package:bloc_test` 的 `blocTest()`；纯函数、值对象、copyWith、Timer/fake_async、生命周期及手控 Completer 的竞态仍用普通 test()。
- 不要求机械迁移旧测试到 blocTest。
- 用 Completer/受控 fake 安排异步时序，避免 Future.delayed 猜测竞态。
- 对请求乱序、取消、重试、重复触发、dispose 后回调，断言调用次数、身份和最终状态。
- 资源所有权与生产代码一致；测试结束确认订阅和资源释放。
- 每个测试创建的 Bloc、StreamController、HTTP client、数据库、临时目录和订阅，在创建后立即注册 `addTearDown`；只有确实在同一 group 内按用例重建的状态才使用 `setUp/tearDown`。避免跨测试共享可变 Fake 或可关闭 client。
- `setUpAll/tearDownAll` 仅用于不可变、昂贵且不被单个测试关闭的共享资源；不要将有状态 Bloc、Fake、MockClient 或 StreamController 提升为文件级 singleton。
- 测试 Fake 若提供 `dispose` / `disposeStreams`，调用点必须显式清理；`flutter_test_config.dart` 已拥有的全局 path_provider / image cache 配置，除非测试明确覆盖该配置行为，否则不要在单个测试文件重复安装或重设。

## 8. 组织、分类与执行

- 文件以 `_test.dart` 结尾；按仓库现有目录组织，不机械要求 test 与 lib 一一镜像。
- App 测试的语义分类清单以 `tool/test_matrix.py` 中的 `TEST_MATRIX` 为事实源，`app/test/TEST_MATRIX.md` 是生成报告；它只分类 App 测试，不参与 Package 测试发现或执行。新增/移动/删除 `app/test` 下的 `*_test.dart` 文件后，按测试实际行为更新映射；从仓库根目录运行 `python3 tool/test_matrix.py --report` 和 `python3 tool/test_matrix.py --check`。Package 测试由 Flutter 官方工具自动发现和执行，不需要加入 App 测试分类矩阵；`--check` 会动态检查每个 Package 是否有测试套件或带理由的显式例外。不得手改生成矩阵或在其他文档写死数量。
- CI Package 测试发现、变更包选择和执行由固定版本的 Flutter 官方 `flutter_plugin_tools` 负责；App 测试由独立 job 运行。CI 范围适配器从 PR base/head 的 Git tree 动态发现 `packages/**/pubspec.yaml`，不再维护 Package 根目录白名单；新增 Package manifest 会触发完整矩阵，后续修改由官方工具选择受影响包。Package 测试代码变更只运行受影响 Package 测试；Package 生产代码变更还运行 App 测试；共享 `data`/`model` 生产代码及全局配置触发完整矩阵；仅修改共享包测试/fixture 时仍选择对应 Package。测试/文档/CI/工具变更不触发 Android/Web runtime build，纯文档变更还会跳过 Flutter SDK 静态检查。`tool/test_matrix.py` 只负责 App `*_test.dart` 的语义分类完整性；Package 测试由官方工具发现、选择和执行。该脚本另会动态检查每个 `packages/**/pubspec.yaml` 对应的 Package 是否有本地测试；无测试 Package 必须在 `PACKAGE_TEST_EXCEPTIONS` 中写明理由。包级测试目录、共享依赖兜底和 CI 范围以 `packages/AGENTS.md`、`CONTRIBUTING.md`、workflow 为准。
- App Golden 测试使用 Alchemist `goldenTest()`，分类以测试矩阵为准；基线只能由 `rerecord-goldens.yml` 生成，不可手改 PNG。
- `app/test/flutter_test_config.dart` 已统一安装假 `path_provider`，并为每个测试文件配置独立临时根目录；除非测试明确覆盖该配置行为，不要在单个测试文件重复安装或重设。
- 本地测试通过不等价于 CI 通过。Flutter 测试 runner 与 CI 的栅格化环境可能不同，Golden 的最终基线/结果以 CI 环境为准；本地结果只能作为额外反馈。
- 执行 Dart/Flutter 命令前按根 AGENTS 核对 `.fvmrc`、`dart --version`、`flutter --version`。
- 先跑最窄测试，再跑受影响 package 完整测试及适用的严格静态分析、格式、矩阵检查。格式化只针对本次修改的 Dart 文件。
- PR 前仍须本地执行受影响包测试；PR CI 会按变更选择受影响 Package，`main` push 执行完整矩阵。共享 `data`/`model` 生产代码、Package 文档契约、全局配置、未知仓库级/Package 根路径及新增/删除/移动 Package manifest 使用全量兜底；不能把未执行的本地验证记为通过。
- 从 `app/` 运行 `LEAK_TRACKING=true flutter test` 检查 disposable 泄漏。
- 未执行的测试、未复现行为和环境限制必须在 PR 中如实说明。

## 9. Agent 自审清单

- [ ] 已搜索同类测试和现有 helper/fixture。
- [ ] 每个新增测试覆盖明确、独立的行为或风险。
- [ ] 没有复制大段 Arrange、JSON、pump 环境或相同断言。
- [ ] 抽取 helper 有多个真实消费者，且没有隐藏关键输入/预期。
- [ ] 没有万能工厂、过度参数化或共享可变实例。
- [ ] fake/mock、数据库、订阅和控制器有清晰生命周期。
- [ ] 关键断言能在回归时失败，不会因空集合/宽泛 matcher 假通过。
- [ ] 测试数据与真实契约一致，没有复制生产算法。
- [ ] 已运行最窄测试、受影响包测试并检查矩阵。
- [ ] PR 描述列出新增测试验证的独立行为和未覆盖项。

## 10. 测试运行器主机故障

`flutter test` 在测试加载前失败，不代表测试/应用代码有问题。Linux/Termux 常见错误为 `flutter_tester: library "libvk_swiftshader.so" not found`。按环境安装 `swiftshader`（Termux 为 `pkg install swiftshader`），不要用任意 `libvulkan*.so` 冒充该库，也不要提交主机特定库。纯 Dart 回退可用 `dart run tool/test_local.dart`；仅在明确要求 Flutter runner 必须可用时用 `--require-flutter`。CI 以 `.github/workflows/ci-test.yml` 为准。
