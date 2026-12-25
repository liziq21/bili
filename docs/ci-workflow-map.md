# CI Workflow Map

| Workflow | 触发条件 | 产出 check |
|---|---|---|
| `ci.yml` | push / PR | 唯一入口：调用下面各 `ci-*.yml` 可复用 workflow |
| `ci-format.yml` | 由 `ci.yml` 调用 | Check Formatting |
| `ci-test.yml` | 由 `ci.yml` 调用 | Run Flutter Test（App，Flutter SDK 矩阵）/ Run Package Tests（Flutter 官方工具，单一 pin SDK） |
| `ci-build.yml` | 由 `ci.yml` 调用 | Build Flutter App (android) (矩阵) / Build Flutter App (web)（单版本，`.fvmrc`）；PR 仅 runtime 输入变更时执行，非运行时变更保留成功的 no-op check；push 到 `main` 始终构建 |
| `ci-tools.yml` | 由 `ci.yml` 调用 | Tool Tests |
| `ci-skills.yml` | 由 `ci.yml` 调用 | scan-skills（SARIF 上传到 Code Scanning） |
| `ci-golden-provenance.yml` | 由 `ci.yml` 调用 | Check Golden Provenance（PR 改动的 golden PNG 必须可追溯到 `rerecord-goldens.yml` run） |
| `rerecord-goldens.yml` | workflow_dispatch | 生成 golden 基线 PR |
| `release.yml` | push tag `v*` | 校验 tag 与 `app/pubspec.yaml` 版本一致后构建签名 APK；不支持手动 `workflow_dispatch` |
| `reviewer.yml` | pull_request (opened / reopened / edited / synchronize / ready_for_review / converted_to_draft) | OpenRabbit（advisory，非门禁：`continue-on-error: true`，永远不阻塞合并，不进 ruleset required checks） |

**只有 `ci.yml` 是触发入口，其余 `ci-*.yml` 都是 `on: workflow_call` 的可复用 workflow。** 新增门禁请加进 `ci.yml`，不要新建监听 push/PR 的顶层 workflow：独立监听的 workflow 会在同一个 commit 上另起一个 check suite，Actions 页面按 suite 分行显示，排查时要跨多个 run 对照。

`reviewer.yml` 是该规则唯一的顶层例外，原因有两条：它提交 Native Pull Request Review 需要 `pull-requests: write`，超过 `ci.yml` 声明的调用权限上限（被调用 workflow 只能降级、不能提权）；它是 advisory 审查，不应与门禁共享取消语义。它必须用 `pull_request` 而不是 `pull_request_target`：后者把 PR 内容交给持有 LLM 凭据与可写 token 的第三方代码，而 `pull_request` 对 fork PR 自动不注入 secret、把 token 降为只读（改动前 1209 次运行全部 `startup_failure`，见 #1224）。残余边界尚未闭合：该 action 自己提交 review，没有结构化产物，因此处理 PR 内容的步骤仍与 `pull-requests: write` 同处一个 job，两阶段拆分见 #1280；不要把这个 workflow 当作「凭据已与不可信内容隔离」的先例。

**测试矩阵迁移说明：** 旧版 `test_matrix_report` 包含 20 个分类 job，其中 15 个 Package job 由单一 `Run Package Tests` job 替代，5 个 App 分类 job 合并到现有 Flutter SDK 矩阵的 `Run Flutter Test` 中。Package 测试改由 Flutter 官方 `flutter_plugin_tools` 发现和执行；Package 根目录由 PR base/head Git tree 中的 `pubspec.yaml` 动态识别，不再维护静态路径白名单。新增、删除、移动 Package manifest，无法归属到已发现 Package 的路径，以及仓库级配置/未分类路径均触发完整 Package 矩阵；`.repo_tool_config.yaml` 还触发静态检查，但不触发 App 测试或 Android/Web runtime build；共享基础包生产代码和 Package 文档契约也有专门的完整矩阵兜底。bili 适配层仅保留 App、共享包消费者、文档契约和运行时构建范围判断。App 测试仍按变更范围选择。



## Ownership

This file describes the workflow topology. The workflow YAML remains authoritative for triggers, permissions, commands and check names; update this map when those executable files change.
