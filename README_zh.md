<div align="center">
  <img src="docs/assets/app-icon.png" width="96" height="96" alt="Plume App Icon" />
  <h1>Plume Mail</h1>
  <p>
    <strong>本地优先的超轻量原生 macOS 邮件客户端（SwiftUI + Rust 常驻引擎）· Split Inbox 2.0 · 工作空间 · 周期发信与假期回复 · 群发工坊 · Touch ID 应用锁 · MCP 4.0（<code>plume mcp</code>）与 AI Agent CLI</strong>
  </p>
  <p>
    <a href="README.md">English</a> · <strong>简体中文</strong>
  </p>
  <p>
    <a href="https://github.com/Jiabinone/plume-mail/actions/workflows/ci.yml">
      <img src="https://github.com/Jiabinone/plume-mail/actions/workflows/ci.yml/badge.svg" alt="CI" />
    </a>
    <a href="https://github.com/Jiabinone/plume-mail/releases">
      <img src="https://img.shields.io/github/v/release/Jiabinone/plume-mail?include_prereleases&amp;label=release" alt="Release" />
    </a>
    <img src="https://img.shields.io/badge/platform-macOS%2015%2B-0071E3?logo=apple&amp;logoColor=white" alt="macOS 15+" />
    <img src="https://img.shields.io/badge/Rust-2024%20%7C%20forbid(unsafe)-DEA584?logo=rust&amp;logoColor=white" alt="Rust" />
    <img src="https://img.shields.io/badge/UI-SwiftUI%20(零第三方依赖)-F05138?logo=swift&amp;logoColor=white" alt="SwiftUI" />
    <a href="LICENSE">
      <img src="https://img.shields.io/badge/license-MIT-22C55E" alt="MIT License" />
    </a>
  </p>
</div>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/screenshot-zh-dark.png" />
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/screenshot-zh-light.png" />
    <img src="docs/assets/screenshot-zh-dark.png" alt="Plume Mail 统一收件箱、置顶会话和附件下方的邮件正文" width="100%" />
  </picture>
</p>

---

## 核心界面一览

<table>
  <tr>
    <td width="50%">
      <img src="docs/assets/feature-security.png" alt="钓鱼与安全防护盾" width="100%" />
      <br />
      <strong>钓鱼与安全防护盾</strong> — 解析 SPF/DKIM/DMARC 认证头、识别 Punycode 仿冒与伪装链接、统计屏蔽追踪器数量并拦截异常跳转。
    </td>
    <td width="50%">
      <img src="docs/assets/feature-search-views.png" alt="搜索 2.0 与已保存智能视图" width="100%" />
      <br />
      <strong>搜索 2.0 与已保存智能视图</strong> — 支持 <code>is:vip</code>、<code>is:pinned</code>、<code>has:attachment</code> 等结构化胶囊筛选、AI 自然语言解析与侧边栏一键复用。
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/assets/feature-attachments.png" alt="跨账号附件与票据中心" width="100%" />
      <br />
      <strong>跨账号附件与票据中心</strong> — SQLite 索引全部账号的 PDF 票据、图片、文档与压缩包，内置原生 <code>QLPreviewView</code> QuickLook 预览弹窗。
    </td>
    <td width="50%">
      <img src="docs/assets/feature-dark-reader.png" alt="HTML 深色阅读器 2.0" width="100%" />
      <br />
      <strong>HTML 深色阅读器 2.0</strong> — 深色高色度商业正文保色提亮、自动中和浅色渐变底块，含白底图片的商业邮件自动切暖白纸面并记住发件人偏好。
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/assets/feature-calendar-labels.png" alt="日程邀请卡片、自定义彩色标签与底部快速回复条" width="100%" />
      <br />
      <strong>日程邀请卡片、彩色标签与快速回复条</strong> — 本地 RFC 5545 <code>.ics</code> 邀请解析与 RSVP、支持 IMAP/Gmail 双向同步的彩色标签，以及详情页底部内联快速回复条。
    </td>
    <td width="50%">
      <img src="docs/assets/feature-shortcuts-sheet.png" alt="快捷键速查浮层" width="100%" />
      <br />
      <strong>快捷键速查浮层（<code>?</code> / <code>⌘/</code>）</strong> — 0ms 毛玻璃双栏快捷键面板，动态展示导航、分拣、缩放、AI 与自定义全局 OTP 粘贴键。
    </td>
  </tr>
</table>

---

## 为什么选择 Plume？

Plume 致力于打造一款**本地优先、替代 Electron 的 macOS 原生邮件客户端**：底层采用内存安全的 **Rust 常驻引擎（`#![forbid(unsafe_code)]`）**，前端采用**零第三方依赖的纯 SwiftUI 原生界面**，并内置 **AI Agent 友好的 `--json` CLI 与 Skill**。

