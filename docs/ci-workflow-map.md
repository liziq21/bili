# CI Workflow Map

| Workflow | 触发条件 | 产出 check |
|---|---|---|
| `ci.yml` | push / PR | 唯一入口：先由 `change_scope` 单次运行 `tool/ci_test_scope.py`，再将同一份分类输出传给测试/构建可复用 workflow；并产出稳定汇总门禁 `Required Checks` |
| `ci-format.yml` | 由 `ci.yml` 调用 | Check Formatting |
| `ci-test.yml` | 由 `ci.yml` 调用 | Run Flutter Test（App，Flutter SDK 矩阵）/ Run Package Tests（Flutter 官方工具，单一 pin SDK） |
| `ci-build.yml` | 由 `ci.yml` 调用 | Build Flutter App (android) (矩阵) / Build Flutter App (web)（单版本，`.fvmrc`）；PR 仅 runtime 输入变更时执行，非运行时变更保留成功的 no-op check；push 到 `main` 始终构建 |
| `ci-tools.yml` | 由 `ci.yml` 调用 | Tool Tests |
| `ci-skills.yml` | 由 `ci.yml` 调用 | scan-skills（SARIF 上传到 Code Scanning） |
| `ci-golden-provenance.yml` | 由 `ci.yml` 调用 | Check Golden Provenance（PR 改动的 golden PNG 必须可追溯到 `rerecord-goldens.yml` run） |
| `rerecord-goldens.yml` | workflow_dispatch | 生成 golden 基线 PR |
| `release.yml` | push tag `v*` | 校验 tag 与 `app/pubspec.yaml` 版本一致后构建签名 APK；不支持手动 `workflow_dispatch` |
| `reviewer.yml` | pull_request (opened / reopened / edited / synchronize / ready_for_review / converted_to_draft) | PR-Agent + Robin（均为 advisory，非门禁；独立 Job 并行运行，失败不阻塞合并，不进 ruleset required checks） |

**只有 `ci.yml` 是触发入口，其余 `ci-*.yml` 都是 `on: workflow_call` 的可复用 workflow。** 新增门禁请加进 `ci.yml`，不要新建监听 push/PR 的顶层 workflow：独立监听的 workflow 会在同一个 commit 上另起一个 check suite，Actions 页面按 suite 分行显示，排查时要跨多个 run 对照。

**Ruleset 门禁：** Ruleset 应只要求稳定的 `Required Checks`（GitHub Actions App integration ID `15368`）。这是顶层 `ci.yml` 中 `required_checks` job 的 `name`，GitHub 不会自动添加 `CI /` 前缀。不要绑定带 Flutter SDK 版本的矩阵 Job 名。该 Job 通过 `needs` 汇总 format、test、build、golden provenance、tools、skills；`change_scope` 是分类准备 job，不是 required workflow，不加入汇总集合。该 Job 使用 `if: always()` 保证上游失败/取消/意外跳过时仍运行，且只有所有上游 workflow 结果均为 `success` 才成功。按变更范围跳过必须发生在子 workflow 的 step 层，不得跳过整个必需 workflow。分类 job 失败或输出不可用时，调用方仍通过 `if: always()` 启动 test/build，并显式传入完整检查默认值；两个 reusable workflow 的 `workflow_call` inputs 也默认完整检查，避免其他调用方因遗漏参数而误跳过。

**新增门禁的归属：** 新增门禁请加进 `ci.yml`，不要新建监听 push/PR 的顶层 workflow：独立监听的 workflow 会在同一个 commit 上另起一个 check suite，Actions 页面按 suite 分行显示，排查时要跨多个 run 对照。

