# Bili App Project Overview & Guidelines

This repository is a Flutter workspace project with a modular structure separating the main application in `app/` and reusable sub-packages in `packages/`.

## 项目结构

- `app/`: The main Flutter application.
- `packages/`: Shared packages/modules (`bilibili`, `youtube`, `data`, `model`). `packages/components/` is currently reserved and has no `pubspec.yaml`, so it is not a workspace package.

## 规范文档

Before writing or modifying code in this repository, read the specification files that govern your change. 这份清单是地图；每个文件是事实源——规则不在此重复。

### 规则归属与优先级

- Executable configuration is authoritative for what the tooling actually does: `.fvmrc`, the root `pubspec.yaml`, `analysis_options.yaml`, package `pubspec.yaml` files, and `.github/workflows/`.
- `AGENTS.md` rules apply to the directory they are in. When rules overlap, the most specific applicable `AGENTS.md` wins; a package rule may narrow a root rule but must not silently contradict it.
- `docs/architecture-principles.md` owns the long-term architecture principles: module dependency direction, capability-first, source-module ownership, localization boundaries, stable identifiers, registration and fallback. `AGENTS.md` files keep short rules and link to it instead of redefining those facts.
- `app/AGENTS.md` owns application-wide rules; `app/lib/AGENTS.md` owns app-source responsibilities and dependency boundaries. `app/docs/design-system.md` owns color, theme, token, contrast, and icon policy. `packages/AGENTS.md` owns shared-package and generic API-package boundaries; `bpi/AGENTS.md` and `ypi/AGENTS.md` record platform-specific facts and platform implementation details, not a second copy of the generic API rules.
- `README.md`, learning journeys, journals, and postmortems provide context or history. They must link to the owning rule instead of creating a second source of truth. `docs/runbook.md` is normative only for incident recovery steps.
- If a document and executable configuration disagree, do not guess: fix the document or configuration in the same change, and state which behavior is intended.

### 文档维护义务

- 可执行配置（`.fvmrc`、`pubspec.yaml`、`analysis_options.yaml`、workflow 文件等）是 SDK 与工具行为的唯一事实源。文档中不得自行硬编码具体 SDK 版本号作为事实源。
- 文档与可执行配置不一致时，以可执行配置为准，文档须在同一次改动中修复。
- 改 CI workflow 或 golden 基线时，同步更新 `docs/postmortems/README.md` 中的引用。

**开工前必读：**

