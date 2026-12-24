# Development Guide

## Commit Messages

PR 标题的 conventional-commit 前缀决定 CHANGELOG.md 的分桶（`tool/generate_changelog.py` 的 `TITLE_SECTIONS`）：

| 前缀 | CHANGELOG 分桶 |
|---|---|
| `feat:` / `feat(` / `Add ` / `Implement ` | Added |
| `fix:` / `fix(` / `Fix ` | Fixed |
| `docs:` / `docs(` | Documentation |
| `test:` / `test(` | Tests |
| `refactor:` / `refactor(` / `design:` / `design(` / `style:` / `style(` / `perf:` / `perf(` | Changed |
| `chore:` / `chore(` / `ci:` / `ci(` | Maintenance |
| `⚡ Bolt:` | Changed |
| `🎨 Palette:` | Changed |
| `🛡️ Sentinel:` | Fixed |
| 无前缀（中文标题含「修复」「修正」等关键词） | Fixed / Other |

PR 上的 `c:` 标签优先于标题前缀分桶。agent 派单时须在 brief 中指定 PR 标题前缀。

## Do Not Touch

- 不得手动修改生成文件（Drift .drift 产物、l10n 等）。修改源文件后运行对应生成命令。
- 不得在 `app/lib/design/app_icons.dart` 之外引用 `Icons.*`（G3 门禁）。
- 不得硬编码面向用户的文案（日志与错误类文案除外）。
- 不得在测试中访问真实网络。
- 不得使用 `material.dart` 或 `cupertino.dart`，使用 `material_ui`。
- 不得降级 Dart SDK 版本。
- 不得对全库跑 `dart format`，只格式化本次改动触及的文件。
- 不得手写 golden 基线。
- 变更日志不在 CI 中自动生成，也不提交 `CHANGELOG.md`。发布时用 `tool/generate_changelog.py` 重新生成；不要手写变更日志，也不要为变更日志单独开 PR。
- 不得在 `packages/*/lib` 中 import `dart:io`：它在 Web 上编译成 unsupported stub，构建不报错、首次使用才在浏览器里抛 `UnsupportedError`，`flutter analyze` 也看不出来。存量清单在 `tool/package_io_imports_allowlist.txt`（逐条写明原因，只减不增），`tool/check_package_io_imports.py` 在 `Tool Tests` job 中执行该检查：登记项失效、或相对 PR base 新增条目都会报错；`import 'stub.dart' if (dart.library.io) 'dart:io';` 这种条件导入在 Web 上不会选中 io 分支，不算违规。
- 不得把 agent 记忆目录 `.openhands/` 提交进仓库。它记录的是某台机器上的运行环境与操作经验，不是产品内容，已在 `.gitignore` 里忽略；需要保留就留在本地工作树。
- 不得在 `.github/workflows/` 中把外部 action 引用到可变 ref（分支、tag、短 SHA）。每个外部 `uses:` 必须是 40 位 commit SHA 或 `docker://…@sha256:` 摘要，本地 `./` 复用 workflow 除外。`tool/check_workflow_action_pins.py` 在 `Tool Tests` job 中执行该检查，并额外拦截 `pull_request_target` 向未固定 action 传递 secret 的写法。

## SDK Versions

**文档不得自行硬编码具体 Flutter/Dart SDK 版本号作为事实源**；需要说明版本时链接到 `.fvmrc` / 根 `pubspec.yaml`，版本值只能从可执行配置读取。

`.fvmrc` 是本地开发与单版本格式门禁的精确 SDK 来源（以 `.fvmrc` 中声明的 `flutter` 值为准，自带的 Dart 版本由该 Flutter 版本决定）；根 `pubspec.yaml` 的 `environment` 是包的最低约束，也是 CI 矩阵的输入。两者必须保持下限与本地 pin 一致。