**reviewer.yml 的特殊边界：** 它是顶层 workflow 例外，因为提交 Native Pull Request Review 需要 `pull-requests: write`，超过 `ci.yml` 声明的调用权限上限（被调用 workflow 只能降级、不能提权）；它是 advisory 审查，不应与门禁共享取消语义。PR-Agent 或 Robin 的实际执行失败应保留为对应 advisory Job 的失败状态（结果汇报步骤仍通过 `if: always()` 执行）；由于这些 Job 不属于 Ruleset 的 `Required Checks`，失败只用于准确呈现审查未完成，不阻塞合并。不得使用 `continue-on-error` 把审查 Action 的失败伪装为 Job 成功。必须使用 `pull_request` 而不是 `pull_request_target`：后者把 PR 内容交给持有 LLM 凭据与可写 token 的第三方代码，而 `pull_request` 对 fork PR 自动不注入 secret、把 token 降为只读（改动前 1209 次运行全部 `startup_failure`，见 #1224）。PR-Agent 通过 GitHub Native COMMENT Review 发布摘要与行内评论；模型分析和发布仍在同一个步骤中，步骤持有 `pull-requests: write`，因此这不是「凭据已与不可信内容隔离」的两阶段方案。两阶段隔离的历史讨论见 #1280；不要把该 workflow 当作已完成隔离的先例。Job 权限保持 `contents: read`、`issues: read`、`pull-requests: write`；PR-Agent 的安全/工作量标签已禁用，避免为可选标签功能授予 `issues: write`。LLM Secret 只注入 PR-Agent 执行步骤；配置校验步骤仅接收是否存在密钥的布尔值，不接触密钥内容。Fork PR 在配置校验阶段明确跳过 PR-Agent（`available=false`），避免因 GitHub 不向 fork PR 提供 Secret/写权限而产生失败 Job；同仓库 PR 缺少必需 Secret 仍视为配置错误并失败。模型供应商通过 Repository Variables 配置：`PR_REVIEW_PROVIDER`（默认 `openrouter`）、`PR_REVIEW_MODEL`（默认 `recursive/flint-v1.1:free`，只填供应商原生模型 ID，不带 Provider 前缀）、可选 `PR_REVIEW_BASE_URL`（仅支持的 Provider 可设置；OpenAI-compatible 自定义端点使用 `PR_REVIEW_PROVIDER=openai`）。凭据使用 Repository Secret `PR_REVIEW_API_KEY`，兼容旧的 `LLM_API_KEY`；不得把 API Key 放入 Variable。Workflow 将 Provider 与原始模型 ID 组合为 LiteLLM 路由；OpenRouter 的原生路由 ID `openrouter/free` 与 `openrouter/auto` 已是完整路由，不重复添加 Provider 前缀。只向选中的 Provider 注入 API Key。支持 Provider 清单和各自端点约束以 `reviewer.yml` 验证逻辑为准。

**Robin 对照审查：** `robin-review` 与 PR-Agent 独立并行，当前只在 `PR_REVIEW_PROVIDER=openrouter` 时启用，复用 `PR_REVIEW_MODEL`、`PR_REVIEW_BASE_URL` 与 `PR_REVIEW_API_KEY`（兼容 `LLM_API_KEY`）；未设置自定义 Base URL 时使用 `https://openrouter.ai/api/v1`。Robin 使用 commit SHA 固定的 `antongulin/robin@e37059d5403cdf67c944115fda2715d85176bdf0`（v2.13.6），显式请求 JSON Schema 响应模式（Provider 不接受时由 Robin 按自身兼容策略降级），并显式设置 `agent-mode: off`，使用单次 Diff Review，避免本次 Agent Mode 中模型反复执行相同搜索、耗尽 40 轮仍未形成结论；此调整不改变 Diff/context 限制默认值。另显式设置 `request-changes: false`，保持 advisory COMMENT review。Robin 的 Job 仅授予 `actions: read`、`contents: read`、`pull-requests: write`，不使用 `pull_request_target`、不 checkout/执行 PR 代码；fork PR 无密钥时跳过。它会额外发布状态 issue comment，并通过 GitHub Native Pull Request Review 发布 findings；不得把 Action 成功状态等同于 Review 有效，需检查状态评论、Review 和解析结果。默认 agent/context 行为不在本 Workflow 中覆盖。