- [`AGENTS.md`](AGENTS.md) (root) — universal guidelines: language, module separation, UI framework constraints, generated files, strict static analysis, screenshot testing, primary constructor syntax, immutability, testing.
- [`app/AGENTS.md`](app/AGENTS.md) — owner of application-wide Flutter rules, styling entry points, Drift conventions, DI overview and caching strategy.
- [`app/lib/AGENTS.md`](app/lib/AGENTS.md) — owner of source-level module responsibilities and dependency rules; detailed supplement to `app/AGENTS.md`.
- [`packages/AGENTS.md`](packages/AGENTS.md) — package classification, data layer rules, API sub-package conventions (`bilibili`/`youtube`), CI test scope.
- [`app/docs/design-system.md`](app/docs/design-system.md) — design token policy: color literal allow-list, contrast requirements, token roles, icon single source and selected/unselected icon pairs. **Must read before touching any UI colors, icons, tokens, or theme code.**
- [`packages/bilibili/bpi/AGENTS.md`](packages/bilibili/bpi/AGENTS.md) — Bilibili API sub-package rules.
- [`packages/youtube/ypi/AGENTS.md`](packages/youtube/ypi/AGENTS.md) — YouTube API sub-package rules.
- [`.coderabbit.yaml`](.coderabbit.yaml) — CodeRabbit review configuration (language, review profile, ignore rules).
- [`CONTRIBUTING.md`](CONTRIBUTING.md) — contribution workflow: branch naming, pre-commit checks, and CI status checks.
- [`.fvmrc`](.fvmrc), [`pubspec.yaml`](pubspec.yaml), [`analysis_options.yaml`](analysis_options.yaml), and [`.github/workflows/`](.github/workflows/) — executable SDK, dependency, analysis, and CI behavior; consult these when a rule mentions a command, version, or gate.
- [`docs/runbook.md`](docs/runbook.md) — incident recovery: reverting merged PRs, re-recording golden baselines, unsticking stale CHANGES_REQUESTED.
- [`docs/product-boundary.md`](docs/product-boundary.md) — 产品边界：只读客户端，不登录、不向平台写。**新增功能、评审工单、triage 判档前必读**；工单标题/描述与它冲突时以它为准。
- [`docs/product-roadmap.md`](docs/product-roadmap.md) — 产品路线图：已确认的统一订阅 Feed、混合内容类型、前台更新 + 手动刷新决策，阶段目标与用户旅程验收。**规划产品功能、拆分 Issue 或评估优先级前必读**；产品边界仍以 `docs/product-boundary.md` 为准。
- [`docs/architecture-principles.md`](docs/architecture-principles.md) — 架构原则：模块依赖方向、能力优先、来源包文案所有权、本地化边界、稳定标识与显示文案分离、Locale 动态性、静态注册与 fallback。**新增来源、改本地化边界、改稳定标识或 fallback 顺序前必读。**
- [`docs/adr/0001-source-module-localization.md`](docs/adr/0001-source-module-localization.md) — ADR-0001：数据源模块的用户可见文案本地化；本地化决策背景、方案对比与 fallback 判定顺序（§4.5）的事实源。
- [`docs/adr/0002-source-architecture.md`](docs/adr/0002-source-architecture.md) — ADR-0002（Proposed，获批并由 #1067 落地后生效）：面向数十个数据源的能力契约、注册与生命周期架构；能力组合、来源隔离、身份命名空间、契约测试与 AI-first 可开发性的目标决策。**设计或修改数据源能力契约、来源注册、来源生命周期前必读。**
- [`docs/adr/0003-user-configurable-source-features.md`](docs/adr/0003-user-configurable-source-features.md) — ADR-0003（Accepted）：用户可配置的数据源与产品功能；来源启用、来源产品功能开关、Feed 实例开关、有效能力边界、持久化与运行时更新。**实现 #1199–#1204 前必读。**
- [`docs/adr/0004-aggregate-search-consumer.md`](docs/adr/0004-aggregate-search-consumer.md) — ADR-0004（Proposed，评估结论为「保留来源能力、暂缓接入 App」）：综合搜索的 App 消费链边界、证据、重新评估触发条件与将来实施的约束。**评估或接入综合搜索（`search.aggregate`）前必读。**
- [`docs/source-localization-migration.md`](docs/source-localization-migration.md) — 来源专属文案与稳定标识的现状盘点（#996）：每个 FilterOption/FilterGroup/SortOption/Feed/来源名称的稳定值、label 语义、ARB key、调用点、持久化用途与迁移风险。**实现 #997–#1000 前必读。**
- [`docs/postmortems/`](docs/postmortems/README.md) — incident write-ups: root causes and the follow-up actions each one left open. Read before dispatching a task to an external coding agent, and before changing a rule that CI depends on.
- [`docs/performance-baseline.md`](docs/performance-baseline.md) — profile-mode frame-time baseline procedure (named Linux desktop target, scenarios, sample size, metrics, JSON schema) and the `tool/compare_perf_baselines.py` comparison workflow. Read before making or claiming a `⚡ Bolt:` performance improvement; also documents why scheduled agent containers cannot collect a baseline.

### Issue 规范（GitHub Issues）

GitHub Issues is the authoritative project tracking and scheduling system. Its specifications live in:

- [`docs/issue-triage-validation.md`](docs/issue-triage-validation.md) — trial record of the GitHub-issue triage flow; documents the review boundary, comment threading, and evidence standards.
- [`.agents/audits/issue-triage-prompt.md`](.agents/audits/issue-triage-prompt.md) — 通用 Agent 的 GitHub Issue 巡检提示词，定义范围、身份核验、预算、结果分类、脱敏评论与交接格式（当前 v6）。
- [`tool/generate_changelog.py`](tool/generate_changelog.py) — 变更日志生成器；当前不接入 CI，发布时手动运行（见 Release section）。
- Issues and pull requests live natively in GitHub; there is no external tracker to sync. Close an issue in the same turn the fix lands, with a closing rationale comment.

**何时读哪个文件：**

