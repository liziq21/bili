# Contributing to bili

本页负责贡献流程；代码规则按 [`AGENTS.md`](AGENTS.md) 的索引查阅，不在此复制。

## 开发环境

- 本地精确 SDK 以 [`.fvmrc`](.fvmrc) 为准；包的最低约束与 CI 矩阵输入以根 [`pubspec.yaml`](pubspec.yaml) 为准。二者的维护规则见 [SDK 版本](docs/development-guide.md#sdk-versions)。
- 执行开发命令前分别确认 `dart --version` 和 `flutter --version`；不匹配时切换到仓库 pin（使用 FVM 时也要检查 `fvm dart --version` / `fvm flutter --version`）。
- 确认 SDK 后，在仓库根执行 `flutter pub get`。workspace 共用依赖解析；`pubspec.lock` 按 [`.gitignore`](.gitignore) 不提交。

## 提交前

1. 涉及生成代码时，先修改源文件，再运行对应生成器。命令见 [`app/AGENTS.md`](app/AGENTS.md#工具命令)；已有受版本控制的生成产物随源文件一起提交。
2. 按 [development guide](docs/development-guide.md#formatting) 规则检查本次触及的 Dart 文件，逐个列出文件名，不格式化目录。
3. 从根目录运行 workspace 分析，不能只分析 `app/lib/` 而漏掉测试与包：

   ```bash
   flutter analyze --fatal-infos --fatal-warnings
   ```

   这是唯一允许的静态分析档，CI 的 `Run analyze` 步骤对 push 与 PR 一律执行同一命令，info 与 warning 都会让检查失败，见 [`ci-test.yml`](.github/workflows/ci-test.yml)。规则见 [development guide](docs/development-guide.md#static-analysis)。不把未运行的检查记为通过。

4. 测试从包目录运行。以下命令都从**仓库根目录**开始，括号保证连续复制执行不会改变后续命令的工作目录：

   ```bash
   (cd app && flutter test)
   (cd packages/bilibili && flutter test test/)
   (cd packages/bilibili/bpi && dart test test/)
   (cd packages/youtube && flutter test test/)
   (cd packages/youtube/ypi && dart test test/)
   (cd packages/data && dart test)
   (cd packages/model && dart analyze) # 当前没有 test/，不是测试通过
   ```

   本地至少运行受影响包的检查；跨包改动需覆盖调用方。CI 中 Package 测试由固定版本 `flutter_plugin_tools 0.14.4+1` 执行。本地使用前先运行 `dart pub global activate flutter_plugin_tools 0.14.4+1`；完整矩阵命令为 `dart pub global run flutter_plugin_tools dart-test`，按变更选择的命令为 `dart pub global run flutter_plugin_tools dart-test --run-on-changed-packages`（后者由 CI 根据变更范围调用）。App 测试仍使用 `flutter test`，与 Package 测试分开调度。范围规则由 `tool/ci_test_scope.py` 执行：`app/test/**` 中的 Dart 测试源和非 Markdown fixture 变更运行 App 测试；测试矩阵等 Markdown 文档不触发 App 测试；这些测试文件变更均不构建 Android/Web；Package 测试/fixture 变更只运行受影响 Package 测试，不运行 App 测试或 runtime build；Package 生产代码变更运行受影响 Package 测试及 App 测试，并触发 Android/Web 构建。`packages/data`、`packages/model` 生产代码、Package 文档契约、根 workspace/SDK/运行时依赖配置，以及新增/删除/移动 Package manifest、未知 Package 路径和仓库级非文档配置，使用完整 Package 矩阵；其中运行时依赖/SDK 或 Package 生产输入同时触发相应构建门禁。纯仓库文档跳过 Flutter 工作；CI/workflow/Python 工具改动按仓库级变更运行完整 Package 矩阵，但不运行 App 测试或 Android/Web 构建。`.repo_tool_config.yaml` 仅供官方工具 `validate` 读取，当前 CI 不调用 `validate`，且 `dart-test` 不读取它；因此该文件单独变化不触发任何 CI 测试、静态分析或构建门禁。包类型与依赖边界见 [`packages/AGENTS.md`](packages/AGENTS.md#package-type-与命令)。Package 路径由 PR base/head Git tree 中的 manifest 动态发现，不维护静态白名单；新增 Package 还需遵循相应 Dart workspace 成员声明。Package 测试不加入 App 语义分类矩阵；新增 Package 测试文件无需修改 `tool/test_matrix.py`。

5. 用 `git diff --check` 和 `git diff` 排除无关格式、生成产物和临时文件。纯文档改动至少检查相对链接、引用的路径/命令和对应的文档门禁测试；不用为此重新生成代码或录制基线。

### Flutter runner 不可用时

如果本机因平台或动态库缺失无法启动 `flutter_tester`，不要删除或在测试内部跳过 Flutter/widget/golden 测试。使用仓库提供的本地入口：

```bash
dart run tool/test_local.dart
```

该入口会先探测 Flutter 测试进程。runner 可用时运行完整本地测试矩阵；runner 仅因主机环境无法启动时，运行仍可执行的纯 Dart 检查，并明确报告未运行的 Flutter 测试。降级结果只代表本地可执行部分通过，完整结果仍以 CI 为准。

需要强制要求 Flutter 测试可启动时使用：

```bash
dart run tool/test_local.dart --require-flutter
```

当前 CI 不使用降级入口，仍按 `.github/workflows/ci-test.yml` 执行完整测试。

## Pull request

1. 从最新 `main` 开分支，分支名用 `类型/描述`（如 `feat/media-history`、`docs/rule-ownership`）。保留已有未提交工作，不用 reset/force-push 清理他人的改动。
2. PR 描述使用 [模板](.github/PULL_REQUEST_TEMPLATE.md)，写明动机、变更边界、实际验证结果及未验证项。
3. 提交后检查 CI 和 review。以下是主要检查，**不是远端 required 清单的副本**：

   | 检查 | 来源 |
   |---|---|
   | `CodeRabbit` | 外部评审服务，配置见 [`.coderabbit.yaml`](.coderabbit.yaml)；不由 `ci-*.yml` 产生 |
   | `Check Formatting` | `ci-format.yml`，使用 `.fvmrc` 的单一 SDK |
   | `Run Flutter Test (…)` | `ci-test.yml`，后缀来自 pubspec 矩阵 |
   | `Build Flutter App (android) (…)` | `ci-build.yml`，后缀来自 pubspec 矩阵 |
   | `scan-skills` | [`ci-skills.yml`](.github/workflows/ci-skills.yml)，结果上传 Code Scanning |

   以上都由 [`ci.yml`](.github/workflows/ci.yml) 作为唯一入口调用，落在同一个 check suite 内。

   哪些检查必需、适用哪些分支、谁能 bypass，必须查看 GitHub 当前 ruleset 和 PR Checks；仅看 workflow 或本文不能证明权限。升级 SDK 的同步要求见 [release guide](docs/release.md) 与 [SDK versions](docs/development-guide.md#sdk-versions)。

4. 逐条处理评审意见。CodeRabbit 暂停或旧 CHANGES_REQUESTED 未解除时按 [runbook](docs/runbook.md#pr-卡在-stale-的-changes_requested) 处理。被 `ignore_usernames` 排除的作者不保证收到自动 review；若缺少 required 状态，交由维护者核对配置，不能伪造状态。

## Issue 与交付 PR

本节是「一个实施 Issue 对应一个交付 PR」的唯一权威说明。`AGENTS.md`、`.agents/audits/issue-to-pr-agent-prompt.md` 与派单模板保持简短摘要并链接到这里，不复制完整规则与示例。

### 对应关系

1. **一个实施 Issue 只允许一个交付 PR。** 只有 PR 合并且满足 Issue 全部验收标准后，才能关闭该 Issue；需要合并后验证的交付按「关闭时机」使用 `Refs #N`，验证通过后附理由手动关闭。
2. **多阶段工作先拆 Issue。** 若任务需要多个独立交付阶段，必须在创建 PR 前拆成多个可执行 Issue；每个 Issue 有独立范围、验收标准和一个交付 PR，并用 Parent / Depends on / Blocks 记录关系。
3. **审计/决策、Epic/Parent 与实施分离。** 审计文档、代码实现、后续测试补充若可独立交付，分别建 Issue，不把多个阶段塞进同一个可关闭 Issue。
4. **一个 PR 原则上只承接一个实施 Issue。** 确需同时承接多个时，必须在 PR 描述中逐个列出每个 Issue 的验收映射，并在合并前由维护者确认；背景、父 Issue 或依赖 Issue 用普通 `Refs #N` 说明，不作为自动关闭目标。
5. **关闭关键词只用于完整交付。** 只有 PR 完整满足所关联实施 Issue 的全部验收标准时，才使用 `Closes #N` / `Fixes #N` / `Resolves #N`；这些关键词仅在 PR 目标为仓库默认分支并合并后生效；部分交付、依赖或背景关联只使用 `Refs #N`。
6. **禁止在 PR 正文中用否定句、问句或代码块写自动关闭关键词。** 例如 `Closes #N? 不关闭`：GitHub 仍可能按关键词关闭 Issue。需要说明保持打开时，只写「关联 #N（保持打开）」。
7. **合并后发现剩余工作：先拆新 Issue。** 这说明原 Issue/PR 边界设计错误：把剩余工作拆成新 Issue，更新原 Issue 的范围与交付记录；不得继续为同一 Issue 创建第二个交付 PR。
8. **历史多 PR Issue 作为 legacy exception。** 已在 Issue 中记录的历史分阶段交付不再新增关联 PR；必要时把剩余工作转移到新 Issue。

### 关闭时机

`Closes #N` 由 GitHub 在 PR 合入默认分支时自动执行，早于 `main` 上的合并后 CI。因此：

- 能在合并前完成的验收证据（PR CI、本地测试、静态分析、review）必须在合并前具备。
- Issue 的验收明确要求合并后人工验证，或需要 `main` 的合并后 CI 结果才能确认时，不要使用 `Closes`；改用 `Refs #N`，验证通过后手动关闭并附理由。
- 合并后验证发现剩余工作时，按规则 7 拆新 Issue，不重新打开原 Issue 作为第二个交付 PR。

### 可复制的 PR 描述示例

完整交付且验收可在合并前完成（GitHub 在合并时自动关闭）：

```markdown
Closes #123
```

完整交付但需要合并后验证（先保持打开，验证通过后手动关闭）：

```markdown
Refs #123
```

背景、父 Issue 或依赖（Issue 保持打开）：

```markdown
Refs #100 (parent epic)

关联 #456（保持打开）
```

部分交付（Issue 保持打开，并建立或链接 follow-up）：

```markdown
Partially addresses #123

Refs #123
```

错误示例（只完成部分验收却自动关闭）：

```markdown
Closes #123
```

错误示例（否定句中出现关键词，GitHub 仍可能触发关闭）：

```markdown
Closes #123? 不关闭
```

## 截图基线

基线政策以 [Golden screenshot policy](docs/development-guide.md#golden-screenshots) 为准。不要本地重录或手工提交 PNG；CI 生成的基线 PR 经审查后可以合入版本控制。

新增/变更 golden 时，基线 PR 合入前 CI 可能暂时变红。按 [重录流程](docs/runbook.md#重录截图基线) 对拥有改动的分支运行 `rerecord-goldens.yml`，审查来源与图像差异，不能用放宽容差或删测试消除失败。
