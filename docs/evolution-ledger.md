# Plume Mail 自动进化账本 (Evolution Ledger)

## 持续进化与清零成果总览

- **进化分支**：`auto-evolve/20261231`
- **停止原因**：收到人工优雅停机信号 (/tmp/plume-evolve.stop)
- **累计交付**：**22 项**端到端功能，已剥离/黑名单 **3 项**
- **最终 Release 门禁**：✅ 全部通过（cargo fmt + test-all.sh + clippy + build-macos-app.sh --install (Release) 全部通过）

### 1. 全部已交付功能与 Commit 列表
| # | Ticket ID | 功能标题 | Commit | 核心摘要 |
| --- | --- | --- | --- | --- |
| 1 | `keyboard-goto-chords-and-hud-01` | Gmail/Superhuman 风格 `G` 双键极速跳转和弦与底部浮动键帽 HUD | `2e4c3e6d` | 完成单票 keyboard-goto-chords-and-hud-01：实现 Gmail/Superhuman 风格 G 双键极速跳转和弦模型与纯值状态机（覆盖 13 个目标：i/r/f/z/o/s/c/d/t/a/u/m/,）、独立 EN/ZH-Hans 双语词典 GoToChordL10n、ShortcutsCatalog 导航组 `G` + `…`  |
| 2 | `cli-doctor-diagnostics-01` | `plume doctor` 全栈引擎、权限、同步与存储诊断 CLI | `d593767e` | Implemented `plume doctor [--strict] [--data-dir <PATH>]` (plus global `--json`, `--socket`, `--url`, `--token-file` support) in `crates/plume-cli` under `#![forbid(unsafe_code)]`, |
| 3 | `spotlight-search-integration-01` | macOS 原生 Spotlight（⌘Space）邮件索引集成与隐私设置面板 | `1b0aab37` | Completed ticket spotlight-search-integration-01: implemented CoreSpotlight models (SpotlightIndexingPreferences, SpotlightSearchableRecord), EN/ZH-Hans L10n dictionary (SpotlightI |
| 4 | `local-inbox-insights-dashboard-01` | 本地收件箱效能与通信洞察面板（Local Inbox Insights Dashboard） | `8090e4b0` | Implemented the end-to-end Local Inbox Insights Dashboard across Rust (plume-core domain types, plume-protocol params, plume-store single-pass SQLite aggregation excluding drafts/t |
| 5 | `mcp-server-agent-workflows-01` | MCP Server 2.0：原生 Prompts、安全草稿起草与会话/标签/附件/简报 Agent 工作流 | `2d439cdb` | Implemented MCP Server 2.0 in plume-cli: added native `prompts/list` and `prompts/get` protocol support (`capabilities.prompts.listChanged = false`) with 4 parameterized prompts (` |
| 6 | `email-read-aloud-tts-01` | 原生邮件朗读助手（Native Read-Aloud TTS Player） | `491677fe` | Completed ticket email-read-aloud-tts-01 (Native Email Read-Aloud TTS Player) end-to-end with pure Apple AVFoundation + SwiftUI, deterministic HTML/quote/signature/URL extraction,  |
| 7 | `cli-watch-filters-and-hooks-01` | `plume watch` 实时事件筛选、等待模式（`--once`/`--timeout-secs`）与本地命令钩子（`--exec`） | `ca6abbc0` | Completed cli-watch-filters-and-hooks-01 via TDD: extended `plume watch` CLI flags and `ExitCode::Timeout = 124`, implemented `EventMeta`/`WatchMatcher` filtering (`--event`, `--ac |
| 8 | `quick-reply-smart-chips-01` | 快速回复条智能短回复胶囊（0ms 中英双语意图感知 + 1 键填入 + 自动过滤通知/验证码） | `4aced8ca` | Completed quick-reply-smart-chips-01 via TDD: implemented zero-latency EN/ZH SmartReplyChipEngine (automated/OTP/newsletter/promotion/draft/Sent/Trash/self suppression, CJK/EN lang |
| 9 | `command-palette-live-jump-01` | `⌘K` 命令面板实时跳转：FTS5 邮件直达、标签/保存视图、前缀筛选与 MRU 最近命令 | `94cfd489` | 完成 command-palette-live-jump-01：实现 >/#/@ 前缀作用域解析与交互式作用域芯片条、0ms 本地+160ms 防抖 FTS5 邮件直达与去重合并、自定义颜色标签与保存视图直达、5 条上限且严格隔离 --demo 持久化的 MRU 最近命令分区，以及 EN/ZH-Hans 100% 键对齐；所有 343 个 Swift 测试、 |
| 10 | `customizable-swipe-triage-actions-01` | 邮件列表自定义触控板滑动分拣手势与防误触设置（Customizable Swipe Triage） | `841d03ca` | 已完成单票 customizable-swipe-triage-actions-01：新增 SwipeTriageModels 与 SwipeTriageL10n（9 种动作、主/次去重与 .none 过滤、UserDefaults 持久化与 --demo 内存隔离、EN/ZH-Hans 100% 键对齐）；在设置→通用中新增 SwipeGestureSet |
| 11 | `reader-outline-and-reading-time-01` | 长邮件智能大纲目录与阅读时长估算（Smart Reader Outline & Reading Time） | `79bd8bec` | 完成单票 reader-outline-and-reading-time-01：实现零依赖中英混合阅读时长估算与 HTML/纯文本章节大纲提取（ReaderOutlineModels.swift）、100% 键对齐双语本地化与胶囊文案（ReaderOutlineL10n.swift）、Atelier 风格大纲 Popover（ReaderOutlinePop |
| 12 | `attachment-safety-guard-01` | 附件安全风险体检与高危打开防护（Attachment Safety Guard & Risk Badges） | `19576567` | Implemented offline attachment safety risk inspection, EN/ZH-Hans localization, Atelier risk badges/banners, and high-risk open confirmation alerts across message detail and Attach |
| 13 | `cli-workflow-and-insights-commands-01` | `plume` CLI 会话脉络、标签、规则与效能洞察子命令（`plume thread` / `labels` / `rules` / `insights`） | `34a02dce` | Implemented `plume thread`, `plume labels` (`list`/`create`/`delete`/`set`), `plume rules` (`list`/`run`), and `plume insights` in `crates/plume-cli/src/workflow_cmds.rs`, wired th |
| 14 | `subscription-hub-bulk-cleanup-01` | 订阅中心搜索、噪音频次排序与批量清理工作台（Subscription Hub Search, Noise Sort & Bulk Cleanup） | `ad0b1c29` | 已完成单票 subscription-hub-bulk-cleanup-01：在 PlumeModels 新增 SubscriptionBulkCleanupModels（5 种排序、噪音分级、多词搜索过滤、批量统计与自动归档规则构造/去重）与 EN/ZH 100% 对齐词典 SubscriptionBulkCleanupL10n；在 AppStore+Su |
| 15 | `cli-doctor-watch-hardening-01` | CLI 诊断模块化与 Watch 钩子并发限流加固（Doctor Submodule Split, Remote HTTP Tests & Watch Hook Semaphore） | `d2919ce1` | 已完成单票 `cli-doctor-watch-hardening-01` 交付：将 `crates/plume-cli/src/doctor.rs`（788 行）拆分为 `crates/plume-cli/src/doctor/{mod.rs,checks.rs,tests.rs}`（分别 408 / 344 / 402 行）并保留 `#![forbid( |
| 16 | `smart-rules-templates-and-portability-01` | 智能规则精选模板库与 JSON 导入/导出（Smart Mail Rules Templates Gallery & JSON Import/Export） | `bf8c8da6` | Implemented Smart Mail Rules Templates Gallery & JSON Import/Export (ticket smart-rules-templates-and-portability-01): added 6 curated non-destructive deterministic rule templates, |
| 17 | `saved-views-editor-and-search-history-01` | 已保存智能视图编辑与搜索历史建议浮层（Saved Views Editor & Recent Search History） | `39e768ff` | Completed ticket saved-views-editor-and-search-history-01: implemented RecentSearchEntry/RecentSearchHistoryStore (12-item case-insensitive MRU + UserDefaults/demo isolation), Quic |
| 18 | `sidebar-layout-and-attachment-safety-polish-01` | 侧边栏底部防遮挡排版修复与附件中心安全徽章/本地化补齐（Sidebar Footer Clip Fix & Attachment Safety Row Polish） | `72f9075d` | Completed sidebar-layout-and-attachment-safety-polish-01: replaced SidebarView bottom safeAreaInset + ultraThinMaterial with a VStack(spacing: 0) layout clipping the ScrollView abo |
| 19 | `swift-core-hardening-and-test-coverage-01` | Swift 核心文本处理加固与 App 层异步测试补齐（Read-Aloud Quote / Quick Reply 称呼 / GoTo & 订阅批量单测） | `37cefd7c` | Completed swift-core-hardening-and-test-coverage-01: (1) added balanced HTML quote-container stripping (stripQuotedHtmlContainers) for Gmail/Outlook/Yahoo/Apple Mail/Thunderbird/Pr |
| 20 | `email-action-tasks-and-reminders-01` | 邮件待办提取、交互式任务清单与原生 Apple Reminders 桥接（Email Action Checklist & Apple Reminders Bridge） | `955a5b30` | Implemented Email Action Checklist & Apple Reminders Bridge (email-action-tasks-and-reminders-01) strictly within the 7 owned_paths: 0ms deterministic EN/ZH action item extractor w |
| 21 | `cli-drafts-and-batch-triage-01` | `plume` CLI 草稿管理、安全批量分拣与自然语言稍后提醒（`plume drafts` / `plume batch` / Human-Friendly `snooze` & `followup`） | `b7a3bfd1` | Implemented `plume drafts` (`list`, `save`), `plume batch` (`archive`, `mark-read`, `mark-unread`, `star`, `unstar`, `delete`, `move`, `label` with `--query`/`--smart`/`--ids` mutu |
| 22 | `contacts-and-vip-directory-01` | 原生联系人与 VIP 通讯录管理中心（Contacts & VIP Directory + vCard/CSV Portability） | `8ea2d674` | Completed contacts-and-vip-directory-01 strictly within the 6 owned paths via TDD: implemented DirectoryContactRecord merging, search/filter/sort, and zero-dependency RFC 6350/3.0  |

### 2. 收官集中清零与全量 Release 门禁 / 视觉 QA 实测结果
- 收官第 1 轮修复并验证通过（检出 4 项）
- 收官第 2 轮全仓审计零问题清零通过
- 文档与截图同步完成: 已同步更新 README.md 与 README_zh.md 的本周期全量新特性、快捷键表与 CLI/MCP 2.0 文档（双语结构与行数严格对齐），并通过快速构建 + Zero-Hijack 隔离抓取 + decision-gate ui
- 最终 Release 门禁 (PASS): cargo fmt + test-all.sh + clippy + build-macos-app.sh --install (Release) 全部通过

### 3. 因熔断已剥离未合入的单票记录
- `compose-smart-send-later-01` — 写信自然语言智能定时发送与非工作时段提醒（Smart Send Later）：WorkerError: failed to resolve workspace for agent: failed to replay uncommitted changes into worktree file:///Users/jiabinfeng/.gemini/antigravity/worktrees/046da76a-a7dc-424e-85fe-f49f8ccda01b/workflow-self-92e456be: failed to apply stage
- `compose-reply-context-drawer-01` — 写信窗口可折叠原邮件参考抽屉与一键摘录引用（Compose Reply Context Drawer）：WorkerError: failed to resolve workspace for agent: failed to replay uncommitted changes into worktree file:///Users/jiabinfeng/.gemini/antigravity/worktrees/046da76a-a7dc-424e-85fe-f49f8ccda01b/workflow-self-096c2f5b: failed to apply stage
- `mcp-workflows-and-demo-seed-hardening-01` — MCP 工作流参数补全与 Rust Demo 样本库加固（offset/html_body/references + 长文与高危附件样本）：WorkerError: failed to resolve workspace for agent: failed to replay uncommitted changes into worktree file:///Users/jiabinfeng/.gemini/antigravity/worktrees/046da76a-a7dc-424e-85fe-f49f8ccda01b/workflow-self-e8ac8fb5: failed to apply stage

### 分支提交历史 (`main..HEAD`)
```text
76cda69 style: 统一全仓 Rust 代码格式
11d4916 fix(release): 修复最终 Release 门禁问题
e8e7399 style: 统一全仓 Rust 代码格式
72aa30e docs(readme): 同步更新中英文 README 新特性与截图
7943dc5 fix(closing): 收官终审第 1 轮全仓清零修复与回归测试
e4ac712 docs(ledger): 补发收官前余量轮次汇报
04d8042 docs(ledger): 记录批量 UI 快检 #5 结果
bf15dc1 docs(ledger): 记录交付 contacts-and-vip-directory-01
8ea2d67 feat(contacts-and-vip-directory): 原生联系人与 VIP 通讯录管理中心（Contacts & VIP Directory + vCard/CSV Portability）
1e04782 docs(ledger): 更新第 7 轮进化汇报
e7a84d0 docs(ledger): 记录交付 cli-drafts-and-batch-triage-01
b7a3bfd feat(cli-drafts-and-batch-triage): `plume` CLI 草稿管理、安全批量分拣与自然语言稍后提醒（`plume drafts` / `plume batch` / Human-Friendly `snooze` & `followup`）
e06c879 docs(ledger): 记录交付 email-action-tasks-and-reminders-01
955a5b3 feat(email-action-tasks-and-reminders): 邮件待办提取、交互式任务清单与原生 Apple Reminders 桥接（Email Action Checklist & Apple Reminders Bridge）
d2fb9ad docs(ledger): 记录交付 swift-core-hardening-and-test-coverage-01
37cefd7 refactor(cleanup): Swift 核心文本处理加固与 App 层异步测试补齐（Read-Aloud Quote / Quick Reply 称呼 / GoTo & 订阅批量单测）
9972d70 docs(ledger): 更新第 6 轮进化汇报
72b2374 docs(ledger): 记录交付 sidebar-layout-and-attachment-safety-polish-01
72f9075 refactor(cleanup): 侧边栏底部防遮挡排版修复与附件中心安全徽章/本地化补齐（Sidebar Footer Clip Fix & Attachment Safety Row Polish）
20fbefe docs(ledger): 单票 mcp-workflows-and-demo-seed-hardening-01 失败记入黑名单
2c706d2 docs(sdd): 后台预规划 email-action-tasks-and-reminders-01, contacts-and-vip-directory-01, cli-drafts-and-batch-triage-01
9e464f0 docs(ledger): 记录批量 UI 快检 #4 结果
54455f3 docs(ledger): 记录交付 saved-views-editor-and-search-history-01
39e768f feat(saved-views-editor-and-search-history): 已保存智能视图编辑与搜索历史建议浮层（Saved Views Editor & Recent Search History）
c3976e4 docs(ledger): 记录交付 smart-rules-templates-and-portability-01
bf8c8da feat(smart-rules-templates-and-portability): 智能规则精选模板库与 JSON 导入/导出（Smart Mail Rules Templates Gallery & JSON Import/Export）
e7f8f58 docs(ledger): 更新第 5 轮进化汇报
95866f1 docs(ledger): 记录交付 cli-doctor-watch-hardening-01
d2919ce refactor(cleanup): CLI 诊断模块化与 Watch 钩子并发限流加固（Doctor Submodule Split, Remote HTTP Tests & Watch Hook Semaphore）
33d0337 docs(sdd): 后台预规划 swift-core-hardening-and-test-coverage-01, mcp-workflows-and-demo-seed-hardening-01
e9e6236 docs(ledger): 记录交付 subscription-hub-bulk-cleanup-01
ad0b1c2 feat(subscription-hub-bulk-cleanup): 订阅中心搜索、噪音频次排序与批量清理工作台（Subscription Hub Search, Noise Sort & Bulk Cleanup）
8ca1ba8 docs(sdd): 后台预规划 cli-doctor-watch-hardening-01, sidebar-layout-and-attachment-safety-polish-01
d135bdf docs(ledger): 记录交付 cli-workflow-and-insights-commands-01
34a02dc feat(cli-workflow-and-insights-commands): `plume` CLI 会话脉络、标签、规则与效能洞察子命令（`plume thread` / `labels` / `rules` / `insights`）
cf45a11 docs(ledger): 更新第 4 轮进化汇报
8c5145f docs(ledger): 记录批量 UI 快检 #3 结果
f698a9e docs(ledger): 记录交付 attachment-safety-guard-01
1957656 feat(attachment-safety-guard): 附件安全风险体检与高危打开防护（Attachment Safety Guard & Risk Badges）
41418fa docs(ledger): 记录交付 reader-outline-and-reading-time-01
79bd8be feat(reader-outline-and-reading-time): 长邮件智能大纲目录与阅读时长估算（Smart Reader Outline & Reading Time）
0e74afa docs(ledger): 记录交付 customizable-swipe-triage-actions-01
841d03c feat(customizable-swipe-triage-actions): 邮件列表自定义触控板滑动分拣手势与防误触设置（Customizable Swipe Triage）
5a42e34 docs(sdd): 后台预规划 subscription-hub-bulk-cleanup-01, saved-views-editor-and-search-history-01, smart-rules-templates-and-portability-01
e46bd81 docs(ledger): 更新第 3 轮进化汇报
de8e6d6 docs(ledger): 记录批量 UI 快检 #2 结果
bf196bb docs(ledger): 记录交付 command-palette-live-jump-01
94cfd48 feat(command-palette-live-jump): `⌘K` 命令面板实时跳转：FTS5 邮件直达、标签/保存视图、前缀筛选与 MRU 最近命令
5845112 docs(ledger): 单票 compose-reply-context-drawer-01 失败记入黑名单
05d25f8 docs(sdd): 后台预规划 reader-outline-and-reading-time-01, attachment-safety-guard-01, cli-workflow-and-insights-commands-01
8b75602 docs(ledger): 记录交付 quick-reply-smart-chips-01
4aced8c feat(quick-reply-smart-chips): 快速回复条智能短回复胶囊（0ms 中英双语意图感知 + 1 键填入 + 自动过滤通知/验证码）
f6ef6a5 docs(ledger): 记录交付 cli-watch-filters-and-hooks-01
ca6abbc feat(cli-watch-filters-and-hooks): `plume watch` 实时事件筛选、等待模式（`--once`/`--timeout-secs`）与本地命令钩子（`--exec`）
933fb26 docs(sdd): 后台预规划 cli-watch-filters-and-hooks-01, customizable-swipe-triage-actions-01, compose-reply-context-drawer-01
859c222 docs(ledger): 更新第 2 轮进化汇报
527f699 docs(ledger): 记录交付 email-read-aloud-tts-01
491677f feat(email-read-aloud-tts): 原生邮件朗读助手（Native Read-Aloud TTS Player）
c6912f7 docs(ledger): 记录交付 mcp-server-agent-workflows-01
2d439cd feat(mcp-server-agent-workflows): MCP Server 2.0：原生 Prompts、安全草稿起草与会话/标签/附件/简报 Agent 工作流
b9293ab docs(ledger): 记录批量 UI 快检 #1 结果
f6990c6 docs(ledger): 记录交付 local-inbox-insights-dashboard-01
8090e4b feat(local-inbox-insights-dashboard): 本地收件箱效能与通信洞察面板（Local Inbox Insights Dashboard）
272a749 docs(ledger): 单票 compose-smart-send-later-01 失败记入黑名单
77a9a29 docs(sdd): 后台预规划 mcp-server-agent-workflows-01, command-palette-live-jump-01, quick-reply-smart-chips-01
29bcdc2 docs(ledger): 更新第 1 轮进化汇报
5688a70 docs(ledger): 记录交付 spotlight-search-integration-01
1b0aab3 feat(spotlight-search-integration): macOS 原生 Spotlight（⌘Space）邮件索引集成与隐私设置面板
df3f493 docs(ledger): 记录交付 cli-doctor-diagnostics-01
d593767 feat(cli-doctor-diagnostics): `plume doctor` 全栈引擎、权限、同步与存储诊断 CLI
3735bb1 docs(ledger): 记录交付 keyboard-goto-chords-and-hud-01
2e4c3e6 feat(keyboard-goto-chords-and-hud): Gmail/Superhuman 风格 `G` 双键极速跳转和弦与底部浮动键帽 HUD
57c7404 docs(sdd): 后台预规划 email-read-aloud-tts-01, local-inbox-insights-dashboard-01, compose-smart-send-later-01
8425459 docs(sdd): 后台预规划 spotlight-search-integration-01, cli-doctor-diagnostics-01, keyboard-goto-chords-and-hud-01
ac2af03 docs(ledger): 归档上一周期进化账本并初始化 auto-evolve/20261231 持续进化账本
```

<!-- LEDGER_STATE_START
{
  "branch": "auto-evolve/20261231",
  "base_branch": "main",
  "started_at": "2026-12-31T14:52:00+08:00",
  "last_completed_round": 8,
  "delivered": [
    {
      "id": "keyboard-goto-chords-and-hud-01",
      "slug": "keyboard-goto-chords-and-hud",
      "title": "Gmail/Superhuman 风格 `G` 双键极速跳转和弦与底部浮动键帽 HUD",
      "commit_sha": "2e4c3e6d368081157ed2feda0b331f46eff1051c",
      "gate": "swift-only",
      "duration": "530.0s",
      "touches_ui": true,
      "summary": "完成单票 keyboard-goto-chords-and-hud-01：实现 Gmail/Superhuman 风格 G 双键极速跳转和弦模型与纯值状态机（覆盖 13 个目标：i/r/f/z/o/s/c/d/t/a/u/m/,）、独立 EN/ZH-Hans 双语词典 GoToChordL10n、ShortcutsCatalog 导航组 `G` + `…` 条目、GoToChordController（1.8s 自动超时与修饰键/文本输入安全边界）、基于 PlumeFloatingBar 与 PlumeKeycapBadge 的底部浮动键帽 GoToChordHudView、MainSplitView 本地 keyDownMonitor 集成，以及 GoToChordTests 单元测试。全量 Swift 测试（330 passed, 0 failed）、文件行数红线检查（395 files OK）、隔离 app 构建与 Zero-Hijack UI QA 均已通过，隔离 bundle 已导出并验证通过。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "cli-doctor-diagnostics-01",
      "slug": "cli-doctor-diagnostics",
      "title": "`plume doctor` 全栈引擎、权限、同步与存储诊断 CLI",
      "commit_sha": "d593767e71f6e89a85bce3f15faf156b2a53dc41",
      "gate": "rust-only+clippy",
      "duration": "788.5s",
      "touches_ui": false,
      "summary": "Implemented `plume doctor [--strict] [--data-dir <PATH>]` (plus global `--json`, `--socket`, `--url`, `--token-file` support) in `crates/plume-cli` under `#![forbid(unsafe_code)]`, covering all 8 diagnostic checks (`env.data_dir`, `security.vault_permissions` metadata-only check, `daemon.connectivity` with latency & socket permissions, `accounts.configured`, `sync.health`, `offline_queue.backlog`, `storage.sqlite_health`, and `mcp.readiness`), graceful RPC skipping when daemon is unreachable, human-readable and deterministic JSON output, and `--strict` exit code semantics (`0` pass, `1` fail, `2` warn-under-strict). Verified with `scripts/check-file-lines.sh` (391 files OK), `scripts/test-all.sh --rust-only` (396 tests passed, 0 failed), `cargo clippy --workspace --all-targets -- -D warnings`, and exported verified isolated bundle at `/Users/jiabinfeng/.gemini/antigravity/brain/046da76a-a7dc-424e-85fe-f49f8ccda01b/scratch/bundles/cli-doctor-diagnostics-01.bundle`.",
      "ui_qa_views": []
    },
    {
      "id": "spotlight-search-integration-01",
      "slug": "spotlight-search-integration",
      "title": "macOS 原生 Spotlight（⌘Space）邮件索引集成与隐私设置面板",
      "commit_sha": "1b0aab377ea3ee5cbbc508d8d0791124447cbfee",
      "gate": "swift-only",
      "duration": "881.4s",
      "touches_ui": true,
      "summary": "Completed ticket spotlight-search-integration-01: implemented CoreSpotlight models (SpotlightIndexingPreferences, SpotlightSearchableRecord), EN/ZH-Hans L10n dictionary (SpotlightIndexingL10n), SpotlightIndexingService with CoreSpotlightIndexBackend and --demo InMemorySpotlightIndexBackend, main window NSUserActivity continuation and sync modifier in PlumeApp.swift, and SpotlightSettingsSectionView in General settings. Verified file-size limits (395 files OK), full Swift test suite (331/331 passed), Zero-Hijack UI QA via decision-gate ui-qa (EN Light PASS 3.36/4, ZH-Hans Dark PASS 3.33/4), and exported verified git bundle.",
      "ui_qa_views": [
        "--open-settings general"
      ]
    },
    {
      "id": "local-inbox-insights-dashboard-01",
      "slug": "local-inbox-insights-dashboard",
      "title": "本地收件箱效能与通信洞察面板（Local Inbox Insights Dashboard）",
      "commit_sha": "8090e4b0578c375c040ee60df86010583502a719",
      "gate": "full+clippy",
      "duration": "612.7s",
      "touches_ui": true,
      "summary": "Implemented the end-to-end Local Inbox Insights Dashboard across Rust (plume-core domain types, plume-protocol params, plume-store single-pass SQLite aggregation excluding drafts/trash, plume-daemon inbox.insights JSON-RPC endpoint) and native SwiftUI (InboxInsightsModels, 100%-parity EN/ZH-Hans InboxInsightsL10n, PlumeClient+Insights, Atelier InboxInsightsSheetView with 7d/30d/90d switcher, 4 KPI cards, daily volume bar chart, category distribution bar, 24-hour local-time arrival strip, and clickable Top Senders drill-down to from:<sender>). Verified with check-file-lines.sh (408/408 OK), full Rust+Swift test suite (734 passed, 0 failed), cargo clippy -D warnings, swift build, and verified git bundle export.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "mcp-server-agent-workflows-01",
      "slug": "mcp-server-agent-workflows",
      "title": "MCP Server 2.0：原生 Prompts、安全草稿起草与会话/标签/附件/简报 Agent 工作流",
      "commit_sha": "2d439cdbfef9b5e4c0e7ff94e485a13dec39e541",
      "gate": "rust-only+clippy",
      "duration": "539.9s",
      "touches_ui": false,
      "summary": "Implemented MCP Server 2.0 in plume-cli: added native `prompts/list` and `prompts/get` protocol support (`capabilities.prompts.listChanged = false`) with 4 parameterized prompts (`morning_briefing`, `inbox_zero_triage`, `draft_reply`, `extract_action_items`), 6 RPC-backed workflow tools (`plume_read_thread`, `plume_list_labels`, `plume_list_attachments`, `plume_daily_briefing` under ReadOnly; `plume_apply_label`, `plume_save_draft` under `--allow-triage` without ever calling `send.enqueue`), and 2 read-only resources (`plume://labels`, `plume://briefing/daily`), plus comprehensive unit tests. Verified with `scripts/check-file-lines.sh`, `scripts/test-all.sh --rust-only` (403 passed, 0 failed), `cargo clippy --workspace --all-targets -- -D warnings`, and exported/verified git bundle `mcp-server-agent-workflows-01.bundle` from `272a749875e008837a71183bde992170edb335cb..4b7408928b93d04864dfcdc34f43a3e5baf38658`.",
      "ui_qa_views": []
    },
    {
      "id": "email-read-aloud-tts-01",
      "slug": "email-read-aloud-tts",
      "title": "原生邮件朗读助手（Native Read-Aloud TTS Player）",
      "commit_sha": "491677fe32a8a0a1af9e91db5595b376a7123ded",
      "gate": "swift-only",
      "duration": "976.7s",
      "touches_ui": true,
      "summary": "Completed ticket email-read-aloud-tts-01 (Native Email Read-Aloud TTS Player) end-to-end with pure Apple AVFoundation + SwiftUI, deterministic HTML/quote/signature/URL extraction, EN/ZH auto-detection and 100% L10n parity, 7 unit tests in EmailReadAloudTests, full Swift test suite pass (337/337), file-size redline check pass (401 files), and Zero-Hijack macOS UI verification pass in both Dark-EN (3.38/4) and Light-ZH (3.25/4) modes. Isolated bundle exported and verified at /Users/jiabinfeng/.gemini/antigravity/brain/046da76a-a7dc-424e-85fe-f49f8ccda01b/scratch/bundles/email-read-aloud-tts-01.bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "cli-watch-filters-and-hooks-01",
      "slug": "cli-watch-filters-and-hooks",
      "title": "`plume watch` 实时事件筛选、等待模式（`--once`/`--timeout-secs`）与本地命令钩子（`--exec`）",
      "commit_sha": "ca6abbc0011ace612ce0f88affe20114968afdc8",
      "gate": "rust-only+clippy",
      "duration": "785.1s",
      "touches_ui": false,
      "summary": "Completed cli-watch-filters-and-hooks-01 via TDD: extended `plume watch` CLI flags and `ExitCode::Timeout = 124`, implemented `EventMeta`/`WatchMatcher` filtering (`--event`, `--account`, `--from`, `--contains`), wait/exit primitives (`--once`, `--limit`, `--timeout-secs`, `--quiet`), bounded `--exec` local command hooks with `stdin` JSON and `PLUME_EVENT_*` env injection, and unified Unix socket + remote HTTP SSE (`--url` / `--token-file`) frame consumption. Verified with `scripts/check-file-lines.sh`, `scripts/test-all.sh --rust-only` (418 passed, 0 failed), `cargo clippy --workspace --all-targets -- -D warnings`, and exported/verified git bundle `cli-watch-filters-and-hooks-01.bundle`.",
      "ui_qa_views": []
    },
    {
      "id": "quick-reply-smart-chips-01",
      "slug": "quick-reply-smart-chips",
      "title": "快速回复条智能短回复胶囊（0ms 中英双语意图感知 + 1 键填入 + 自动过滤通知/验证码）",
      "commit_sha": "4aced8ca578a076f054d4c29fd80ae4784d66807",
      "gate": "swift-only",
      "duration": "1047.4s",
      "touches_ui": true,
      "summary": "Completed quick-reply-smart-chips-01 via TDD: implemented zero-latency EN/ZH SmartReplyChipEngine (automated/OTP/newsletter/promotion/draft/Sent/Trash/self suppression, CJK/EN language detection, 5-way intent classification, and 3-chip suggestions with optional greeting), complete EN/ZH-Hans L10n parity in SmartReplyChipsL10n, Atelier capsule strip QuickReplySmartChipsView with hover/reduce-motion/tooltip support, and 1-click expand-and-fill integration in QuickReplyBarView. Verified with check-file-lines.sh (420 files OK), test-all.sh --swift-only (343/343 passed), fast macOS app build, Zero-Hijack Peekaboo UI tests, decision-gate ui-qa (all 4 captures PASS), and exported verified git bundle at /Users/jiabinfeng/.gemini/antigravity/brain/046da76a-a7dc-424e-85fe-f49f8ccda01b/scratch/bundles/quick-reply-smart-chips-01.bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "command-palette-live-jump-01",
      "slug": "command-palette-live-jump",
      "title": "`⌘K` 命令面板实时跳转：FTS5 邮件直达、标签/保存视图、前缀筛选与 MRU 最近命令",
      "commit_sha": "94cfd489d8f19909198525a135b7a7f9a605f725",
      "gate": "swift-only",
      "duration": "1269.4s",
      "touches_ui": true,
      "summary": "完成 command-palette-live-jump-01：实现 >/#/@ 前缀作用域解析与交互式作用域芯片条、0ms 本地+160ms 防抖 FTS5 邮件直达与去重合并、自定义颜色标签与保存视图直达、5 条上限且严格隔离 --demo 持久化的 MRU 最近命令分区，以及 EN/ZH-Hans 100% 键对齐；所有 343 个 Swift 测试、文件行数红线、本地调试版构建及 Zero-Hijack + decision-gate UI 质检全部通过，并已导出隔离 bundle。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "customizable-swipe-triage-actions-01",
      "slug": "customizable-swipe-triage-actions",
      "title": "邮件列表自定义触控板滑动分拣手势与防误触设置（Customizable Swipe Triage）",
      "commit_sha": "841d03cadee90735c0b2459ef57d99380c538566",
      "gate": "swift-only",
      "duration": "971.5s",
      "touches_ui": true,
      "summary": "已完成单票 customizable-swipe-triage-actions-01：新增 SwipeTriageModels 与 SwipeTriageL10n（9 种动作、主/次去重与 .none 过滤、UserDefaults 持久化与 --demo 内存隔离、EN/ZH-Hans 100% 键对齐）；在设置→通用中新增 SwipeGestureSettingsSectionView（含双向滑动实时预览条、左右滑主/次动作选择器、全滑触发主动作防误触开关及恢复默认按钮）；改造 MessageListView+Actions 动态绑定配置与全部 8 种真实动作分派（含废纸篓/归档上下文兼容与草稿 Snooze 防护）；新增 SwipeTriageTests（4 项测试）。已通过 check-file-lines.sh（428 文件）、test-all.sh --swift-only（349/349 通过）、build-macos-app.sh --fast --install 与通用设置浅/深色 ui-qa（PASS，3.36/4、3.22/4），并导出验证隔离 git bundle。",
      "ui_qa_views": [
        "--open-settings general",
        "--view unified_inbox"
      ]
    },
    {
      "id": "reader-outline-and-reading-time-01",
      "slug": "reader-outline-and-reading-time",
      "title": "长邮件智能大纲目录与阅读时长估算（Smart Reader Outline & Reading Time）",
      "commit_sha": "79bd8bec445648e0890d5a7fc9fb043cd20492b0",
      "gate": "swift-only",
      "duration": "885.3s",
      "touches_ui": true,
      "summary": "完成单票 reader-outline-and-reading-time-01：实现零依赖中英混合阅读时长估算与 HTML/纯文本章节大纲提取（ReaderOutlineModels.swift）、100% 键对齐双语本地化与胶囊文案（ReaderOutlineL10n.swift）、Atelier 风格大纲 Popover（ReaderOutlinePopoverView.swift）、阅读区胶囊集成及 --demo 演示数据（MessageDetailView+Outline.swift、MessageDetailView.swift），以及保持 allowsContentJavaScript=false 下由宿主 .defaultClient 驱动的幂等锚点注入与 1.2s 焦点高亮滚动（EmailWebView.swift）。通过 9 项新增单元测试、359 项全量 Swift 测试、433 文件行数门禁及英文浅色/中文深色 Zero-Hijack ui-qa（PASS 3.29 / 3.43），并已提交及导出校验隔离 bundle。",
      "ui_qa_views": [
        "--view unified_inbox --lang en --appearance light",
        "--view unified_inbox --lang zh-Hans --appearance dark"
      ]
    },
    {
      "id": "attachment-safety-guard-01",
      "slug": "attachment-safety-guard",
      "title": "附件安全风险体检与高危打开防护（Attachment Safety Guard & Risk Badges）",
      "commit_sha": "1957656757330d336b93c3cb8c7dec273480c463",
      "gate": "swift-only",
      "duration": "1232.4s",
      "touches_ui": true,
      "summary": "Implemented offline attachment safety risk inspection, EN/ZH-Hans localization, Atelier risk badges/banners, and high-risk open confirmation alerts across message detail and Attachments Hub, verified with file-line checks, 363 Swift tests, Zero-Hijack macOS UI QA, and verified git bundle export.",
      "ui_qa_views": [
        "--view unified_inbox --lang en --appearance light",
        "--view unified_inbox --lang zh-Hans --appearance dark"
      ]
    },
    {
      "id": "cli-workflow-and-insights-commands-01",
      "slug": "cli-workflow-and-insights-commands",
      "title": "`plume` CLI 会话脉络、标签、规则与效能洞察子命令（`plume thread` / `labels` / `rules` / `insights`）",
      "commit_sha": "34a02dcee39b395d0c33d037c877df2548b1502a",
      "gate": "rust-only+clippy",
      "duration": "690.9s",
      "touches_ui": false,
      "summary": "Implemented `plume thread`, `plume labels` (`list`/`create`/`delete`/`set`), `plume rules` (`list`/`run`), and `plume insights` in `crates/plume-cli/src/workflow_cmds.rs`, wired them in `commands.rs` and `lib.rs`, and added comprehensive clap parsing, validation, human formatting, and mock Unix-socket RPC end-to-end tests in `crates/plume-cli/src/workflow_cmds_tests.rs`. Verified file line limits (`check-file-lines.sh`), Rust test suite (`test-all.sh --rust-only`: 424 passed, 0 failed), workspace clippy (`-D warnings`), and exported + verified the isolated git bundle (`14d62529b1e858bcd355f087becfdf879788443b`).",
      "ui_qa_views": []
    },
    {
      "id": "subscription-hub-bulk-cleanup-01",
      "slug": "subscription-hub-bulk-cleanup",
      "title": "订阅中心搜索、噪音频次排序与批量清理工作台（Subscription Hub Search, Noise Sort & Bulk Cleanup）",
      "commit_sha": "ad0b1c296b0ef122155b16df92542b3fe79b4aca",
      "gate": "swift-only",
      "duration": "1049.1s",
      "touches_ui": true,
      "summary": "已完成单票 subscription-hub-bulk-cleanup-01：在 PlumeModels 新增 SubscriptionBulkCleanupModels（5 种排序、噪音分级、多词搜索过滤、批量统计与自动归档规则构造/去重）与 EN/ZH 100% 对齐词典 SubscriptionBulkCleanupL10n；在 AppStore+SubscriptionBulk 实现批量归档、静默批量退订并归档（不拉起外部浏览器）与一键创建自动归档规则；在 SubscriptionHubView 与 SubscriptionHubView+BulkBar / Detail 接入搜索栏、排序菜单、多选模式、阅读健康度微条、底部批量操作栏与详情页创建自动归档规则按钮。已通过 check-file-lines.sh（446 个文件全部合规）、bash scripts/test-all.sh --swift-only（374 tests, 0 failures）、build-macos-app.sh --fast --install 与 Zero-Hijack 浅色英文/深色中文截图 decision-gate ui-qa（PASS），并导出校验了隔离 git bundle（41418fa4d8d108617d2710dd78cf3fc47963c6a2..80d7e34ea8baf39ae83f204a23a6fd6728a2c621）。",
      "ui_qa_views": [
        "--view subscriptions"
      ]
    },
    {
      "id": "cli-doctor-watch-hardening-01",
      "slug": "cli-doctor-watch-hardening",
      "title": "CLI 诊断模块化与 Watch 钩子并发限流加固（Doctor Submodule Split, Remote HTTP Tests & Watch Hook Semaphore）",
      "commit_sha": "d2919ce186f6948b62b5de3d52103ca4e767000a",
      "gate": "rust-only+clippy",
      "duration": "573.8s",
      "touches_ui": false,
      "summary": "已完成单票 `cli-doctor-watch-hardening-01` 交付：将 `crates/plume-cli/src/doctor.rs`（788 行）拆分为 `crates/plume-cli/src/doctor/{mod.rs,checks.rs,tests.rs}`（分别 408 / 344 / 402 行）并保留 `#![forbid(unsafe_code)]` 与既有 `pub` 接口；补齐基于 `tokio::net::TcpListener` (`127.0.0.1:0`) 的远端 HTTP mock RPC 端到端测试（全绿路径 Bearer 鉴权 + 6 项 RPC、0644 token 权限告警与防泄密、HTTP 401 与不可达端口优雅降级）；在 `crates/plume-cli/src/watch.rs` 新增 `DEFAULT_MAX_CONCURRENT_HOOKS = 8`、`WatchOptions.max_concurrent_hooks` 及 `Arc<tokio::sync::Semaphore>` 有界并发限流（运行时 `.max(1)` 防零死锁，`--timeout-secs` 退出时 `abort_all()` 立即释放 permit），并在 `crates/plume-cli/src/watch_tests.rs` 新增并发峰值 ≤ 2（6 事件全完成）及零值防死锁集成测试。全部门禁（`check-file-lines.sh` 454 文件通过、`test-all.sh --rust-only` 429 passed / 0 failed、`cargo clippy --workspace --all-targets -- -D warnings` 零警告）与隔离 bundle 导出校验均已通过。",
      "ui_qa_views": []
    },
    {
      "id": "smart-rules-templates-and-portability-01",
      "slug": "smart-rules-templates-and-portability",
      "title": "智能规则精选模板库与 JSON 导入/导出（Smart Mail Rules Templates Gallery & JSON Import/Export）",
      "commit_sha": "bf8c8da6bea7d788187d778939bae1dd51480f94",
      "gate": "swift-only",
      "duration": "1122.5s",
      "touches_ui": true,
      "summary": "Implemented Smart Mail Rules Templates Gallery & JSON Import/Export (ticket smart-rules-templates-and-portability-01): added 6 curated non-destructive deterministic rule templates, canonical MailRuleSignature deduplication, versioned schema_version=1 JSON export/import codec with runtime stats & local account noise stripping, standalone EN/ZH-Hans localization, AppStore+RulePortability actions, RuleTemplatesGalleryView + RuleImportPreviewSheet, and SettingsView+Rules integration. Verified with check-file-lines.sh (452 files OK), test-all.sh --swift-only (383/383 Swift tests passing), fast macOS app build/install, Zero-Hijack UI screenshots (light zh-Hans & dark en) passing decision-gate ui-qa, and exported verified isolated git bundle from d135bdf83e2352d6ef57e919049d9d0c028884ce..eec948ec9c6f8fd01bb76767895ca081172a5dd7.",
      "ui_qa_views": [
        "--open-settings rules"
      ]
    },
    {
      "id": "saved-views-editor-and-search-history-01",
      "slug": "saved-views-editor-and-search-history",
      "title": "已保存智能视图编辑与搜索历史建议浮层（Saved Views Editor & Recent Search History）",
      "commit_sha": "39e768ff5a7d4ca06062a8d53fd8825adb9316ed",
      "gate": "swift-only",
      "duration": "1429.9s",
      "touches_ui": true,
      "summary": "Completed ticket saved-views-editor-and-search-history-01: implemented RecentSearchEntry/RecentSearchHistoryStore (12-item case-insensitive MRU + UserDefaults/demo isolation), QuickSearchOperatorPreset (7 operators with quote-aware idempotent toggling), SavedViewFormDraft, SearchHistoryL10n (100% EN/ZH-Hans parity), AppStore+SearchHistory, SavedViewEditorSheet, SearchHistoryPopoverView, and wired SidebarView+Sections and MessageListView+Toolbar. Verified file-size limits, 383 Swift tests (including 7 SearchHistoryTests), fast macOS app build, Zero-Hijack light/dark UI + popover screenshots via decision-gate ui-qa (PASS), and exported verified git bundle from cf45a11b0c26021800b5944f7594ec4c71eca085..5a5c62c6486cf9aba934a6a3421e3b1363262dbc.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "sidebar-layout-and-attachment-safety-polish-01",
      "slug": "sidebar-layout-and-attachment-safety-polish",
      "title": "侧边栏底部防遮挡排版修复与附件中心安全徽章/本地化补齐（Sidebar Footer Clip Fix & Attachment Safety Row Polish）",
      "commit_sha": "72f9075d70b8c7d35edde80ebb210a00129bce86",
      "gate": "swift-only",
      "duration": "925.0s",
      "touches_ui": true,
      "summary": "Completed sidebar-layout-and-attachment-safety-polish-01: replaced SidebarView bottom safeAreaInset + ultraThinMaterial with a VStack(spacing: 0) layout clipping the ScrollView above an opaque palette.canvasSidebar footer and tightened SidebarSyncActivityBar margins; added compact AttachmentSafetyBadge on caution/high-risk rows in AttachmentsHubView with middle-truncation and layoutPriority(1); added AttachmentSizeFormatter and wired AttachmentsHubView + MessageDetailView+Controls to store.effectiveLocale with unit tests. Verified with check-file-lines.sh (456 files OK), swift test-all --swift-only (385 passed, 0 failures), build-macos-app.sh --fast --install, Zero-Hijack UI screenshots + decision-gate ui-qa (all 4 PASS; unified_inbox layout_overlap_or_clip 0.0523 light EN / 0.0214 dark ZH-Hans), and verified git bundle export.",
      "ui_qa_views": [
        "--view unified_inbox",
        "--view attachments"
      ]
    },
    {
      "id": "swift-core-hardening-and-test-coverage-01",
      "slug": "swift-core-hardening-and-test-coverage",
      "title": "Swift 核心文本处理加固与 App 层异步测试补齐（Read-Aloud Quote / Quick Reply 称呼 / GoTo & 订阅批量单测）",
      "commit_sha": "37cefd7c45c5590d2f8189dbc331aa6273b546ed",
      "gate": "swift-only",
      "duration": "636.4s",
      "touches_ui": false,
      "summary": "Completed swift-core-hardening-and-test-coverage-01: (1) added balanced HTML quote-container stripping (stripQuotedHtmlContainers) for Gmail/Outlook/Yahoo/Apple Mail/Thunderbird/ProtonMail quote blocks in EmailReadAloudExtractor with malformed-HTML safety; (2) enhanced SmartReplyChipEngine.extractHumanGreetingName to strip whitelisted trailing parenthesized service suffixes (Calendar, 飞书日历, via ..., etc.) while keeping team/machine/unknown qualifiers conservative; (3) added GoToChordControllerTests covering routing, timeout disarm + cancellation non-interference, modifier keys, and Esc/unknown-key handling; (4) added SubscriptionBulkStoreTests covering batchArchiveSubscriptionSenders, batchUnsubscribeSubscriptionSenders, reentrancy lock, and createAutoArchiveRuleForSubscriptionSender over a local Unix-socket mock RPC server. Verified with bash scripts/check-file-lines.sh (461 files OK) and bash scripts/test-all.sh --swift-only (400/400 Swift tests passed). Committed 261f70b7dff924ceeacac7e72f2ef7a4ab92419f and verified git bundle swift-core-hardening-and-test-coverage-01.bundle.",
      "ui_qa_views": []
    },
    {
      "id": "email-action-tasks-and-reminders-01",
      "slug": "email-action-tasks-and-reminders",
      "title": "邮件待办提取、交互式任务清单与原生 Apple Reminders 桥接（Email Action Checklist & Apple Reminders Bridge）",
      "commit_sha": "955a5b3080d60a471a6889a4d36a2ad420723a94",
      "gate": "swift-only",
      "duration": "1048.3s",
      "touches_ui": true,
      "summary": "Implemented Email Action Checklist & Apple Reminders Bridge (email-action-tasks-and-reminders-01) strictly within the 7 owned_paths: 0ms deterministic EN/ZH action item extractor with quote/signature stripping, OTP/promotion/newsletter/draft/automated suppression, due-date hint parsing, Markdown checklist export with plume://message/<id> deep links, thread-safe PLUME_HOME/--demo-isolated EmailActionTaskStore, 100% EN/ZH-Hans L10n parity table, EventKit AppleRemindersBridge (with --demo simulation and TCC Info.plist safety guard), compact Atelier EmailActionTasksCardView, and MessageDetailView integration (+14 lines). Verified with check-file-lines.sh (471 files OK), test-all.sh --swift-only (406 passed, 0 failures), fast app build/install, Zero-Hijack UI captures in EN Light (decision-gate ui-qa PASS, visual_craft=3.175) and ZH-Hans Dark (decision-gate ui-qa PASS, visual_craft=3.391), background Reminders interaction test, and verified git bundle export.",
      "ui_qa_views": [
        "--view unified_inbox --lang en --appearance light",
        "--view unified_inbox --lang zh-Hans --appearance dark"
      ]
    },
    {
      "id": "cli-drafts-and-batch-triage-01",
      "slug": "cli-drafts-and-batch-triage",
      "title": "`plume` CLI 草稿管理、安全批量分拣与自然语言稍后提醒（`plume drafts` / `plume batch` / Human-Friendly `snooze` & `followup`）",
      "commit_sha": "b7a3bfd10470661f095d1c8a695c365e89ad757a",
      "gate": "rust-only+clippy",
      "duration": "873.9s",
      "touches_ui": false,
      "summary": "Implemented `plume drafts` (`list`, `save`), `plume batch` (`archive`, `mark-read`, `mark-unread`, `star`, `unstar`, `delete`, `move`, `label` with `--query`/`--smart`/`--ids` mutual exclusion, `--limit` 50 default / 200 hard cap, `--dry-run`, and `--yes` delete guard), and deterministic `parse_time_spec`/`resolve_target_timestamp` for human-friendly `plume snooze` (`--in`/`--until`) and `plume followup` (`--in`/`--at`) while keeping `--until-ts`/`--at-ts` 100% backward compatible. Verified with `scripts/check-file-lines.sh` (471 files OK), `scripts/test-all.sh --rust-only` (443 passed, 0 failed), `cargo clippy --workspace --all-targets -- -D warnings` (0 warnings), and verified git bundle export `cli-drafts-and-batch-triage-01.bundle`.",
      "ui_qa_views": []
    },
    {
      "id": "contacts-and-vip-directory-01",
      "slug": "contacts-and-vip-directory",
      "title": "原生联系人与 VIP 通讯录管理中心（Contacts & VIP Directory + vCard/CSV Portability）",
      "commit_sha": "8ea2d6747d3cf0decb21fc1aeae0764d07db916c",
      "gate": "swift-only",
      "duration": "1487.5s",
      "touches_ui": true,
      "summary": "Completed contacts-and-vip-directory-01 strictly within the 6 owned paths via TDD: implemented DirectoryContactRecord merging, search/filter/sort, and zero-dependency RFC 6350/3.0 vCard & RFC 4180 CSV portability codecs (with formula-injection neutralization and strict email validation) in ContactsDirectoryModels.swift; added 100% EN/ZH-Hans parity dictionary in ContactsDirectoryL10n.swift; extended ContactAutocompleteStore.swift with thread-safe manual upsert, remove, batch import, and isolated --demo seeding; added the Settings > Accounts summary card in SettingsView+Accounts.swift and the Atelier ContactsDirectorySheetView.swift modal (inline Add/Edit Contact/VIP, VIP toggle via AppStore.toggleSenderVip, Pin/Remove, Compose, Filter mail, and NSOpenPanel/NSSavePanel .vcf/.csv import/export); verified with ContactsDirectoryTests (6 tests), full Swift suite (405/405 passing), check-file-lines.sh (471 files OK), Zero-Hijack UI QA via decision-gate ui-qa (PASS on EN Light & ZH-Hans Dark Settings and Directory Sheet), and exported verified git bundle at /Users/jiabinfeng/.gemini/antigravity/brain/046da76a-a7dc-424e-85fe-f49f8ccda01b/scratch/bundles/contacts-and-vip-directory-01.bundle.",
      "ui_qa_views": [
        "--open-settings accounts --lang en --appearance light",
        "--open-settings accounts --lang zh-Hans --appearance dark"
      ]
    }
  ],
  "blacklist": [
    {
      "id": "compose-smart-send-later-01",
      "title": "写信自然语言智能定时发送与非工作时段提醒（Smart Send Later）",
      "reason": "WorkerError: failed to resolve workspace for agent: failed to replay uncommitted changes into worktree file:///Users/jiabinfeng/.gemini/antigravity/worktrees/046da76a-a7dc-424e-85fe-f49f8ccda01b/workflow-self-92e456be: failed to apply stage",
      "at": "2026-12-31T15:15:18+08:00"
    },
    {
      "id": "compose-reply-context-drawer-01",
      "title": "写信窗口可折叠原邮件参考抽屉与一键摘录引用（Compose Reply Context Drawer）",
      "reason": "WorkerError: failed to resolve workspace for agent: failed to replay uncommitted changes into worktree file:///Users/jiabinfeng/.gemini/antigravity/worktrees/046da76a-a7dc-424e-85fe-f49f8ccda01b/workflow-self-096c2f5b: failed to apply stage",
      "at": "2026-12-31T15:47:33+08:00"
    },
    {
      "id": "mcp-workflows-and-demo-seed-hardening-01",
      "title": "MCP 工作流参数补全与 Rust Demo 样本库加固（offset/html_body/references + 长文与高危附件样本）",
      "reason": "WorkerError: failed to resolve workspace for agent: failed to replay uncommitted changes into worktree file:///Users/jiabinfeng/.gemini/antigravity/worktrees/046da76a-a7dc-424e-85fe-f49f8ccda01b/workflow-self-e8ac8fb5: failed to apply stage",
      "at": "2026-12-31T16:47:02+08:00"
    }
  ],
  "ui_qa_deferred": [],
  "closing_cleanup_queue": [],
  "rounds": [
    {
      "round": 1,
      "kind": "round",
      "count": 3,
      "visual_qa": "累计满 3 票 UI 改动后自动触发批量快检",
      "delivered_total": 3,
      "at": "2026-12-31T15:15:17+08:00"
    },
    {
      "round": 2,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: 4/4 PASS (Zero-Hijack, decision-gate ui-qa): unified_inbox_en_light.png PASS 3.28/4 (exit 0); unified_inbox_zh_dark.png PASS 3.33/4 (exit 0); settings_general_en_light.png PASS 3.2",
      "delivered_total": 6,
      "at": "2026-12-31T15:28:39+08:00"
    },
    {
      "round": 3,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: Batch #2 Zero-Hijack UI QA — 4/4 captures PASS (exit_code=0, 0 fail_reasons, 0 warn_reasons):\n- dark_en_unified_inbox.png (--demo --lang en --appearance dark --view unified_inbox):",
      "delivered_total": 9,
      "at": "2026-12-31T15:51:29+08:00"
    },
    {
      "round": 4,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: 4/4 Zero-Hijack screenshots PASSED ui-qa (exit_code=0, no fail/warn reasons): settings_general_en_light.png (--open-settings general --lang en --appearance light): PASS, visual_cra",
      "delivered_total": 12,
      "at": "2026-12-31T16:17:21+08:00"
    },
    {
      "round": 5,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: 4/4 Zero-Hijack screenshots PASSED ui-qa (exit_code=0, no fail/warn reasons): settings_general_en_light.png (--open-settings general --lang en --appearance light): PASS, visual_cra",
      "delivered_total": 15,
      "at": "2026-12-31T16:33:18+08:00"
    },
    {
      "round": 6,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: UI QA 异常跳过: agent \"ca174edf-fd50-4a6c-ba53-c075bd4f0aa5\": the agent ended without calling finish",
      "delivered_total": 18,
      "at": "2026-12-31T16:51:06+08:00"
    },
    {
      "round": 7,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: UI QA 异常跳过: agent \"ca174edf-fd50-4a6c-ba53-c075bd4f0aa5\": the agent ended without calling finish",
      "delivered_total": 21,
      "at": "2026-12-31T17:07:45+08:00"
    },
    {
      "round": 8,
      "kind": "partial",
      "count": 1,
      "visual_qa": "收官前余量补发",
      "delivered_total": 22,
      "at": "2026-12-31T17:18:24+08:00"
    }
  ],
  "cleanup_batches_done": 3,
  "ui_since_last_qa": 0,
  "pending_round_items": [],
  "recent_ui_tickets": []
}
LEDGER_STATE_END -->

## 当前状态
- **演化分支**：`auto-evolve/20261231`
- **基准分支**：`main`
- **启动时间**：`2026-12-31T14:52:00+08:00`
- **最近完成轮次**：`8`
- **已交付项数**：`22`
- **已剥离黑名单项数**：`3`
- **延迟视觉验收队列数**：`0`
- **待收官清零挂账数**：`0`

## 已交付的功能
| # | ID | 标题 | Commit | 门禁 | 耗时 | 说明 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `keyboard-goto-chords-and-hud-01` | Gmail/Superhuman 风格 `G` 双键极速跳转和弦与底部浮动键帽 HUD | `2e4c3e6d` | swift-only | 530.0s | 完成单票 keyboard-goto-chords-and-hud-01：实现 Gmail/Superhuman 风格 G 双键极速跳转和弦模型与纯值状态机（覆盖 13 个目标：i/r/f/z/o/s/c/d/t/a/u/m/,）、独立 EN/ZH-Hans 双语词典 GoToChordL10n、ShortcutsCatalog 导航组 `G` + `…` 条目、GoToChordControll |
| 2 | `cli-doctor-diagnostics-01` | `plume doctor` 全栈引擎、权限、同步与存储诊断 CLI | `d593767e` | rust-only+clippy | 788.5s | Implemented `plume doctor [--strict] [--data-dir <PATH>]` (plus global `--json`, `--socket`, `--url`, `--token-file` support) in `crates/plume-cli` under `#![forbid(unsafe_code)]`, covering all 8 diag |
| 3 | `spotlight-search-integration-01` | macOS 原生 Spotlight（⌘Space）邮件索引集成与隐私设置面板 | `1b0aab37` | swift-only | 881.4s | Completed ticket spotlight-search-integration-01: implemented CoreSpotlight models (SpotlightIndexingPreferences, SpotlightSearchableRecord), EN/ZH-Hans L10n dictionary (SpotlightIndexingL10n), Spotli |
| 4 | `local-inbox-insights-dashboard-01` | 本地收件箱效能与通信洞察面板（Local Inbox Insights Dashboard） | `8090e4b0` | full+clippy | 612.7s | Implemented the end-to-end Local Inbox Insights Dashboard across Rust (plume-core domain types, plume-protocol params, plume-store single-pass SQLite aggregation excluding drafts/trash, plume-daemon i |
| 5 | `mcp-server-agent-workflows-01` | MCP Server 2.0：原生 Prompts、安全草稿起草与会话/标签/附件/简报 Agent 工作流 | `2d439cdb` | rust-only+clippy | 539.9s | Implemented MCP Server 2.0 in plume-cli: added native `prompts/list` and `prompts/get` protocol support (`capabilities.prompts.listChanged = false`) with 4 parameterized prompts (`morning_briefing`, ` |
| 6 | `email-read-aloud-tts-01` | 原生邮件朗读助手（Native Read-Aloud TTS Player） | `491677fe` | swift-only | 976.7s | Completed ticket email-read-aloud-tts-01 (Native Email Read-Aloud TTS Player) end-to-end with pure Apple AVFoundation + SwiftUI, deterministic HTML/quote/signature/URL extraction, EN/ZH auto-detection |
| 7 | `cli-watch-filters-and-hooks-01` | `plume watch` 实时事件筛选、等待模式（`--once`/`--timeout-secs`）与本地命令钩子（`--exec`） | `ca6abbc0` | rust-only+clippy | 785.1s | Completed cli-watch-filters-and-hooks-01 via TDD: extended `plume watch` CLI flags and `ExitCode::Timeout = 124`, implemented `EventMeta`/`WatchMatcher` filtering (`--event`, `--account`, `--from`, `- |
| 8 | `quick-reply-smart-chips-01` | 快速回复条智能短回复胶囊（0ms 中英双语意图感知 + 1 键填入 + 自动过滤通知/验证码） | `4aced8ca` | swift-only | 1047.4s | Completed quick-reply-smart-chips-01 via TDD: implemented zero-latency EN/ZH SmartReplyChipEngine (automated/OTP/newsletter/promotion/draft/Sent/Trash/self suppression, CJK/EN language detection, 5-wa |
| 9 | `command-palette-live-jump-01` | `⌘K` 命令面板实时跳转：FTS5 邮件直达、标签/保存视图、前缀筛选与 MRU 最近命令 | `94cfd489` | swift-only | 1269.4s | 完成 command-palette-live-jump-01：实现 >/#/@ 前缀作用域解析与交互式作用域芯片条、0ms 本地+160ms 防抖 FTS5 邮件直达与去重合并、自定义颜色标签与保存视图直达、5 条上限且严格隔离 --demo 持久化的 MRU 最近命令分区，以及 EN/ZH-Hans 100% 键对齐；所有 343 个 Swift 测试、文件行数红线、本地调试版构建及 Zero |
| 10 | `customizable-swipe-triage-actions-01` | 邮件列表自定义触控板滑动分拣手势与防误触设置（Customizable Swipe Triage） | `841d03ca` | swift-only | 971.5s | 已完成单票 customizable-swipe-triage-actions-01：新增 SwipeTriageModels 与 SwipeTriageL10n（9 种动作、主/次去重与 .none 过滤、UserDefaults 持久化与 --demo 内存隔离、EN/ZH-Hans 100% 键对齐）；在设置→通用中新增 SwipeGestureSettingsSectionView（含双向 |
| 11 | `reader-outline-and-reading-time-01` | 长邮件智能大纲目录与阅读时长估算（Smart Reader Outline & Reading Time） | `79bd8bec` | swift-only | 885.3s | 完成单票 reader-outline-and-reading-time-01：实现零依赖中英混合阅读时长估算与 HTML/纯文本章节大纲提取（ReaderOutlineModels.swift）、100% 键对齐双语本地化与胶囊文案（ReaderOutlineL10n.swift）、Atelier 风格大纲 Popover（ReaderOutlinePopoverView.swift）、阅读区胶 |
| 12 | `attachment-safety-guard-01` | 附件安全风险体检与高危打开防护（Attachment Safety Guard & Risk Badges） | `19576567` | swift-only | 1232.4s | Implemented offline attachment safety risk inspection, EN/ZH-Hans localization, Atelier risk badges/banners, and high-risk open confirmation alerts across message detail and Attachments Hub, verified  |
| 13 | `cli-workflow-and-insights-commands-01` | `plume` CLI 会话脉络、标签、规则与效能洞察子命令（`plume thread` / `labels` / `rules` / `insights`） | `34a02dce` | rust-only+clippy | 690.9s | Implemented `plume thread`, `plume labels` (`list`/`create`/`delete`/`set`), `plume rules` (`list`/`run`), and `plume insights` in `crates/plume-cli/src/workflow_cmds.rs`, wired them in `commands.rs`  |
| 14 | `subscription-hub-bulk-cleanup-01` | 订阅中心搜索、噪音频次排序与批量清理工作台（Subscription Hub Search, Noise Sort & Bulk Cleanup） | `ad0b1c29` | swift-only | 1049.1s | 已完成单票 subscription-hub-bulk-cleanup-01：在 PlumeModels 新增 SubscriptionBulkCleanupModels（5 种排序、噪音分级、多词搜索过滤、批量统计与自动归档规则构造/去重）与 EN/ZH 100% 对齐词典 SubscriptionBulkCleanupL10n；在 AppStore+SubscriptionBulk 实现批量归 |
| 15 | `cli-doctor-watch-hardening-01` | CLI 诊断模块化与 Watch 钩子并发限流加固（Doctor Submodule Split, Remote HTTP Tests & Watch Hook Semaphore） | `d2919ce1` | rust-only+clippy | 573.8s | 已完成单票 `cli-doctor-watch-hardening-01` 交付：将 `crates/plume-cli/src/doctor.rs`（788 行）拆分为 `crates/plume-cli/src/doctor/{mod.rs,checks.rs,tests.rs}`（分别 408 / 344 / 402 行）并保留 `#![forbid(unsafe_code)]` 与既有 ` |
| 16 | `smart-rules-templates-and-portability-01` | 智能规则精选模板库与 JSON 导入/导出（Smart Mail Rules Templates Gallery & JSON Import/Export） | `bf8c8da6` | swift-only | 1122.5s | Implemented Smart Mail Rules Templates Gallery & JSON Import/Export (ticket smart-rules-templates-and-portability-01): added 6 curated non-destructive deterministic rule templates, canonical MailRuleS |
| 17 | `saved-views-editor-and-search-history-01` | 已保存智能视图编辑与搜索历史建议浮层（Saved Views Editor & Recent Search History） | `39e768ff` | swift-only | 1429.9s | Completed ticket saved-views-editor-and-search-history-01: implemented RecentSearchEntry/RecentSearchHistoryStore (12-item case-insensitive MRU + UserDefaults/demo isolation), QuickSearchOperatorPrese |
| 18 | `sidebar-layout-and-attachment-safety-polish-01` | 侧边栏底部防遮挡排版修复与附件中心安全徽章/本地化补齐（Sidebar Footer Clip Fix & Attachment Safety Row Polish） | `72f9075d` | swift-only | 925.0s | Completed sidebar-layout-and-attachment-safety-polish-01: replaced SidebarView bottom safeAreaInset + ultraThinMaterial with a VStack(spacing: 0) layout clipping the ScrollView above an opaque palette |
| 19 | `swift-core-hardening-and-test-coverage-01` | Swift 核心文本处理加固与 App 层异步测试补齐（Read-Aloud Quote / Quick Reply 称呼 / GoTo & 订阅批量单测） | `37cefd7c` | swift-only | 636.4s | Completed swift-core-hardening-and-test-coverage-01: (1) added balanced HTML quote-container stripping (stripQuotedHtmlContainers) for Gmail/Outlook/Yahoo/Apple Mail/Thunderbird/ProtonMail quote block |
| 20 | `email-action-tasks-and-reminders-01` | 邮件待办提取、交互式任务清单与原生 Apple Reminders 桥接（Email Action Checklist & Apple Reminders Bridge） | `955a5b30` | swift-only | 1048.3s | Implemented Email Action Checklist & Apple Reminders Bridge (email-action-tasks-and-reminders-01) strictly within the 7 owned_paths: 0ms deterministic EN/ZH action item extractor with quote/signature  |
| 21 | `cli-drafts-and-batch-triage-01` | `plume` CLI 草稿管理、安全批量分拣与自然语言稍后提醒（`plume drafts` / `plume batch` / Human-Friendly `snooze` & `followup`） | `b7a3bfd1` | rust-only+clippy | 873.9s | Implemented `plume drafts` (`list`, `save`), `plume batch` (`archive`, `mark-read`, `mark-unread`, `star`, `unstar`, `delete`, `move`, `label` with `--query`/`--smart`/`--ids` mutual exclusion, `--lim |
| 22 | `contacts-and-vip-directory-01` | 原生联系人与 VIP 通讯录管理中心（Contacts & VIP Directory + vCard/CSV Portability） | `8ea2d674` | swift-only | 1487.5s | Completed contacts-and-vip-directory-01 strictly within the 6 owned paths via TDD: implemented DirectoryContactRecord merging, search/filter/sort, and zero-dependency RFC 6350/3.0 vCard & RFC 4180 CSV |

## CLOSING_CLEANUP_QUEUE（待整理波/收官清零挂账）
（暂无）

## 已剥离黑名单
| ID | 标题 | 原因 | 时间 |
| --- | --- | --- | --- |
| `compose-smart-send-later-01` | 写信自然语言智能定时发送与非工作时段提醒（Smart Send Later） | WorkerError: failed to resolve workspace for agent: failed to replay uncommitted changes into worktree file:///Users/jiabinfeng/.gemini/antigravity/worktrees/046da76a-a7dc-424e-85fe-f49f8ccda01b/workflow-self-92e456be: f | `2026-12-31T15:15:18+08:00` |
| `compose-reply-context-drawer-01` | 写信窗口可折叠原邮件参考抽屉与一键摘录引用（Compose Reply Context Drawer） | WorkerError: failed to resolve workspace for agent: failed to replay uncommitted changes into worktree file:///Users/jiabinfeng/.gemini/antigravity/worktrees/046da76a-a7dc-424e-85fe-f49f8ccda01b/workflow-self-096c2f5b: f | `2026-12-31T15:47:33+08:00` |
| `mcp-workflows-and-demo-seed-hardening-01` | MCP 工作流参数补全与 Rust Demo 样本库加固（offset/html_body/references + 长文与高危附件样本） | WorkerError: failed to resolve workspace for agent: failed to replay uncommitted changes into worktree file:///Users/jiabinfeng/.gemini/antigravity/worktrees/046da76a-a7dc-424e-85fe-f49f8ccda01b/workflow-self-e8ac8fb5: f | `2026-12-31T16:47:02+08:00` |

## UI_QA_DEFERRED 延迟视觉验收队列
（暂无）

## 轮次验收与视觉评分日志
| 轮次 | 交付数 | 视觉快检 | 累计交付 | 时间 |
| --- | --- | --- | --- | --- |
| R1 | 3 | 累计满 3 票 UI 改动后自动触发批量快检 | 3 | `2026-12-31T15:15:17+08:00` |
| R2 | 3 | PASS: 4/4 PASS (Zero-Hijack, decision-gate ui-qa): unified_inbox_en_light.png PASS 3.28/4 (exit 0); unified_inbox_zh_dark.png PASS 3.33/4 (exit 0); settings_gen | 6 | `2026-12-31T15:28:39+08:00` |
| R3 | 3 | PASS: Batch #2 Zero-Hijack UI QA — 4/4 captures PASS (exit_code=0, 0 fail_reasons, 0 warn_reasons): - dark_en_unified_inbox.png (--demo --lang en --appearance d | 9 | `2026-12-31T15:51:29+08:00` |
| R4 | 3 | PASS: 4/4 Zero-Hijack screenshots PASSED ui-qa (exit_code=0, no fail/warn reasons): settings_general_en_light.png (--open-settings general --lang en --appearanc | 12 | `2026-12-31T16:17:21+08:00` |
| R5 | 3 | PASS: 4/4 Zero-Hijack screenshots PASSED ui-qa (exit_code=0, no fail/warn reasons): settings_general_en_light.png (--open-settings general --lang en --appearanc | 15 | `2026-12-31T16:33:18+08:00` |
| R6 | 3 | MINOR: UI QA 异常跳过: agent "ca174edf-fd50-4a6c-ba53-c075bd4f0aa5": the agent ended without calling finish | 18 | `2026-12-31T16:51:06+08:00` |
| R7 | 3 | MINOR: UI QA 异常跳过: agent "ca174edf-fd50-4a6c-ba53-c075bd4f0aa5": the agent ended without calling finish | 21 | `2026-12-31T17:07:45+08:00` |
| R8 | 1 | 收官前余量补发 | 22 | `2026-12-31T17:18:24+08:00` |