| You are about to… | Read first |
|---|---|
| Write or change any app widget, Bloc, or repository | `app/AGENTS.md` + `app/lib/AGENTS.md` |
| Add or change a shared UI component under `app/lib/ui/` | `app/docs/ui-boundaries.md` + `app/lib/AGENTS.md` (Shared UI section) |
| Touch colors, themes, or design tokens | `app/docs/design-system.md` + `app/AGENTS.md` |
| Add or change an icon, or an icon's selected/unselected style | `app/docs/design-system.md` (R9/R10/G3) + `app/lib/design/app_icons.dart` |
| Add or modify a package under `packages/` | `packages/AGENTS.md` + the relevant sub-package `AGENTS.md` |
| Add a new API endpoint or DTO in `bpi` or `ypi` | `packages/AGENTS.md` (API 子包通用规范 section) + the corresponding sub-package `AGENTS.md` (platform endpoint facts) |
| Add a new data source, change localization boundaries, stable identifiers, or fallback order | `docs/architecture-principles.md` + `docs/adr/0001-source-module-localization.md` + `docs/adr/0002-source-architecture.md` + `docs/source-localization-migration.md` + `app/docs/source-injection.md` |
| Design or change source capability bundles, source registration, isolation, or lifecycle | `docs/adr/0002-source-architecture.md` + `docs/architecture-principles.md` + `app/docs/source-injection.md` |
| Evaluate or wire aggregate search (`search.aggregate`) | `docs/adr/0004-aggregate-search-consumer.md` + `docs/adr/0002-source-architecture.md` + `app/lib/data/repository/search_contents_repository.dart` |
| Change pagination, refresh, or stale-response handling in a list consumer | `docs/architecture-principles.md` (§10 分页消费会话) + `app/lib/domain/paged_request.dart` |
| Add or change source-owned user-facing copy (source name, filter/sort labels, feed titles) | `docs/architecture-principles.md` + `docs/adr/0001-source-module-localization.md` + `docs/source-localization-migration.md` |
| Add or change link resolution (open a user-provided URL, register a source's link resolver, or handle a new in-app link target) | `app/docs/source-injection.md` (§6 resolver 注册与决策顺序) + `app/lib/routing/source_link_navigation.dart` + `packages/data/lib/src/link/source_link.dart` + `app/AGENTS.md` (链接规则) |
| Write a test (unit, widget, or golden) | Root `AGENTS.md` (Testing section) + the test's layer file |
| Use the Dart MCP server (code navigation, analysis, pub) | `app/AGENTS.md` (Dart MCP Server section) |
| Change CI workflows or golden baselines | `.github/workflows/ci-*.yml` + `.github/workflows/rerecord-goldens.yml` + `docs/postmortems/README.md` |
| Change SDK, formatter, analyzer, or package commands | `.fvmrc` + root `pubspec.yaml` + relevant `analysis_options.yaml` + `.github/workflows/ci-*.yml` |
| Dispatch a task to an external coding agent | `docs/postmortems/README.md` + the relevant `.github/workflows/` files — check that the brief has a satisfiable CI path before dispatching |
| Make or claim a performance improvement | [`docs/performance-baseline.md`](docs/performance-baseline.md) + [`.agents/audits/performance-prompt.md`](.agents/audits/performance-prompt.md) |
| Bump the app version or cut a release | The Release section below |

### CI Workflow Map

| Workflow | 触发条件 | 产出 check |
|---|---|---|
| `ci.yml` | push / PR | 唯一入口：调用下面各 `ci-*.yml` 可复用 workflow |
| `ci-format.yml` | 由 `ci.yml` 调用 | Check Formatting |
| `ci-test.yml` | 由 `ci.yml` 调用 | Run Flutter Test (矩阵) |
| `ci-build.yml` | 由 `ci.yml` 调用 | Build Flutter App (android) (矩阵) / Build Flutter App (web)（单版本，`.fvmrc`） |
| `ci-tools.yml` | 由 `ci.yml` 调用 | Tool Tests |
| `ci-skills.yml` | 由 `ci.yml` 调用 | scan-skills（SARIF 上传到 Code Scanning） |
| `ci-golden-provenance.yml` | 由 `ci.yml` 调用 | Check Golden Provenance（PR 改动的 golden PNG 必须可追溯到 `rerecord-goldens.yml` run） |
| `rerecord-goldens.yml` | workflow_dispatch | 生成 golden 基线 PR |
| `release.yml` | workflow_dispatch / tag | 发布构建 |
| `reviewer.yml` | pull_request (opened / reopened / edited / synchronize / ready_for_review / converted_to_draft) | OpenRabbit（advisory，非门禁：`continue-on-error: true`，永远不阻塞合并，不进 ruleset required checks） |

**只有 `ci.yml` 是触发入口，其余 `ci-*.yml` 都是 `on: workflow_call` 的可复用 workflow。** 新增门禁请加进 `ci.yml`，不要新建监听 push/PR 的顶层 workflow：独立监听的 workflow 会在同一个 commit 上另起一个 check suite，Actions 页面按 suite 分行显示，排查时要跨多个 run 对照。

`reviewer.yml` 是该规则唯一的顶层例外，原因有两条：它提交 Native Pull Request Review 需要 `pull-requests: write`，超过 `ci.yml` 声明的调用权限上限（被调用 workflow 只能降级、不能提权）；它是 advisory 审查，不应与门禁共享取消语义。它必须用 `pull_request` 而不是 `pull_request_target`：后者把 PR 内容交给持有 LLM 凭据与可写 token 的第三方代码，而 `pull_request` 对 fork PR 自动不注入 secret、把 token 降为只读（改动前 1209 次运行全部 `startup_failure`，见 #1224）。残余边界尚未闭合：该 action 自己提交 review，没有结构化产物，因此处理 PR 内容的步骤仍与 `pull-requests: write` 同处一个 job，两阶段拆分见 #1280；不要把这个 workflow 当作「凭据已与不可信内容隔离」的先例。

**关于 main 上 `CI` run 显示红叉（已知未解，勿重复排查）：** 该 run 的 conclusion 自 2026-10-30 引入 `test_matrix_report` 的 20 个矩阵 job 起一直是 `failure`，而 suite 内全部 check run 都是 `completed/success`（实测 `166a458`：28/28；`2b878e7`：30/30，重跑后 60/60 亦全绿）。最后一个成功的 CI run 是 10-28 的 `40629252954`，当时仅 8 个 job。这不是 job 或 step 失败，也不是跨 suite 汇总（早期归因已被数据推翻），GitHub 侧对这类 run 的结论计算如此。`statusCheckRollup` 始终是 `SUCCESS`，ruleset 的 required check 也始终通过，**合并不受影响**。不要为此把判断改成 job 级 `if`：job 级 `if` 为假产生的 skipped job 反而会把 run 判成 failure（PR #548 实测 9 success / 2 skipped / 0 failure → run failure）。

## 发布

- **Version source of truth** is `app/pubspec.yaml` `version: X.Y.Z+N`, not the git tag. Local `flutter build` reads the pubspec, so making the tag authoritative would silently produce a wrong `versionCode` on developer machines. The tag is a release marker; `.github/workflows/release.yml` fails the build when `vX.Y.Z` disagrees with the pubspec's `X.Y.Z`.
- **Build number** is injected by CI and never committed. The verification builds in `ci-build.yml` use `run_number * 1000 + run_attempt` so every CI build — including a workflow re-run — gets a distinct `versionCode` for artifact identification (the job fails if `run_attempt` reaches 1000, the point where that packing would collide); the release build in `release.yml` uses `run_number * 10 + run_attempt` so that re-running a release workflow yields a distinct `versionCode` (Play rejects duplicates). `--build-name` / `--build-number` and `FLUTTER_BUILD_NAME` / `FLUTTER_BUILD_NUMBER` all override the pubspec value.
- **Release signing is mandatory.** `app/android/app/build.gradle.kts` throws `GradleException` when a release build has no `key.properties`, so a release build can never silently fall back to the debug keystore. `BILI_ALLOW_UNSIGNED_RELEASE=1` is the single opt-out; CI sets it to verify that the release variant compiles, and artifacts built that way are not publishable.
- **Status check names carry a version suffix for matrix jobs.** `ci-test.yml` and `ci-build.yml` emit check names like `Run Flutter Test (<flutter>, <dart>)` and `Build Flutter App (android) (<flutter>, <dart>)`, where the versions are dynamically expanded from the `environment` block in the root `pubspec.yaml` by `pubspec-matrix-action`; `Check Formatting` is an independent, single-version job. The GitHub ruleset decides which emitted checks are required. **Upgrading Flutter or Dart requires updating the ruleset's required names in the same change**, or every PR can block on a missing check.

- **Changelog generation is manual and deferred to releases.** `tool/generate_changelog.py` can rebuild `CHANGELOG.md` from git tags plus the GitHub pulls API (`python3 tool/generate_changelog.py`), but CI does not run it and `CHANGELOG.md` is not committed to the repository for now — regenerate it when cutting a release. 在浅克隆或缺失标签的工作区里先 `git fetch --tags`（浅克隆再加 `--unshallow`）；生成器在没有任何标签时会报错退出（`--allow-no-tags` 可显式接受单个 `[Unreleased]` 段落）。 Each tag becomes one `## vX.Y.Z - <tag date>` section holding the pull requests merged after the previous tag and no later than this one; the range newer than the newest tag lands under `## [Unreleased]`; the oldest tag absorbs everything merged before it so nothing is dropped. Section headings come from the tag, which means cutting a release needs no manual edit. Bucketing is by the `c:` label on the pull request when present, otherwise by the conventional-commit or agent-emoji prefix in the pull request title, with `Other` as the fallback rather than dropping the entry. When the bucketing looks wrong, change the generator, not the file. `generate_changelog.py` 排除来自 `ci/changelog` 分支的 PR（`GENERATED_BRANCH`）——历史 `ci/changelog` PR 仍在仓库中，不排除会让它们污染生成结果。 Its unit tests run in the `Tool Tests` job: `python3 -m unittest discover -s tool -p 'test_*.py'`.

For architectural walkthroughs — not prescriptive rules, but context on why boundaries fall where they do:
- [`docs/architecture-learning-journey.md`](docs/architecture-learning-journey.md).
- [`docs/modularization-learning-journey.md`](docs/modularization-learning-journey.md).

## 通用开发指南

### 提交信息格式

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

### 不得触碰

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

### SDK 版本

`.fvmrc` 是本地开发与单版本格式门禁的精确 SDK 来源（以 `.fvmrc` 中声明的 `flutter` 值为准，自带的 Dart 版本由该 Flutter 版本决定）；根 `pubspec.yaml` 的 `environment` 是包的最低约束，也是 CI 矩阵的输入。两者必须保持下限与本地 pin 一致。

**执行任何 `dart` / `flutter` 命令前，先分别确认两个 SDK 与 `.fvmrc` 一致**（`dart --version` 与 `flutter --version`）。不一致时不要继续，改用 `fvm dart` / `fvm flutter`，或先切换到 `.fvmrc` 中声明的版本。两个都要看：PATH 里的 Dart 与 Flutter 可能来自不同 SDK，且 Flutter 自带的 Dart 可能与独立安装的 Dart 冲突——只核对 `dart --version` 匹配，仍可能让后续 `flutter` 命令跑在另一个版本上。

原因：`dart format` 的输出随 SDK 版本变化，同一份源码在不同 formatter 上会得到不同排版。agent 在与仓库不一致的 SDK 上跑一次格式化，它碰过的每个文件都会被整体重排；如果这些文件此后又与 main 前进过的版本撞车，PR 就会变成 dirty，而这类 dirty 的净差异里混着「把 main 已合内容改回旧写法」的回退，只能关单重开。2026-10-04 的六条 PR 全部是这个成因。

CI 的 Flutter 版本由根 `pubspec.yaml` 的 `environment` 约束经 `pubspec-matrix-action` 展开，产出下限版本（来自 `pubspec.yaml`）与最新 stable 两项；`.fvmrc` 与下限项一致，也是 `rerecord-goldens.yml` 录制 golden 基线所用的版本。**升级 SDK 时 `.fvmrc`、`pubspec.yaml`、ruleset 的 required check 名三者必须同一次改动里一起改。**

### 静态分析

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

### 格式
提交代码前对本次改动的文件运行格式检查；`analysis_options.yaml` 配置了 `formatter`，默认参数见 `dart format --help -v`。

**只格式化本次改动触及的文件**，不要对整个目录或全库跑，也不要把目录作为参数传给 `dart format`——它会递归处理目录下所有 Dart 文件并改写它们，其中未改动的文件也会被重排。格式化一个你没改过的文件，会把它的排版整体换成当前 SDK formatter 的风格，与 main 上尚未重排的部分形成无意义的大范围差异。

```bash
dart format --set-exit-if-changed <本次改动触及的 Dart 文件，逐个列出>
```

该命令会直接改写被格式化的文件，退出码非 0 表示有文件被修改过（即原格式不符），但不代表修复后仍不符。看到退出码非 0 时，先确认文件已被改写，再重跑一次同样的命令，确认退出码为 0 后才可提交。

**CI 有 `Check Formatting` 门禁**；对全库跑 `dart format --output=none --set-exit-if-changed .`，用 `.fvmrc` 里的单个版本，不跑 pubspec 矩阵。门禁覆盖全库，但仍按上面的纪律只格式化本次改动触及的文件：全库已经是当前 SDK 的排版，改动未触及的文件本来就不会被改写，纪律是为了让你在提交前就看清自己那几个文件的变化，而不是依赖 CI 回头打回。

门禁刻意不跑矩阵版本：`dart_style` 会在 patch release 里带非语言版本化的样式修复（例如枚举主构造函数的尾逗号），两个 SDK 版本的 formatter 输出可能不同，同一份代码在一个版本绿、另一个版本红，门禁本身就变成随机失败。一个权威版本足够拦住「未格式化的代码进 main」这件事。**因此 `.fvmrc` 升级时门禁行为可能一次性变化**：先用 CI 同款命令 `dart format --output=none --set-exit-if-changed .` 评估变化；只有明确把全仓库格式迁移纳入该升级 PR 时，才按迁移清单逐文件格式化，否则仍只格式化本次改动触及的文件。

注意：代码格式化命令严禁频繁使用，理想情况下仅完成所有代码修改后使用一次。

### 语言灵活性
- 注释、文档、commit message 可用中文或英文，根据上下文灵活选择。
- 保持代码库内的一致性，同类文件建议统一语言。

### 模块分离
- 在 `app/lib/feature/` 中添加应用功能。将共享逻辑、工具或数据模型添加到 `packages/` 下的对应包。

### UI 框架
- 不得使用 `flutter/material.dart` 或 `flutter/cupertino.dart`，改用 `material_ui`。
- **官方部件优先原则**：编写任何 UI 组件前，必须先检索并优先使用 Flutter SDK 已有的官方现成部件（本仓库经 `material_ui` 引入的 Material 组件）。严禁用多层 `Container` / `Row` / `Column` 手动拼凑官方已有的标准组件；只有官方部件确实无法满足需求时才自行组合，并在代码注释中说明为什么现成部件不适用。

### 生成文件
- 不要手动修改生成文件（如 Drift .drift 产物、l10n 等）。需要变更时修改源文件，再运行对应的生成命令重新生成：修改 Drift 或其他由 build_runner 管理的源文件后，运行 `build_runner build`；修改 ARB 文件后，从对应 Flutter package 目录运行 `flutter gen-l10n`。

### 文案与本地化

- 应用自有的面向用户文案（label、title、tooltip、hint、SnackBar、错误提示、空态文案）必须放在 `app/lib/l10n/app_.arb`（英文，gen-l10n 模板）与 `app/lib/l10n/app_zh.arb`（中文），两个文件**键必须完全一致**，值分别为英文与中文。通过 `AppLocalizations.of(context)` 读取，不得硬编码在 Dart 源文件里。
- 平台来源专属的文案（例如某个来源的搜索筛选/排序标签）由该来源包的本地化资源拥有；当前搜索标签由组合根的 `SearchLabelResolver` 解析，Feed 标题由 `FeedTitleResolver` / `MediaSourceFeedTitleResolver` 解析。目标边界、稳定标识、来源注册与 fallback 原则以 [架构原则](docs/architecture-principles.md) 为准，fallback 判定顺序与决策依据以 [ADR-0001](docs/adr/0001-source-module-localization.md) 为准；后续实现按关联 Issues 分阶段迁移。不要把来源文案搬进应用 ARB，也不要在共享组件里硬编码。`hardcoded_copy_test.dart` 只扫描 `app/lib`，来源包文案不受应用 ARB 键约束。
- **日志与错误类文案可以硬编码英文**。这是本规则唯一需要的例外，且不需要任何豁免机制：护栏断言的是「不得有非 ASCII 字面量」，ASCII 天然满足。不要为此引入 ignore 注释或白名单。
- 注释、文档、commit message 不受本规则约束（见 Language Flexibility 段）。
- 这条规则由 `app/test/golden/hardcoded_copy_test.dart` 机器执行，不是纸面约定：断言 `app/lib` 下非生成的 `.dart` 文件里不存在非 ASCII 字符串字面量。唯一的路径级排除是 gen-l10n 的产物目录 `app/lib/l10n/localization_file/`（ARB 的值是它的源，不是硬编码处）。
- ARB 内不得出现重复 key：`tool/check_arb_duplicate_keys.py` 在 `Tool Tests` job 中运行。`json` 与 gen-l10n 都是 last-wins，重复 key 会静默丢弃前一条的值与 `@key` 描述。
- ARB 内不得留下无引用的 key：`tool/check_unused_arb_keys.py --check` 在 `Tool Tests` job 中运行。默认扫描 app 与 `packages/*/lib/l10n` 的全部源 ARB，引用根为 `app/lib`、`app/test` 与 `packages`（引用可能跨层，任一处读到即视为使用）。gen-l10n 会为每个 key 生成 getter 与每个 locale 的取值，死 key 会永久烧掉生成代码并让翻译待办分不清「未翻译」和「已废弃」。确需保留时写进 `tool/unused_arb_keys_allowlist.txt` 并注明理由（一行一个 key，`#` 起注释）；该 key 重新被引用或删除后，`--check` 会因这条过期条目失败，须在同一次改动里删掉它。
- 该护栏与 Screenshot Tests 段的字体子集契约是**两件事**：前者管文案放在哪，后者管渲染时有没有字形。新增中文文案需同步改 `app_zh.arb`；子集缺字时按顺序做三步：先跑 `tool/generate_subset_characters.py --check`（STALE 分支会打印完整的 `pyftsubset` 重切命令，`--write` 之后清单就新鲜了，那时不再打印），再 `--write` 更新清单，然后用上一步打印的命令重切 OTF（仓库内没有 `bin/bili-fonts`，源字体 `NotoSansCJK-Regular.ttc` 也不内置，命令里带了下载地址与 face 编号）；清单与 OTF 先提交并推到分支，基线才能由 `rerecord-goldens.yml` 重录（该 workflow 检出的是分支，不是本地工作树）。
- `l10n.yaml` 的 `supported-locales` 必须显式列出 `en` 与 `zh`。`en` 是 gen-l10n 的模板语言，也是生成的 `AppLocalizations.supportedLocales` 首项（缺失 key 时的回退来源）。
- **运行时默认语言是中文，不是英文**。`app/lib/app.dart` 在 `MaterialApp.router` 的 `supportedLocales` 首位放入 `Locale('zh','CN')`，`localeResolutionCallback` 对不支持的系统语言回退到该首位，因此默认渲染 `app_zh.arb`；系统语言为 `en` 时渲染 `app_.arb`（英文）。`notification_locale.dart` 的兜底同样回落到 `zh`。改动默认语言时必须同时改 `app.dart`、本段与 `notification_locale.dart`。


### 截图测试

- 应用使用 Alchemist 的 CI golden 基线（`app/test/flutter_test_config.dart` 禁用了 `platformGoldensConfig`）。文字以仓库锁定的字体子集（`app/test/fonts/NotoSansSC-golden-subset.otf`，通过 `FontLoader` 加载）的真实字形渲染，而非 Ahem 占位框——同文件的 `ciGoldensConfig` 中 `obscureText: false` 允许此行为。Alchemist 的 `obscureText` 默认值（`true`）会强制 CI 变体使用 Ahem 字体并忽略主题的 `fontFamily`，该设置是关键配置。
- **为什么用可读字形**：Ahem 将每个字形绘制为 1em 宽且任意两个字符渲染为相同像素，因此 12 个 `i` 的标题与 12 个 `W` 的标题字节完全相同（实测 0 字节差异），文字换行、溢出和字形宽度回归对门禁不可见。字体子集使这些差异可见。
- **代价明确说明**：可读字形换来了对栅格化的依赖。相同字体字节不保证跨 Flutter 版本或平台的相同像素。跨机器一致性依赖 `diffThreshold`，在一个工具链下录制的基线不自动适用于另一个工具链。
- **基线只由 `rerecord-goldens.yml` 录制**：`ci-test.yml` 只比较不更新基线。不得手写基线，不得用本地 PNG 让 CI 变绿。功能分支需要更新基线时，用 `rerecord-goldens.yml` 的 `target_ref` 输入指向该分支，**并从该分支派发**（CLI `--ref`，UI 的 Use workflow from），让 run head 落在分支上；只设 `target_ref` 而从 `main` 派发时，run head 是 `main`，要求它出现在 `target_ref` 的历史里（`target_ref` 已包含该 `main` 提交才成立；`main` 之后前进不影响已成立的证明），否则判红——被校验的是基线 PR（base 是 `target_ref`），stacked PR 也应从上层 `target_ref` 派发。
- **来源由 `Check Golden Provenance` 校验**：`ci-golden-provenance.yml`（由 `ci.yml` 调用，校验脚本取自 base 分支，PR 无法修改自己受检的逻辑）对 PR 中新增/修改的 `app/test/golden/goldens/ci/*.png`，找到最后改动该文件的 commit，并在其祖先链（最多遍历 100 个提交）上找成功的 `rerecord-goldens.yml` run；若 rerecord 是从其他 ref 派发、用 `target_ref` 指向本分支，则退回到 PR base 的祖先链。证明成立需要同时满足：run 的 `goldens-<run_id>` artifact 里有该路径且 git blob SHA 与 PR head 一致，且该文件在 run 自己的 head 上不是同一个 blob（artifact 会原样打包整个目录，未重录的文件不算证据）。分支名和 PR 正文可复制，都不是凭据；比对失败即红。此外还要求：该文件在 run 自己的 head 上与 PR head 不同（artifact 会打包整个目录，未重写的旧 PNG 不算证据），且 run 使用的 `rerecord-goldens.yml` 版本曾出现在 PR base 历史上（防止 PR 修改 recorder 后自我认证）。实现见 `tool/check_golden_provenance.py`。
- `diffThreshold` 为 `0.01`，是比较容差——差异像素比例低于此值的测试仍会通过，通过不等于像素精确相等。
- **覆盖范围限制**：golden test 只证明其渲染的 widget 在该主题下的表现。测试 `pumpWidget` 树外的任何像素变化均未被验证。
- **经验教训**：格式不一致（同一 SDK 下 `dart format` 输出不同）曾导致 2026-10-04 的六条 PR 全部 dirty，只能关单重开。

### Dart 版本与语法
- Do not arbitrarily downgrade the Dart SDK version.
- Prioritize using primary constructors and concise syntax features available in the Dart SDK declared in root `pubspec.yaml`; do not write syntax that requires a newer SDK than the root constraint.

#### 主构造函数与简洁语法（Dart 3.13+）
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

#### 不可变性与值相等
- **`@immutable`**: Always apply `@immutable` from `package:meta` to data models, state classes, DTOs, and value objects.
- **`EquatableMixin`**: Use `package:equatable` (preferably `EquatableMixin` to preserve class hierarchies) for structural equality on state classes and models. Include all identifying properties in `props`.

## 外部 agent 派单

派单给外部编码 agent 前，先读 [`docs/postmortems/README.md`](docs/postmortems/README.md) 并对照实际 workflow 能力。brief 必须说明预期 CI 状态和依赖生成产物的门禁的合规恢复路径。

派单前核实 brief 中的每条要求在 `.github/workflows/` 中有可执行路径（交集检查），不存在合规路径时停止并升级。

## 测试

Flutter 自身对该层的指导见 `flutter/flutter` 仓库的 `docs/rules/rules.md`（Testing）；以下规则是本仓库实际需要的。

- **测试位置**：单元测试覆盖领域逻辑、仓库和状态管理；widget 测试覆盖 UI；渲染回归由 Alchemist CI golden 覆盖而非断言。
- **准备-执行-断言**：每个测试按 given / when / then 编写，一个行为一个测试。
- **优先 fake 而非 mock**：优先使用手写 fake 和通过构造函数注入的依赖。仅当没有 fake 的接缝时才使用生成的 mock。
- **Bloc/Cubit 状态序列测试**：用 `package:bloc_test` 的 `blocTest()` 断言有序状态序列（`app/pubspec.yaml` 已声明 dev_dependency）。纯函数、值对象与 `copyWith`、生命周期/`close` 行为、`fake_async`/`Timer` 用例、以及需要手控 `Completer` 的并发竞态仍用普通 `test()`；不要求机械迁移全部旧测试。
- **禁止真实网络**：测试和 CI 均不得访问网络。使用录制 fixture、fake client 或 `MockClient`。
- **Widget 测试框架**：断言缩略图实际**加载**的测试必须将其 pump 包裹在 `network_image_mock` 的 `mockNetworkImagesFor` 中——加载失败的 `CachedNetworkImage` 仍留在树中，断言组件存在证明不了任何事。只断言文字、布局或语义的测试无需 mock。`app/test/flutter_test_config.dart` 已安装假 `path_provider` 和按文件的临时根目录，测试文件中无需再次设置。
- **Widget 测试外壳**：用 `material_ui` fork 的 `MaterialApp` 构建树并注册 `GlobalMaterialLocalizations.delegates`。Flutter 自身的 `MaterialApp` 不提供 fork 的 `MaterialLocalizations`，在非英文 locale 下会抛出异常。
- **断言 widget 树**：当被测代码读取可变全局状态（如 `$styles`）时，测试必须改变该状态并断言渲染输出。从测试中读回同一静态值无论 widget 树是否重建都会通过。
- **真实数据库 I/O 与假时钟**：widget 测试里的 `NativeDatabase.memory()` 仍走真实异步 I/O，`tester.pump` / `pumpAndSettle` 只推进假时钟，推不动未完成的 Future。先 `await tester.runAsync(() => Future.delayed(...))` 让 I/O 落地，再 `pump()` 一帧断言；不要用 `pumpAndSettle` 断言 `SnackBar`，它会连自动消失计时一起走完。
- **异步回调里取 messenger**：删除类操作会让发起调用的 `context` 退出树（行被删、列表清空后整段重建），`ScaffoldMessenger.of(context)` 必须在第一个 `await` 之前取好，否则提示发不出去。
- **泄漏追踪**：从 `app/` 运行 `LEAK_TRACKING=true flutter test` 报告未释放的 disposable。测试在清理前抛出导致的泄漏是可接受的例外；将其标记为例外而非删除测试。
- **测试分类矩阵**：`app/test/TEST_MATRIX.md` 由 `tool/test_matrix.py --report` 生成，把全部测试文件映射到六类（unit/widget/golden/contract/integration/performance）；具体数量以生成结果为准，不在文档里写死。新增/移动测试文件须登记分类，`python3 tool/test_matrix.py --check` 是 CI 门禁（Tool Tests job），映射与测试树不一致即红。分类维度定义见该文件。

### Flutter 测试运行器主机故障

- `flutter test` 是 Flutter 测试命令，但测试进程实际由平台特定的 `flutter_tester` 二进制启动。测试加载前的失败不证明测试或应用代码有问题。
- 在 Linux/Termux 主机上，最常见的失败是 `CANNOT LINK EXECUTABLE ... flutter_tester: library "libvk_swiftshader.so" not found`。**修复是 `pkg install swiftshader`**（提供 `$PREFIX/lib/libvk_swiftshader.so`），而不是 `flutter precache --linux`。安装前先确认 `flutter --version` 与 `.fvmrc` 一致。
- **不得**通过将任意 `libvulkan*.so` 符号链接为 `libvk_swiftshader.so` 来解决此问题：ABI 和渲染器不同，这会将清晰的启动错误变成 `flutter_tester` 崩溃或无效测试结果。不得向仓库添加主机特定库或测试跳过。
- 使用 `dart run tool/test_local.dart` 运行纯 Dart 回退。它先探测运行器，再运行主机上可用的全部离线检查。**Termux 上安装 `pkg install swiftshader` 后 `flutter test`（widget/golden）已可正常运行**（`/data/data/com.termux/files/usr/lib/libvk_swiftshader.so` 提供 `flutter_tester` 所需的 Vulkan CPU 实现）；纯 Dart 回退仅作为不依赖 `flutter_tester` 的快速检查保留。CI 仍须运行 `.github/workflows/ci-test.yml` 的完整 Flutter 矩阵并作为最终准则。仅在明确要求本地 Flutter 运行器且不可用运行器必须立即失败时，使用 `dart run tool/test_local.dart --require-flutter`。
- 对于 PR，核实 CI 的 `Run Flutter Test (…)` 检查覆盖 Flutter/widget/golden。**新增或修改 widget 测试时必须在提交前本地跑一遍**（`flutter test <路径>`，swiftshader 已装时可用）；本地 Termux 通过不等价于 CI 通过（栅格化路径不同，golden 仍以 CI 为准），但纯逻辑断言（如去重、路由、状态）在本地即可暴露。只跑静态检查就提交，曾经漏掉一个把「不同词」写成「同词大小写变体」的断言。
