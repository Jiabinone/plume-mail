# Plume Mail 自动进化账本 (Evolution Ledger)

## 持续进化与清零成果总览

- **进化分支**：`auto-evolve/20261231`
- **停止原因**：收到人工优雅停机信号
- **进化规模**：共完成 2 个开放探索功能进化波，累计交付 **6 项端到端功能**（`main..HEAD` 共 16 个提交），已剥离单票 **0** 项
- **最终 Release 门禁**：`test-all.sh`（文件行数红线 + 全量 Rust/Swift 单测）+ `clippy` + `build-macos-app.sh --install`（Release 构建并安装）**全部通过**

### 1. 已交付且清零的功能与 Commit 列表

#### 核心功能交付（6 项）

| Wave | Ticket ID | 功能标题 | Commit | 核心交付摘要 |
| --- | --- | --- | --- | --- |
| Wave 1 | `sender-screener-01` | First-Time Sender Screener (HEY-style Consent Gatekeeper) | `7b4a0f4` | 全栈实现 Rust Core、SQLite Schema v11、JSON-RPC、Demo 夹具与 macOS 筛选横幅 / `ScreenerSheetView`（Pending/Reviewed、`Y/F/N` 快捷键、Reset、EN/ZH 双语）。 |
| Wave 1 | `focus-mode-and-quiet-hours-01` | Focus Mode, Quiet Hours & VIP/OTP Break-Through | `3c5aac1` | 纯 Swift 专注/免打扰规则模型、50 条 FIFO 队列与 `--demo` 隔离、通知拦截与 VIP/OTP 放行、工具栏入口/角标、`FocusModePopoverView`、通用设置卡片及 7 项单测。 |
| Wave 1 | `deep-link-and-reference-copy-01` | `plume://` Deep Links, `mailto:` Handler & Rich Reference Copy | `c83991f` | 零依赖 `plume://` 与 RFC 6068 `mailto:` 解析/构建、Markdown/任务清单引用复制（`⇧⌘C`）、顶栏按钮与 `ViewThatFits` 窄窗（960px）防裁切、App Bundle URL Scheme 注册。 |
| Wave 2 | `inbox-retention-and-auto-sweep-01` | Auto-Expiry & Inbox Retention Policies (Inbox Hygiene & Auto-Sweep) | `2f0657c` | Rust Core 领域模型与安全预设、SQLite Schema v12（只读预览/事务清理/防误删护栏）、5 个 RPC 方法与 30min/6h 后台调度器、规则设置卡片与策略编辑器/预览弹窗。 |
| Wave 2 | `plume-mcp-server-01` | Native MCP Server (`plume mcp`) & One-Click Agent Setup in AI Settings | `fc43c82` | 原生 JSON-RPC 2.0 stdio MCP 服务、分级安全权限（默认只读、`--allow-triage`、`--allow-send` 幂等与 `undo_secs >= 5`）、UTF-8 安全截断、MCP Resources、`--print-config` 导出及 Settings → AI 一键配置卡片。 |
| Wave 2 | `smart-snooze-natural-language-01` | Bilingual Natural-Language Smart Snooze Palette (`H`) & Custom Snooze Presets | `a5abe76` | 中英双语自然语言智能稍后提醒浮层（`H`）与可自定义预设时段，含 7 项 `SmartSnoozeTests` 回归单测。 |

#### 完整分支提交历史（`main..HEAD`）

