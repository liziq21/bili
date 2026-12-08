# Issue Triage 提示词真实试运行记录

状态：完成一次受限试运行

日期：2026-10-12（2026-12-08 更新：triage 流程迁移到 GitHub Issues，工单原生存在于 GitHub）

## 试运行目标

验证「通过 GitHub API 审查仓库 issue」的实际边界，而不是只凭字段名称设计提示词。首轮只处理一条管理员创建的低风险参考事项，不创建工单、不关闭 issue、不指派执行者。

## 候选与来源

- GitHub：[`#295`](https://github.com/liziq21/bili/issues/295)
- 原始标题：`https://github.com/MohanedZekry/flutter-go-router-example 是否可供参考？`
- 作者：仓库 `OWNER`（GitHub Issue API 查询确认）。
- 该事项没有正文细节、标签、milestone 或 assignee，状态为 `open`。
- 没有关联 PR，也没有既有 `[AI HANDOFF]` 审核评论。

## 实际调查

外部参考仓库 `MohanedZekry/flutter-go-router-example`：

- HEAD：`8e28f6731fae4ec708660bc16d3155e021f906b3`
- 最近提交时间：2023-03-04
- README 以 go_router 6.2.0 为例
- 使用单一 `ShellRoute`，由 Cubit 保存底栏索引，并使用 `context.go` 切换页面
- 参考仓库使用 Flutter Material；它不是 bili 的现成代码补丁

bili 当前实现：

- `app/lib/routing/router.dart` 使用 `StatefulShellRoute.indexedStack`
- 当前保留三个分支导航栈
- 根级次级页面通过外层 `ShellRoute` 组织
- `app/lib/ui/common/app_navigation_shell.dart` 在窄屏使用 `NavigationBar`，宽屏使用 `NavigationRail`
- 项目规范要求 app 使用 `material_ui`，且数据源能力和路由 source scope 有既定边界

## GitHub 侧观察

1. 通过 GitHub Issue API / `gh` 只读读取 #295 的正文与评论，确认没有关联 PR 或既有 handoff。
2. 审核回复以 issue 评论形式出现在 #295 的评论线程中，可按 comment ID 定位并复核正文。
3. 没有关闭 issue、修改标签、指派 assignee、设置 milestone 或创建实现工单/Draft PR。
4. 只读复核同样通过 GitHub API 完成；正式 Jules 任务需要评论写入权限，不能依赖实现方的写路径。

## 提示词因此采用的约束

- 必须区分管理员项目事项、普通用户 issue 和已有规划工单；有 label 或 assignee 不能单独证明它是新入口问题。
- 管理员短文本必须保留项目意图并获得实质调查，不能套用普通 bug 的「请补充复现步骤」。
- GitHub 仓库权限与 issue 作者身份分开记录；管理员身份不等于自动提高优先级或自动批准方案。
- 所有审核回复都以 issue 评论回复原 issue；不能确认 issue 归属时不得跨仓库处理，也不得另建复制 issue 代替。
- 不能复用实现任务的 `[AI CLAIM]`，不能创建 Draft PR，不能把 issue 自动关闭。唯一的指派例外是 `ready-for-jules` 档按 `.jules/issue-triage-prompt.md` §5 派发（`@jules` + 指派 `google-labs-jules[bot]`，并可按《项目标签规范》各补一个缺失的 `c:`/`a:` 标签）。
- 真实审核应有单条调查预算和每轮数量上限；超出预算进入 `needs-refinement` 或 `blocked-tooling`，而不是猜测或静默遗漏。
- 真实结论要区分「评论写入成功」「评论 URL 可读」和「维护者已在 GitHub 侧注意到」。

## 局限

- 试运行只处理一条管理员参考事项，未验证普通用户缺信息、重复 issue、真实 bug 或需要 HITL 的实现决策。
- 正式 Jules 任务需要 GitHub 评论写入权限；只读复核不能替代写入验证。
- 调度器如何提供 session、并发串行化和时间预算仍需根据 Jules 的实际运行配置确认；提示词只规定行为边界，不启用调度。
