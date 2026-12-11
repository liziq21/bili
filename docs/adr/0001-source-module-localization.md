# ADR-0001: 数据源模块的用户可见文案本地化

- **状态**：Accepted（架构方向已确定；具体迁移由关联 Issues 分阶段实施）
- **日期**：2026-12-09
- **决策范围**：数据源名称、搜索过滤器组/选项、排序选项、Feed/分区标题等由数据源模块拥有的用户可见文案
- **相关规范**：`AGENTS.md`、`packages/AGENTS.md`、`app/AGENTS.md`、`app/docs/source-injection.md`
- **关联实现**：`app/lib/feature/search/search_label_resolver.dart`、`app/lib/providers/search_label_provider.dart`、`app/lib/feature/home/feed_title_resolver.dart`、`app/lib/providers/feed_title_provider.dart`、`app/lib/providers/media_sources_provider.dart`、`packages/bilibili/`、`packages/youtube/`

## 1. 背景与问题

bili 通过中立能力接口和具体数据源模块组合不同平台的数据能力。数据源模块不仅提供网络数据，也提供平台特有的搜索筛选、排序、Feed 等功能定义。这些定义中的显示文案必须随 App 当前 Locale 变化，同时不能让共享 UI 依赖具体平台包。

当前实现已经建立了部分正确边界：

- Bilibili、YouTube 各自拥有 ARB 和生成的 Localizations。
- 来源专属的本地化 Extension 位于对应来源包。
- `SearchLabelResolver` 位于 App，供共享搜索 UI 使用。
- `search_label_provider.dart` 在组合根识别具体来源类型并调用来源包本地化。
- `packages/data` 保持中立，不依赖 Flutter 或具体来源包。

但现状仍有不一致和扩展风险：

1. `MediaSourceDefinition.name` 是静态字符串，与来源包提供的本地化名称并存，UI 容易选择错误入口。
2. `FilterOption.label` 在不同来源中语义不一致：有的值是翻译 key，有的是直接显示的中文文案。
3. `FilterGroup.label` 同样可能承担默认文案职责，无法明确区分稳定标识与展示内容。
4. `MediaSourceSearchLabelResolver` 使用具体 Dart 类型分发。新增来源或新增来源专属类型时，组合根需要持续增加分支。
5. 部分过滤器交互会把来源专属 FilterGroup 转换为中立对象，原始 Dart 类型丢失；依赖类型识别会失效。
6. 当前 Feed 标题等其他来源专属展示文案尚未纳入统一、可发现的规范。

## 2. 决策目标

- 每个来源模块拥有并维护自己的来源专属翻译资源。
- 同一份来源定义在不同 Locale 下动态显示正确文案。
- 稳定 ID/value 与用户可见翻译彻底分离。
- 共享 UI 只依赖中立模型和 App 提供的解析能力，不导入具体来源包。
- App 组合根是具体来源包的唯一组装/分发边界。
- 新增来源时不修改既有来源的实现；只需增加该来源的翻译资源、适配声明和组合根注册。
- 缺失翻译、未知来源和未知选项有明确、可测试的 fallback。
- 不为本地化引入对网络层、领域模型或纯 Dart 数据包的 Flutter 依赖。

## 3. 非目标

本 ADR 不决定：

- 第三方来源的运行时动态下载、热插拔或 Dart 动态代码加载。
- 用户贡献翻译、远程翻译服务或服务端 Locale 协商。
- 平台 API 请求参数、排序值或过滤值的业务语义。
- App 自身通用文案的归属。App 自有文案仍由 App ARB 管理。
- 数据源能力接口（如 VideoSearchRemoteDataSource）的整体重构。
- 立即一次性迁移所有已有来源和所有 UI。迁移由关联 Issues 分阶段完成。

## 4. 核心决策

### 4.1 翻译资源归属来源模块

- 来源专属文案由来源包拥有，继续使用该包自己的 ARB、LocalizationsDelegate 和生成类。
- App 自身的通用界面文案（按钮、通用空态、通用错误提示、设置说明等）由 App ARB 拥有。
- 不得将 Bilibili/YouTube/其他来源专属筛选器名称、排序名称、Feed 名称复制到 App ARB。
- 来源包的翻译资源应包含所有受支持 Locale 的对应键；新增键时遵循该包现有生成和测试流程。
- App 组合根只调用来源包生成的本地化 API，不复制翻译文本。
- 来源 Adapter 与对应的 `LocalizationsDelegate` 是一组运行时依赖：注册 Adapter 时必须确认该来源 delegate 也已注册到 App 的 Localizations delegates 列表。不能只注册 Adapter 而遗漏 delegate。