| Commit | 类型 / 说明 |
| --- | --- |
| `ccf916e` | `style: 统一全仓 Rust 代码格式` |
| `e84fb36` | `docs(readme): 同步更新中英文 README 新特性、快捷键、MCP CLI 说明并刷新深浅色主图` |
| `6973858` | `fix: 修复收官终审第 2 轮 5 项交互、MCP 截断与专注/保留策略缺陷并补齐回归测试` |
| `fb3d73d` | `fix: 收官终审 8 项问题清零并补齐回归测试与视觉验收` |
| `20971e4` | `docs(ledger): 更新 Wave 2 进化账本` |
| `d25c98a` | `fix(ui): 优化 AI 设置页 MCP 配置卡片排版与 JSON 预览防裁切` |
| `a5abe76` | `feat(apple): 实现中英双语自然语言智能稍后提醒浮层 (H) 与可自定义预设时段` |
| `fc43c82` | `feat(mcp): 新增原生 MCP stdio 服务与 AI 设置一键接入卡片` |
| `2f0657c` | `feat(retention): 实现收件箱自动过期与清理策略全栈功能` |
| `f8b0800` | `docs(sdd): Wave 2 规划规格与任务拆分` |
| `0e11091` | `docs(ledger): 更新 Wave 1 进化账本` |
| `c83991f` | `feat(apple): 支持 plume:// 深度链接、mailto: 协议处理与富文本引用复制` |
| `3c5aac1` | `feat(focus): 实现专注模式、免打扰时段与 VIP/OTP 紧急放行` |
| `7b4a0f4` | `feat(screener): 实现首次发件人筛选器全栈功能（Core/Store/RPC/Demo/macOS UI）` |
| `afa6f83` | `docs(sdd): Wave 1 规划规格与任务拆分` |
| `3f245a3` | `docs(ledger): 归档 20261230 进化账本并初始化 auto-evolve/20261231 无限进化账本` |

### 2. 收官集中清零与全量 Release 门禁 / 视觉 QA 实测结果

- **Wave 1 门禁与视觉 QA（高速交付通过）**：
  - 工程门禁：`test-all.sh`（文件行数红线 + Rust/Swift 单测）+ `clippy` 全部通过。
  - Zero-Hijack 视觉抽检（R1，3/3 PASS，零崩溃/零重叠）：
    - `01_unified_inbox_zh_light.png`：PASS（`visual_craft=3.25`，覆盖筛选器横幅、专注模式工具栏按钮、深度链接复制按钮）
    - `02_unified_inbox_en_dark.png`：PASS（`visual_craft=3.30`，英文暗色一致）
    - `03_settings_general_zh_dark.png`：PASS（`visual_craft=3.29`，通用设置中文暗色）
- **Wave 2 门禁与视觉 QA（高速交付通过，非阻断细节转入收官精修）**：
  - 工程门禁：`test-all.sh`（文件行数红线 + Rust/Swift 单测）+ `clippy` 全部通过。
  - Zero-Hijack 视觉抽检（R2，3/4 PASS，1/4 UNCERTAIN，0 REJECT，零严重缺陷）：
    - `01_rules_retention_light_zh.png`：PASS（`visual_craft=3.3327`）
    - `02_ai_mcp_dark_en.png`：PASS（`visual_craft=3.3605`）
    - `03_main_inbox_light_en.png`：UNCERTAIN（`visual_craft=2.9104`，`fail_reasons=[]`）
    - `04_snoozed_dark_zh.png`：PASS（`visual_craft=3.2378`）
- **收官集中清零**：
  - 完成 AI 设置页 MCP 卡片排版与 JSON 预览防裁切优化（`d25c98a`）。
  - 完成收官终审第 1 轮 8 项问题清零并补齐回归测试与视觉验收（`fb3d73d`）。
  - 完成收官终审第 2 轮 5 项交互、MCP 截断及专注/保留策略缺陷修复并补齐回归测试（`6973858`）。
  - 同步更新中英文 README、快捷键与 MCP CLI 文档并刷新深浅色主图（`e84fb36`），统一全仓 Rust 代码格式（`ccf916e`）。
  - 全仓清零状态：连续 3 轮未根治后触发收尾校验，精准剥离列表为空（`[]`），未剥离任何功能单票并顺利通过最终门禁。
- **最终 Release 门禁**：
  - `test-all.sh` + `clippy` + `build-macos-app.sh --install`（Release）**全部通过**。

### 3. 因熔断已剥离未合入的单票记录

无。