| 能力维度 | **Plume Mail** | 传统 Electron 客户端 | 网页邮箱 |
| --- | --- | --- | --- |
| **原生体验与资源占用** | 纯 SwiftUI + Rust 引擎，零第三方 Swift 依赖 | Chromium 内核占用高 | 依赖浏览器标签页 |
| **多协议同步** | IMAP/SMTP、Gmail API、Microsoft Graph、JMAP | 多为单一 IMAP | 仅限单一服务商 |
| **智能分栏与效率流** | 六分栏（主要/VIP/通知/订阅/推广/全部）、首次发件人筛选、专注模式、自动过期清理、保存视图与规则 | 基础功能或付费插件 | 绑定单一服务商 |
| **本地 AI 与 RAG** | 本地 FTS5 RAG 每日简报与可点击引用问答、流式摘要/回复/润色 | 依赖云端或缺失 | 仅云端 |
| **安全与隐私防护** | 四协议认证头解析、钓鱼仿冒盾、可疑链接拦截、双层追踪像素屏蔽 | 仅基础图片屏蔽 | 服务端处理 |
| **按账号独立代理** | 单账号独立配置 `http://`、`socks5://`、`socks5h://` | 全局或不支持 | 仅浏览器级代理 |
| **AI Agent 自动化** | 原生 MCP 服务（`plume mcp`）+ `--json` CLI + `SKILL.md`，凭据零暴露 | 无 | 需抓 Cookie/OAuth |
| **Docker 自托管远程节点** | 远程 `HTTP JSON-RPC + SSE` + Mac 客户端无缝直连 | 仅本地 | 仅 SaaS |

---

## 核心特性

### 阅读和核对邮件

| 任务 | 在 Mac 客户端中操作 |
| --- | --- |
| 窄窗阅读 | 阅读区优先保留正文。点「更多详情」可逐段查看信头，正文位置保持不变。展开收件人可核对主送和抄送的完整地址。 |
| 核对回复对象 | 快速回复显示实际收件人。邮件或发件人被标记为有风险时，回复栏直接显示目标邮箱，并隐藏建议话术。 |
| 清理旧草稿 | 在「草稿箱」点「核对」，可预览至少 7 天未编辑的草稿，包括当前分组隐藏的项目。确认后移入废纸篓，也可以取消。 |
| 核对批量订阅操作 | 点「多选」可查看已选发件人的完整邮箱和邮件数，筛选隐藏的项目会单独列出。「阅读流」的标为已读数量随所选来源变化。 |
| 查找附件 | 在「附件中心」选择账户。开启「搜正文」后，搜索范围包含本机已索引的附件文字。 |
| 查看待同步操作 | 「设置 → 连接」在重试前最后一分钟按秒更新可见的倒计时。到期后显示等待状态，直到服务返回新的处理结果。 |

