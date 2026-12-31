<div align="center">
  <img src="docs/assets/app-icon.png" width="96" height="96" alt="Plume App Icon" />
  <h1>Plume Mail</h1>
  <p>
    <strong>本地优先的超轻量原生 macOS 邮件客户端（SwiftUI + Rust 常驻引擎）· Split Inbox 2.0 · <code>G</code> 双键和弦 · Spotlight 索引 · 本地效能洞察 · 邮件待办 + Apple 提醒事项 · 原生朗读 TTS · MCP 2.0（<code>plume mcp</code>）与 AI Agent CLI</strong>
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
    <img src="docs/assets/screenshot-zh-dark.png" alt="Plume Mail — 原生 macOS SwiftUI 邮件客户端" width="100%" />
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

### 智能收件箱、分拣与效率工作流
- **Split Inbox 2.0 六分栏 & VIP 发件人**：统一收件箱内置自适应六分栏（**主要 / VIP / 通知 / 订阅 / 推广 / 全部**），支持 `⌃1`–`⌃6` 瞬切、零 Token 本地确定性分拣、按发件人记忆归类、按需 AI 深度分类以及按分栏一键批量操作（*归档全部推广*、*通知/订阅全部已读*）。
- **首次发件人筛选器（Sender Screener）**：HEY 风格陌生发件人准入守门员，统一收件箱顶部提供紧凑筛选横幅，弹窗内区分「待筛选 / 已审核」标签，支持一键重置及 `Y` / `F` / `N` 键盘快筛（*放行到收件箱 / 归入订阅流 / 拦截*）。
- **专注模式、免打扰时段与 VIP/OTP 紧急放行**：工具栏一键开启专注模式或配置定时免打扰时段，期间将常规桌面通知暂存至待查看队列，同时允许 VIP 发件人与验证码（OTP）紧急放行。
- **自动过期与收件箱保留策略（Auto-Sweep）**：在 **设置 → 规则** 中按分类/时效配置自动归档或清理策略（如过期验证码、旧推广/订阅/通知），支持只读预览命中清单以及星标/置顶/VIP 防误删护栏。
- **中英双语自然语言智能稍后提醒（`h`）**：按 `h` 呼出自然语言稍后提醒浮层，支持中英文口语表达（如 *「下周一上午9点」*、*「2小时后」*、*「tomorrow morning」*、*「next Monday 9am」*），实时预览精确唤醒时间并支持自定义预设时段。
- **`plume://` 深度链接、`mailto:` 协议处理与富文本引用复制（`⇧⌘C`）**：原生注册 `plume://`（邮件/搜索/视图/写信）与 RFC 6068 `mailto:` 协议，详情页顶栏一键复制深度链接、Markdown 链接或任务清单引用。
- **邮件置顶与可展开会话时间线**：重要邮件一键置顶至「今天」上方独立分组；详情页支持展开/折叠纵向会话时间轴与上下步进切换，跨列表查看同会话不丢上下文。
- **发件人速览卡片（Sender Dossier）**：点击详情页发件人头像或姓名即可弹出速览卡片，查看往来总数/未读/附件统计与最近 5 封往来，并一站完成 VIP 切换、信任远程图片、筛选全部往来与创建自动规则。
- **搜索 2.0、搜索历史与已保存智能视图**：基于 SQLite FTS5 `trigram` 毫秒级中英文及全 Unicode 大小写折叠检索，支持 `from:`、`to:`、`label:`、`has:attachment`、`is:unread`、`is:starred`、`is:vip`、`is:pinned`、`is:muted`、`category:`、`after:`、`before:`、`account:` 等可编辑胶囊、最近搜索历史浮层与 7 枚快捷操作符胶囊、AI 自然语言转结构化筛选，以及可随时编辑的侧边栏「已保存视图」。
- **macOS 原生 Spotlight（`⌘Space`）集成**：内置 CoreSpotlight 索引与 **设置 → 通用** 隐私开关，可直接在系统聚焦搜索（`⌘Space`）中定位并跳转打开邮件。
- **自定义彩色标签与 IMAP/Gmail 双向同步**：支持 10 色 Atelier 标签体系、侧边栏标签计数、批量打标与 `label:` 筛选，并通过 RFC 3501 IMAP 关键字（`$plume_*`）与 Gmail 自定义标签实现跨设备双向同步。
- **日程 `.ics` 邀请卡片与 RSVP 回复**：纯本地 Rust RFC 5545 解析器在详情页渲染日程卡片，支持时区换算、防钓鱼会议链接校验、一键**添加到日历** / **导出 `.ics`**，以及附带标准 `METHOD:REPLY` `.ics` 附件的接受/暂定/谢绝回复。
- **内联快速回复条、智能短回复胶囊与 Markdown 富文本写信**：详情页底部内嵌快速回复条，新增 0ms 中英双语意图感知**智能短回复胶囊**（一键展开并填入，自动过滤验证码/通知/推广邮件）、回复/回复全部切换、`/shortcut` 模板变量展开（`{{sender_name}}`、`{{subject}}`、`{{date}}`、`{{my_name}}`）与 `⌘↩` 撤销发送队列；独立写信窗提供 **Markdown 富文本模式**（格式化工具栏与沙盒实时 HTML 预览）、键盘优先**常用联系人自动补全**、**防崩溃离线草稿恢复**（含远端冲突检测）、附件上传、密送、按账号签名与定时发送。
- **邮件待办清单与原生 Apple 提醒事项桥接**：详情页 0ms 确定性提取中英文待办与截止日期提示，支持导出含 `plume://` 深度链接的 Markdown 任务清单，并通过 EventKit 一键同步至 **Apple 提醒事项**。
- **`G` 双键极速跳转、`⌘K` 实时命令面板与自定义滑动分拣**：Gmail/Superhuman 风格 `G` + 按键双键和弦（覆盖 13 个视图与设置）并配底部浮动键帽 HUD；`⌘K` 命令面板支持 `>` / `#` / `@` 前缀作用域筛选、即时 FTS5 邮件直达、标签/视图跳转与 MRU 最近命令；内置 25 步整理撤销栈（`⌘Z`）；在 **设置 → 通用** 中可自定义触控板左右滑动主/次动作与全滑防误触开关。
- **本地收件箱效能洞察面板**：单次 SQLite 聚合统计（7 天 / 30 天 / 90 天），呈现 4 项核心 KPI、每日收发趋势图、分类占比条、24 小时本地到达热力条，以及可点击下钻（`from:<sender>`）的高频发件人排行。
- **联系人与 VIP 通讯录中心（vCard / CSV 导入导出）**：在 **设置 → 账户** 中内置通讯录管理弹窗，支持行内新增/编辑/VIP/置顶、一键写信与筛选往来，以及 RFC 6350 `.vcf` / RFC 4180 `.csv` 导入导出。
- **菜单栏快捷分拣与交互式系统通知**：状态栏弹窗支持 *未读 / VIP / 待回复* 分栏筛选、行内悬停快捷操作（已读/归档/星标）与全部已读；macOS 通知中心支持交互式动作，后台直接完成分拣不抢占前台焦点。
- **本地结构化实体卡片**：零 Token 本地确定性提取器，在详情页自动呈现**账单/发票、快递物流、航班与高铁行程**摘要卡片，支持一键复制与折叠隐藏。
- **离线变更队列、本地存储管理与同步健康诊断**：网络异常时的远端变更（已读/星标/移动/删除/标签）自动进入 SQLite 离线队列并按指数退避重放，侧边栏实时展示待同步状态；**设置 → 连接** 集成单账号同步健康诊断、队列重试/丢弃、保留元数据的附件与 AI 缓存清理以及 SQLite `VACUUM`。
- **会话静音（`⇧⌘M`）**：静音冗长群发讨论串后自动清除待回复状态，后续新回复自动标为已读并抑制桌面通知，随时可通过 `is:muted` 检索恢复。
- **原生打印（`⌘P`）、多格式导出与阅读偏好**：支持原生打印及导出浅色纸面 PDF（全程阻断未授权远程追踪）、带 YAML 元数据的 Markdown 与标准 RFC 5322 `.eml`；设置页支持阅读字号缩放（`85%`–`140%`）、标准/宽幅列宽与自动标为已读延迟。
- **智能邮件规则引擎、精选模板库与 JSON 导入/导出**：支持多条件/多动作自动化规则、执行前预览命中列表、命中统计、自然语言 AI 生成规则、6 套开箱即用的非破坏性精选模板，以及带去重与预览的版本化 JSON 导入/导出。
- **订阅管理中心与批量清理工作台**：聚合订阅与推广发件人，支持搜索、噪音频次排序、阅读健康度微条、多选批量归档 / 静默批量 RFC 8058 退订、一键创建自动归档规则与 AI 订阅速览。
- **跨账号附件与票据中心 + 附件安全防护**：自动索引全部账号附件并按 *PDF 票据*、*图片*、*文档*、*压缩包* 分类，内置原生 `QLPreviewView` QuickLook 预览弹窗；并集成离线附件安全风险体检、警示/高危徽章与高危打开二次确认防护。
- **验证码助手、稍后提醒与跟进提醒**：高精度中英文 OTP 提取（列表/详情/状态栏一键复制或自动复制）、到期唤醒 Snooze 与待回复 Follow-up 追踪。

