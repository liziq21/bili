# Agent Audits

本目录保存仓库定期巡检与 GitHub Issue 分流所使用的通用 Agent 提示词。

- `performance-prompt.md`：性能风险定向巡检。
- `ux-prompt.md`：用户体验与无障碍定向巡检。
- `security-prompt.md`：安全边界与输入数据流巡检。
- `issue-triage-prompt.md`：GitHub Issue 审核、必要评论与独立问题开单。
- `issue-to-pr-agent-prompt.md`：按仓库验收与认领规则执行 Issue → PR 的开发、验证、Review 和交付闭环。
- `history/`：历史观察记录，只作为调查线索，不是现行规则，也不得由定时巡检任务自动修改。

所有巡检均使用当前环境配置的模型，不绑定特定 Agent 平台；预算、只读边界、证据门槛和写入权限以各提示词为准。