**执行任何 `dart` / `flutter` 命令前，先分别确认两个 SDK 与 `.fvmrc` 一致**（`dart --version` 与 `flutter --version`）。不一致时不要继续，改用 `fvm dart` / `fvm flutter`，或先切换到 `.fvmrc` 中声明的版本。两个都要看：PATH 里的 Dart 与 Flutter 可能来自不同 SDK，且 Flutter 自带的 Dart 可能与独立安装的 Dart 冲突——只核对 `dart --version` 匹配，仍可能让后续 `flutter` 命令跑在另一个版本上。

原因：`dart format` 的输出随 SDK 版本变化，同一份源码在不同 formatter 上会得到不同排版。agent 在与仓库不一致的 SDK 上跑一次格式化，它碰过的每个文件都会被整体重排；如果这些文件此后又与 main 前进过的版本撞车，PR 就会变成 dirty，而这类 dirty 的净差异里混着「把 main 已合内容改回旧写法」的回退，只能关单重开。2026-10-04 的六条 PR 全部是这个成因。

CI 的 Flutter 版本由根 `pubspec.yaml` 的 `environment` 约束经 `pubspec-matrix-action` 展开，产出下限版本（来自 `pubspec.yaml`）与最新 stable 两项；`.fvmrc` 与下限项一致，也是 `rerecord-goldens.yml` 录制 golden 基线所用的版本。**升级 SDK 时 `.fvmrc`、`pubspec.yaml`、ruleset 的 required check 名三者必须同一次改动里一起改。**

## Static Analysis

静态分析统一使用严格档：`--fatal-infos` 与 `--fatal-warnings` 必须同时开启，info 与 warning 都按失败处理。

- 仓库根目录（覆盖 workspace 全部包，含 `app/test/`）：

  ```bash
  flutter analyze --fatal-infos --fatal-warnings
  ```

- 纯 Dart 包（`packages/data`、`packages/model`、`packages/bilibili/bpi`、`packages/youtube/ypi`）在包目录执行：

  ```bash
  dart analyze --fatal-infos --fatal-warnings
  ```

CI 的 `Run analyze` 步骤对 push 与 PR 一律跑上面的严格档，并用 `pipefail` 保留 `flutter analyze` 的退出码；info 级问题会让检查变红。不得通过删减 `analysis_options.yaml` 规则、添加 `// ignore` 注释或改用非 fatal 档来让门禁变绿。

- 官方 BLoC 专项 lint 不在 `dart analyze` 里：规则写在 `analysis_options.yaml` 的 `bloc:` 段，由 `dart run tool/bloc_lint.dart` 执行（CI 的 `Flutter Test Setup` 跑同一命令）。新增或修改 Bloc/Cubit 后跑一次；确需例外时只对具体声明写 `// ignore: <rule>` 并注明原因，不要关闭整条规则，也不要用它掩盖新问题。

## Formatting
提交代码前对本次改动的文件运行格式检查；`analysis_options.yaml` 配置了 `formatter`，默认参数见 `dart format --help -v`。

**只格式化本次改动触及的文件**，不要对整个目录或全库跑，也不要把目录作为参数传给 `dart format`——它会递归处理目录下所有 Dart 文件并改写它们，其中未改动的文件也会被重排。格式化一个你没改过的文件，会把它的排版整体换成当前 SDK formatter 的风格，与 main 上尚未重排的部分形成无意义的大范围差异。

```bash
dart format --set-exit-if-changed <本次改动触及的 Dart 文件，逐个列出>
```

该命令会直接改写被格式化的文件，退出码非 0 表示有文件被修改过（即原格式不符），但不代表修复后仍不符。看到退出码非 0 时，先确认文件已被改写，再重跑一次同样的命令，确认退出码为 0 后才可提交。

**CI 有 `Check Formatting` 门禁**；对全库跑 `dart format --output=none --set-exit-if-changed .`，用 `.fvmrc` 里的单个版本，不跑 pubspec 矩阵。门禁覆盖全库，但仍按上面的纪律只格式化本次改动触及的文件：全库已经是当前 SDK 的排版，改动未触及的文件本来就不会被改写，纪律是为了让你在提交前就看清自己那几个文件的变化，而不是依赖 CI 回头打回。