### 4.2 稳定标识与显示文案分离

- `MediaSourceDefinition.id`、`MediaSource.id`、FilterOption.value、FilterGroup.key、SortOption.value（或仓库对应稳定字段）是机器可读标识。
- 稳定标识用于比较、请求参数、持久化、恢复选择和解析分发；不得使用翻译后的字符串替代。
- 用户可见文案必须在当前 BuildContext/Locale 下解析，不得在数据源实例创建时缓存为固定字符串。
- 不同来源允许有不同显示名称；显示名称不得作为 source ID。
- `label` 若保留，只能作为有明确文档语义的中立 fallback，不得一部分表示翻译 key、一部分表示最终 UI 文案。长期目标是让中立模型不承担来源专属 UI 文案职责。

### 4.3 本地化解析留在 Flutter 表现/组合层

- `packages/data` 是中立纯 Dart 契约层，不引入 `BuildContext`、`Localizations`、Flutter SDK 或 App 依赖。
- 不把 Flutter 本地化 Adapter 接口放入 `packages/data` 或纯 Dart `packages/model`。
- 当前阶段保留 App 的 `SearchLabelResolver` / 来源标签解析职责；可以逐步扩展为覆盖 source name、filter option、filter group、sort、feed title 的 App-owned resolver/registry。
- Feed 标题已有独立的 `FeedTitleResolver` 契约（`app/lib/feature/home/feed_title_resolver.dart`）和组合根实现 `MediaSourceFeedTitleResolver`（`app/lib/providers/feed_title_provider.dart`），后者已经按 sourceId 分发并调用来源包的 feed title 本地化 API：对已知来源，只有 `feedId` 未知时 `feedTitle` 才返回 `null` 并由调用方回退；若对应来源的 `LocalizationsDelegate` 未注册，`BilibiliLocalizations.of` / `YoutubeLocalizations.of` 返回 null，Adapter 回退到来源声明的备用 Locale（#997 已补上该安全回退，覆盖见 `app/test/feature/home/feed_title_localization_test.dart`）。该实现是现有能力，不得另造重复的 Feed resolver。迁移时只保留 `FeedTitleResolver` 的调用契约（接口形状及调用方依赖），不保留现有实现中“当前 Locale 缺失时直接使用调用方数据层标题快照”的旧回退顺序；实际回退优先级必须按本 ADR §4.5 执行，即当前 Locale、来源配置的备用 Locale，最后才是调用方传入的 fallback。不得将旧实现行为误当作需要兼容的 fallback 语义。本地化注册机制应复用其 sourceId 分发经验。是否将搜索标签与 Feed 标题的底层注册表收敛为同一 Registry 属于实现选择，只有在不破坏现有调用方/测试且确实减少重复时才做；不要求把两个面向不同 UI 能力的 resolver facade 强行合并。
- 解析接口的输入应包含规范化 `sourceId` 和稳定业务标识/中立对象；在需要来源专属对象时允许组合根适配，但共享 UI 不得对具体来源类型做 switch。
- 来源模块继续通过自己的 Extension/函数暴露 Localizations 访问；App 组合根注册闭包/Adapter，将中立请求委派给正确来源包。
- App-owned Adapter 是组装时的适配对象，不意味着来源包依赖 App。禁止反向依赖。

### 4.4 注册与分发

- 具体来源包只允许在 App 组合根导入，遵守 `app/docs/source-injection.md`。
- 组合根为每个已集成来源注册一份本地化 Adapter/解析回调；注册键使用规范化 source ID。
- 注册表必须校验 ID 唯一性，避免静默覆盖。
- 新增一个来源时只新增该来源的注册项和适配代码，不修改既有来源 Adapter 的内部逻辑。
- 目前是编译期静态注册。新增 Flutter package 后仍需在 App 依赖和组合根显式注册；不得声称已经支持运行时自动发现或动态插件。
- 注册/配置必须同时覆盖 Adapter 与来源 `LocalizationsDelegate`，并检查来源资源实际支持的 Locale 与 App 的 `supportedLocales`。
- 若采用 delegate 内部 Locale fallback，delegate 的 `isSupported` 必须接受需要回退的 App Locale（例如通过规范化语言代码判断）；`load` 再将该 App Locale 映射到来源明确配置的备用 Locale。不能只在 `load` 中实现映射却让 `isSupported` 返回 `false`，否则 Flutter 会跳过该 delegate。该映射只影响该来源资源，不得改变 App 或其他来源的 Locale。
- 若采用解析层显式读取备用 Locale，则 Adapter 必须能安全取得该 Locale 对应的资源；两种方式均须保证缺少当前 Locale 不会触发本地化访问器强制解包异常。
- 若来源只提供部分 Locale，必须明确该来源回退到哪个 Locale，并确保该 Locale 的资源存在；不得假设 App 当前 Locale 一定能从来源 delegate 取得对象。
- 如果未来确有多个 App 消费同一来源本地化契约，再评估抽取独立 Flutter presentation package；当前不为抽象而新建 package。

