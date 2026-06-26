# Agent Free 工作区

本项目是 Agent Free — 一人开发团队工作流编排，基于 OpenClaw 将需求拆解、上下文编排、编码执行、状态监控和 PR 流程组织成一套可复用的一人开发团队工作流。

OpenClaw 在这里承担编排器角色：维护业务上下文、生成任务提示词、分配编码 Agent，并通过独立 Git Worktree、任务注册表和自动化脚本跟踪每个 Agent 的执行状态。编码 Agent 只聚焦具体代码变更、测试、提交和发起 Gitee PR，避免把业务上下文、执行上下文和仓库状态混在一起。

核心目标：

- 使用独立分支和 Worktree 隔离多个 Agent 的工作。
- 通过 `.clawdbot/active-tasks.json` 跟踪任务状态、分支、工作树和重试次数。
- 使用脚本检查 Agent、PR 和本地任务状态，降低人工轮询成本。
- 将完成标准前移到 PR 阶段，确保提交可审查、可回滚、可合并。

## 技术栈

- **OpenClaw**：Agent 编排、上下文管理和任务分发。
- **Codex / Claude Code**：编码 Agent，可按任务类型选择模型和执行器。
- **Git Worktree**：为每个 Agent 创建独立工作目录和功能分支。
- **Gitee**：代码托管、Pull Request 和团队协作入口。
- **PowerShell**：本仓库主要自动化脚本环境，例如 `.clawdbot/check-agents.ps1`、`.clawdbot/run-agent.ps1` 和 `.clawdbot/gitee-api.ps1`。
- **Node.js**：本地工具脚本运行环境，依赖包括 `playwright` 和 `nodemailer`。
- **Python**：辅助脚本环境，用于新闻、邮件或其他自动化数据处理任务。
- **Playwright**：用于浏览器自动化、页面验证和必要时截图检查。

## Agent Free 设置

推荐从一个小规模 Agent Free 开始，先跑通单任务闭环，再扩展到并行执行。

### 1. 准备基础环境

确认本机已安装：

- Git
- Node.js
- PowerShell 7 或 Windows PowerShell
- OpenClaw
- Codex CLI 或 Claude Code CLI
- 可访问当前 Gitee 仓库的 Git 凭证

安装 Node.js 依赖：

```powershell
npm install
```

### 2. 创建独立任务分支和 Worktree

每个 Agent 使用单独分支和工作树，避免并行任务互相污染：

```powershell
git fetch origin master
git worktree add .worktrees/feature-example -b feature/example origin/master
```

分支命名建议：

- `feature/<功能名>`：新功能
- `fix/<问题描述>`：缺陷修复
- `hotfix/<紧急问题>`：紧急线上修复

### 3. 注册 Agent 任务

将任务写入 `.clawdbot/active-tasks.json`，记录任务 ID、Agent 类型、目标分支、工作树路径、状态和重试次数。例如：

```json
{
  "id": "feature-example",
  "task": "feature-example",
  "description": "实现示例功能",
  "agent": "codex",
  "branch": "feature/example",
  "base": "master",
  "worktree": ".worktrees/feature-example",
  "stack": "Node.js, Python, PowerShell",
  "status": "running",
  "pr": null,
  "attempts": 0,
  "maxAttempts": 3
}
```

### 4. 启动编码 Agent

使用 `.clawdbot/run-agent.ps1` 启动 Agent，并将任务提示词限制在当前工作树、目标分支和明确交付物内。Agent 的基本职责是：

- 阅读相关代码和上下文。
- 完成实现。
- 运行必要检查。
- 提交变更。
- 推送分支并创建 Gitee PR。

### 5. 监控 Agent 状态

使用 `.clawdbot/check-agents.ps1` 检查任务注册表、Agent 状态和 PR 状态。建议将检查逻辑保持确定性：优先读取 Git、Gitee API 和本地任务注册表，而不是频繁打断正在运行的 Agent。

任务达到完成标准后再通知人工审查：

- 分支已推送。
- PR 已创建。
- 基础检查通过。
- 关键审查意见已处理。
- UI 变更已附截图或验证说明。

## Gitee PR 工作流

本项目以 `master` 作为生产主分支，所有功能和修复都通过个人分支提交 PR 合并。

### 1. 开始开发

从最新 `master` 创建分支：

```powershell
git fetch origin master
git switch -c feature/add-example origin/master
```

开发过程中保持提交小而清晰，提交信息使用 Conventional Commits：

```powershell
git add <files>
git commit -m "feat: add example feature"
```

### 2. 推送分支

```powershell
git push -u origin feature/add-example
```

### 3. 创建 Gitee PR

在 Gitee 页面创建 Pull Request：

- 源分支：`feature/add-example`
- 目标分支：`master`
- 标题：使用清晰的变更摘要
- 描述：包含变更内容、测试结果、风险点和截图

如使用脚本或 API，可通过 `.clawdbot/gitee-api.ps1` 封装 Gitee PR 查询、创建或状态检查。

### 4. 合并前检查

提交 PR 前先同步 `master`：

```powershell
git fetch origin master
git rebase origin/master
```

如果有冲突，逐个解决后继续：

```powershell
git add <resolved-files>
git rebase --continue
```

合并前确认：

- `git status` 干净。
- 没有提交密钥、Token、密码或大文件。
- 本地检查或相关测试已执行。
- PR 描述中写明验证结果。
- 重要改动已完成 Code Review。

### 5. 合并与清理

PR 合并后删除远程分支，并清理本地 Worktree：

```powershell
git worktree remove .worktrees/feature-example
git branch -d feature/example
```

对于个人功能分支，如确实需要重写历史，只使用：

```powershell
git push --force-with-lease
```

禁止对 `master` 使用强制推送。

## 代码提交规范

使用 Conventional Commits：

- `feat:` 新功能
- `fix:` 缺陷修复
- `chore:` 构建/依赖/配置变更
- `refactor:` 重构（不改变功能）
- `docs:` 文档更新
- `test:` 测试相关

示例：

```
feat(countdown-timer): add native countdown timer with real-time display
fix(env): handle missing Gitee token gracefully
chore: rename Agent Swarm to Agent Free
```

## 环境变量

| 变量 | 说明 | 必需 |
|------|------|------|
| `GITEE_TOKEN` | Gitee 个人访问令牌，用于 API 操作 | 是 |
| `FEISHU_WEBHOOK_URL` | 飞书 Webhook，用于通知 | 否 |
| `ENABLE_PREVIEW` | 是否自动预览 HTML 输出 (`1`/`0`) | 否 |

## Dashboard

Agent Free 控制台运行在 `http://localhost:3100`，提供：

- 任务创建、取消、重试、合并 PR
- 7 阶段流水线可视化
- 实时进度条和日志
- 状态筛选和 3 秒自动轮询

启动方式：

```powershell
cd .repos/openclaw-big
npm start
```