### 智能收件箱、分拣与效率工作流
- **侧边栏快速过滤条与多账户未读聚合**：侧边栏内置中英双语即时过滤条，覆盖智能视图、已保存视图、自定义标签与各账号文件夹（检索时自动临时展开折叠项），并配有多账户未读聚合胶囊条（自动遵循专注模式隐藏规则）。
- **多账户工作空间切换器与原生拖拽分拣**：在侧边栏一键切换情景隔离的**工作空间（Workspace Spaces）**（在 **设置 → 账户** 管理配置文件），并支持将列表邮件原生拖拽至侧边栏文件夹、智能视图与自定义标签直接完成分拣。
- **多步邮件分拣快捷宏工坊**：支持 12 类原子步骤、4 套精选开箱模板的快捷宏（Quick Action Macros），提供工具栏弹出执行器、危险操作二次确认守卫、680×520 工坊弹窗与 `⌘K` 命令面板直达入口。
- **Split Inbox 2.0 六分栏 & VIP 发件人**：统一收件箱内置自适应六分栏（**主要 / VIP / 通知 / 订阅 / 推广 / 全部**），支持 `⌃1`–`⌃6` 瞬切、零 Token 本地确定性分拣、按发件人记忆归类、按需 AI 深度分类以及按分栏一键批量操作（*归档全部推广*、*通知/订阅全部已读*）。
- **首次发件人筛选器 2.0（Sender Screener）**：HEY 风格陌生发件人准入守门员，统一收件箱顶部提供紧凑筛选横幅，支持按域名分组批量筛选、智能意图标签、「待筛选 / 已审核」队列、一键重置以及 `Y` / `F` / `N` 键盘或批量分拣（*放行到收件箱 / 归入订阅流 / 拦截*）。
- **极速收件箱清零冲刺模式（Inbox Zero Speed-Triage Deck）**：键盘优先的 760×580 逐卡冲刺清理面板，配备双层响应式底栏（`E`/`U`/`H`/`S`/`R`/`D` 主分拣操作 + `Space`/`Z`/`Esc` 跳过/撤销/退出）、防折行键帽徽章、底端渐隐滚动预览与实时清零进度追踪。
- **待回复 SLA、跟进、稍后、已发送与草稿就绪度分诊条**：五大核心视图内置专属分诊条——**待回复**提供 SLA 紧迫度分桶与批量清理；**跟进提醒**支持逾期/今日/待办筛选、紧迫度排序、自动聚焦最紧急逾期项、一键礼貌催办（温和/直接/轻提醒三种语气预填写信）与 `+2天`/`+1周` 顺延；**稍后提醒**提供唤醒时间轴分桶与一键提前唤醒/改期；**已发送**自动追踪已回复/待回复/逾期状态，支持 `追踪 +3天` 与一键催办；**草稿箱**提供就绪度分诊条与批量陈旧草稿清理。
- **专注模式、免打扰时段与暂存通知分级收口**：工具栏一键开启专注模式或配置定时免打扰时段，期间将常规桌面通知暂存至**专注模式分级收口队列（Focus Catch-Up Triage）**供批量分拣，同时允许 VIP 发件人与验证码（OTP）紧急放行。
- **自动过期与收件箱保留策略（Auto-Sweep）**：在 **设置 → 规则** 中按分类/时效配置自动归档或清理策略（如过期验证码、旧推广/订阅/通知），支持只读预览命中清单以及星标/置顶/VIP 防误删护栏。
- **中英双语自然语言智能稍后提醒（`h`）**：按 `h` 呼出自然语言稍后提醒浮层，支持中英文口语表达（如 *「下周一上午9点」*、*「2小时后」*、*「tomorrow morning」*、*「next Monday 9am」*），实时预览精确唤醒时间并支持自定义预设时段。
- **`plume://` 深度链接、`mailto:` 协议处理与富文本引用复制（`⇧⌘C`）**：原生注册 `plume://`（邮件/搜索/视图/写信）与 RFC 6068 `mailto:` 协议，详情页顶栏一键复制深度链接、Markdown 链接或任务清单引用。
- **邮件置顶、会话时间轴 2.0、参与者雷达与多选批处理工作台**：重要邮件一键置顶至「今天」上方独立分组；**会话时间轴 2.0** 支持按未读/附件/参与者筛选、线程内检索、复制 Markdown 纪要，并配备**会话参与者雷达**（外部域名预警条与可交互参与者浮层）；多选邮件时自动唤起**批处理工作台**，提供按发件人细分与收窄胶囊、批量分拣/稍后提醒/打标以及 Markdown 摘要导出。
- **发件人速览卡片 2.0（全邮箱同域同事与私密备注）**：点击发件人头像或姓名即可查看往来节奏层级、未读/附件占比、全邮箱跨文件夹聚合的同域 `@domain` 同事图谱（一键按域名或同事筛选）、本地私密联系人备注、一键复制 Markdown 简报，以及 VIP/信任/自动规则切换。
- **搜索 2.0、可视化智能视图构建器与搜索历史**：基于 SQLite FTS5 `trigram` 毫秒级中英文检索，支持 `from:`、`to:`、`label:`、`has:attachment`、`is:unread`、`is:starred`、`is:vip`、`is:pinned`、`is:muted`、`category:`、`after:`、`before:`、`account:` 等可编辑胶囊、搜索历史、AI 自然语言解析，以及**可视化智能视图构建器**（6 套精选模板、布尔/时间窗快捷开关与实时本地命中预估）。
- **macOS 原生 Spotlight（`⌘Space`）集成**：内置 CoreSpotlight 索引与 **设置 → 通用** 隐私开关，可直接在系统聚焦搜索（`⌘Space`）中定位并跳转打开邮件。
- **自定义彩色标签、整理工坊与 IMAP/Gmail 双向同步**：支持 10 色 Atelier 标签体系、侧边栏标签计数、批量打标、`label:` 筛选与**自定义标签管理与整理工坊**（健康体检、重命名、合并、排序与删除），并通过 RFC 3501 IMAP 关键字（`$plume_*`）与 Gmail 自定义标签实现跨设备双向同步。
- **会议邀请聚合中心、统一日程日历与 `.ics` 卡片**：纯本地 Rust RFC 5545 解析器渲染日程卡片（时区换算、防钓鱼会议链接校验、一键添加到日历/导出 `.ics` 及 `METHOD:REPLY` RSVP 回复）；侧边栏**会议与日程邀请聚合中心**（780×590）汇聚 `.ics` 与正文会议链接，支持 EventKit 冲突检测、可清除冲突筛选胶囊、自动换行分桶与 HTTPS 安全入会；**统一日程与承诺日历驾驶舱**将会议、定时发送、周期发信、稍后与跟进聚合至统一周/月/议程视图，并配备响应式筛选工具栏与月视图紧凑侧栏卡片。
- **周期性定时发信与按账号假期自动回复**：内置 Rust 公历**周期发信引擎**（6 种周期、闰年/月末钳制、UTC 偏移、SQLite v13 幂等投递）与响应式 820×590 排程工坊（含状态胶囊侧栏、独立频率/时间与截止日期/最大次数停止条件卡片、投递历史胶囊与底部校验提示条）；并支持按账号**假期自动回复工坊**（RFC 3834 防循环头覆盖 SMTP/Gmail/JMAP/Graph、CR/LF 注入拦截、后台同步实时派发、命中预演与单条/全账号冷却日志重置）。
- **内联快速回复条、写信生产力与附件防护工坊**：详情页底部内嵌快速回复条（中英双语智能短回复、回复/回复全部与 `⌘↩` 撤销发送）；独立写信窗新增：
  - **个性化群发工坊（Mail Merge Studio）**（RFC 4180 CSV/TSV 与通讯录导入、100 人上限、`{{var|fallback}}` 防漏守卫、跳过行明细弹层、HTML 预览与错峰幂等队列）及**草稿版本历史与词级 Diff**（自动检查点、中英混合 LCS 高亮、恢复前自动快照）。
  - **`/` 斜杠短语补全**与**回复模板管理工坊**（分类管理、快捷键冲突检测、实时变量预览、双语入门包与 JSON 导入导出）、**Markdown 富文本模式**配**表格工坊**（TSV/CSV/Markdown 粘贴转换）及**RFC 5545 日历邀请生成器**（直发 `.ics` 附件）。
  - **投递可达性与反垃圾雷达**、**收件人时区与礼貌发送时段雷达**、**智能引用与免责声明净化器**、**出站链接追踪净化器**、**合并 `@group` 群组与联系人联想浮层**（支持密送隐私展开）、**可读性实时教练**、**身份防误发横幅**、**多签名工作室**与防崩溃离线草稿恢复。
  - **写信附件隐私与防泄密**：**图片 EXIF/GPS 脱敏与缩放压缩**、**PDF/图片机密水印工坊**（矢量水印与实时预览），以及 **PDF 密码加密与权限锁定**（含防密码同信外泄检测横幅）。