门禁刻意不跑矩阵版本：`dart_style` 会在 patch release 里带非语言版本化的样式修复（例如枚举主构造函数的尾逗号），两个 SDK 版本的 formatter 输出可能不同，同一份代码在一个版本绿、另一个版本红，门禁本身就变成随机失败。一个权威版本足够拦住「未格式化的代码进 main」这件事。**因此 `.fvmrc` 升级时门禁行为可能一次性变化**：先用 CI 同款命令 `dart format --output=none --set-exit-if-changed .` 评估变化；只有明确把全仓库格式迁移纳入该升级 PR 时，才按迁移清单逐文件格式化，否则仍只格式化本次改动触及的文件。

注意：代码格式化命令严禁频繁使用，理想情况下仅完成所有代码修改后使用一次。

## Language
- 注释、文档、commit message 可用中文或英文，根据上下文灵活选择。
- 保持代码库内的一致性，同类文件建议统一语言。

## Module Separation
- 在 `app/lib/feature/` 中添加应用功能。将共享逻辑、工具或数据模型添加到 `packages/` 下的对应包。

## UI Framework
- 不得使用 `flutter/material.dart` 或 `flutter/cupertino.dart`，改用 `material_ui`。
- **官方部件优先原则**：编写任何 UI 组件前，必须先检索并优先使用 Flutter SDK 已有的官方现成部件（本仓库经 `material_ui` 引入的 Material 组件）。严禁用多层 `Container` / `Row` / `Column` 手动拼凑官方已有的标准组件；只有官方部件确实无法满足需求时才自行组合，并在代码注释中说明为什么现成部件不适用。

## Generated Files
- 不要手动修改生成文件（如 Drift .drift 产物、l10n 等）。需要变更时修改源文件，再运行对应的生成命令重新生成：修改 Drift 或其他由 build_runner 管理的源文件后，运行 `build_runner build`；修改 ARB 文件后，从对应 Flutter package 目录运行 `flutter gen-l10n`。

## Copy and Localization

