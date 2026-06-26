# Git 开发规范

> 老大团队的 Git 协作规范，操作时必须遵守。

## 分支规范

- 生产分支：`master`（唯一，不设 `dev` / `release/*`）
- 个人分支从 `master` 切出：
  - `feature/<功能名>` — 新功能
  - `fix/<问题描述>` — 修 bug
  - `hotfix/<紧急问题>` — 紧急修复
- 分支名用 **kebab-case**
- 合并后删除远程分支并清理本地

## 提交规范

- 格式：`<type>(<scope>): <description>`
- 类型：`feat` / `fix` / `hotfix` / `chore` / `docs` / `refactor` / `test`
- 提交前 `git status` 确认变更范围
- 禁止模糊提交信息

## 推送与同步

- 随时推送，不强制每日
- 推送前检查无密码/密钥/大文件
- 提 MR 前 rebase：`git fetch origin master && git rebase origin/master`
- 冲突逐条解决 → `git add . && git rebase --continue`
- 禁止 `--force` 推 `master`；个人分支用 `--force-with-lease`

## MR 合并

- 提 MR 前 rebase master，确保无冲突
- 核心模块/公共接口 → 须 Code Review
- 个人独立模块 → 可自审合并
- 合并后删除远程分支

## 发布

- `master` 打 tag 发布，无 `release/*` 分支
- 当前无 CI/CD，手动流程：
  1. 拉取 master
  2. 本地构建测试
  3. 打 tag
  4. 执行部署脚本
  5. 冒烟验证
- 建议维护 `deploy.sh`
- 紧急修复走 `hotfix/*` → MR 回 master → 打新 tag
- 禁止手工改服务器代码
- 部署失败优先回滚到上一 tag
- 构建产物保留最近 2-3 个版本

## CI/CD 待办

- 短期：写 `deploy.sh`
- 中期：CI 自动测试 + CD 自动部署

## 行为准则

- 操作时提醒规范
- 发现违规（提交含糊、直操 master）及时指出