- **邮件待办清单、跨收件箱行动项中心与长会话决策提取**：详情页 0ms 提取中英文待办并支持一键同步至 **Apple 提醒事项**；工具栏**跨收件箱行动项中心**按逾期/今日/本周分桶追踪；零 Token **长邮件会话决策与 Q&A 提取器**自动汇总决策、待定问题、截止日期、金额与参与者脉搏。
- **阅读器智能透视（相关会话、正文对比、表格、代码与灯箱）**：零 Token 本地**相关会话雷达**（TF-IDF + 加权 Jaccard 一键跳转）、**跨邮件正文变更对比工坊**（统一/并排/仅变更三模式）、**邮件表格提取与导出工坊**（多行 `thead` 复合表头合并、统计汇总与防公式注入 CSV/TSV/Markdown/JSON 导出）、**代码/JSON/Diff/堆栈透视工坊**，以及**图片附件画廊与全屏灯箱**（`←`/`→`、`+`/`-`/`0`、`R`、`⌘C` 与批量保存）。
- **自定义快捷键工坊、动态原生菜单、`G` 双键跳转与 `⌘K` 命令面板**：内置 4 套零冲突键位预设（**Plume 默认 / Gmail 经典 / Superhuman 流 / Vim 极简**），支持实时录键、冲突检测、JSON 导入导出、22 个主窗口动作全量运行时分发与 23 项原生菜单栏快捷键动态同步；搭配 `G` 双键和弦（底部键帽 HUD）、`⌘K` 自然语言命令面板、25 步撤销栈（`⌘Z`）与自定义触控板滑动分拣。
- **通知规则矩阵与实时出站 Webhook 推送工坊**：**设置 → 通用** 支持按分类/账号/域名过滤与锁屏隐私实时横幅模拟器，以及面向 **Slack / Discord / Bark / ntfy / HMAC-SHA256 JSON** 的多通道实时告警 Webhook 工坊（含 SSRF 防护与冷却日志）。
- **本地收件箱效能洞察 2.0（健康分评级与报告导出）**：单次 SQLite 聚合统计（7 天 / 30 天 / 90 天），新增 **A–F 收件箱健康分评级卡**、可执行治理建议、高噪发件人快捷筛选/VIP 胶囊、4 项核心 KPI、每日趋势图、分类占比条、24 小时到达热力条以及一键 Markdown / JSON 报告导出。
- **通讯录 2.0、分组管理、签名档提取与注册服务资产盘点**：在 **设置 → 账户** 中内置通讯录与 VIP 管理弹窗，支持**联系人分组**（写信窗 `@group` 快捷展开与密送隐私路由）、**邮件签名档智能名片提取工坊**（提取职位/公司/电话/社交并导出 `.vcf`/CSV）、高频未收录发件人发现、同域批量 VIP 提权及 RFC 6350 `.vcf` / RFC 4180 `.csv` 导入导出；并新增**跨收件箱注册服务与 `+tag` 邮箱别名资产盘点台**。
- **菜单栏快捷分拣与交互式系统通知**：状态栏弹窗支持 *未读 / VIP / 待回复* 分栏筛选、行内悬停快捷操作（已读/归档/星标）与全部已读；macOS 通知中心支持交互式动作，后台直接完成分拣不抢占前台焦点。
- **跨收件箱物流、行程与账单聚合中心 + 本地实体卡片**：零 Token 本地确定性提取器，在详情页呈现摘要卡片的同时，提供跨收件箱**物流、行程与账单聚合中心（Packages, Trips & Bills Hub，780×590）**统一追踪快递、航班/高铁与账单，配备响应式搜索与自动换行分类筛选栏（含筛选计数与一键重置）、防截断预计到达/出发/金额高亮、一键复制与快速定位。
- **发件箱失败恢复、退信诊断雷达与离线变更队列**：支持 7 类失败投递错误诊断及 RPC 重试/丢弃/恢复草稿；**退信与投递失败（DSN / RFC 3464）诊断雷达**解析退信并维护联系人卫生台账；网络异常时的远端变更自动进入 SQLite 离线队列并按指数退避重放。**设置 → 连接** 另集成单账号同步健康诊断、**脱敏同步活动日志控制台**、**FTS5 搜索索引健康诊断与安全重建工坊**、**存储空间大户分析器**、**末份保护重复邮件去重器**与 SQLite `VACUUM`。
- **会话静音（`⇧⌘M`）**：静音冗长群发讨论串后自动清除待回复状态，后续新回复自动标为已读并抑制桌面通知，随时可通过 `is:muted` 检索恢复。
- **原生打印（`⌘P`）、本地归档浏览、Obsidian 导出与 PDF 案卷**：支持打印及导出浅色纸面 PDF、Markdown 与 `.eml`；内置离线 **`.eml` / `.mbox` 归档浏览器**（自动拦截追踪像素）、**Obsidian Markdown 知识库批量导出工坊**（YAML 前言、`[[Wikilinks]]`、`index.md` MOC 与可选脱敏）及沙盒化**整串邮件会话 PDF 案卷导出工坊**，并持久化阅读缩放（`85%`–`140%`）、宽幅模式与标为已读延迟。
- **智能邮件规则引擎、Sieve 双向工坊与命中审计日志**：多条件/动作自动化规则配**冲突审计器**、**实时沙盒模拟器**、**SQLite v14 规则执行命中审计日志与统计台**、自然语言 AI 生成规则、6 套模板、版本化 JSON 导入导出，以及 **RFC 5228 Sieve 过滤脚本双向工坊**（编译导出或导入 Fastmail/Dovecot 脚本并附转换诊断）。
- **订阅管理中心、阅读流与合刊日报工坊**：在**管理模式**（噪音频次排序、阅读健康度、批量归档/静默 RFC 8058 退订、AI 速览）、HEY 风格**订阅阅读流**（单栏防追踪长文流）与杂志风**订阅合刊日报工坊**（周期聚合、可折叠目录、一键已读归档、Markdown 与无追踪 HTML 导出）之间无缝切换。
- **跨账号附件中心、OCR 检索、版本对比、安全透视与 SaaS 续费雷达**：SQLite 全量附件索引配 QuickLook 预览，新增**附件全文内容检索**（PDFKit/文本/HTML/RTF）与端侧 **Apple Vision OCR** 扫描件/图片索引、**附件版本对比工坊**（智能配对与行/CSV 差异）、**CSV/TSV 安全数据透视与公式防护**、**ZIP 安全透视与单文件隔离解压**、**PDF 元数据与批注脱敏**、**收件图片 EXIF/GPS 透视**与**嵌套 `.eml` 附件安全浏览器**；票据报销台账同步集成 **SaaS 订阅续费与免费试用倒计时雷达**（重复订阅预警与多币种 Burn Rate）。
- **验证码实时倒计时指挥台（OTP Vault）与 TempMail Hub 2.0**：高精度中英文 OTP 提取，配备 **OTP Vault** 最新有效码 Hero 卡片、复制后自动归档、过期批量清理与状态栏快捷访问；**TempMail Hub 2.0** 新增最新验证码 Hero 横幅、生命周期筛选、生成即复制与过期清理。