- 应用自有的面向用户文案（label、title、tooltip、hint、SnackBar、错误提示、空态文案）必须放在 `app/lib/l10n/app_.arb`（英文，gen-l10n 模板）与 `app/lib/l10n/app_zh.arb`（中文），两个文件**键必须完全一致**，值分别为英文与中文。通过 `AppLocalizations.of(context)` 读取，不得硬编码在 Dart 源文件里。
- 平台来源专属的文案（例如某个来源的搜索筛选/排序标签）由该来源包的本地化资源拥有；当前搜索标签由组合根的 `SearchLabelResolver` 解析，Feed 标题由 `FeedTitleResolver` / `MediaSourceFeedTitleResolver` 解析。目标边界、稳定标识、来源注册与 fallback 原则以 [架构原则](architecture-principles.md) 为准，fallback 判定顺序与决策依据以 [ADR-0001](adr/0001-source-module-localization.md) 为准；后续实现按关联 Issues 分阶段迁移。不要把来源文案搬进应用 ARB，也不要在共享组件里硬编码。`hardcoded_copy_test.dart` 只扫描 `app/lib`，来源包文案不受应用 ARB 键约束。
- **日志与错误类文案可以硬编码英文**。这是本规则唯一需要的例外，且不需要任何豁免机制：护栏断言的是「不得有非 ASCII 字面量」，ASCII 天然满足。不要为此引入 ignore 注释或白名单。
- 注释、文档、commit message 不受本规则约束（见 Language Flexibility 段）。
- 这条规则由 `app/test/golden/hardcoded_copy_test.dart` 机器执行，不是纸面约定：断言 `app/lib` 下非生成的 `.dart` 文件里不存在非 ASCII 字符串字面量。唯一的路径级排除是 gen-l10n 的产物目录 `app/lib/l10n/localization_file/`（ARB 的值是它的源，不是硬编码处）。
- ARB 内不得出现重复 key：`tool/check_arb_duplicate_keys.py` 在 `Tool Tests` job 中运行。`json` 与 gen-l10n 都是 last-wins，重复 key 会静默丢弃前一条的值与 `@key` 描述。
- ARB 内不得留下无引用的 key：`tool/check_unused_arb_keys.py --check` 在 `Tool Tests` job 中运行。默认扫描 app 与 `packages/*/lib/l10n` 的全部源 ARB，引用根为 `app/lib`、`app/test` 与 `packages`（引用可能跨层，任一处读到即视为使用）。gen-l10n 会为每个 key 生成 getter 与每个 locale 的取值，死 key 会永久烧掉生成代码并让翻译待办分不清「未翻译」和「已废弃」。确需保留时写进 `tool/unused_arb_keys_allowlist.txt` 并注明理由（一行一个 key，`#` 起注释）；该 key 重新被引用或删除后，`--check` 会因这条过期条目失败，须在同一次改动里删掉它。
- 该护栏与 Screenshot Tests 段的字体子集契约是**两件事**：前者管文案放在哪，后者管渲染时有没有字形。新增中文文案需同步改 `app_zh.arb`；子集缺字时按顺序做三步：先跑 `tool/generate_subset_characters.py --check`（STALE 分支会打印完整的 `pyftsubset` 重切命令，`--write` 之后清单就新鲜了，那时不再打印），再 `--write` 更新清单，然后用上一步打印的命令重切 OTF（仓库内没有 `bin/bili-fonts`，源字体 `NotoSansCJK-Regular.ttc` 也不内置，命令里带了下载地址与 face 编号）；清单与 OTF 先提交并推到分支，基线才能由 `rerecord-goldens.yml` 重录（该 workflow 检出的是分支，不是本地工作树）。
- `l10n.yaml` 的 `supported-locales` 必须显式列出 `en` 与 `zh`。`en` 是 gen-l10n 的模板语言，也是生成的 `AppLocalizations.supportedLocales` 首项（缺失 key 时的回退来源）。
- **运行时默认语言是中文，不是英文**。`app/lib/app.dart` 在 `MaterialApp.router` 的 `supportedLocales` 首位放入 `Locale('zh','CN')`，`localeResolutionCallback` 对不支持的系统语言回退到该首位，因此默认渲染 `app_zh.arb`；系统语言为 `en` 时渲染 `app_.arb`（英文）。`notification_locale.dart` 的兜底同样回落到 `zh`。改动默认语言时必须同时改 `app.dart`、本段与 `notification_locale.dart`。


## Golden Screenshots