### 本地 AI、阅读体验与安全防护
- **本地 FTS5 RAG 每日简报 & 向收件箱提问**：零外部向量库，直接基于本地 FTS5 召回生成每日收件箱摘要与带可点击引用的自然语言问答，点击引用直达原邮件。
- **流式 AI 与离线双语对照翻译**：兼容 OpenAI API 与本地 CLI AI 后端，支持流式摘要、待办提取、回复起草与写信润色；原生接入 macOS 离线翻译框架，支持原文 / 译文 / 双语对照及按发件人自动翻译记忆。
- **长邮件智能大纲、阅读时长与原生朗读助手（TTS）**：零依赖中英混合阅读时长估算与交互式章节大纲浮层，支持保持 `allowsContentJavaScript=false` 的平滑锚点跳转与高亮；并内置纯 Apple `AVFoundation` **原生朗读播放器**，自动剔除引用块/签名并切换中英文语音。
- **HTML 深色阅读器 2.0**：深色模式下对深蓝/藏青商业字体做保色提亮、自动中和浅色渐变与柔色卡片，并对含背景图/白底卡片的商业 HTML 邮件自动切换暖白纸面（支持按发件人覆盖记忆）。
- **钓鱼安全盾、域名信任策略与隐私控制中心**：解析 SPF/DKIM/DMARC 认证结果、识别显示名仿冒、`Reply-To` 跨域名异常、Punycode 国际化域名仿冒与显示网址不一致链接（点击前二次确认拦截）；支持在安全盾浮层一键设置域名策略（*信任 / 可疑 / 拦截*），在 **设置 → 隐私** 查看追踪器拦截统计并统一管理策略，配合 `ammonia` HTML 清洗与 `WKContentRuleList` 双层屏蔽远程追踪像素。