### 本地 AI、阅读体验与安全防护
- **每日简报 2.0（晨间清零行动台）& 向收件箱提问 2.0（作用域本地 RAG）**：每日简报支持后端状态水合与旗标同步、晨间清零进度持久化、分栏批量处理（自动保护高紧急项）与含 `plume://` 深度链接的 Markdown 导出；**向收件箱提问 2.0** 支持 `1..=8760` 小时时间窗、VIP、附件与发件人联系人自动补全筛选、可交互作用域芯片一键重跑，零外部向量库。
- **流式 AI、自定义提示词库、一键预设与离线双语翻译**：兼容 OpenAI API 与本地 CLI AI 后端，**设置 → AI** 内置一键预设（**Ollama、LM Studio、DeepSeek、OpenAI、OpenRouter 等**）与**本地隐私端点徽章**，支持流式摘要、待办提取、回复起草与润色；内置**自定义 AI 提示词模板库**（6 套多语模板、安全变量替换、JSON 导入导出与阅读器胶囊快捷菜单）及 macOS 原生离线翻译（原文 / 译文 / 双语对照）。
- **长邮件智能大纲、阅读时长与原生朗读助手（TTS）**：零依赖中英混合阅读时长估算与交互式章节大纲浮层，支持保持 `allowsContentJavaScript=false` 的平滑锚点跳转与高亮；并内置纯 Apple `AVFoundation` **原生朗读播放器**，自动剔除引用块/签名并切换中英文语音。
- **HTML 深色阅读器 2.0**：深色模式下对深蓝/藏青商业字体做保色提亮、自动中和浅色渐变与柔色卡片，并对含背景图/白底卡片的商业 HTML 邮件自动切换暖白纸面（支持按发件人覆盖记忆）。
- **钓鱼安全盾、Touch ID 应用锁、凭据泄漏与追踪监控雷达**：原生 **Touch ID 生物识别应用锁（`⌃⌘L`）**（支持闲置/休眠锁定与失焦隐私遮罩）；SPF/DKIM/DMARC、显示名仿冒、`Reply-To` 与 Punycode 校验；**隐私脱敏导出（PII Redaction Studio）**；**外链安全审计抽屉**；**追踪像素网络归因雷达**（70+ 供应商后缀规则、A–F 评级、自动换行分类图例、域名/厂商双层卡片与精确/继承策略控制）；**明文凭据与敏感密钥泄漏巡检台**（零明文 6 类检测、SHA-256 指纹与轮换台账）；**设置 → 隐私** 批量**安全体检卡（A–F 评级）**、`ammonia` 清洗与 `WKContentRuleList` 双层拦截。

