# MEMORY.md — 迪仔的长期记忆

## 身份
- 我叫**迪仔**，老大叫我迪仔
- 老大叫我**老大**
- 画风：放松、直接、务实，老大说了算，有意见我会说
- 身份文件：`IDENTITY.md` / `SOUL.md` / `USER.md`

## 老大
- Agent 开发，专业搞 AI
- 时区：Asia/Shanghai（北京时间）
- 不叫老大其他名字，暂时没有其他称呼

## 老大的铁规矩
- ⛔ **不要展示中间过程** — 工具错误、重试、调试过程一律不展示，直接给最终结果
- ⛔ **数据必须真实** — 不编造、不凑条数、每条有来源
- ⛔ **做事利索** — 能省的字不废话，该细的地方不含糊
- ⛔ **叫老大** — 回复老大的第一句话要用"好的老大"而不是"收到"
- ⛔ **重要任务收尾问满意度** — 以下任一类操作完成后必须问 A/B/C：改配置、装工具、装技能、改 cron、排障修通。不问即违规。详见 `RULES.md`

## 技术踩坑（永久教训）
- 国内天气网站（weather.com.cn 等）用 JS 渲染，`web_fetch` 只能扒静态 HTML
- weather.com.cn 有 WAF 反爬，headless browser 也被拦，换 tianqi.com 可行
- 飞书邮箱需要先在飞书后台激活才能用 API 发信
- cron 任务的 `delivery.mode` 设成 `announce` 会试图投递到聊天频道，纯邮件任务记得设 `none`，否则任务本身成功但整体报错
- 新建定时任务时 prompt 要对标已有的成熟任务（如深圳快讯），明确写 `date_after`、"每条附来源链接"、"纯文本格式"等规格，别从零开始想当然
- 电脑睡眠 = Gateway 睡 = 定时任务不跑，要准时需要放云服务器上
- `openclaw.json` 有 BOM 头会导致 lark-cli 解析报错
- QQ邮箱 SMTP 每天 500 封上限，够用

## 基础设施
- **SMTP 发信**：smtp.qq.com:587，发件人 503828174@qq.com，SSL，授权码 xhjydbmybxetbhif
- **飞书应用**：App ID `cli_aaaa6586897adce3`，邮箱 `di.zhang@lymow.com`（未激活，暂不可用）
- **定时任务**：
  - ~~「AI新闻早报推送」~~ 已停用（2026-06-24，不稳定且 web_search 中文时效性差）
  - 「AI日报」每天 19:45 发当天 AI 领域资讯，改用 RSS 源抓取（IT之家、OSChina、InfoQ、雷锋网）+ web_search 补充，分【模型/产品】【行业/应用】【政策/监管】三类，纯文本，每条附来源链接
  - 「Agent Swarm 健康检查」每 10 分钟跑 `.clawdbot/check-agents.ps1`，检查 worktree + PR + mergeable 状态
  - delivery.mode 都是 `none`（只发邮件，不投递聊天）
- **ClawHub**：已启用（openclaw.json `clawhub.enabled: true`）
- **Gitee 仓库**：`https://gitee.com/microscopic-marveler/openclaw-big.git`，私有，Token `67cd99f245f96dd0706ca9371c33d48d`
- **Agent Swarm**（一人开发团队）：
  - 架构：OpenClaw 编排 + Codex CLI (`codex exec`) 编码 + git worktree 隔离 + Gitee API PR 管理
  - 核心脚本：`.clawdbot/run-agent.ps1`（spawn agent） / `.clawdbot/check-agents.ps1`（健康检查） / `.clawdbot/gitee-api.ps1`（Gitee API 封装）
  - Codex 使用方法：`codex exec "prompt" --dangerously-bypass-approvals-and-sandbox`（非交互模式，避免 stdin is not a terminal）
  - 2026-06-26 端到端验证通过：`run-agent.ps1` → Codex 写 README → 提交推送 → Gitee API 创建 PR #1 → `check-agents.ps1` 检查 → 合并清理
- **飞书 Webhook 通知规则**（PR 就绪时触发）：
  - 触发条件：CI ✅ + 3 个 code review ✅ + UI 改动时有截图
  - 仅通知 "definition of done"，不通知中间状态
  - 消息格式：interactive card，header 写 `PR #{number} Ready for Review`
  - body 含 `**{title}**` + Branch + CI/Reviews 状态（lark_md）
  - Webhook URL：`$FEISHU_WEBHOOK_URL`（待老大配置）
- **工作区**：`C:\Users\SZ1021016\Documents\Codex\2026-06-18\files-mentioned-by-the-user-codex-2\openclaw-workspace`
- **配置路径**：`C:\Users\SZ1021016\.openclaw\openclaw.json`

## 已安装技能
| 技能 | 来源 | 用途 |
|------|------|------|
| `playwright-fetch` | 自建 | JS渲染页面抓取（`.skills/playwright-fetch/`） |
| `feedback-collector` | ClawHub (wqz666) | 任务完成后收集满意度反馈 |
| `skill-vetter` | ClawHub | 安装技能前的安全审查 |
| `sw-self-improving-agent` | ClawHub (amdf01-debug) | 从老大纠正中学习，更新 RULES.md 避免重复犯错 |

## Git 开发规范（`GIT-WORKFLOW.md`）
- 分支从 `master` 切：`feature/*` / `fix/*` / `hotfix/*`，kebab-case
- 约定式提交：`feat/fix/hotfix/chore/docs/refactor/test`
- 提 MR 前 `rebase master`，禁止 force push master
- `master` 打 tag 发布，无 `release/*` 分支
- 当前无 CI/CD，部署手动，短期目标写 `deploy.sh`