### 4.5 Fallback 策略

解析顺序应明确且统一，并以“单条文案是否取得有效译文”为判断单位，而不是仅判断整套资源包是否存在：

1. 按规范化 source ID 找到来源 Adapter；未注册来源直接进入安全的中立/App fallback，不得借用其他来源的翻译器。
2. 对当前 App Locale，尝试解析该稳定 option/group/sort/feed ID。只有取得非空、有效的译文才算成功；资源包存在不代表其中每个条目都有译文。
3. 如果当前 Locale 下该条目没有有效译文（包括资源包缺失、条目缺失或空译文），尝试该来源明确配置且实际可用的备用 Locale。备用 Locale 是来源级策略，必须可发现、可测试，不能由某个 resolver 随意猜测。
4. 若来源使用 Flutter gen_l10n 生成代码，并由模板语言自动填补缺失条目，模板语言必须与该来源声明的备用 Locale 一致；否则生成代码可能在显式 fallback 逻辑执行前就返回模板文本，造成 ADR 声明的回退顺序无法兑现。若无法保证一致，应通过可区分缺失条目的资源/解析方式显式查询备用 Locale。
5. 当前 Locale 与来源备用 Locale 均没有该条有效译文时，使用该模型明确提供的中立 fallback（仅在其语义确实是可显示文案时）。
6. 若无安全的中立 fallback，显示 App 定义的通用占位/可诊断 fallback；不得把内部 key、空字符串或 null 直接展示给用户。
7. 未注册来源、重复注册和未知业务标识必须可测试；开发期应有足够诊断，不得静默把某来源选项交给另一个来源的翻译器。

来源 delegate 自身通过 Flutter Locale resolution 返回备用语言资源，或 Adapter/resolver 显式读取备用 Locale，均可作为实现方式；但两条路径对用户必须产生一致结果。若采用 delegate 路径，必须同时满足 isSupported 接受需要回退的 App Locale、load 将其映射到来源备用 Locale；若采用解析层路径，则必须在单条译文缺失时也查询备用 Locale。不得因某来源 delegate 只在整套资源缺失时回退，或因当前 Locale 的资源包存在而跳过备用资源查询，导致两种接入方式产生不同结果。

Feed 标题迁移必须遵循同一单条文案回退顺序：保留 FeedTitleResolver 的调用契约，但 MediaSourceFeedTitleResolver 应先尝试当前 App Locale 的 Feed 标题，再尝试来源配置的备用 Locale，最后才使用调用方传入的数据层标题快照作为安全 fallback。不得把现有“当前 Locale 缺失即直接使用数据层标题”的旧行为误写成目标优先级；迁移时应同步检查首页与配置编辑器等调用方。

不得把 YouTube 的 Localizations 当作全局默认翻译器，也不得因为两个来源碰巧使用相同 key 就共享来源专属翻译。

移除现有跨来源默认翻译路径之前，必须先补齐所有来源当前实际展示的组标题翻译。例如当前 Bilibili 的 `VideoDurationFilter` 使用 `duration` 组 key，英文显示当前借用 YouTube 的 `filterGroupDuration`；Bilibili 必须先拥有自己的中英文时长组标题资源，并确保原始组与转换后的中立 `SingleFilterGroup` 都能解析。不得在切换后让英文界面退回中文、空白或内部 key。

### 4.6 FilterGroup 在交互转换后的身份

- 过滤器组的本地化不得依赖 Dart 运行时类型。
- 过滤器组在被复制、选择、序列化或转换为中立类型后，必须保留其稳定 key；解析时使用 source scope + group key。
- 如果现有 FilterGroup 没有来源作用域，来源 ID 应由持有该过滤器组的搜索/来源上下文提供，而不是重复塞入每个 FilterOption。
- 同一个 key 在不同来源可以有不同含义；跨来源不得假定 key 相同就代表同一个本地化资源。
- 需要跨来源通用的概念（例如 duration）可以共享语义 ID，但翻译归属仍需由当前来源或明确的通用词汇表决定。