### 超轻量 Rust 引擎、多协议与国内外邮箱预设
- 全工作区 13 个 crate 严格 **`#![forbid(unsafe_code)]`**，纯 `rustls` TLS + 内嵌 SQLite WAL & FTS5（零 CGO、零 OpenSSL），凭据由 AES-256-GCM Vault（`0600`）加密隔离。
- **Actor-per-Account 多协议同步**：IMAP/SMTP（隐式 TLS / STARTTLS、`IMAP IDLE` 推送、RFC 6154 `SPECIAL-USE`、Modified UTF-7 中文文件夹）、OAuth2 PKCE (`XOAUTH2`)、Gmail REST API v1、Microsoft Graph API v1.0 与 JMAP (RFC 8620/8621)。
- **按账号独立代理 & 10+ 邮箱开箱预设**：内置 **Gmail / Google Workspace**、**Outlook / Microsoft 365**、**苹果邮箱 (iCloud)**、**Fastmail**、**QQ / Foxmail**、**腾讯企业邮箱**、**网易 163 / 126**、**阿里企业邮箱**、**LINUX DO 邮箱** 与自定义服务器预设，国内邮箱直连、海外邮箱单独挂代理互不干扰；内置 Cloudflare Email Worker 临时邮箱网关（`deploy/cloudflare-worker/worker.js`）。

---

## 常用快捷键

| 快捷键 | 功能 |
| --- | --- |
| `⌘K` | 打开实时命令面板（`>` 指令、`#` 标签/视图、`@` 邮件/发件人、MRU 及自然语言动作如 `稍后 明早9点`、`跟进 3d`、`标签`、`移动`、`写信`） |
| `g` 接 `i`/`r`/`f`/`z`/`o`/`s`/`c`/`d`/`t`/`a`/`u`/`m`/`,` | 双键极速跳转和弦与底部键帽 HUD（收件箱/待回复/跟进/稍后/验证码/星标/定时/草稿/已发/附件/订阅/临时邮箱/设置） |
| `?` / `⌘/` | 打开/关闭快捷键速查浮层（0ms 零延迟） |
| `⌃1` – `⌃6` | 切换统一收件箱六分栏（主要 / VIP / 通知 / 订阅 / 推广 / 全部） |
| `⌘1` – `⌘5` | 快速直达智能视图（统一收件箱 / 待回复 / 验证码 / 已星标 / 临时邮箱） |
| `j` / `k` | 按当前筛选、分组及置顶顺序，跳到列表中的下一封或上一封 |
| `⌘N` / `⌘R` / `⇧⌘R` / `⇧⌘F` | 写新邮件 / 回复 / 回复全部 / 转发 |
| `⌘↩` | 发送快速回复或当前撰写邮件（支持撤销发送） |
| `⌘E` / `⌘U` / `⇧⌘L` / `⇧⌘M` / `⌘⌫` | 归档 / 切换已读未读 / 切换星标 / 静音会话 / 删除 |
| `⌘Z` | 撤销最近一次整理操作（归档/删除/已读/星标/静音，最多 25 步） |
| `⌘=` / `⌘-` / `⌘0` / `⌘P` | 放大 / 缩小 / 重置阅读字号 / 打印邮件 |
| `⇧⌘C` | 复制邮件引用 / `plume://` 深度链接 |
| `t` / `s` / `h` | 切换翻译模式 / AI 总结 / 中英自然语言智能稍后提醒 |
| `⌃⌘L` | 立即锁定 Plume Mail（Touch ID 生物识别应用锁，可在设置 → 通用自定义） |
| `Y` / `F` / `N` *（筛选器内）* | 首次发件人筛选：放行到收件箱 / 归入订阅流 / 拦截 |
| `E` / `U` / `H` / `S` / `R` / `D`、`Space` / `Z` / `Esc` *（清零冲刺内）* | 归档 / 标为已读 / 稍后提醒 / 星标 / 回复 / 删除，以及跳过 / 撤销 / 退出冲刺 |
| `/` 或 `@group` *（写信窗内）* | 斜杠短语即时补全（展开 `{{变量}}` 填充器）或展开联系人分组（密送隐私路由） |
| `←`/`→`、`+`/`-`/`0`、`R`、`⌘C` *（灯箱内）* | 阅读器图片灯箱内翻页、缩放/重置、顺时针旋转 90° 或复制图片 |

> 全部 22 个主窗口动作与 23 项原生菜单栏命令均会随 **设置 → 通用 → 快捷键** 中的预设（**Plume 默认 / Gmail 经典 / Superhuman 流 / Vim 极简**）或自定义按键实时同步。

---

## AI Agent 优先设计（`plume mcp`、`plume --json` 与 Agent Skill）

上述核对窗口和筛选条件仅用于 Mac 客户端。CLI 和 MCP 请求使用各自指定的目标和筛选条件。

Plume 让 AI Agent（Claude Desktop、Cursor、Antigravity、Windsurf、Zed、Claude Code、Codex 等）安全检索、分拣、提码与代发邮件，同时**绝不接触邮箱密码或 OAuth 凭据**：