### 超轻量 Rust 引擎、多协议与国内外邮箱预设
- 全工作区 13 个 crate 严格 **`#![forbid(unsafe_code)]`**，纯 `rustls` TLS + 内嵌 SQLite WAL & FTS5（零 CGO、零 OpenSSL），凭据由 AES-256-GCM Vault（`0600`）加密隔离。
- **Actor-per-Account 多协议同步**：IMAP/SMTP（隐式 TLS / STARTTLS、`IMAP IDLE` 推送、RFC 6154 `SPECIAL-USE`、Modified UTF-7 中文文件夹）、OAuth2 PKCE (`XOAUTH2`)、Gmail REST API v1、Microsoft Graph API v1.0 与 JMAP (RFC 8620/8621)。
- **按账号独立代理 & 10+ 邮箱开箱预设**：内置 **Gmail / Google Workspace**、**Outlook / Microsoft 365**、**苹果邮箱 (iCloud)**、**Fastmail**、**QQ / Foxmail**、**腾讯企业邮箱**、**网易 163 / 126**、**阿里企业邮箱**、**LINUX DO 邮箱** 与自定义服务器预设，国内邮箱直连、海外邮箱单独挂代理互不干扰；内置 Cloudflare Email Worker 临时邮箱网关（`deploy/cloudflare-worker/worker.js`）。

---

## 常用快捷键

| 快捷键 | 功能 |
| --- | --- |
| `⌘K` | 打开实时命令面板（`>` 指令、`#` 标签/视图、`@` 邮件/发件人、MRU 最近命令） |
| `g` 接 `i`/`r`/`f`/`z`/`o`/`s`/`c`/`d`/`t`/`a`/`u`/`m`/`,` | 双键极速跳转和弦与底部键帽 HUD（收件箱/待回复/跟进/稍后/验证码/星标/定时/草稿/已发/附件/订阅/临时邮箱/设置） |
| `?` / `⌘/` | 打开/关闭快捷键速查浮层（0ms 零延迟） |
| `⌃1` – `⌃6` | 切换统一收件箱六分栏（主要 / VIP / 通知 / 订阅 / 推广 / 全部） |
| `⌘1` – `⌘5` | 快速直达智能视图（统一收件箱 / 待回复 / 验证码 / 已星标 / 临时邮箱） |
| `j` / `k` | 下一封 / 上一封邮件 |
| `⌘N` / `⌘R` / `⇧⌘R` / `⇧⌘F` | 写新邮件 / 回复 / 回复全部 / 转发 |
| `⌘↩` | 发送快速回复或当前撰写邮件（支持撤销发送） |
| `⌘E` / `⌘U` / `⇧⌘L` / `⇧⌘M` / `⌘⌫` | 归档 / 切换已读未读 / 切换星标 / 静音会话 / 删除 |
| `⌘Z` | 撤销最近一次整理操作（归档/删除/已读/星标/静音，最多 25 步） |
| `⌘=` / `⌘-` / `⌘0` / `⌘P` | 放大 / 缩小 / 重置阅读字号 / 打印邮件 |
| `⇧⌘C` | 复制邮件引用 / `plume://` 深度链接 |
| `t` / `s` / `h` | 切换翻译模式 / AI 总结 / 中英自然语言智能稍后提醒 |
| `Y` / `F` / `N` *（筛选器内）* | 首次发件人筛选：放行到收件箱 / 归入订阅流 / 拦截 |