## 5. 文案分类与归属表

| 文案类别 | 例子 | 翻译资源所有者 | 解析入口 |
|---|---|---|---|
| App 通用 UI | 搜索、取消、重试、通用错误 | App | AppLocalizations |
| 来源显示名称 | Bilibili、YouTube | 对应来源包 | Source localization resolver |
| 来源过滤器组 | 时长、地区、类型 | 对应来源包 | Source localization resolver |
| 来源过滤选项 | 10 分钟以下、全部用户 | 对应来源包 | Source localization resolver |
| 来源排序选项 | 最新、最相关、最多播放 | 对应来源包 | Source localization resolver |
| 来源 Feed/分区标题 | Trending、Gaming、Live | 对应来源包 | Source localization resolver |
| API/调试诊断 | HTTP 状态、解析失败原因 | 代码/日志，不作为 UI 翻译资源 | 日志与错误处理层 |

## 6. 推荐目标形态

以下为职责示意，不是要求逐字照搬的最终 API：

```dart
// App-owned Flutter presentation contract.
// Do not put BuildContext in packages/data.
abstract interface class SourceLocalizationAdapter {
  String get sourceId;

  String sourceName(BuildContext context);

  String? filterOptionLabel(
    BuildContext context,
    FilterOption option,
  );

  String? filterGroupLabel(
    BuildContext context,
    FilterGroup group,
  );

  String? sortLabel(
    BuildContext context,
    SortOption option,
  );

  String? feedTitle(
    BuildContext context,
    String feedId,
  );
}
```

实现方式允许按迁移成本调整：

- 来源包继续导出自己的本地化 Extension，例如 `localizedSourceName(context)`、`labelWithL10n(...)`。
- App 组合根创建 Adapter/闭包，调用来源包 API。
- App resolver 按 source ID 查找 Adapter，并统一处理 fallback。
- 若当前接口无法携带来源 ID，应由调用方的 source scope 提供，不要仅靠具体类型推断。

不要为尚不存在的能力强行增加大量空方法。可根据实际使用情况拆分 source identity、search labels、feed labels 等小型能力接口，但注册和 fallback 规则必须统一。

## 7. 现有实现到目标形态的迁移

### 阶段 0：规范确立

1. 建立根级架构原则文档，定义模块依赖方向、文案归属、稳定 ID 和组合根职责。
2. 更新根 `AGENTS.md`、`packages/AGENTS.md`、`app/AGENTS.md` 和必要的目录级 AGENTS，写入短规则并链接到唯一事实源。
3. 将本 ADR 和迁移 Issues 加入相关规范文档的索引。

### 阶段 1：盘点和语义统一

1. 盘点所有 `FilterOption`、`FilterGroup`、`SortOption`、Feed title、来源名称及其显示位置。
2. 为每个字段标注：稳定标识、请求值、翻译 key、fallback 文案，避免语义混用。
3. 设计兼容迁移，不改变现有 API 请求参数和用户已保存的选择。
4. 明确 FilterGroup 复制/转换时保留 key 与 source scope 的方式。

### 阶段 2：来源名称和搜索标签解析

1. 将来源名称 UI 统一切换到当前 Locale 的解析入口。
2. 扩展 App resolver/registry，按 source ID 分发。
3. Bilibili/YouTube 各自提供 Adapter 回调；共享 UI 不导入具体来源包。
4. 将每个来源 Adapter 与其 LocalizationsDelegate 配套注册，并验证 App 支持的 Locale 都能取得安全的来源 Localizations；对部分 Locale 覆盖定义显式回退。
5. 在删除跨来源默认翻译器前，补齐 Bilibili 等来源当前依赖该默认路径的组标题翻译（至少覆盖 Bilibili duration group 的中英文），并验证原始 FilterGroup 与中立副本。
7. 删除对某一来源作为默认翻译器的隐式依赖。
8. 为未知来源、未知 key、缺失翻译定义 fallback。

### 阶段 3：模型清理与功能覆盖

1. 逐步移除 `FilterOption.label` / `FilterGroup.label` 的双重语义。
2. 确保过滤器复制、选中、恢复时稳定 ID 不丢失。
3. 将 Feed/分区标题纳入同一来源本地化规范。
4. 检查其他来源专属用户可见文案，不将其误放入 App ARB。

