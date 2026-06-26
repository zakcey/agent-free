$smtpServer = 'smtp.qq.com'
$smtpPort = 587
$from = '503828174@qq.com'
$to = '503828174@qq.com'
$password = 'xhjydbmybxetbhif'
$subject = [System.Net.Mail.MailAddress]::new('dummy@test.com').DisplayName  # dummy to init
$subject = '📌 AI日报 2026-06-24'

$body = @"
🤖 模型/产品
—————————————————

* xAI 悄然上线 Grok Build 0.1：定价激进的新一代测试版、智能超越 Grok 4.3
  https://www.oschina.net/news/466730/grok-build-0-1-06-16
  xAI 未公告上线新模型，独立评测机构称其多项基准超越 Grok 4.3

* 千问开源原生语言世界模型 Qwen-AgentWorld
  https://www.oschina.net/news/466541
  首个原生语言世界模型，贯穿 CPT→SFT→RL 全流程，覆盖七大领域

* 豆包专业版正式上线，标准套餐连续包月 68 元
  https://www.oschina.net/news/466434
  基于豆包 2.1 系列大模型，支持可执行 Agent 任务的办公模式

* 阿里 QoderWork 推"峰谷Token"，夜间使用 Qwen3.7 低至2折
  https://www.leiphone.com/category/industrynews/fnvQGe0cc0EAX1bK.html
  国内首个峰谷Token Agent产品，晚10点到早8点自动优惠

* Spring AI 2.0 正式发布
  https://www.infoq.cn/article/Jpi5XBmoO8smLYSyaD9t
  Spring 生态 AI 框架大版本发布，与 Boot/Security 等同步更新

* 谷歌 LiteRT-LM 通过 Gemma 4 多Token预测将本地推理速度提升最高2.2倍
  https://www.infoq.cn/article/lv6xh4HeBfWaYubLv54y
  面向端侧部署的轻量推理引擎，配 Gemma 4 加速

📰 行业/应用
—————————————————

* 宇树科技宣布 R1 机器人 2.99 万元起现货开售，直降1万
  https://www.ithome.com/0/968/145.htm
  消费级双足人形机器人，26关节，集成多模态大模型

* 比亚迪计划每家门店部署机器人销售，未来一两年应用
  https://www.ithome.com/0/968/153.htm
  执行副总裁李柯：人形机器人将成为比亚迪巨大市场

* Anthropic 发布 Claude Tag，让 AI 以团队成员身份加入 Slack
  https://www.oschina.net/news/466760
  @Claude 即像同事一样理解上下文、规划任务、异步执行并主动汇报

* 马斯克官宣 Starmind：规划100万颗 AI 算力卫星入轨
  https://www.oschina.net/news/466647
  SpaceX 轨道 AI 数据中心项目定名，首代硬件 AI1 已公布

* Meta 内部 AI 训练计划因数据泄露暂停
  https://www.oschina.net/news/466567
  记录员工输入和截图训练 AI，私聊被全公司围观，高管被骂

* Meta 几周内毁掉二十年工程文化，给所有"AI优先"公司上了一课
  https://www.infoq.cn/article/CuH2KDSV1bvb6btQOeRf
  用员工行为数据训练 AI 引发的信任危机全面爆发

* 为什么大量企业Agent死在原型阶段？AWS储瑞松：Agent工程是关键
  https://www.infoq.cn/article/zod9SeNbe75T8YtrIcEC
  Agent 从原型到落地需要工程化，而非仅靠模型能力

* Anthropic 解释 Claude 如何构建自己的执行框架
  https://www.infoq.cn/article/DYIUw7abCW7ZYI1OER9i
  Claude 内部如何规划与执行任务

* 360 发布"中国版Mythos"图龙锋：AI漏洞自动挖掘系统
  https://www.leiphone.com/category/industrynews/t81MR1roNriefQ6v.html
  已累计挖掘漏洞3432个，周鸿祎称已具备Mythos同等能力

* 腾讯云发布边缘 Web 与 AI Agent 托管平台 EdgeOne Makers
  https://www.infoq.cn/article/5iz5ew8NpQXIvvpFphDk
  一键开发部署，分钟级全球上线

* 大众点评明确抵制 AI 评价，美团副总裁称已深刻反思
  https://www.ithome.com/0/968/146.htm
  点评事业部表示反对 AI 评价出现在社区公告板上

* 中科曙光 scaleX AI 超集群在 ISC 2026 展示，万卡集群已运行超一年
  https://www.ithome.com/0/968/152.htm
  数台万卡集群接入超算互联网，提供 token/API/MaaS 等算力服务

* 大厂不再隐藏身份直接抢购数千台 B300 显卡
  https://www.leiphone.com/category/chips/B9OrnyYJ8xX88loZ.html
  华东某大厂采购超2000台，华北科技巨头采购一两千台

📋 政策/监管
—————————————————

* 蚂蚁集团副总裁周俊确认出席 AICon 上海站，分享百灵 2.6 系统设计
  https://www.infoq.cn/article/hG1Rz8KImMfgLirwscPv
  蚂蚁百灵大模型系统协同设计与挑战

* 红帽 AI 3.4 发布，IBM 与红帽联合投入 50 亿美元
  https://www.oschina.net/news/466057
  2026红帽媒体Open讲：未来的平台即是选择

——
📊 今日共采集 20 条 AI 相关资讯
来源：IT之家 RSS、OSChina RSS、InfoQ RSS、雷锋网 RSS
"@

$message = New-Object System.Net.Mail.MailMessage($from, $to, $subject, $body)
$message.BodyEncoding = [System.Text.Encoding]::UTF8
$message.SubjectEncoding = [System.Text.Encoding]::UTF8
$client = New-Object System.Net.Mail.SmtpClient($smtpServer, $smtpPort)
$client.EnableSsl = $true
$client.Credentials = New-Object System.Net.NetworkCredential($from, $password)
$client.Send($message)
Write-Output 'Sent OK'