- 应用使用 Alchemist 的 CI golden 基线（`app/test/flutter_test_config.dart` 禁用了 `platformGoldensConfig`）。文字以仓库锁定的字体子集（`app/test/fonts/NotoSansSC-golden-subset.otf`，通过 `FontLoader` 加载）的真实字形渲染，而非 Ahem 占位框——同文件的 `ciGoldensConfig` 中 `obscureText: false` 允许此行为。Alchemist 的 `obscureText` 默认值（`true`）会强制 CI 变体使用 Ahem 字体并忽略主题的 `fontFamily`，该设置是关键配置。
- **为什么用可读字形**：Ahem 将每个字形绘制为 1em 宽且任意两个字符渲染为相同像素，因此 12 个 `i` 的标题与 12 个 `W` 的标题字节完全相同（实测 0 字节差异），文字换行、溢出和字形宽度回归对门禁不可见。字体子集使这些差异可见。
- **代价明确说明**：可读字形换来了对栅格化的依赖。相同字体字节不保证跨 Flutter 版本或平台的相同像素。跨机器一致性依赖 `diffThreshold`，在一个工具链下录制的基线不自动适用于另一个工具链。
- **基线只由 `rerecord-goldens.yml` 录制**：`ci-test.yml` 只比较不更新基线。不得手写基线，不得用本地 PNG 让 CI 变绿。功能分支需要更新基线时，用 `rerecord-goldens.yml` 的 `target_ref` 输入指向该分支，**并从该分支派发**（CLI `--ref`，UI 的 Use workflow from），让 run head 落在分支上；只设 `target_ref` 而从 `main` 派发时，run head 是 `main`，要求它出现在 `target_ref` 的历史里（`target_ref` 已包含该 `main` 提交才成立；`main` 之后前进不影响已成立的证明），否则判红——被校验的是基线 PR（base 是 `target_ref`），stacked PR 也应从上层 `target_ref` 派发。
- **来源由 `Check Golden Provenance` 校验**：`ci-golden-provenance.yml`（由 `ci.yml` 调用，校验脚本取自 base 分支，PR 无法修改自己受检的逻辑）对 PR 中新增/修改的 `app/test/golden/goldens/ci/*.png`，找到最后改动该文件的 commit，并在其祖先链（最多遍历 100 个提交）上找成功的 `rerecord-goldens.yml` run；若 rerecord 是从其他 ref 派发、用 `target_ref` 指向本分支，则退回到 PR base 的祖先链。证明成立需要同时满足：run 的 `goldens-<run_id>` artifact 里有该路径且 git blob SHA 与 PR head 一致，且该文件在 run 自己的 head 上不是同一个 blob（artifact 会原样打包整个目录，未重录的文件不算证据）。分支名和 PR 正文可复制，都不是凭据；比对失败即红。此外还要求：该文件在 run 自己的 head 上与 PR head 不同（artifact 会打包整个目录，未重写的旧 PNG 不算证据），且 run 使用的 `rerecord-goldens.yml` 版本曾出现在 PR base 历史上（防止 PR 修改 recorder 后自我认证）。实现见 `tool/check_golden_provenance.py`。
- `diffThreshold` 为 `0.01`，是比较容差——差异像素比例低于此值的测试仍会通过，通过不等于像素精确相等。
- **覆盖范围限制**：golden test 只证明其渲染的 widget 在该主题下的表现。测试 `pumpWidget` 树外的任何像素变化均未被验证。
- **经验教训**：格式不一致（同一 SDK 下 `dart format` 输出不同）曾导致 2026-10-04 的六条 PR 全部 dirty，只能关单重开。

## Dart Language and Syntax
- Do not arbitrarily downgrade the Dart SDK version.
- Prioritize using primary constructors and concise syntax features available in the Dart SDK declared in root `pubspec.yaml`; do not write syntax that requires a newer SDK than the root constraint.

### Primary Constructors and Concise Syntax
权威规范见 Dart constructors — Concise constructor syntax: https://dart.dev/language/constructors#concise-constructor-syntax；本仓库特例见下文的无参类规则。

- **Primary constructors may be parameterless for enums.** Keep explicit empty parentheses for parameterless enum constructors.
  ```dart
  enum ThemeConfig() { followSystem, light, dark; }
  ```
- **Parameterized primary constructors**: Use `var`/`final` in the parameter header to implicitly declare and initialize fields.
  ```dart
  class Person(final String name, var int age);
  ```

- **Constant Constructors**: Place `const` before `class`, `enum`, or `extension type`.
  ```dart
  class const UserProfile(final String id, final String name);
  enum Priority(final int level) { low(1), high(2); }
  ```
- **Class Body Constructors**: Omit repeating class names for secondary (`new`) and factory (`factory`) constructors in class bodies.
  ```dart
  class Logger {
    new(this.name);
    factory fromJson(Map<String, dynamic> json) => Logger(json['name'] as String);
    final String name;
  }
  ```
- **Initializer Scope & Body**: Use `this : initializerList { body }` for assertions or post-initialization logic.
  ```dart
  class Rectangle(final int width, final int height) {
    final int area;
    this : assert(width > 0), area = width * height;
  }
  ```

### Immutability and Value Equality
- **`@immutable`**: Always apply `@immutable` from `package:meta` to data models, state classes, DTOs, and value objects.
- **`EquatableMixin`**: Use `package:equatable` (preferably `EquatableMixin` to preserve class hierarchies) for structural equality on state classes and models. Include all identifying properties in `props`.