<!-- LEDGER_STATE_START
{
  "branch": "auto-evolve/20261231",
  "started_at": "2026-12-31T12:52:37+08:00",
  "last_completed_wave": 2,
  "delivered": [
    {
      "wave": 1,
      "id": "sender-screener-01",
      "title": "First-Time Sender Screener (HEY-style Consent Gatekeeper)",
      "commit_sha": "7b4a0f461a5da150bbbe3b859cede056781dfe4d",
      "summary": "Implemented First-Time Sender Screener (sender-screener-01) full-stack across Rust Core, SQLite schema v11 & ops, JSON-RPC protocol & daemon handlers, --demo fixtures, and macOS SwiftUI client (compact Screener Banner Pill in Unified Inbox + ScreenerSheetView with Pending/Reviewed tabs, Y/F/N shortcuts, Reset, and EN/ZH localization). All clippy, Rust unit tests, Swift tests, and file-line redline checks pass."
    },
    {
      "wave": 1,
      "id": "focus-mode-and-quiet-hours-01",
      "title": "Focus Mode, Quiet Hours & VIP/OTP Break-Through",
      "commit_sha": "3c5aac17f4f672ee08754cdac3e6a10e3f5d8e38",
      "summary": "已完成 Wave 1 Ticket focus-mode-and-quiet-hours-01（专注模式、免打扰时段与 VIP/OTP 紧急放行）：新增纯 Swift 领域模型与规则评估器（FocusModeModels.swift）、EN/ZH-Hans 完整双语字典（FocusModeL10n.swift）、支持 UserDefaults 持久化与 --demo 内存隔离及 50 条 FIFO 队列上限的 FocusModeController.swift、NotificationService 通知拦截与 VIP/OTP 放行接入（含 AppStore+Events.swift 最小接线传递 isVip 与 messageId）、Plume Atelier 风格的 FocusModePopoverView 弹窗、MainSplitView 工具栏入口与角标、SettingsView+General 专注与免打扰设置卡片，以及 7 项 TDD 单元测试（FocusModeTests.swift）。全部 236 项 Swift 测试、文件行数红线检查及 Zero-Hijack 后台双语/深浅色 UI 截图验收均已执行通过，并已在隔离分支提交 commit 8d49a15 且生成非空 git bundle。"
    },
    {
      "wave": 1,
      "id": "deep-link-and-reference-copy-01",
      "title": "plume:// Deep Links, mailto: Handler & Rich Reference Copy",
      "commit_sha": "c83991f9bc6dd508aabae2e551f3cebfa4b65da8",
      "summary": "已完成 deep-link-and-reference-copy-01：实现零三方依赖的 plume://（message/search/view/compose）与 RFC 6068 mailto: 解析器/构建器及 Markdown/任务清单引用格式化器（含 CRLF/控制字符拦截与长度上限保护）；补齐 EN/ZH-Hans 全量双语词条；接入 DeepLinkRouter、.onOpenURL 与邮件菜单快捷键（⇧⌘C）；在邮件详情顶栏新增 DeepLinkCopyMenuButton 并顺手以 ViewThatFits 修复窄窗（960px）操作栏左右裁切问题；在 build-macos-app.sh 注册 plume 与 mailto URL Schemes；所有 Swift 单测、行数红线检查及 4 组 Zero-Hijack UI QA 全部通过。"
    },
    {
      "wave": 2,
      "id": "inbox-retention-and-auto-sweep-01",
      "title": "Auto-Expiry & Inbox Retention Policies (Inbox Hygiene & Auto-Sweep)",
      "commit_sha": "2f0657c4458b903452e632e4cc05d795e37bf0fb",
      "summary": "完成 Wave 2 Ticket inbox-retention-and-auto-sweep-01 全栈实现：Rust Core 领域模型与安全默认预设（plume-core）、SQLite Schema v12 与只读预览/事务清理/防误删护栏（plume-store）、JSON-RPC 协议与 5 个 RPC 方法 + 30min/6h 后台调度器（demo 模式跳过自动变更）+ 3 条演示策略与历史老化邮件夹具（plume-protocol / plume-daemon），以及 macOS SwiftUI Plume Atelier 设置卡片、快捷预设、策略编辑器、只读预览弹窗与 EN/ZH 100% 双语对齐。全部 Rust/Swift 编译、clippy、单元测试及文件行数红线检查均通过，已提交并打包 bundle。"
    },
    {
      "wave": 2,
      "id": "plume-mcp-server-01",
      "title": "Native MCP Server (plume mcp) & One-Click Agent Setup in AI Settings",
      "commit_sha": "fc43c822ca4f92ab15ccbb0dd060faaea8966867",
      "summary": "Implemented native JSON-RPC 2.0 stdio MCP server (`plume mcp`) in `plume-cli` with tiered safety permissions (read-only default, `--allow-triage`, `--allow-send` with mandatory `idempotency_key` and `undo_secs >= 5`), UTF-8 safe body truncation, MCP resources (`plume://status`, `plume://inbox/recent`, `plume://otps/recent`), `--print-config <claude|cursor|generic>` JSON export, `skills/plume/SKILL.md` documentation, and the macOS SwiftUI `McpAgentSetupCardView` in Settings → AI with full EN/ZH-Hans L10n parity and unit tests."
    },
    {
      "wave": 2,
      "id": "smart-snooze-natural-language-01",
      "title": "Bilingual Natural-Language Smart Snooze Palette (H) & Custom Snooze Presets",
      "commit_sha": "a5abe76e22d7b614703b53c9447d7804f363a644",
      "summary": "Completed ticket smart-snooze-natural-language-01 across all 8 owned_paths, verified 236 Swift tests (including 7 SmartSnoozeTests), file-size redlines (368 files OK), and Zero-Hijack UI QA (EN/Light & ZH/Dark PASS via decision-gate ui-qa), committed on isolated branch and exported verified git bundle."
    }
  ],
  "blacklist": [],
  "ui_qa_deferred": [],
  "closing_cleanup_queue": [],
  "waves": [
    {
      "wave": 1,
      "kind": "开放探索功能进化波",
      "screen_locked": false,
      "delivered_count": 3,
      "gate": "test-all.sh (红线+Rust/Swift单测) + clippy 全部通过",
      "visual_qa": "PASS (R1): Wave 1 Round 1/2 visual spot-check PASSED (3/3 screenshots PASS, exit_code=0, zero crashes/overlaps). Scores (decision-gate ui-qa): 01_unified_inbox_zh_light.png PASS (visual_craft=3.25, exit=0; covers Screener banner '17 位新发件人待筛选 [去筛选]', Focus Mode toolbar button, Deep Link copy button), 02_unified_inbox_en_dark.png PASS (visual_craft=3.30, exit=0; EN Dark parity), 03_settings_general_zh_dark.png PASS (visual_craft=3.29, exit=0; General Settings ZH Dark). Isolated PLUME_HOME temp dirs and daemons verified cleaned.",
      "note": "高速交付通过"
    },
    {
      "wave": 2,
      "kind": "开放探索功能进化波",
      "screen_locked": false,
      "delivered_count": 3,
      "gate": "test-all.sh (红线+Rust/Swift单测) + clippy 全部通过",
      "visual_qa": "非阻断细节已挂账待收官精修: Wave 2 Spot QA (Round 2/2) captured 4 isolated Zero-Hijack screenshots in /Users/jiabinfeng/.gemini/antigravity/brain/e545d16c-4b13-4be5-be30-f219197aa02d/scratch/qa_shots/wave2_spot_r2: 3/4 PASS, 1/4 UNCERTAIN, 0 REJECT, 0 catastrophic defects. Scores: 01_rules_retention_light_zh.png PASS (exit_code=0, visual_craft=3.3327), 02_ai_mcp_dark_en.png PASS (exit_code=0, visual_craft=3.3605), 03_main_inbox_light_en.png UNCERTAIN (exit_code=2, visual_craft=2.9104, fail_reasons=[]), 04_snoozed_dark_zh.png PASS (exit_code=0, visual_craft=3.2378). All isolated PlumeApp/daemon processes and temp PLUME_HOME directories were cleaned up.",
      "note": "高速交付通过"
    }
  ]
}
LEDGER_STATE_END -->