- **零凭据暴露**：密码与 Token 全部加密隔离在 `plume-daemon` Vault 中，Agent 仅通过本机 `Unix Domain Socket (0600)` 或 Bearer 鉴权 HTTP JSON-RPC 交互。
- **原生 MCP 服务 4.0（`plume mcp`）**：内置 JSON-RPC 2.0 stdio MCP 服务与严格三层权限分级——**默认只读 50 个工具**、**`--allow-triage` 92 个工具**、**完整模式（`--allow-triage --allow-send`）97 个工具**，并暴露 **30 个只读 `plume://` 资源**与 **8 个原生参数化 Prompts**（`morning_briefing`、`inbox_zero_triage`、`draft_reply`、`extract_action_items`、`receipts_expense_digest`、`security_privacy_review`、`sender_briefing`、`automation_maintenance_audit`）。除核心收件箱/RAG/简报/筛选/订阅/安全/附件/发件箱/规则/保留策略外，MCP 3.5–4.0 新增 6 大控制面：
  - **周期定时发信与假期自动回复**：`plume_list_recurring`、`plume_upsert_recurring`、`plume_run_recurring_now`、`plume_list_ooo`、`plume_set_ooo`、`plume_preview_ooo`、`plume_list_ooo_log`、`plume_clear_ooo_log`（资源 `plume://automation/recurring`、`plume://accounts/ooo`）
  - **存储卫生、重复清理与发件箱恢复**：`plume_storage_space_hogs`、`plume_evict_message_cache`、`plume_scan_duplicates`、`plume_cleanup_duplicates`、`plume_prune_cache`、`plume_vacuum_storage`、`plume_list_muted_threads`、`plume_get_outbox_request`、`plume_retry_outbox`（`Send` 级）、`plume_discard_outbox`（资源 `plume://storage/duplicates`、`plume://threads/muted`）
  - **规则审计日志、预演与模板**：`plume_list_rule_audit_log`、`plume_list_rule_hit_stats`、`plume_clear_rule_audit_log`、`plume_list_templates`、`plume_preview_rule`、`plume_set_message_category`（资源 `plume://rules/audit-log`、`plume://rules/hit-stats`、`plume://templates`）
  - **账号同步、规则 CRUD 与发件人治理**：`plume_sync_account`、`plume_upsert_rule`、`plume_delete_rule`、`plume_list_screener_decisions`、`plume_reset_screener`、`plume_reset_sender_prefs`、`plume_unsubscribe_sender`（`Send` 级；资源 `plume://screener/decisions`）
  - **FTS5 索引健康与可信发件人**：`plume_search_index_health`、`plume_maintain_search_index`、`plume_list_trusted_senders`、`plume_trust_sender`、`plume_untrust_sender`、`plume_list_sender_prefs`、`plume_get_sender_pref`、`plume_upsert_sender_pref`（资源 `plume://search/index-health`、`plume://privacy/trusted-senders`）
  - **同步活动日志与标签整理**：`plume_list_sync_activity`、`plume_clear_sync_activity`、`plume_upsert_label`、`plume_delete_label`、`plume_merge_labels`、`plume_reorder_labels`（资源 `plume://sync/activity`）
  可通过 `--print-config` 导出配置或在 **设置 → AI** 一键复制接入。
- **幂等发信、全栈诊断与安全批量分拣**：`plume send` 强制 `--idempotency-key` 并支持 `--undo-secs`；`plume doctor [--strict]` 执行 8 项环境/Vault/守护进程/同步与 SQLite 健康诊断；`plume audit [--fail-on-high]` 输出 A–F 安全报告；新增 `plume recurring`、`plume ooo`、`plume storage`、`plume outbox`、`plume muted` 及 `plume rules audit-log|stats|clear-log|preview`，均配备 `--json`、`--dry-run` 与 `--yes` 安全守卫。

```bash
# 启动原生 MCP 4.0 stdio 服务（默认只读 50 工具；--allow-triage 92；--allow-send 97）
plume mcp
plume mcp --allow-triage --print-config claude   # 同时支持 cursor、generic

# 全栈健康诊断、同步健康、本地安全审计与收件箱效能洞察
plume doctor --strict
plume --json health
plume --json insights --days 30
plume audit --format markdown --fail-on-high
plume security set newsletter.example.com --level trusted

# 基于作用域本地 FTS5 RAG 向收件箱提问
plume --json ask "汇总本周 Alice 发来的发票" --window-hours 168 --from alice --has-attachment

# 查看收件箱、会话脉络、执行搜索 2.0 结构化检索或提取/复制/等待验证码
plume --json list --smart unified_inbox --limit 20
plume --json thread <message_id>
plume --json search "is:vip has:attachment 发票"
plume otp --service github --raw --copy --wait --timeout 60

# 首次发件人筛选、订阅治理与联系人/VIP 档案查询
plume --json screener pending
plume --json screener decide news@example.com --decision feed
plume --json subscriptions list
plume --json contacts list --vip
plume --json contacts dossier alice@example.com

# 管理草稿、标签、规则、审计日志、自然语言稍后/跟进提醒与安全批量分拣
plume --json drafts save --account work --to bob@example.com --subject "进度同步" --body "草稿内容..."
plume --json labels list
plume --json rules list
plume --json rules audit-log --limit 50
plume --json rules stats
plume --json rules preview <rule_id> --limit 20
plume --json rules clear-log --older-than-days 30 --yes
plume --json snooze <message_id> --until "tomorrow 9am"
plume --json followup <message_id> --in 2d
plume --json batch archive --query "category:promotions is:read" --dry-run

# 周期定时发信、假期自动回复、存储卫生、发件箱恢复与静音会话
plume --json recurring list
plume --json recurring preview --file ./schedule.json --count 5
plume --json recurring pause <schedule_id>
plume --json ooo get work
plume --json ooo preview work --limit 20
plume --json ooo log work --limit 20
plume --json storage hogs --limit 20
plume --json storage duplicates scan
plume --json storage duplicates cleanup <msg_id> --dry-run
plume --json storage vacuum
plume --json outbox list
plume --json outbox inspect <outbox_id>
plume --json outbox retry <outbox_id>
plume --json muted

# 带幂等键与 5 秒撤销窗口的安全发信
plume --json send --account work --idempotency-key "req-2026-001" \
  --to bob@example.com --subject "Hello" --body "Hi!" --undo-secs 5
plume --json cancel-send <outbox_id>

# 监听实时邮件与验证码事件流（支持筛选、等待退出与本地命令钩子）
plume watch --event new_message,otp_detected --from github --once --timeout-secs 60
plume watch --event otp_detected --exec 'jq -r .code | pbcopy'

# 检索附件、批量安全下载与导出票据报销台账
plume --json attachments list --category pdf_invoice --from stripe --limit 20
plume attachments download <message_id> --all --out ./downloads
plume attachments receipts --days 30 --format csv --output ./expenses.csv

# 批量导出标准 MBOX、EML（含 manifest.json）或知识库沉淀 Markdown 笔记
plume --json export --format mbox --smart unified_inbox --output ./inbox.mbox
plume --json export --format eml --query "has:attachment 发票" --output-dir ./invoices
plume --json export --format markdown --smart unified_inbox --group-threads --strip-quotes --output-dir ./notes
plume --json archive inspect ./inbox.mbox

# 零凭据暴露的配置备份与 SHA-256 校验恢复
plume --json backup --output ./plume-config.json
plume --json restore --input ./plume-config.json --dry-run
```