**PR-Agent 供应商配置：** 默认值为 `PR_REVIEW_PROVIDER=openrouter`、`PR_REVIEW_MODEL=recursive/flint-v1.1:free`。供应商变量使用 LiteLLM Provider 名称（例如 `openrouter`、`anthropic`、`groq`、`deepseek`、`gemini`、`mistral`、`xai`、`zai`、`ollama`）；模型变量只填写供应商原生模型 ID，不带 Provider 前缀。当前 Workflow 白名单还支持 PR-Agent v0.51.0 `litellm_ai_handler.py` 中 `PROVIDER_SETTING_PATHS` 声明的 `codestral`、`cohere`、`cohere_chat`、`compactifai`、`dashscope`、`databricks`、`deepinfra`、`huggingface`、`moonshot`、`opencode_go`、`replicate`、`sambanova`、`xiaomi_mimo`。密钥统一从 Secret `PR_REVIEW_API_KEY` 读取；为兼容迁移期，未设置时回退到旧 Secret `LLM_API_KEY`。工作流只向所选 Provider 的 LiteLLM 配置项注入密钥。可选 `PR_REVIEW_BASE_URL` 仅适用于 PR-Agent/LiteLLM 有明确 API Base 配置项的 Provider（当前 Workflow 允许 `openrouter`、`openai`、`databricks`、`huggingface`、`moonshot`、`ollama`）；自定义 OpenAI-compatible API 使用 `PR_REVIEW_PROVIDER=openai` 并设置 Base URL。Ollama 必须设置 Base URL，其余 Provider 必须提供 API Key。新增 Provider 时，必须同步验证 LiteLLM 路由前缀、PR-Agent 的配置路径和密钥环境变量映射，不得只添加一个任意字符串。

**测试矩阵迁移说明：** 旧版 `test_matrix_report` 包含 20 个分类 job，其中 15 个 Package job 由单一 `Run Package Tests` job 替代，5 个 App 分类 job 合并到现有 Flutter SDK 矩阵的 `Run Flutter Test` 中。Package 测试改由 Flutter 官方 `flutter_plugin_tools` 发现和执行；Package 根目录由 PR base/head Git tree 中的 `pubspec.yaml` 动态识别，不再维护静态路径白名单。新增、删除、移动 Package manifest，无法归属到已发现 Package 的路径，以及仓库级配置/未分类路径均触发完整 Package 矩阵；`.repo_tool_config.yaml` 仅供官方 `validate` 使用，当前 CI 不调用 `validate` 且 `dart-test` 不读取该文件，单独变化不触发 CI 门禁；共享基础包生产代码和 Package 文档契约也有专门的完整矩阵兜底。bili 适配层仅保留 App、共享包消费者、文档契约和运行时构建范围判断。App 测试仍按变更范围选择。

**触发与并发约束：** `pull_request` 不得增加 `branches:` 过滤；golden 录制工作流会为功能分支创建基线 PR，限制目标分支会使这些 PR 完全跳过 CI。并发组只允许定义在调用方 `ci.yml`；被 `workflow_call` 调用的子 workflow 不得自行声明 `concurrency`，因为调用上下文中的 `github.workflow` 使用调用方名称，子 workflow 会共享并发组并互相取消，甚至取消调用方 run。

**范围跳过的可见性：** Job 的步骤按变更范围被跳过时，GitHub 仍会把整个 Job 标记为 `success`。因此必须有显式的 scope/no-op 步骤说明“未执行”的原因；Job 的绿色状态只表示没有失败，不代表其内部所有测试或构建步骤都实际运行。

## Ownership

This file describes the workflow topology. The workflow YAML remains authoritative for triggers, permissions, commands and check names; update this map when those executable files change.