## 当前状态
- **演化分支**：`auto-evolve/20261231`
- **启动时间**：`2026-12-31T12:52:37+08:00`
- **最近完成 Wave**：`2`
- **已交付项数**：`6`
- **已剥离黑名单项数**：`0`
- **延迟视觉验收队列数**：`0`
- **待收官清零挂账数**：`0`

## 已交付的功能
| Wave | ID | 标题 | Commit | 说明 |
| --- | --- | --- | --- | --- |
| 1 | `sender-screener-01` | First-Time Sender Screener (HEY-style Consent Gatekeeper) | `7b4a0f46` | Implemented First-Time Sender Screener (sender-screener-01) full-stack across Rust Core, SQLite schema v11 & ops, JSON-RPC protocol & daemon handlers, --demo fixtures, and macOS SwiftUI client (compact Screener Banner Pill in Unified Inbox + ScreenerSheetView with Pending/Reviewed tabs, Y/F/N shortcuts, Reset, and EN/ZH localization). All clippy, Rust unit tests, Swift tests, and file-line redline checks pass. |
| 1 | `focus-mode-and-quiet-hours-01` | Focus Mode, Quiet Hours & VIP/OTP Break-Through | `3c5aac17` | 已完成 Wave 1 Ticket focus-mode-and-quiet-hours-01（专注模式、免打扰时段与 VIP/OTP 紧急放行）：新增纯 Swift 领域模型与规则评估器（FocusModeModels.swift）、EN/ZH-Hans 完整双语字典（FocusModeL10n.swift）、支持 UserDefaults 持久化与 --demo 内存隔离及 50 条 FIFO 队列上限的 FocusModeController.swift、NotificationService 通知拦截与 VIP/OTP 放行接入（含 AppStore+Events.swift 最小接线传递 isVip 与 messageId）、Plume Atelier 风格的 FocusModePopoverView 弹窗、MainSplitView 工具栏入口与角标、SettingsView+General 专注与免打扰设置卡片，以及 7 项 TDD 单元测试（FocusModeTests.swift）。全部 236 项 Swift 测试、文件行数红线检查及 Zero-Hijack 后台双语/深浅色 UI 截图验收均已执行通过，并已在隔离分支提交 commit 8d49a15 且生成非空 git bundle。 |
| 1 | `deep-link-and-reference-copy-01` | plume:// Deep Links, mailto: Handler & Rich Reference Copy | `c83991f9` | 已完成 deep-link-and-reference-copy-01：实现零三方依赖的 plume://（message/search/view/compose）与 RFC 6068 mailto: 解析器/构建器及 Markdown/任务清单引用格式化器（含 CRLF/控制字符拦截与长度上限保护）；补齐 EN/ZH-Hans 全量双语词条；接入 DeepLinkRouter、.onOpenURL 与邮件菜单快捷键（⇧⌘C）；在邮件详情顶栏新增 DeepLinkCopyMenuButton 并顺手以 ViewThatFits 修复窄窗（960px）操作栏左右裁切问题；在 build-macos-app.sh 注册 plume 与 mailto URL Schemes；所有 Swift 单测、行数红线检查及 4 组 Zero-Hijack UI QA 全部通过。 |
| 2 | `inbox-retention-and-auto-sweep-01` | Auto-Expiry & Inbox Retention Policies (Inbox Hygiene & Auto-Sweep) | `2f0657c4` | 完成 Wave 2 Ticket inbox-retention-and-auto-sweep-01 全栈实现：Rust Core 领域模型与安全默认预设（plume-core）、SQLite Schema v12 与只读预览/事务清理/防误删护栏（plume-store）、JSON-RPC 协议与 5 个 RPC 方法 + 30min/6h 后台调度器（demo 模式跳过自动变更）+ 3 条演示策略与历史老化邮件夹具（plume-protocol / plume-daemon），以及 macOS SwiftUI Plume Atelier 设置卡片、快捷预设、策略编辑器、只读预览弹窗与 EN/ZH 100% 双语对齐。全部 Rust/Swift 编译、clippy、单元测试及文件行数红线检查均通过，已提交并打包 bundle。 |
| 2 | `plume-mcp-server-01` | Native MCP Server (plume mcp) & One-Click Agent Setup in AI Settings | `fc43c822` | Implemented native JSON-RPC 2.0 stdio MCP server (`plume mcp`) in `plume-cli` with tiered safety permissions (read-only default, `--allow-triage`, `--allow-send` with mandatory `idempotency_key` and `undo_secs >= 5`), UTF-8 safe body truncation, MCP resources (`plume://status`, `plume://inbox/recent`, `plume://otps/recent`), `--print-config <claude/cursor/generic>` JSON export, `skills/plume/SKILL.md` documentation, and the macOS SwiftUI `McpAgentSetupCardView` in Settings → AI with full EN/ZH-Hans L10n parity and unit tests. |
| 2 | `smart-snooze-natural-language-01` | Bilingual Natural-Language Smart Snooze Palette (H) & Custom Snooze Presets | `a5abe76e` | Completed ticket smart-snooze-natural-language-01 across all 8 owned_paths, verified 236 Swift tests (including 7 SmartSnoozeTests), file-size redlines (368 files OK), and Zero-Hijack UI QA (EN/Light & ZH/Dark PASS via decision-gate ui-qa), committed on isolated branch and exported verified git bundle. |