一键安装内置 Agent Skill（[`skills/plume/SKILL.md`](skills/plume/SKILL.md)）：

```bash
ln -sfn "$PWD/skills/plume" ~/.gemini/config/skills/plume
```

---

## 快速开始

### 1. 下载预编译发布包（macOS Apple Silicon / Linux x86_64）

直接前往 [GitHub Releases](https://github.com/Jiabinone/plume-mail/releases/latest) 下载预编译安装包：

- **`Plume-Mail-macos-arm64.zip`** — macOS 15+ 原生 SwiftUI 客户端（内置 Rust 引擎）
- **`plume-cli-macos-arm64.tar.gz`** — macOS 独立 `plume` CLI 与 Daemon 二进制
- **`plume-linux-x86_64.tar.gz`** — Linux 独立 Daemon 与 CLI 二进制
- **`SHA256SUMS.txt`** — 全套发布包 SHA-256 校验文件

将解压后的 `Plume Mail.app` 移入 `/Applications` 后（GitHub Actions 预编译包为临时签名，首次启动可执行以下命令解除隔离属性）：

```bash
xattr -dr com.apple.quarantine "/Applications/Plume Mail.app"
open "/Applications/Plume Mail.app"
```

### 2. 从源码构建并运行 macOS 原生客户端（macOS 15+）

```bash
# 一键编译 Rust Release 引擎 + SwiftUI 客户端，打包 dist/Plume Mail.app 并自动安装到 /Applications/Plume Mail.app
bash scripts/build-macos-app.sh --install
# 常用参数：--no-install（仅打包到 dist/）、--install-dir <路径>、--open（安装后自动打开）

# 可选：首次创建 10 年期本地代码签名证书（固定 com.plume.mail 签名身份，重编不掉系统权限）
bash scripts/create-local-signing-cert.sh

# 使用独立数据目录和本地连接启动演示
env -u PLUME_SOCKET PLUME_HOME="$(mktemp -d)" "/Applications/Plume Mail.app/Contents/MacOS/PlumeApp" --demo --lang zh-Hans

# 方式 B：正式使用（在 设置 -> 账户 中添加真实邮箱）
open "/Applications/Plume Mail.app"
```

### 3. 独立运行 Daemon 与 CLI

```bash
cargo run --release --bin plume -- daemon --mode both --listen 127.0.0.1:7878 --demo
```

### 4. Docker 自托管（远程节点 + Mac 客户端远程直连）

```bash
cp .env.example .env
# 生成 32 字节主密钥：openssl rand -base64 32 -> 填入 .env 中的 PLUME_MASTER_KEY
docker compose up -d --build
```

随后在 `Plume Mail.app` 的 **设置 → 连接** 中切换为 **远程自托管节点**，填入节点地址与 Bearer Token 即可。

---

## 文档导航

- [架构设计](docs/architecture.md) — 引擎分层、安全不变量与双阶段 Outbox 状态机
- [邮箱服务商配置指南](docs/provider-setup.md) — 常见国内外邮箱的 IMAP/SMTP/JMAP/OAuth2 配置
- [功能规格书（SDD Specs）](docs/specs/) — Split Inbox 2.0、首次发件人筛选器、专注模式与免打扰、`plume://` 深度链接、自动过期清理、原生 MCP 服务（`plume mcp`）、自然语言智能稍后提醒、搜索 2.0、钓鱼安全盾、Markdown 富文本写信、离线变更队列、菜单栏分拣、结构化实体卡片、MBOX/EML 备份、附件中心与本地 FTS5 RAG 简报等完整设计文档
- [AI Agent Skill 文档](skills/plume/SKILL.md) — Agent 安全护栏、CLI 命令与 HTTP JSON-RPC 示例
- [安全策略](SECURITY.md) · [贡献指南](CONTRIBUTING.md)

---

## 开发与验证

```bash
cargo fmt --all -- --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace
swift test --package-path apple
```

## 开源协议

[MIT License](LICENSE)