### 阶段 4：护栏和回归

1. 增加来源本地化注册唯一性、fallback 和 Locale 切换测试。
2. 增加架构 import 测试，阻止共享 UI 导入具体来源包。
3. 增加测试确保 `packages/data` 不依赖 Flutter。
4. 为 Bilibili、YouTube 至少覆盖中英文、未知 key、过滤器组转换后的解析。
5. 更新文档和新增来源模板/检查清单。

## 8. 测试与验收原则

- 切换 Locale 后，同一个 source ID/option ID 应显示新 Locale 的文案，无需重新创建数据源实例。
- source ID、FilterOption.value、FilterGroup.key、SortOption.value 在 Locale 变化前后保持不变。
- 同一稳定 key 在不同来源可解析成各自的文案。
- FilterGroup 转为中立副本后仍能正确解析。
- 未注册 source 不得回退到其他来源的翻译。
- 未知选项不得显示翻译 key 或空字符串。
- 注册重复 source ID 时应显式失败。
- 共享 UI 不得 import `package:bilibili` / `package:youtube`。
- `packages/data` 不得依赖 Flutter、本地化生成类或 App。
- 测试使用固定 Locale、fake adapter 和纯内存数据，不访问真实网络。
- fake adapter 单元测试之外，必须至少通过真实 App 的 `MaterialApp` / `localizationsDelegates` 配置验证来源 delegate 确实注册、受支持 Locale 能读取资源、来源缺少当前 Locale 时按备用 Locale 回退且不触发强制解包异常。测试应复用 `sourceLocalizationsDelegates` 与 `media_sources_provider_test.dart` 的现有模式；仅 mock resolver 返回预设字符串不满足该验收项。

## 9. 被考虑的方案

### 方案 A：所有来源文案放入 App ARB

**拒绝。** App 会逐渐成为平台翻译的所有者，新增/删除来源需要同步改动 App 翻译，模块边界被削弱，翻译键也容易与平台实现脱节。

### 方案 B：FilterOption.label 直接存最终文案

**拒绝作为长期方案。** 无法随 Locale 动态变化，并且当前来源间语义已经不一致。

### 方案 C：FilterOption.label 统一存翻译 key，由 App 一个大 switch 解析

**不作为目标方案。** 比直接存文案更稳定，但 App 仍需知道每个来源的具体类型和翻译 API；新增来源会持续扩大 switch，且 key 的命名空间和来源归属容易混淆。

### 方案 D：把 Flutter Localizations 放进 packages/data

**拒绝。** 会让中立纯 Dart 数据契约依赖 Flutter 表现层，破坏现有包边界。

### 方案 E：来源包拥有 ARB，App 组合根注册来源本地化 Adapter，UI 使用统一 resolver

**采纳。** 兼顾模块翻译所有权、共享 UI 解耦、静态 Flutter 编译依赖和清晰的组装边界；不引入动态插件系统或过度抽象。

## 10. 风险与约束

- App 组合根仍然需要显式注册新来源，这是静态依赖与 Flutter Localizations 的合理成本，不应伪装成自动发现。
- 如果只用 source ID + 字符串 key，需防止 key 冲突和拼写错误；优先使用明确的命名空间/常量。
- 移除 label 前必须检查所有调用方、排序/过滤 UI、活跃筛选 chips、持久化恢复与测试。
- 不得改变 API 请求所需的 value/paramValue，也不得将翻译文本写入数据库。
- 迁移过程中允许短期兼容旧 label，但必须标记弃用目标和清理 Issue，不允许无限期双轨。
- 文档中的示例 API 仅表达边界；最终类型/文件位置应在实施 Issue 中根据现有代码确认。

## 11. 后续工作项

- 建立架构原则文档并同步 AGENTS 规则。
- 盘点并规范来源专属文案、稳定标识与 fallback。盘点结果见
  [`docs/source-localization-migration.md`](../source-localization-migration.md)。
- 统一来源名称的本地化解析入口。
- 将 SearchLabelResolver 演进为按 source ID 注册/分发的解析机制。
- 清理 FilterOption/FilterGroup 的 label 双重语义和类型依赖。
- 补齐 Feed/分区标题等来源专属文案的本地化覆盖与测试。

以上工作应由独立 GitHub Issues 跟踪；实现 PR 必须引用本 ADR，并按阶段完成，避免一次性大改。