## CLOSING_CLEANUP_QUEUE（待整理波/收官清零挂账）
（暂无）

## 已剥离黑名单
（暂无）

## UI_QA_DEFERRED 延迟视觉验收队列
（暂无）

## 波次验收与视觉评分日志
| Wave | 类型 | 锁屏 | 交付数 | 门禁结果 | 视觉 QA | 备注 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 开放探索功能进化波 | False | 3 | test-all.sh (红线+Rust/Swift单测) + clippy 全部通过 | PASS (R1): Wave 1 Round 1/2 visual spot-check PASSED (3/3 screenshots PASS, exit_code=0, zero crashes/overlaps). Scores (decision-gate ui-qa): 01_unified_inbox_zh_light.png PASS (visual_craft=3.25, exit=0; covers Screener banner '17 位新发件人待筛选 [去筛选]', Focus Mode toolbar button, Deep Link copy button), 02_unified_inbox_en_dark.png PASS (visual_craft=3.30, exit=0; EN Dark parity), 03_settings_general_zh_dark.png PASS (visual_craft=3.29, exit=0; General Settings ZH Dark). Isolated PLUME_HOME temp dirs and daemons verified cleaned. | 高速交付通过 |
| 2 | 开放探索功能进化波 | False | 3 | test-all.sh (红线+Rust/Swift单测) + clippy 全部通过 | 非阻断细节已挂账待收官精修: Wave 2 Spot QA (Round 2/2) captured 4 isolated Zero-Hijack screenshots in /Users/jiabinfeng/.gemini/antigravity/brain/e545d16c-4b13-4be5-be30-f219197aa02d/scratch/qa_shots/wave2_spot_r2: 3/4 PASS, 1/4 UNCERTAIN, 0 REJECT, 0 catastrophic defects. Scores: 01_rules_retention_light_zh.png PASS (exit_code=0, visual_craft=3.3327), 02_ai_mcp_dark_en.png PASS (exit_code=0, visual_craft=3.3605), 03_main_inbox_light_en.png UNCERTAIN (exit_code=2, visual_craft=2.9104, fail_reasons=[]), 04_snoozed_dark_zh.png PASS (exit_code=0, visual_craft=3.2378). All isolated PlumeApp/daemon processes and temp PLUME_HOME directories were cleaned up. | 高速交付通过 |