---

## AI Agent 优先设计（`plume mcp`、`plume --json` 与 Agent Skill）

Plume 让 AI Agent（Claude Desktop、Cursor、Antigravity、Windsurf、Zed、Claude Code、Codex 等）安全检索、分拣、提码与代发邮件，同时**绝不接触邮箱密码或 OAuth 凭据**：

- **零凭据暴露**：密码与 Token 全部加密隔离在 `plume-daemon` Vault 中，Agent 仅通过本机 `Unix Domain Socket (0600)` 或 Bearer 鉴权 HTTP JSON-RPC 交互。
- **原生 MCP 服务 2.0（`plume mcp`）**：内置 JSON-RPC 2.0 stdio MCP 服务与分级安全权限——**默认只读**（提供 `plume_read_thread`、`plume_list_labels`、`plume_list_attachments`、`plume_daily_briefing` 等工具；`plume://status`、`plume://inbox/recent`、`plume://otps/recent`、`plume://labels`、`plume://briefing/daily` 资源；以及 4 个原生参数化 Prompts：`morning_briefing`、`inbox_zero_triage`、`draft_reply`、`extract_action_items`），按需开启 `--allow-triage`（新增 `plume_apply_label`、只存不发的 `plume_save_draft` 与标星/移动/稍后提醒）与 `--allow-send`（强制 `idempotency_key` 与 `undo_secs >= 5`）。可通过 `--print-config` 导出配置或在 **设置 → AI** 一键复制接入。
- **幂等发信、全栈诊断与安全批量分拣**：`plume send` 强制 `--idempotency-key` 并支持 `--undo-secs`；`plume doctor [--strict]` 执行 8 项环境/Vault 权限/守护进程/同步与 SQLite 健康诊断；`plume batch` 支持 `--dry-run` 预览与删除 `--yes` 防护。

```bash
# 启动原生 MCP 2.0 stdio 服务（默认只读；按需开启 --allow-triage / --allow-send）
plume mcp
plume mcp --allow-triage --print-config claude   # 同时支持 cursor、generic

# 全栈健康诊断、引擎状态与本地收件箱效能洞察
plume doctor --strict
plume --json status
plume --json insights --days 30

# 查看收件箱、会话脉络、执行搜索 2.0 结构化检索或提取验证码
plume --json list --smart unified_inbox --limit 20
plume --json thread <message_id>
plume --json search "is:vip has:attachment 发票"
plume --json otp

# 管理草稿、标签、规则、自然语言稍后/跟进提醒与安全批量分拣
plume --json drafts save --account work --to bob@example.com --subject "进度同步" --body "草稿内容..."
plume --json labels list
plume --json rules list
plume --json snooze <message_id> --until "tomorrow 9am"
plume --json followup <message_id> --in 2d
plume --json batch archive --query "category:promotions is:read" --dry-run

# 带幂等键与 5 秒撤销窗口的安全发信
plume --json send --account work --idempotency-key "req-2026-001" \
  --to bob@example.com --subject "Hello" --body "Hi!" --undo-secs 5
plume --json cancel-send <outbox_id>

# 监听实时邮件与验证码事件流（支持筛选、等待退出与本地命令钩子）
plume watch --event new_message,otp_detected --from github --once --timeout-secs 60
plume watch --event otp_detected --exec 'jq -r .code | pbcopy'

# 批量导出标准 MBOX 或 EML（含 manifest.json）并离线校验归档
plume --json export --format mbox --smart unified_inbox --output ./inbox.mbox
plume --json export --format eml --query "has:attachment 发票" --output-dir ./invoices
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

# 方式 A：内置 Demo 数据立即体验全部新功能（无需配置真实邮箱）
PLUME_DEMO=1 open "/Applications/Plume Mail.app"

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
