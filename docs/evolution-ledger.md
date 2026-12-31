# Plume Mail 自动进化账本 (Evolution Ledger)

🏁 **【31 票完好 Bundle 补捞与二次收官总览】**

- **分支**：`auto-evolve/20261231`
- **补捞结果**：成功合入 **31 / 31** 票 | 跳过（已被覆盖）`0` | 仍失败 `0`
- **分支累计交付**：**62** 项端到端功能（剩余黑名单 `0`）
- **最终 Release 门禁**：✅ PASS — cargo fmt + check-file-lines + test-all.sh + clippy + build-macos-app.sh --install (Release) 全部通过

### 本次补捞合入清单
1. `reader-thread-participants-radar-01` — **详情页会话参与者雷达：外部域名预警条与可交互参与者浮层** (`22764109` | `74.3s` | `swift-only`)
2. `tempmail-hub-otp-and-lifecycle-01` — **TempMail Hub 2.0：最新验证码 Hero 横幅、生命周期筛选、生成即复制与过期清理** (`408ee858` | `143.5s` | `swift-only`)
3. `compose-propose-meeting-times-01` — **写信窗口原生「提议会议时段」与双时区日程选择器** (`82290b80` | `155.4s` | `swift-only`)
4. `privacy-redacted-share-and-forward-01` — **隐私脱敏导出与安全转发（PII Redaction Studio）：本地敏感信息识别、打码预览与安全转发/复制** (`d47fdc01` | `143.5s` | `swift-only`)
5. `life-trackers-entities-hub-01` — **跨收件箱物流、行程与账单聚合中心（Packages, Trips & Bills Hub）** (`e30bb940` | `92.0s` | `swift-only`)
6. `inbox-triage-sprint-deck-01` — **极速收件箱清零冲刺模式（Inbox Zero Speed-Triage Deck）** (`7f3fd129` | `170.8s` | `swift-only`)
7. `calendar-invite-conflict-radar-01` — **日历邀请冲突雷达、日程迷你时间轴与一键冲突改期** (`4234b842` | `113.5s` | `swift-only`)
8. `rules-conflict-auditor-and-simulator-01` — **智能邮件规则冲突审计器与实时沙盒模拟器** (`082e12f3` | `83.7s` | `swift-only`)
9. `mcp-agent-dossier-rules-and-outbox-01` — **MCP 3.1：AI Agent 发件人档案、发件箱/规则审计、线程静音与 VIP 治理闭环** (`c4f5881a` | `184.7s` | `rust-only+clippy`)
10. `otp-vault-command-bar-01` — **验证码实时倒计时指挥台（OTP Vault）：最新有效码 Hero 卡片、复制后自动归档与过期批量清理** (`f33ad64f` | `144.8s` | `swift-only`)
11. `screener-domain-batch-and-rules-01` — **首次发件人筛选器 2.0：按域名分组批量筛选、智能意图标签与一键批量放行/归流/拦截** (`852da7d1` | `108.2s` | `swift-only`)
12. `focus-held-notifications-triage-01` — **专注模式「暂存通知分级收口与批量分拣」（Focus Catch-Up Triage）** (`5a68ee29` | `82.3s` | `swift-only`)
13. `ui-compose-audit-insights-polish-01` — **写信短语清理与 Demo 对齐、安全审计定位邮件及洞察高噪卡片响应式网格** (`ece056d3` | `32.4s` | `swift-only`)
14. `cli-stream-dedup-and-audit-rpc-01` — **CLI 事件流去重重构与 plume audit 接入守护进程批量安全审计 RPC** (`5116f0e7` | `201.0s` | `rust-only+clippy`)
15. `rag-window-parity-and-demo-clock-hardening-01` — **RAG 时间窗上限对齐（1..=8760）与 Demo 午夜边界时间戳加固** (`33ee5e19` | `84.4s` | `rust-only+clippy`)
16. `ask-inbox-sender-autocomplete-and-ledger-pagination-01` — **向收件箱提问联系人自动补全、可交互作用域芯片重跑与票据台账全量分页加载** (`95ca70c2` | `81.5s` | `swift-only`)
17. `daily-briefing-state-hydration-01` — **每日简报后端状态水合：BriefingItem 旗标同步与晨间行动台进度持久化** (`5ed5dc79` | `48.7s` | `full+clippy`)
18. `otp-sse-wait-and-clipboard-hardening-01` — **CLI OTP HTTP SSE --wait 传输与剪贴板子进程运行时测试加固** (`a8c795fe` | `13.0s` | `rust-only+clippy`)
19. `sender-dossier-full-mailbox-colleagues-01` — **发件人档案全邮箱同域同事发现：Rust 跨文件夹聚合查询与 Swift 关系引擎合并** (`d84e1d82` | `181.0s` | `full+clippy`)
20. `cli-ask-and-mcp-ops-test-parity-01` — **CLI plume ask 过滤边界与 MCP 3.0 工具/资源测试闭环加固** (`2345b848` | `61.1s` | `rust-only+clippy`)
21. `needs-reply-sla-triage-bar-01` — **待回复 SLA 分诊条与批量清理工作台（Needs Reply SLA & Triage Bar）** (`caaf4147` | `211.1s` | `full+clippy`)
22. `contacts-frequent-senders-and-domain-groups-01` — **通讯录 2.0：高频未收录发件人发现与同域批量 VIP 提权（Contacts Frequent Senders & Domain Groups）** (`218a2efd` | `98.7s` | `swift-only`)
23. `cli-export-markdown-and-notes-01` — **CLI 知识库沉淀导出：plume export --format markdown（YAML Frontmatter、HTML→Markdown、引用清洗与会话合并）** (`77858b87` | `14.8s` | `rust-only+clippy`)
24. `drafts-readiness-and-triage-bar-01` — **草稿箱「就绪度分诊条」与批量陈旧草稿清理（Drafts Readiness & Stale Triage Bar）** (`96f8d091` | `179.5s` | `full+clippy`)
25. `compose-clarity-and-reading-coach-01` — **写信窗口「可读性与篇幅实时教练」与多端阅读时长估算（Compose Clarity & Reading Coach）** (`ee17f85a` | `100.8s` | `swift-only`)
26. `signature-studio-and-reply-defaults-01` — **设置页多签名工作室与「新邮件 vs 回复/转发」默认签名策略** (`094d15d0` | `84.1s` | `swift-only`)
27. `thread-timeline-filter-and-digest-01` — **会话时间轴 2.0：未读/附件/参与者筛选、线程内检索与 Markdown 纪要复制** (`61842b86` | `85.2s` | `swift-only`)
28. `mcp-automation-and-offline-ops-01` — **MCP 3.4：自动化规则、归档保留策略与离线队列运维闭环** (`1b8b7c80` | `106.7s` | `rust-only+clippy`)
29. `compose-attachment-budget-and-safety-bar-01` — **写信窗口「附件体积预算仪表条、敏感后缀预警与快速管理」** (`2b5d6485` | `165.7s` | `swift-only`)
30. `cli-attachments-and-receipts-ops-01` — **CLI 附件检索、批量安全下载与票据报销导出（plume attachments）** (`e9325a0b` | `16.4s` | `rust-only+clippy`)
31. `compose-identity-mismatch-guard-01` — **写信窗口「发件身份自动匹配与外部域防误发横幅」** (`2fc7b5b3` | `107.1s` | `swift-only`)

### 二次收官记录
- 二次终审第 1 轮检出 2 项，启动定向修复
- 二次终审第 2 轮零问题通过
- README 双语同步完成: 已同步更新 README.md 与 README_zh.md（各 316 行，章节标题与条目行号严格对齐），凝练补充了本次 31 项补捞合入的高价值能力，包括：原生界面新能力（极速收件箱清零冲刺、首次发件人筛选器 2.0、待回复 SLA 与草稿就绪度分诊条、专注模式暂存通知分级收口、会话时间轴 2.0 与参与者雷达、全
- 最终 Release 门禁 (PASS): cargo fmt + check-file-lines + test-all.sh + clippy + build-macos-app.sh --install (Release) 全部通过

<!-- LEDGER_STATE_START
{
  "branch": "auto-evolve/20261231",
  "base_branch": "main",
  "started_at": "2026-12-31T20:11:17+08:00",
  "last_completed_round": 11,
  "delivered": [
    {
      "id": "mcp-cli-agent-inbox-ops-01",
      "slug": "mcp-cli-agent-inbox-ops",
      "title": "MCP & CLI 3.0：接入本地 RAG 问答、首次发件人筛选、订阅治理与同步健康",
      "commit_sha": "d9c6b14c656e7fc903f549a1ef6cd1f2fea208d5",
      "gate": "rust-only+clippy",
      "duration": "648.9s",
      "touches_ui": false,
      "summary": "Implemented MCP & CLI 3.0 inbox operations in crates/plume-cli: added 5 read-only MCP tools (plume_ask_inbox, plume_list_screener_pending, plume_list_subscriptions, plume_sync_health, plume_inbox_insights), 2 triage MCP tools gated by --allow-triage (plume_decide_screener, plume_archive_subscription), 3 read-only MCP resources (plume://screener/pending, plume://subscriptions, plume://sync/health), and first-class CLI subcommands (plume ask, plume screener pending|decide, plume subscriptions list|archive, plume health) with --json and human formatters. Verified check-file-lines.sh, cargo test -p plume-cli (78 unit + 3 archive_backup + 7 archive_export), cargo clippy -p plume-cli --all-targets -- -D warnings, and exported/verified git bundle at scratch/bundles/mcp-cli-agent-inbox-ops-01.bundle.",
      "ui_qa_views": []
    },
    {
      "id": "subscription-newsletter-feed-reader-01",
      "slug": "subscription-newsletter-feed-reader",
      "title": "订阅阅读流（Newsletter Feed Reader）：HEY 风格沉浸式单栏长文阅读与一键清零",
      "commit_sha": "cf03ae1eca9ea94df0e0d15d51d634e1497bfd4a",
      "gate": "swift-only",
      "duration": "388.3s",
      "touches_ui": true,
      "summary": "Implemented Newsletter Reading Feed (subscription-newsletter-feed-reader-01): pure-Swift SubscriptionFeedEngine and 100% EN/ZH-Hans parity SubscriptionFeedL10n, store-scoped @Observable SubscriptionFeedController querying category:newsletters with subscription fallback and lazy full-body expansion via readMessage(id:allowRemote:), HEY-style single-column SubscriptionFeedView + sidebar source panel + Manage|Feed mode switcher in SubscriptionHubView and SubscriptionHubView+Detail. Verified check-file-lines.sh (494 files OK), Swift build across PlumeModels/PlumeApp/Tests, all 6 tests in SubscriptionFeedEngineTests passing, committed to isolated branch, and exported/verified git bundle.",
      "ui_qa_views": [
        "--view subscriptions"
      ]
    },
    {
      "id": "attachments-receipt-expense-ledger-01",
      "slug": "attachments-receipt-expense-ledger",
      "title": "附件与票据中心「票据报销台账」与标准化报销包导出",
      "commit_sha": "d7025ab94feafdf94e22251573205ecbdd1e0bc6",
      "gate": "swift-only",
      "duration": "668.9s",
      "touches_ui": true,
      "summary": "完成附件与票据中心「票据报销台账」与标准化报销包导出功能：实现纯本地解析引擎 ReceiptExpenseLedgerEngine（候选票据识别、商户/日期/多币种含逗号小数金额/分类提取、周期筛选与多币种汇总、RFC 4180 CSV 防公式注入与 UTF-8 BOM、Markdown 报销表、路径穿越安全且 APFS 大小写无关去重的标准化命名、--demo 隔离的 ReceiptLedgerOverrideStore）、100% EN/ZH 键与占位符对齐的 ReceiptExpenseLedgerL10n、台账弹窗 ReceiptExpenseLedgerSheetView（含行内编辑、复制 Markdown、导出 CSV 及可取消的报销包导出与访达定位）以及 AttachmentsHubView header 入口接线与 7 项 ReceiptExpenseLedgerTests 单元测试。",
      "ui_qa_views": [
        "--view attachments"
      ]
    },
    {
      "id": "followup-radar-and-nudge-01",
      "slug": "followup-radar-and-nudge",
      "title": "跟进雷达分诊条、逾期紧迫度排序与一键礼貌跟进工作流",
      "commit_sha": "c76659b48d0aa50e8a5405fc883a26899dc9817b",
      "gate": "full+clippy",
      "duration": "679.3s",
      "touches_ui": true,
      "summary": "Implemented followup-radar-and-nudge-01 end-to-end with TDD: added pure FollowUpRadarEngine and FollowUpRadarL10n (100% EN/ZH key and placeholder parity), built Atelier FollowUpRadarBarView with live Overdue/Due Today/Upcoming/All filter pills, Most Urgent vs. Newest sort toggle, one-click polite Nudge split button (Gentle/Direct/Check-in tones opening pre-filled Compose), +2d/+1w deadline extensions, and Done dismiss wiring in MessageListView and MessageListView+Actions context menus, enriched Rust demo seed data in messages_extra.rs, verified 7/7 FollowUpRadarEngineTests, 30/30 plume-daemon demo tests, zero-warning clippy, and file-line redlines, and exported verified git bundle.",
      "ui_qa_views": [
        "--view follow_up"
      ]
    },
    {
      "id": "rag-time-window-and-daemon-ops-01",
      "slug": "rag-time-window-and-daemon-ops",
      "title": "本地 RAG 时间窗与发件人精准检索升级（Rust 引擎 + MCP/CLI 闭环）",
      "commit_sha": "06b1476a4a9fc9dc21df5dcf751b566be4866b75",
      "gate": "rust-only+clippy",
      "duration": "354.9s",
      "touches_ui": false,
      "summary": "Implemented daemon-side scoped local RAG filtering (window_hours, sender, vip_only, has_attachment) end-to-end across plume-protocol, plume-store SQLite FTS5/fallback queries, plume-daemon ai.ask_inbox RPC, and plume-cli/MCP plume_ask_inbox. All file-size checks, clippy checks (-D warnings), targeted Rust unit tests, and isolated git bundle verification passed.",
      "ui_qa_views": []
    },
    {
      "id": "cli-security-privacy-audit-01",
      "slug": "cli-security-privacy-audit",
      "title": "CLI 本地安全、隐私追踪审计报告与域名策略管理（plume audit / plume security）",
      "commit_sha": "37e872675289275451eadaee0e566228aa1d909e",
      "gate": "rust-only+clippy",
      "duration": "440.8s",
      "touches_ui": false,
      "summary": "Implemented `plume audit` (local inbox security, phishing & tracker privacy audit report with text/markdown/JSON output, deterministic A-F grading, and `--fail-on-high` exit gating) and `plume security list|set|delete` (domain trust policy management with strict domain validation/normalization) in `crates/plume-cli`. Verified file-line compliance (`scripts/check-file-lines.sh`), `cargo test -p plume-cli` (87 unit tests + 10 integration tests passing), `cargo clippy -p plume-cli --all-targets -- -D warnings`, and exported verified git bundle `cli-security-privacy-audit-01.bundle`.",
      "ui_qa_views": []
    },
    {
      "id": "ask-inbox-scoped-rag-filters-01",
      "slug": "ask-inbox-scoped-rag-filters",
      "title": "向收件箱提问 2.0：作用域筛选条（时间窗 / VIP / 附件 / 发件人）与最近提问历史",
      "commit_sha": "f1802489c960891124c9b7c25f365d576bc4246d",
      "gate": "swift-only",
      "duration": "435.0s",
      "touches_ui": true,
      "summary": "已完成单票 ask-inbox-scoped-rag-filters-01（向收件箱提问 2.0：作用域筛选条与最近提问历史），提交 15f88933a28d4ab7c547f68a636569124aee6d8b 并导出验证通过 git bundle（/Users/jiabinfeng/.gemini/antigravity/brain/a3f9d314-3248-4b0d-b4b4-227e9ef71fa2/scratch/bundles/ask-inbox-scoped-rag-filters-01.bundle）。实现包含：(1) PlumeModels 中新增 AskInboxTimeWindow、AskInboxScopeFilter、AskInboxHistoryEntry、AskInboxHistoryStore（8 条去重环形历史与 --demo 内存隔离及双语演示数据）与 AskInboxScopeL10n（100% EN/ZH-Hans 键与占位符对齐）；(2) PlumeClient+AI 扩展 aiAskInbox 向后兼容可选参数 window_hours/sender/vip_only/has_attachment；(3) AskInboxScopeController 与 AppStore+AIAndTranslation 接线；(4) AskInboxScopeBarView 与 InboxBriefingSheet+AskInbox 实现时间窗/VIP/有附件/发件人筛选条、回答来源范围徽章及一键重跑最近提问条。验证结果：check-file-lines.sh 通过（511 文件，全部新增/修改文件 <= 665 行），AskInboxScopeTests 6/6 通过，swift build 零错误零警告完成。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "compose-slash-snippets-and-variables-01",
      "slug": "compose-slash-snippets-and-variables",
      "title": "写信窗口 `/` 斜杠短语即时补全与交互式模板变量填充器",
      "commit_sha": "4dc71c1bec76f6f3f61d80636a96a72381630e69",
      "gate": "swift-only",
      "duration": "557.0s",
      "touches_ui": true,
      "summary": "完成写信窗口 `/` 斜杠短语即时补全与交互式模板变量填充器：新增纯 Swift 引擎 ComposeSnippetEngine 与 EN/ZH-Hans 100% 键对齐文案表 ComposeSnippetL10n（含 --demo 富变量演示模板）、SwiftUI 浮动条 ComposeSlashSnippetBarView（斜杠建议列表、变量填充栏、未填充占位符琥珀色警示胶囊），完成 ComposeWindowView 最小集成及 8 项 ComposeSnippetEngineTests 单元测试，并通过 swift build 与 check-file-lines.sh 检查，已提交并导出验证隔离 git bundle。",
      "ui_qa_views": [
        "--open-compose"
      ]
    },
    {
      "id": "snoozed-queue-timeline-and-reschedule-01",
      "slug": "snoozed-queue-timeline-and-reschedule",
      "title": "稍后提醒视图「唤醒时间轴分诊条」与一键提前唤醒 / 顺延调度",
      "commit_sha": "f5a7fcfd620f759bc399a93df564fb6470fbacd3",
      "gate": "full+clippy",
      "duration": "662.1s",
      "touches_ui": true,
      "summary": "Implemented the Snoozed Queue Wake-Up Timeline bar, deterministic bucketing/sorting/reschedule engine, EN/ZH-Hans L10n parity table, list & row context-menu wiring, enriched 3-bucket --demo snoozed fixtures, and unit tests; verified file-line limits, Swift tests (6/6), Swift build, cargo clippy, cargo demo tests (31/31), commit, and isolated git bundle export.",
      "ui_qa_views": [
        "--view snoozed"
      ]
    },
    {
      "id": "privacy-security-audit-center-01",
      "slug": "privacy-security-audit-center",
      "title": "隐私与安全审计中心：守护进程批量安全扫描 RPC 与设置页安全体检卡",
      "commit_sha": "0d8ca6f332009881bd1adeae66edaf5aa66c1caf",
      "gate": "full+clippy",
      "duration": "475.7s",
      "touches_ui": true,
      "summary": "Implemented the Privacy & Security Audit Center end-to-end: added deterministic audit types and scoring in plume-core, SecurityAuditInboxParams in plume-protocol, single-pass SQLite batch scanner audit_inbox_security in plume-store (evaluating domain trust policies, Punycode/homograph domains, SPF/DKIM/DMARC failures, Reply-To mismatches, stored high-risk flags, and tracker totals), and the security.audit_inbox RPC handler in plume-daemon. Added Swift models, Markdown report formatter, 100%-parity EN/ZH-Hans localization, PlumeAPIClient.auditInboxSecurity, and SecurityAuditCardView integrated at the top of Settings -> Privacy (PrivacyPolicyDashboardView) with Grade A-F badge, 4-metric strip, severity filters, 1-click inline domain trust remediation, Rescan, and Copy Markdown Report. Verified via check-file-lines.sh (522 files OK), Rust clippy (-D warnings, 0 warnings), 6 Rust audit unit tests, 3 Swift SecurityAuditTests, and PlumeApp build; exported and verified bundle privacy-security-audit-center-01.bundle.",
      "ui_qa_views": [
        "--open-settings privacy"
      ]
    },
    {
      "id": "sender-dossier-relationship-intel-01",
      "slug": "sender-dossier-relationship-intel",
      "title": "发件人速览卡片 2.0：同域同事图谱、往来节奏洞察与本地私密联系人备注",
      "commit_sha": "644cb5496b549f546e1647a1eeec63d6a6be01ce",
      "gate": "swift-only",
      "duration": "320.3s",
      "touches_ui": true,
      "summary": "Implemented Sender Dossier 2.0 (relationship cadence tiers, unread/attachment ratios, same-organization @domain colleague discovery with 1-click domain/colleague filtering, 1-click Markdown brief copy, and atomic local private sender notes with isolated --demo seeding). Verified with check-file-lines.sh (524 files OK), Swift compilation across PlumeModels/PlumeApp/Tests, 6/6 passing SenderRelationshipTests, and verified git bundle export.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "inbox-insights-actionable-digest-01",
      "slug": "inbox-insights-actionable-digest",
      "title": "收件箱洞察 2.0：健康分评级卡（A–F）、高噪发件人快捷治理与 Markdown/JSON 报告导出",
      "commit_sha": "363e396c083d95a8d140ba2d4b1386ba687ac95f",
      "gate": "swift-only",
      "duration": "480.8s",
      "touches_ui": true,
      "summary": "Implemented Inbox Insights 2.0 (inbox-insights-actionable-digest-01) via TDD on isolated branch cab5b5c11d9fe29b625856795eab4b5e7b66ac27 and exported verified git bundle from f5de1dba8a91aa67fc5c0db38caf27e18a03661b..HEAD. Added pure-Swift InboxInsightsDigestEngine (0-100 health score, A-F grading, 1-3 localized recommendations, noisy sender extraction/sorting, Markdown digest with pipe escaping, pretty-printed UTF-8 JSON export, sanitized filename generator), 100% EN/ZH-Hans placeholder-matched InboxInsightsDigestL10n, Atelier SwiftUI InboxInsightsDigestCardView (grade badge, Copy Markdown with 2s feedback, .md/.json NSSavePanel export with graceful cancel, noisy sender Filter + VIP toggle chips), minimal wiring in InboxInsightsSheetView (713 lines), and 7 unit tests in InboxInsightsDigestTests. Verified swift build, 10 passing InboxInsights* tests, and scripts/check-file-lines.sh (535 files OK).",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "cli-otp-wait-and-extract-01",
      "slug": "cli-otp-wait-and-extract",
      "title": "CLI OTP 2.0：plume otp 验证码过滤、裸码管道输出、剪贴板复制与实时等待（--wait）",
      "commit_sha": "c5848899b4d85a70894487d535788868e915dcc6",
      "gate": "rust-only+clippy",
      "duration": "500.3s",
      "touches_ui": false,
      "summary": "Implemented CLI OTP 2.0 (plume otp) with --service, --max-age, --latest, --raw, --copy, --wait, --fresh-only, --timeout, and --limit; added unit and mock-daemon tests; verified file-line limits, cargo test -p plume-cli, and clippy -D warnings; committed and exported verified git bundle.",
      "ui_qa_views": []
    },
    {
      "id": "mcp-security-privacy-and-tempmail-01",
      "slug": "mcp-security-privacy-and-tempmail",
      "title": "MCP 3.2：安全审计、隐私域名策略与临时邮箱（TempMail）Agent 工具集",
      "commit_sha": "171d00eb137b3093154b7c353cfa9a0074a4d94b",
      "gate": "rust-only+clippy",
      "duration": "300.2s",
      "touches_ui": false,
      "summary": "Implemented MCP 3.2 security audit, privacy domain policy, and TempMail agent tools and resources in crates/plume-cli/src/mcp/security_ops.rs with mock-backend unit tests in security_ops_tests.rs, minimal wiring in mod.rs/tools.rs, and updated tool/resource counts in tests.rs. All file-line checks, 110 plume-cli tests, and clippy (-D warnings) passed; commit 7cd27dde51284874b2c4ebe8c035ed0c2244e7ae exported and verified in mcp-security-privacy-and-tempmail-01.bundle.",
      "ui_qa_views": []
    },
    {
      "id": "daily-briefing-action-deck-01",
      "slug": "daily-briefing-action-deck",
      "title": "每日简报 2.0：可交互「晨间清零行动台」与 Markdown 导出",
      "commit_sha": "9f67b2ac4a85c8a05f1dfc3bfcf2acf1bbd78ded",
      "gate": "swift-only",
      "duration": "429.8s",
      "touches_ui": true,
      "summary": "Completed Daily Briefing 2.0 (Interactive Morning Catch-Up Action Deck & Markdown Export) via TDD: added pure-Swift `DailyBriefingActionEngine` (deduplicated progress, Hide Handled filtering, section batch targeting protecting high-urgency items, deterministic tomorrow 9:00 AM calculation, and bilingual Markdown export with `plume://message/<id>` deep links), added 100%-aligned EN/ZH-Hans `DailyBriefingActionL10n`, built `DailyBriefingHeroProgressBar`, `DailyBriefingSectionBatchBar`, `DailyBriefingActionRowView`, and `DailyBriefingDeckDispatch` in `DailyBriefingActionRowView.swift`, wired them into `InboxBriefingSheet.swift` (707 lines, under the 800-line redline), and verified with `check-file-lines.sh`, `swift build`, 6 passing unit tests in `DailyBriefingActionEngineTests`, and verified git bundle export.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "mcp-security-daemon-e2e-hardening-01",
      "slug": "mcp-security-daemon-e2e-hardening",
      "title": "MCP 3.2 安全审计与临时邮箱工具集真实守护进程端到端集成测试加固",
      "commit_sha": "a659203adac87f53134e9a8ae85ef90c05bf607a",
      "gate": "rust-only+clippy",
      "duration": "207.4s",
      "touches_ui": false,
      "summary": "Exposed CliRpcBackend publicly with CliRpcBackend::new in crates/plume-cli/src/mcp/mod.rs, added 5 live-daemon Unix-socket E2E integration tests in crates/plume-cli/tests/mcp_security_e2e.rs covering permission boundaries, security audit tool/resource, domain policy upsert/filter/delete roundtrip, tempmail list/create/read with body truncation, and multi-line serve_stdio NDJSON framing, aligned doc URI references, verified all tests/clippy/file-line checks pass with zero leftover temp dirs, and exported the verified git bundle.",
      "ui_qa_views": []
    },
    {
      "id": "compose-slash-keyboard-navigation-01",
      "slug": "compose-slash-keyboard-navigation",
      "title": "写信窗口斜杠短语建议栏键盘导航（↑/↓ 选择、Return/Tab 插入、Esc 收起）",
      "commit_sha": "3ecf715fd5b2b2851415c2f93ee5a86a28c9ade1",
      "gate": "swift-only",
      "duration": "386.1s",
      "touches_ui": true,
      "summary": "Completed compose-slash-keyboard-navigation-01 via TDD: added wrap-around selection index helpers (`clampedSelectionIndex`, `moveSelectionIndex`, `selectedTemplate`) to `ComposeSnippetEngine`, added EN/ZH-Hans `compose.slash.kbd_hint` localization to `ComposeSnippetL10n`, wired a scoped IME-safe `NSEvent` `.keyDown` monitor with active-row highlight, `↵` keycap indicator, hover sync, and header shortcut hint in `ComposeSlashSnippetBarView`, verified `check-file-lines.sh`, `swift build --package-path apple`, and all 11 `ComposeSnippetEngineTests` tests, and exported & verified `compose-slash-keyboard-navigation-01.bundle`.",
      "ui_qa_views": [
        "--open-compose"
      ]
    },
    {
      "id": "followup-radar-autoselect-and-feed-rich-html-01",
      "slug": "followup-radar-autoselect-and-feed-rich-html",
      "title": "跟进雷达自动聚焦逾期项与订阅阅读流内联富文本渲染",
      "commit_sha": "8c3dc07135fc7e7d37018fbf727e8d783b8e5bf9",
      "gate": "swift-only",
      "duration": "616.4s",
      "touches_ui": true,
      "summary": "完成票据 followup-radar-autoselect-and-feed-rich-html-01：实现 FollowUpRadarEngine.preferredInitialSelection 自动聚焦最紧急逾期/到期跟进项并补齐 FollowUpRadarL10n 与 FollowUpRadarBarView 快捷键提示及自动选中接线；实现 SubscriptionFeedBodyMode 与 resolvedRichHtml/hasRichHtmlBody 纯模型能力、SubscriptionFeedController 缓存、新建 SubscriptionFeedRichBodyView.swift（原生 WKWebView 阻断外链图片、浅深色适配、外链外部打开及 120...960pt 动态测高）并将 SubscriptionFeedView.swift 瘦身至 769 行。定向单测（15/15）与 check-file-lines.sh（544 文件）均通过，并已导出验证通过的隔离 git bundle。",
      "ui_qa_views": [
        "--view follow_up",
        "--view subscriptions"
      ]
    },
    {
      "id": "compose-footer-bar-responsive-layout-01",
      "slug": "compose-footer-bar-responsive-layout",
      "title": "写信窗口底部操作栏三档响应式紧凑布局优化",
      "commit_sha": "bcc97fc08ada9391f904637db18a5ff7797ff0ca",
      "gate": "swift-only",
      "duration": "465.9s",
      "touches_ui": true,
      "summary": "完成单票 compose-footer-bar-responsive-layout-01：在 PlumeModels 新增三档密度模型 ComposeFooterDensityTier（.regular / .compactSecondary / .compactAllSecondary）及确定性宽度预算 helper recommendedTier(...)，按 TDD 红绿循环补齐 ComposeFooterLayoutModeTests（5 个测试全部通过）；将 polishMenu(compact:)、translateMenu(compact:) 与 scheduleMenu(compact:) 参数化并补齐 .help / .accessibilityLabel，在 ComposeWindowView+Toolbar.swift 中以 ViewThatFits(in: .horizontal) 按三档密度渐进压缩次级操作（始终保留 Send 主按钮文字与图标）。已通过 check-file-lines.sh、PlumeApp 编译与定向 Swift 测试，并提交导出已验证的隔离 git bundle。",
      "ui_qa_views": [
        "--demo --open-compose --lang en --appearance dark",
        "--demo --open-compose --lang zh-Hans --appearance light"
      ]
    },
    {
      "id": "compose-preview-parser-and-snoozed-bar-polish-01",
      "slug": "compose-preview-parser-and-snoozed-bar-polish",
      "title": "写信实时预览解析器抽离加固与稍后提醒窄列分桶栏自动滚动抛光",
      "commit_sha": "4f69b3c4206b6fd4cee88f0358c5fff9c0f61da5",
      "gate": "swift-only",
      "duration": "335.9s",
      "touches_ui": true,
      "summary": "Completed ticket compose-preview-parser-and-snoozed-bar-polish-01: extracted pure-Swift ComposeMarkdownPreviewParser into PlumeModels with fixes for paragraph-to-ordered-list/horizontal-rule boundaries, #hashtag paragraph preservation, and fenced code block language capture; refactored ComposeMarkdownPreviewView to use the shared parser, display code language tags, and reset isWebViewReady on palette.isDark changes; wrapped SnoozedQueueBarView's narrow horizontal pill ScrollView in ScrollViewReader with reduced-motion-aware centering on filter appear/change; added 8 Swift Testing unit tests in ComposeMarkdownPreviewParserTests.swift; verified line limits, swift test (8/8 passed), swift build, commit, and bundle export.",
      "ui_qa_views": [
        "--demo --view snoozed --lang en --appearance light",
        "--demo --view snoozed --lang zh-Hans --appearance dark",
        "--demo --open-compose --lang en --appearance dark",
        "--demo --open-compose --lang zh-Hans --appearance light"
      ]
    },
    {
      "id": "storage-space-hogs-cleanup-01",
      "slug": "storage-space-hogs-cleanup",
      "title": "本地存储「空间大户分析器」与选择性缓存释放（Storage Space Hogs & Cache Eviction）",
      "commit_sha": "1a919580b88de89857c663c1ab4ced16b94b8d5a",
      "gate": "full+clippy",
      "duration": "628.0s",
      "touches_ui": true,
      "summary": "Implemented Local Storage Space Hogs Analyzer & Selective Cache Eviction end-to-end across Rust (plume-core, plume-protocol, plume-store, plume-daemon) and SwiftUI (PlumeModels, PlumeClient, StorageSpaceHogsCardView embedded in StorageAndSyncHealthView). Verified file-size limits (559 files OK), Rust unit tests (3/3 passed) covering ranking, account scoping, metadata-preserving eviction, and symlink/path-traversal safety, Rust clippy (-D warnings clean), Swift unit tests (4/4 passed) including EN/ZH-Hans L10n parity, PlumeApp target build, and verified git bundle export.",
      "ui_qa_views": [
        "--open-settings connection"
      ]
    },
    {
      "id": "command-palette-smart-actions-01",
      "slug": "command-palette-smart-actions",
      "title": "命令面板（⌘K）自然语言参数化动作引擎（Snooze / Follow-up / Label / Move / Compose 即时执行）",
      "commit_sha": "1043706459e6740410de6313eac8faadf2ee160c",
      "gate": "swift-only",
      "duration": "469.3s",
      "touches_ui": true,
      "summary": "完成命令面板（⌘K）自然语言参数化动作引擎与 UI 集成：在 PlumeModels 中新增零延迟中英双语解析器 CommandPaletteSmartActionEngine（支持 snooze/later/稍后/延后、followup/follow-up/remind/跟进/提醒、label/tag/标签、move/mv/移动、compose/mail/to/写信 五类意图，复用 SmartSnoozeParser、支持标签/文件夹/联系人模糊排序与直写邮箱回退、每意图最多 4 条、严格校验选中态与多选守卫）与 100% 键对齐的 CommandPaletteSmartActionL10n；在 PlumeApp 中新增 CommandPaletteView+SmartActions 并集成至 CommandPaletteView（.smartAction 置顶分组与一次性联系人预加载）及 CommandPaletteView+Items；编写并跑通 CommandPaletteSmartActionEngineTests 7 项单元测试及文件行数检查，已提交并导出验证通过的 git bundle。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "reader-outbound-link-inspector-01",
      "slug": "reader-outbound-link-inspector",
      "title": "阅读器外链安全审计与一键净化提取抽屉（Outbound Link Inspector & Clean-Copy Drawer）",
      "commit_sha": "43ae70b2a6da5b7dfcfc05aa0c4506cf8d8ae445",
      "gate": "swift-only",
      "duration": "514.8s",
      "touches_ui": true,
      "summary": "已完成单票 reader-outbound-link-inspector-01（阅读器外链安全审计与一键净化提取抽屉）：1) 在 PlumeModels 新增零第三方依赖、零网络请求的 MessageLinkInspectorEngine（HTML <a href> 与纯文本裸链提取、常见追踪参数剥离、本地去重、锚文本域名伪装/Punycode/短链/明文 HTTP 风险分级、Markdown 汇总导出及 gmail:INBOX:105 --demo 演示数据）与 EN/ZH-Hans 100% 键对齐的 MessageLinkInspectorL10n；2) 在 MessageDetailView 与 MessageDetailView+Outline 接入元信息外链审计胶囊及高风险链接经由 pendingSuspiciousLink 确认拦截逻辑；3) 新增 420pt Atelier 风格的 MessageLinkInspectorPopoverView（All/Risky/Tracked 筛选、单链复制净化 URL、安全打开与 Copy All (MD)）；4) 新增 9 个单元测试（MessageLinkInspectorEngineTests）并通过 TDD Red→Green 验证、swift build 编译与 scripts/check-file-lines.sh 红线检查；5) 已提交并导出验证隔离 bundle。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "mcp-outbox-and-receipts-ops-01",
      "slug": "mcp-outbox-and-receipts-ops",
      "title": "MCP 3.3：定时发件箱管控、票据报销汇总与合规审校 Prompt 集",
      "commit_sha": "a6fc1f96dea144a7453390c0a0d1d24d141ccd0e",
      "gate": "rust-only+clippy",
      "duration": "516.7s",
      "touches_ui": false,
      "summary": "Implemented MCP 3.3 scheduled outbox control (plume_list_outbox, plume_cancel_outbox), deterministic receipt expense aggregation (plume_expense_summary with pure-Rust extract_currency_amount), MCP resources (plume://outbox/scheduled, plume://attachments/receipts), and guided prompts (receipts_expense_digest, security_privacy_review). Verified with check-file-lines.sh (565 files OK), cargo test -p plume-cli (108 unit + 15 integration tests passed), cargo clippy -p plume-cli --all-targets -- -D warnings (0 warnings), and git bundle verification.",
      "ui_qa_views": []
    },
    {
      "id": "multi-select-batch-workbench-01",
      "slug": "multi-select-batch-workbench",
      "title": "多选邮件智能批处理工作台（选区发件人细分、批量稍后提醒与 Markdown 摘要导出）",
      "commit_sha": "e84ac3f93327b09ab6c7d6ecec6216f9e3d5af83",
      "gate": "swift-only",
      "duration": "404.9s",
      "touches_ui": true,
      "summary": "Implemented Multi-Selection Batch Intelligence & Action Workbench (`MultiSelectBatchEngine`, `MultiSelectBatchL10n`, `MultiSelectBatchWorkbenchView`, and `MessageDetailView+States.swift` wiring) with full EN/ZH-Hans localization parity, sender breakdown & refinement chips, batch triage/snooze/labels/Markdown digest export, unit tests (6/6 passing), `swift build` passing, file line-limit compliance, commit `a2e576fbf9bc49357ab676662e7de0def009cb6d`, and verified git bundle export.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "cli-contacts-vip-and-dossier-01",
      "slug": "cli-contacts-vip-and-dossier",
      "title": "CLI 联系人、VIP 与发件人档案命令集（plume contacts）",
      "commit_sha": "e06053616af4674a5fa88f565db1411ab3175cce",
      "gate": "rust-only+clippy",
      "duration": "833.0s",
      "touches_ui": false,
      "summary": "Implemented the `plume contacts` CLI subcommand (`list`, `dossier`, `vip`, `prefs`) in `crates/plume-cli` with strict email validation/normalization, mutually exclusive flag checks (`ExitCode::Usage`), human-readable and `--json` output parity, and unit + mock Unix-socket RPC tests. Verified `check-file-lines.sh`, `cargo test -p plume-cli` (106 unit + 15 integration tests passed), `cargo clippy -p plume-cli --all-targets -- -D warnings`, and exported/verified git bundle `cli-contacts-vip-and-dossier-01.bundle`.",
      "ui_qa_views": []
    },
    {
      "id": "duplicate-message-detector-and-cleaner-01",
      "slug": "duplicate-message-detector-and-cleaner",
      "title": "本地重复邮件扫描与安全去重器（Rust 末份保护去重引擎 + 设置页清理卡片）",
      "commit_sha": "0edd6f39e74150ac978afd85b42cfe3387bae8ac",
      "gate": "full+clippy",
      "duration": "393.6s",
      "touches_ui": true,
      "summary": "端到端完成本地重复邮件检测与末份保护安全去重器（duplicate-message-detector-and-cleaner-01）：在 plume-core 新增 DuplicateCopyInfo/DuplicateMessageGroup/DuplicateScanReport/DuplicateCleanupResult 与文件夹优先级/去重键规范化逻辑；在 plume-store 实现事务内末份保护去重引擎（scan_duplicate_messages + cleanup_duplicate_messages）及 4 项 Rust 单元测试；在 plume-protocol 与 plume-daemon 接线 storage.scan_duplicates / storage.cleanup_duplicates RPC（清理后广播 CountsUpdated）并补充 2 条 --demo 跨文件夹重复演示邮件；在 Swift 端交付 DuplicateCleanerModels、100% EN/ZH-Hans 对齐的 DuplicateCleanerL10n、PlumeClient+Duplicates、设置页 DuplicateCleanerCardView（集成至 StorageAndSyncHealthView）与 3 项 Swift 单元测试。所有文件行数检查、Rust 单测与 clippy、Swift 单测与编译均通过，并已提交导出校验通过的隔离 bundle。",
      "ui_qa_views": [
        "--open-settings connection"
      ]
    },
    {
      "id": "sent-reply-status-radar-01",
      "slug": "sent-reply-status-radar",
      "title": "已发送视图「回复状态雷达」分诊条与一键跟踪/催办工作流",
      "commit_sha": "c21fc8462ec262731fef7f11e54c7882bf8afe83",
      "gate": "full+clippy",
      "duration": "635.8s",
      "touches_ui": true,
      "summary": "Completed ticket sent-reply-status-radar-01: implemented SentReplyRadarEngine and SentReplyRadarL10n (100% EN/ZH-Hans parity), SentReplyRadarBarView and MessageListView wiring (--view sent triage strip, status badge, Track +3d, Nudge compose prefill, Oldest Unanswered / Newest sort), demo Sent fixtures in crates/plume-daemon/src/demo/messages_sent.rs covering all 4 status buckets, unit tests in SentReplyRadarEngineTests.swift (6/6 passed) and plume-daemon (87/87 passed, clippy clean), file-size redline check (580 files OK), and exported verified git bundle sent-reply-status-radar-01.bundle.",
      "ui_qa_views": [
        "--view sent"
      ]
    },
    {
      "id": "saved-view-visual-query-builder-01",
      "slug": "saved-view-visual-query-builder",
      "title": "智能视图「可视化查询构建器、精选模板库与实时本地命中预估」",
      "commit_sha": "ab0fa9a203ce4b0028848ae77a79f585cf84aed9",
      "gate": "swift-only",
      "duration": "457.1s",
      "touches_ui": true,
      "summary": "已完成单票 saved-view-visual-query-builder-01：新增 SavedViewQueryBuilderEngine（6 个精选模板、双向布尔筛选开关、7d/30d 时间窗口、带引号与大小写去重的 from:/label: 快速追加、单 Chip 移除及本地邮件命中实时评估）、SavedViewQueryBuilderL10n（EN/ZH-Hans 100% 键与占位符对齐）、SavedViewQueryBuilderView 与 SavedViewMatchPreviewBanner，并集成至 SavedViewEditorSheet（扩展宽度至 468pt、ScrollView 包装、可点击 × 移除的预览 Chip、10 图标 5×2 选择网格）。已通过 check-file-lines.sh、SavedViewQueryBuilderTests（8/8）与 SearchHistoryTests（7/7），提交 commit 851846edce523c2725ed9370454c5d2a5bfcf76c 并导出校验隔离 bundle。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "sidebar-folder-filter-and-account-unread-rollup-01",
      "slug": "sidebar-folder-filter-and-account-unread-rollup",
      "title": "侧边栏文件夹/标签快速过滤条与多账户未读聚合胶囊（Sidebar Quick Filter & Account Unread Rollup）",
      "commit_sha": "3fefc1f34da54741914d448fde572fe22a0269a1",
      "gate": "swift-only",
      "duration": "390.6s",
      "touches_ui": true,
      "summary": "Implemented the pure-Swift Sidebar Quick Filter & Multi-Account Unread Rollup feature: added `SidebarFilterEngine` (bilingual Smart Folder, Saved View, Custom Label, and Account/Folder case- and diacritic-insensitive filtering with temporary filter auto-expansion, plus Inbox-preferred multi-account unread rollup), `SidebarFilterL10n` (100% EN/ZH-Hans key parity), Atelier UI components in `SidebarQuickFilterBarView.swift` (`SidebarQuickFilterBarView`, `SidebarAccountRollupStripView`, `SidebarFilterEmptyStateView`), wired them into `SidebarView.swift` and `SidebarView+Sections.swift` respecting `FocusModeController.shared.shouldHideUnreadBadges`, added 6 unit tests in `SidebarFilterEngineTests.swift` (all passing), verified `scripts/check-file-lines.sh` and `swift build --package-path apple`, committed at `fe0ad2a7a30127d8e0b011f8948452abfaf63173`, and exported verified bundle `sidebar-folder-filter-and-account-unread-rollup-01.bundle`.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "settings-ai-provider-presets-and-privacy-badge-01",
      "slug": "settings-ai-provider-presets-and-privacy-badge",
      "title": "AI 设置页一键服务商预设（Ollama / DeepSeek / OpenAI 等）与本地隐私端点徽章",
      "commit_sha": "bf0a06faa2a0a91bdaacfc5cb3e64e6568685127",
      "gate": "swift-only",
      "duration": "610.8s",
      "touches_ui": true,
      "summary": "Implemented the pure-Swift AI provider preset & endpoint privacy engine (AiProviderPresetEngine), bilingual EN/ZH-Hans localization dictionary (AiProviderPresetL10n), Atelier SwiftUI preset strip/privacy banner/readiness checklist view (AiProviderPresetPickerView), minimal SettingsView+AI wiring with --demo Ollama default seeding, and 7 unit tests in AiProviderPresetTests. Verified with bash scripts/check-file-lines.sh (596 files OK), swift test --filter AiProviderPresetTests (7/7 passed), swift build --package-path apple (succeeded), and exported/verified git bundle at /Users/jiabinfeng/.gemini/antigravity/brain/a3f9d314-3248-4b0d-b4b4-227e9ef71fa2/scratch/bundles/settings-ai-provider-presets-and-privacy-badge-01.bundle.",
      "ui_qa_views": [
        "--open-settings ai"
      ]
    },
    {
      "id": "reader-thread-participants-radar-01",
      "slug": "reader-thread-participants-radar",
      "title": "详情页会话参与者雷达：外部域名预警条与可交互参与者浮层",
      "commit_sha": "2276410987bfa0ba996d97d4a7d4ceb73b772fb7",
      "gate": "swift-only",
      "duration": "74.3s (salvage)",
      "touches_ui": true,
      "summary": "Implemented reader-thread-participants-radar-01 via TDD: added pure-Swift ThreadParticipantsAnalyzer (deduplication, role/message-count aggregation, corporate external vs org-root subdomain classification,",
      "ui_qa_views": []
    },
    {
      "id": "tempmail-hub-otp-and-lifecycle-01",
      "slug": "tempmail-hub-otp-and-lifecycle",
      "title": "TempMail Hub 2.0：最新验证码 Hero 横幅、生命周期筛选、生成即复制与过期清理",
      "commit_sha": "408ee858ff54d096dfc956412f77ecab44a03c53",
      "gate": "swift-only",
      "duration": "143.5s (salvage)",
      "touches_ui": true,
      "summary": "Implemented TempMail Hub 2.0 end-to-end across PlumeModels, PlumeApp, and PlumeModelsTests: pure-Swift lifecycle organizer & demo showcase data (TempMailHubOrganizer, TempMailHubPreferencesStore), 100% EN/",
      "ui_qa_views": []
    },
    {
      "id": "compose-propose-meeting-times-01",
      "slug": "compose-propose-meeting-times",
      "title": "写信窗口原生「提议会议时段」与双时区日程选择器",
      "commit_sha": "82290b80df605d588a12ff89c6c8cb4b818ec6af",
      "gate": "swift-only",
      "duration": "155.4s (salvage)",
      "touches_ui": true,
      "summary": "Implemented compose-propose-meeting-times-01 end-to-end: deterministic availability engine and dual-timezone bilingual formatter (ComposeMeetingTimesEngine.swift), 100%-parity EN/ZH-Hans localization (Comp",
      "ui_qa_views": []
    },
    {
      "id": "privacy-redacted-share-and-forward-01",
      "slug": "privacy-redacted-share-and-forward",
      "title": "隐私脱敏导出与安全转发（PII Redaction Studio）：本地敏感信息识别、打码预览与安全转发/复制",
      "commit_sha": "d47fdc016463b78dcd8072f1855aca5adc6fd0cd",
      "gate": "swift-only",
      "duration": "143.5s (salvage)",
      "touches_ui": true,
      "summary": "Implemented the 100% local PII & Secret Redaction Studio (`MessageRedactionEngine`, `MessageRedactionL10n`, `MessageRedactionSheetView`, `MessageDetailView+Redaction`) and wired the `Redact & Share…` actio",
      "ui_qa_views": []
    },
    {
      "id": "life-trackers-entities-hub-01",
      "slug": "life-trackers-entities-hub",
      "title": "跨收件箱物流、行程与账单聚合中心（Packages, Trips & Bills Hub）",
      "commit_sha": "e30bb940ad2a64a2b239b56820765e4cf1be8074",
      "gate": "swift-only",
      "duration": "92.0s (salvage)",
      "touches_ui": true,
      "summary": "Implemented Cross-Inbox Packages, Trips & Bills Hub (TrackersHubEngine, TrackersHubL10n, TrackersHubSheetView, SidebarView+Sections entry row, AppStore+HubsAndSearch candidate loader & jump helper, and Tra",
      "ui_qa_views": []
    },
    {
      "id": "inbox-triage-sprint-deck-01",
      "slug": "inbox-triage-sprint-deck",
      "title": "极速收件箱清零冲刺模式（Inbox Zero Speed-Triage Deck）",
      "commit_sha": "7f3fd12937daaeff315b8cc12f95f40c1dba9905",
      "gate": "swift-only",
      "duration": "170.8s (salvage)",
      "touches_ui": true,
      "summary": "Implemented Inbox Zero Speed-Triage Deck (inbox-triage-sprint-deck-01): pure-Swift deterministic TriageSprintEngine & TriageSprintSession state machine, 100%-parity EN/ZH-Hans TriageSprintL10n, Atelier Swi",
      "ui_qa_views": []
    },
    {
      "id": "calendar-invite-conflict-radar-01",
      "slug": "calendar-invite-conflict-radar",
      "title": "日历邀请冲突雷达、日程迷你时间轴与一键冲突改期",
      "commit_sha": "4234b842177c7cc3bea512b352e9582a0907a82c",
      "gate": "swift-only",
      "duration": "113.5s (salvage)",
      "touches_ui": true,
      "summary": "Completed ticket calendar-invite-conflict-radar-01: implemented pure-Swift CalendarConflictEngine (overlap/tight-buffer/all-day/cancelled evaluation, workday free-slot finder, normalized mini day-timeline",
      "ui_qa_views": []
    },
    {
      "id": "rules-conflict-auditor-and-simulator-01",
      "slug": "rules-conflict-auditor-and-simulator",
      "title": "智能邮件规则冲突审计器与实时沙盒模拟器",
      "commit_sha": "082e12f30a7143a0a6c8d5ffef6c169c11e52fdd",
      "gate": "swift-only",
      "duration": "83.7s (salvage)",
      "touches_ui": true,
      "summary": "Implemented pure-Swift MailRuleAuditor engine, EN/ZH MailRuleAuditorL10n dictionary, Atelier Settings RulesAuditorAndSimulatorView embedded in SettingsView+Rules.swift, and MailRuleAuditorTests unit tests;",
      "ui_qa_views": []
    },
    {
      "id": "mcp-agent-dossier-rules-and-outbox-01",
      "slug": "mcp-agent-dossier-rules-and-outbox",
      "title": "MCP 3.1：AI Agent 发件人档案、发件箱/规则审计、线程静音与 VIP 治理闭环",
      "commit_sha": "c4f5881a4b7fdb9e50cfce379559dcdc7cd9cd0e",
      "gate": "rust-only+clippy",
      "duration": "184.7s (salvage)",
      "touches_ui": false,
      "summary": "完成 MCP 3.1 治理闭环（mcp-agent-dossier-rules-and-outbox-01）：新增 governance.rs 与 governance_tests.rs，实现 5 个只读工具（plume_sender_profile、plume_list_outbox、plume_list_rules、plume_list_saved_searches、plume_storage_stat",
      "ui_qa_views": []
    },
    {
      "id": "otp-vault-command-bar-01",
      "slug": "otp-vault-command-bar",
      "title": "验证码实时倒计时指挥台（OTP Vault）：最新有效码 Hero 卡片、复制后自动归档与过期批量清理",
      "commit_sha": "f33ad64f0519c51f3ceeaa5b3ea86cf412c0de3f",
      "gate": "swift-only",
      "duration": "144.8s (salvage)",
      "touches_ui": true,
      "summary": "Implemented OTP Vault Live Command Bar (`otp-vault-command-bar-01`) with pure-Swift `OtpVaultEngine` (fresh/recent/expired classification with future-timestamp clamping, activeFirst/newest sorting, 6/8-dig",
      "ui_qa_views": []
    },
    {
      "id": "screener-domain-batch-and-rules-01",
      "slug": "screener-domain-batch-and-rules",
      "title": "首次发件人筛选器 2.0：按域名分组批量筛选、智能意图标签与一键批量放行/归流/拦截",
      "commit_sha": "852da7d11a28b832fa8f22e39014cf63fa6c6e0d",
      "gate": "swift-only",
      "duration": "108.2s (salvage)",
      "touches_ui": true,
      "summary": "Completed screener-domain-batch-and-rules-01 via TDD: implemented ScreenerBatchEngine (0ms deterministic intent classification, multi-token search & filter chips, corporate domain grouping with consumer-do",
      "ui_qa_views": []
    },
    {
      "id": "focus-held-notifications-triage-01",
      "slug": "focus-held-notifications-triage",
      "title": "专注模式「暂存通知分级收口与批量分拣」（Focus Catch-Up Triage）",
      "commit_sha": "5a68ee296669b41b133c23424e10abec11796f61",
      "gate": "swift-only",
      "duration": "82.3s (salvage)",
      "touches_ui": true,
      "summary": "Completed ticket focus-held-notifications-triage-01 via TDD: implemented FocusCatchUpEngine & FocusCatchUpL10n in PlumeModels, added removeHeldNotifications(ids:) and in-memory seedDemoHeldIfNeeded to Focu",
      "ui_qa_views": []
    },
    {
      "id": "ui-compose-audit-insights-polish-01",
      "slug": "ui-compose-audit-insights-polish",
      "title": "写信短语清理与 Demo 对齐、安全审计定位邮件及洞察高噪卡片响应式网格",
      "commit_sha": "ece056d307d15ca75320240dc412e58d5d29641d",
      "gate": "swift-only",
      "duration": "32.4s (salvage)",
      "touches_ui": true,
      "summary": "完成单票 ui-compose-audit-insights-polish-01 的全部 4 项界面清理与交互打磨：移除 ComposeWindowView+Toolbar.swift 中未使用的 slashExpansionBar 死代码；将 ReplyTemplatesPopover 切换为 ComposeSnippetEngine.effectiveTemplates 并在展示层面保护只读 Demo",
      "ui_qa_views": []
    },
    {
      "id": "cli-stream-dedup-and-audit-rpc-01",
      "slug": "cli-stream-dedup-and-audit-rpc",
      "title": "CLI 事件流去重重构与 plume audit 接入守护进程批量安全审计 RPC",
      "commit_sha": "5116f0e7fe38ce912f69cb78c187a8db84c5a927",
      "gate": "rust-only+clippy",
      "duration": "201.0s (salvage)",
      "touches_ui": false,
      "summary": "完成单票 cli-stream-dedup-and-audit-rpc-01：抽取共享模块 crates/plume-cli/src/event_stream.rs 统一 Unix socket (events.subscribe) 与 HTTP SSE (/events) 流传输、SseDecoder 及 check_subscribe_ack，将 watch.rs 降至 503 行、otp_cmd.rs",
      "ui_qa_views": []
    },
    {
      "id": "rag-window-parity-and-demo-clock-hardening-01",
      "slug": "rag-window-parity-and-demo-clock-hardening",
      "title": "RAG 时间窗上限对齐（1..=8760）与 Demo 午夜边界时间戳加固",
      "commit_sha": "33ee5e198c0409d945615349e646105fdc03ef11",
      "gate": "rust-only+clippy",
      "duration": "84.4s (salvage)",
      "touches_ui": false,
      "summary": "Aligned `plume ask` (`crates/plume-cli/src/agent_cmds.rs`) and MCP `plume_ask_inbox` (`crates/plume-cli/src/mcp/inbox_ops.rs`) `window_hours` clamping and schema metadata to `1..=8760` (matching `plume-dae",
      "ui_qa_views": []
    },
    {
      "id": "ask-inbox-sender-autocomplete-and-ledger-pagination-01",
      "slug": "ask-inbox-sender-autocomplete-and-ledger-pagination",
      "title": "向收件箱提问联系人自动补全、可交互作用域芯片重跑与票据台账全量分页加载",
      "commit_sha": "95ca70c21caeb814cb489f7c1d780c3d19f0a1b4",
      "gate": "swift-only",
      "duration": "81.5s (salvage)",
      "touches_ui": true,
      "summary": "Completed ticket ask-inbox-sender-autocomplete-and-ledger-pagination-01: added AskInboxScopeFacet/AskInboxScopeChipItem, activeFacetChips(localeCode:), removing(_:), and AskInboxSenderSuggester in AskInbox",
      "ui_qa_views": []
    },
    {
      "id": "daily-briefing-state-hydration-01",
      "slug": "daily-briefing-state-hydration",
      "title": "每日简报后端状态水合：BriefingItem 旗标同步与晨间行动台进度持久化",
      "commit_sha": "5ed5dc7992ee7a26d874ae715e285db0c0491d38",
      "gate": "full+clippy",
      "duration": "48.7s (salvage)",
      "touches_ui": true,
      "summary": "完成 daily-briefing-state-hydration-01 端到端交付：在 Rust 端 BriefingItem 新增向后兼容的 is_read/is_starred/is_snoozed/is_archived 旗标并于 sanitize_briefing_result、build_demo_daily_briefing 及缓存命中路径自动锚定本地候选状态；在 Swift 端 Briefi",
      "ui_qa_views": []
    },
    {
      "id": "otp-sse-wait-and-clipboard-hardening-01",
      "slug": "otp-sse-wait-and-clipboard-hardening",
      "title": "CLI OTP HTTP SSE --wait 传输与剪贴板子进程运行时测试加固",
      "commit_sha": "a8c795fe8577793cccf2de60b498b8f01043932d",
      "gate": "rust-only+clippy",
      "duration": "13.0s (salvage)",
      "touches_ui": false,
      "summary": "Completed ticket otp-sse-wait-and-clipboard-hardening-01: exposed pub(crate) fn run_clipboard_cmd in crates/plume-cli/src/otp_cmd.rs (756 lines), added deterministic local TCP HTTP/1.1 SSE --wait tests (fr",
      "ui_qa_views": []
    },
    {
      "id": "sender-dossier-full-mailbox-colleagues-01",
      "slug": "sender-dossier-full-mailbox-colleagues",
      "title": "发件人档案全邮箱同域同事发现：Rust 跨文件夹聚合查询与 Swift 关系引擎合并",
      "commit_sha": "d84e1d82e1a98fc41cdecffc3b825c92adffc47c",
      "gate": "full+clippy",
      "duration": "181.0s (salvage)",
      "touches_ui": true,
      "summary": "Completed sender-dossier-full-mailbox-colleagues-01 via TDD: added SenderColleague and backward-compatible SenderProfile.colleagues in plume-core, implemented full-mailbox cross-folder colleague discovery",
      "ui_qa_views": []
    },
    {
      "id": "cli-ask-and-mcp-ops-test-parity-01",
      "slug": "cli-ask-and-mcp-ops-test-parity",
      "title": "CLI plume ask 过滤边界与 MCP 3.0 工具/资源测试闭环加固",
      "commit_sha": "2345b8487b041a0fee6e5eb809111367e4472a4b",
      "gate": "rust-only+clippy",
      "duration": "61.1s (salvage)",
      "touches_ui": false,
      "summary": "完成单票 cli-ask-and-mcp-ops-test-parity-01：在 crates/plume-cli/src/mcp/tests.rs 中补全 MCP 3.0 工具分层权限断言、只读拦截与分派测试 (mcp_inbox_ops_permission_gating_and_dispatch) 及 3 个新资源 URI 读取测试 (mcp_inbox_ops_resources_read_dis",
      "ui_qa_views": []
    },
    {
      "id": "needs-reply-sla-triage-bar-01",
      "slug": "needs-reply-sla-triage-bar",
      "title": "待回复 SLA 分诊条与批量清理工作台（Needs Reply SLA & Triage Bar）",
      "commit_sha": "caaf4147d6cdedb7fae2197334d62912a99d9ac1",
      "gate": "full+clippy",
      "duration": "211.1s (salvage)",
      "touches_ui": true,
      "summary": "Implemented the Needs Reply SLA & Triage Bar (`needs-reply-sla-triage-bar-01`): pure-Swift `NeedsReplySlaEngine` and `NeedsReplySlaL10n` (EN/ZH-Hans parity), Atelier `NeedsReplySlaBarView` with horizontal",
      "ui_qa_views": []
    },
    {
      "id": "contacts-frequent-senders-and-domain-groups-01",
      "slug": "contacts-frequent-senders-and-domain-groups",
      "title": "通讯录 2.0：高频未收录发件人发现与同域批量 VIP 提权（Contacts Frequent Senders & Domain Groups）",
      "commit_sha": "218a2efddbce617506f30875215538672e021e75",
      "gate": "swift-only",
      "duration": "98.7s (salvage)",
      "touches_ui": true,
      "summary": "Completed ticket contacts-frequent-senders-and-domain-groups-01: implemented pure-Swift ContactsDiscoveryEngine (automated/noreply filtering, frequency+recency ranking, --demo fallback candidates, org-firs",
      "ui_qa_views": []
    },
    {
      "id": "cli-export-markdown-and-notes-01",
      "slug": "cli-export-markdown-and-notes",
      "title": "CLI 知识库沉淀导出：plume export --format markdown（YAML Frontmatter、HTML→Markdown、引用清洗与会话合并）",
      "commit_sha": "77858b877d5c59d5c720cdb2515021934cc381e2",
      "gate": "rust-only+clippy",
      "duration": "14.8s (salvage)",
      "touches_ui": false,
      "summary": "Implemented CLI knowledge-base Markdown export (`plume export --format markdown` / `md`) with YAML frontmatter escaping, deterministic HTML-to-Markdown conversion, `--strip-quotes` trailing quote cleaning,",
      "ui_qa_views": []
    },
    {
      "id": "drafts-readiness-and-triage-bar-01",
      "slug": "drafts-readiness-and-triage-bar",
      "title": "草稿箱「就绪度分诊条」与批量陈旧草稿清理（Drafts Readiness & Stale Triage Bar）",
      "commit_sha": "96f8d09170f0403e7dfc9f71de9fbc63c216934a",
      "gate": "full+clippy",
      "duration": "179.5s (salvage)",
      "touches_ui": true,
      "summary": "已完成 drafts-readiness-and-triage-bar-01（commit 724ff0f1332da3cabb0e77109b8fc21816542e90），并导出校验隔离 bundle：/Users/jiabinfeng/.gemini/antigravity/brain/da248422-0979-434a-bd46-637706888ea1/scratch/bundles/draft",
      "ui_qa_views": []
    },
    {
      "id": "compose-clarity-and-reading-coach-01",
      "slug": "compose-clarity-and-reading-coach",
      "title": "写信窗口「可读性与篇幅实时教练」与多端阅读时长估算（Compose Clarity & Reading Coach）",
      "commit_sha": "ee17f85ab73fe6fcde2c844712dfa3008c6bed1e",
      "gate": "swift-only",
      "duration": "100.8s (salvage)",
      "touches_ui": true,
      "summary": "已完成单票 compose-clarity-and-reading-coach-01：实现纯 Swift 零依赖的 ComposeClarityEngine（双语阅读时长估算、移动端主题预览与分级、RFC 3676 签名与引用块剥离、占位符/密段落/长主题/过度强调检测及安全句末拆段）、完整 EN/ZH-Hans 本地化 ComposeClarityL10n、ComposeClarityPopoverVie",
      "ui_qa_views": []
    },
    {
      "id": "signature-studio-and-reply-defaults-01",
      "slug": "signature-studio-and-reply-defaults",
      "title": "设置页多签名工作室与「新邮件 vs 回复/转发」默认签名策略",
      "commit_sha": "094d15d0dee088a60d237b7cf313ece8ceadfc02",
      "gate": "swift-only",
      "duration": "84.1s (salvage)",
      "touches_ui": true,
      "summary": "Implemented Signature Studio and context-aware New vs. Reply/Forward signature defaults (`signature-studio-and-reply-defaults-01`): added pure-Swift models, variable interpolation (`{{name}}`, `{{email}}`,",
      "ui_qa_views": []
    },
    {
      "id": "thread-timeline-filter-and-digest-01",
      "slug": "thread-timeline-filter-and-digest",
      "title": "会话时间轴 2.0：未读/附件/参与者筛选、线程内检索与 Markdown 纪要复制",
      "commit_sha": "61842b861c1f24e73dc33b6b5e442f269c79a7ad",
      "gate": "swift-only",
      "duration": "85.2s (salvage)",
      "touches_ui": true,
      "summary": "Implemented Thread Timeline 2.0 (thread-timeline-filter-and-digest-01) using TDD: added ThreadTimelineInsightsL10n (100% EN/ZH-Hans parity), ThreadTimelineInsightsEngine (thread metrics, participant dedupl",
      "ui_qa_views": []
    },
    {
      "id": "mcp-automation-and-offline-ops-01",
      "slug": "mcp-automation-and-offline-ops",
      "title": "MCP 3.4：自动化规则、归档保留策略与离线队列运维闭环",
      "commit_sha": "1b8b7c809cead9275b18a94474a5157e44ba29e0",
      "gate": "rust-only+clippy",
      "duration": "106.7s (salvage)",
      "touches_ui": false,
      "summary": "Implemented MCP 3.4 Automation Rules, Retention Policies, and Offline Queue Operations in crates/plume-cli/src/mcp/automation_ops.rs (4 ReadOnly tools, 4 Triage-gated tools, and 3 ReadOnly resources) plus",
      "ui_qa_views": []
    },
    {
      "id": "compose-attachment-budget-and-safety-bar-01",
      "slug": "compose-attachment-budget-and-safety-bar",
      "title": "写信窗口「附件体积预算仪表条、敏感后缀预警与快速管理」",
      "commit_sha": "2b5d648514a6942a63fd6bf09eedf8bdd727035d",
      "gate": "swift-only",
      "duration": "165.7s (salvage)",
      "touches_ui": true,
      "summary": "Implemented compose-attachment-budget-and-safety-bar-01: added pure-Swift `ComposeAttachmentBudgetEngine` (25 MiB quota tiering at 75%/100%, 20 MiB strict-provider advisory, errored attachment exclusion, s",
      "ui_qa_views": []
    },
    {
      "id": "cli-attachments-and-receipts-ops-01",
      "slug": "cli-attachments-and-receipts-ops",
      "title": "CLI 附件检索、批量安全下载与票据报销导出（plume attachments）",
      "commit_sha": "e9325a0bd42b84073adcfa11e889e78d92b94a2d",
      "gate": "rust-only+clippy",
      "duration": "16.4s (salvage)",
      "touches_ui": false,
      "summary": "Implemented `plume attachments` (`list`, `download`, `receipts`) in crates/plume-cli with #![forbid(unsafe_code)], zero new external dependencies, strict filename path-traversal sanitization and collision",
      "ui_qa_views": []
    },
    {
      "id": "compose-identity-mismatch-guard-01",
      "slug": "compose-identity-mismatch-guard",
      "title": "写信窗口「发件身份自动匹配与外部域防误发横幅」",
      "commit_sha": "2fc7b5b382a983d5c52c09c62c102dfbb039c9e1",
      "gate": "swift-only",
      "duration": "107.1s (salvage)",
      "touches_ui": true,
      "summary": "Implemented Compose Identity & Audience Guard (compose-identity-mismatch-guard-01): pure-Swift ComposeIdentityMatcher engine with RFC 5322 recipient parsing, freemail suppression, tie-broken account switch",
      "ui_qa_views": []
    }
  ],
  "blacklist": [],
  "ui_qa_deferred": [],
  "closing_cleanup_queue": [],
  "rounds": [
    {
      "round": 1,
      "kind": "round",
      "count": 3,
      "visual_qa": "累计满 3 票 UI 改动后自动触发批量快检",
      "delivered_total": 3,
      "at": "2026-12-31T20:41:14+08:00"
    },
    {
      "round": 2,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: Batch #1 Zero-Hijack Visual QA (4/4 PASS via decision-gate ui-qa, exit_code=0, isolated temp PLUME_HOME & processes cleaned): subscriptions_zh_light.png PASS (visual_craft=3.29, ex",
      "delivered_total": 6,
      "at": "2026-12-31T21:06:02+08:00"
    },
    {
      "round": 3,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: Batch #2 Zero-Hijack 视觉快检共抓取 4 张隔离截图（已彻底清理全部隔离进程与临时 PLUME_HOME）：01_snoozed_zh_dark.png PASS (visual_craft=3.38, exit_code=0)；02_snoozed_en_light.png PASS (visual_craft=3.17, exit_c",
      "delivered_total": 9,
      "at": "2026-12-31T21:33:47+08:00"
    },
    {
      "round": 4,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: UI QA 超时跳过: budget of 600 s exceeded",
      "delivered_total": 12,
      "at": "2026-12-31T22:01:48+08:00"
    },
    {
      "round": 5,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: UI QA 超时跳过: budget of 600 s exceeded",
      "delivered_total": 15,
      "at": "2026-12-31T22:10:35+08:00"
    },
    {
      "round": 6,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: Batch #4 Zero-Hijack 视觉快检共抓取 5 张后台截图（覆盖 zh-Hans/en、浅/深色及 unified_inbox + 每日简报 2.0 弹窗、follow_up、subscriptions、compose）：01_briefing_action_deck_zh_light.png PASS (visual_craft=3.0903",
      "delivered_total": 18,
      "at": "2026-12-31T22:51:06+08:00"
    },
    {
      "round": 7,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: Batch #5 Zero-Hijack QA (4/4 PASS, all exit_code=0, zero fail/warn reasons):\n1. 01_compose_en_dark.png (--demo --open-compose --lang en --appearance dark): verdict=PASS, visual_cra",
      "delivered_total": 21,
      "at": "2026-12-31T23:17:30+08:00"
    },
    {
      "round": 8,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: Batch #5 Zero-Hijack QA (4/4 PASS, all exit_code=0, zero fail/warn reasons):\n1. 01_compose_en_dark.png (--demo --open-compose --lang en --appearance dark): verdict=PASS, visual_cra",
      "delivered_total": 24,
      "at": "2026-12-31T23:36:53+08:00"
    },
    {
      "round": 9,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: Batch #6 Zero-Hijack UI QA (4/4 PASS, exit_code=0, no crashes/overlaps/clipping/jargon leaks): 01_unified_inbox_zh_light.png PASS (visual_craft=3.45, exit_code=0); 02_unified_inbox",
      "delivered_total": 27,
      "at": "2027-01-01T00:09:36+08:00"
    },
    {
      "round": 10,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: Batch #7 Zero-Hijack UI QA (4 captures in /Users/jiabinfeng/.gemini/antigravity/brain/a3f9d314-3248-4b0d-b4b4-227e9ef71fa2/scratch/qa_shots/batch_7): 01_settings_connection_zh_ligh",
      "delivered_total": 30,
      "at": "2027-01-01T00:40:48+08:00"
    },
    {
      "round": 11,
      "kind": "partial",
      "count": 1,
      "visual_qa": "收官前余量补发",
      "delivered_total": 31,
      "at": "2027-01-01T00:45:36+08:00"
    }
  ],
  "cleanup_batches_done": 5,
  "ui_since_last_qa": 2,
  "pending_round_items": [],
  "recent_ui_tickets": [
    {
      "id": "sidebar-folder-filter-and-account-unread-rollup-01",
      "slug": "sidebar-folder-filter-and-account-unread-rollup",
      "title": "侧边栏文件夹/标签快速过滤条与多账户未读聚合胶囊（Sidebar Quick Filter & Account Unread Rollup）",
      "commit_sha": "3fefc1f34da54741914d448fde572fe22a0269a1",
      "gate": "swift-only",
      "duration": "390.6s",
      "touches_ui": true,
      "summary": "Implemented the pure-Swift Sidebar Quick Filter & Multi-Account Unread Rollup feature: added `SidebarFilterEngine` (bilingual Smart Folder, Saved View, Custom Label, and Account/Folder case- and diacritic-insensitive filtering with temporary filter auto-expansion, plus Inbox-preferred multi-account unread rollup), `SidebarFilterL10n` (100% EN/ZH-Hans key parity), Atelier UI components in `SidebarQuickFilterBarView.swift` (`SidebarQuickFilterBarView`, `SidebarAccountRollupStripView`, `SidebarFilterEmptyStateView`), wired them into `SidebarView.swift` and `SidebarView+Sections.swift` respecting `FocusModeController.shared.shouldHideUnreadBadges`, added 6 unit tests in `SidebarFilterEngineTests.swift` (all passing), verified `scripts/check-file-lines.sh` and `swift build --package-path apple`, committed at `fe0ad2a7a30127d8e0b011f8948452abfaf63173`, and exported verified bundle `sidebar-folder-filter-and-account-unread-rollup-01.bundle`.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "settings-ai-provider-presets-and-privacy-badge-01",
      "slug": "settings-ai-provider-presets-and-privacy-badge",
      "title": "AI 设置页一键服务商预设（Ollama / DeepSeek / OpenAI 等）与本地隐私端点徽章",
      "commit_sha": "bf0a06faa2a0a91bdaacfc5cb3e64e6568685127",
      "gate": "swift-only",
      "duration": "610.8s",
      "touches_ui": true,
      "summary": "Implemented the pure-Swift AI provider preset & endpoint privacy engine (AiProviderPresetEngine), bilingual EN/ZH-Hans localization dictionary (AiProviderPresetL10n), Atelier SwiftUI preset strip/privacy banner/readiness checklist view (AiProviderPresetPickerView), minimal SettingsView+AI wiring with --demo Ollama default seeding, and 7 unit tests in AiProviderPresetTests. Verified with bash scripts/check-file-lines.sh (596 files OK), swift test --filter AiProviderPresetTests (7/7 passed), swift build --package-path apple (succeeded), and exported/verified git bundle at /Users/jiabinfeng/.gemini/antigravity/brain/a3f9d314-3248-4b0d-b4b4-227e9ef71fa2/scratch/bundles/settings-ai-provider-presets-and-privacy-badge-01.bundle.",
      "ui_qa_views": [
        "--open-settings ai"
      ]
    }
  ]
}
LEDGER_STATE_END -->

## 当前状态
- **演化分支**：`auto-evolve/20261231`
- **基准分支**：`main`
- **启动时间**：`2026-12-31T20:11:17+08:00`
- **最近完成轮次**：`11`
- **已交付项数**：`62`
- **已剥离黑名单项数**：`0`
- **延迟视觉验收队列数**：`0`
- **待收官清零挂账数**：`0`

## 已交付的功能
| # | ID | 标题 | Commit | 门禁 | 耗时 | 说明 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `mcp-cli-agent-inbox-ops-01` | MCP & CLI 3.0：接入本地 RAG 问答、首次发件人筛选、订阅治理与同步健康 | `d9c6b14c` | rust-only+clippy | 648.9s | Implemented MCP & CLI 3.0 inbox operations in crates/plume-cli: added 5 read-only MCP tools (plume_ask_inbox, plume_list_screener_pending, plume_list_subscriptions, plume_sync_health, plume_inbox_insi |
| 2 | `subscription-newsletter-feed-reader-01` | 订阅阅读流（Newsletter Feed Reader）：HEY 风格沉浸式单栏长文阅读与一键清零 | `cf03ae1e` | swift-only | 388.3s | Implemented Newsletter Reading Feed (subscription-newsletter-feed-reader-01): pure-Swift SubscriptionFeedEngine and 100% EN/ZH-Hans parity SubscriptionFeedL10n, store-scoped @Observable SubscriptionFe |
| 3 | `attachments-receipt-expense-ledger-01` | 附件与票据中心「票据报销台账」与标准化报销包导出 | `d7025ab9` | swift-only | 668.9s | 完成附件与票据中心「票据报销台账」与标准化报销包导出功能：实现纯本地解析引擎 ReceiptExpenseLedgerEngine（候选票据识别、商户/日期/多币种含逗号小数金额/分类提取、周期筛选与多币种汇总、RFC 4180 CSV 防公式注入与 UTF-8 BOM、Markdown 报销表、路径穿越安全且 APFS 大小写无关去重的标准化命名、--demo 隔离的 ReceiptLedger |
| 4 | `followup-radar-and-nudge-01` | 跟进雷达分诊条、逾期紧迫度排序与一键礼貌跟进工作流 | `c76659b4` | full+clippy | 679.3s | Implemented followup-radar-and-nudge-01 end-to-end with TDD: added pure FollowUpRadarEngine and FollowUpRadarL10n (100% EN/ZH key and placeholder parity), built Atelier FollowUpRadarBarView with live  |
| 5 | `rag-time-window-and-daemon-ops-01` | 本地 RAG 时间窗与发件人精准检索升级（Rust 引擎 + MCP/CLI 闭环） | `06b1476a` | rust-only+clippy | 354.9s | Implemented daemon-side scoped local RAG filtering (window_hours, sender, vip_only, has_attachment) end-to-end across plume-protocol, plume-store SQLite FTS5/fallback queries, plume-daemon ai.ask_inbo |
| 6 | `cli-security-privacy-audit-01` | CLI 本地安全、隐私追踪审计报告与域名策略管理（plume audit / plume security） | `37e87267` | rust-only+clippy | 440.8s | Implemented `plume audit` (local inbox security, phishing & tracker privacy audit report with text/markdown/JSON output, deterministic A-F grading, and `--fail-on-high` exit gating) and `plume securit |
| 7 | `ask-inbox-scoped-rag-filters-01` | 向收件箱提问 2.0：作用域筛选条（时间窗 / VIP / 附件 / 发件人）与最近提问历史 | `f1802489` | swift-only | 435.0s | 已完成单票 ask-inbox-scoped-rag-filters-01（向收件箱提问 2.0：作用域筛选条与最近提问历史），提交 15f88933a28d4ab7c547f68a636569124aee6d8b 并导出验证通过 git bundle（/Users/jiabinfeng/.gemini/antigravity/brain/a3f9d314-3248-4b0d-b4b4-227e9 |
| 8 | `compose-slash-snippets-and-variables-01` | 写信窗口 `/` 斜杠短语即时补全与交互式模板变量填充器 | `4dc71c1b` | swift-only | 557.0s | 完成写信窗口 `/` 斜杠短语即时补全与交互式模板变量填充器：新增纯 Swift 引擎 ComposeSnippetEngine 与 EN/ZH-Hans 100% 键对齐文案表 ComposeSnippetL10n（含 --demo 富变量演示模板）、SwiftUI 浮动条 ComposeSlashSnippetBarView（斜杠建议列表、变量填充栏、未填充占位符琥珀色警示胶囊），完成 Com |
| 9 | `snoozed-queue-timeline-and-reschedule-01` | 稍后提醒视图「唤醒时间轴分诊条」与一键提前唤醒 / 顺延调度 | `f5a7fcfd` | full+clippy | 662.1s | Implemented the Snoozed Queue Wake-Up Timeline bar, deterministic bucketing/sorting/reschedule engine, EN/ZH-Hans L10n parity table, list & row context-menu wiring, enriched 3-bucket --demo snoozed fi |
| 10 | `privacy-security-audit-center-01` | 隐私与安全审计中心：守护进程批量安全扫描 RPC 与设置页安全体检卡 | `0d8ca6f3` | full+clippy | 475.7s | Implemented the Privacy & Security Audit Center end-to-end: added deterministic audit types and scoring in plume-core, SecurityAuditInboxParams in plume-protocol, single-pass SQLite batch scanner audi |
| 11 | `sender-dossier-relationship-intel-01` | 发件人速览卡片 2.0：同域同事图谱、往来节奏洞察与本地私密联系人备注 | `644cb549` | swift-only | 320.3s | Implemented Sender Dossier 2.0 (relationship cadence tiers, unread/attachment ratios, same-organization @domain colleague discovery with 1-click domain/colleague filtering, 1-click Markdown brief copy |
| 12 | `inbox-insights-actionable-digest-01` | 收件箱洞察 2.0：健康分评级卡（A–F）、高噪发件人快捷治理与 Markdown/JSON 报告导出 | `363e396c` | swift-only | 480.8s | Implemented Inbox Insights 2.0 (inbox-insights-actionable-digest-01) via TDD on isolated branch cab5b5c11d9fe29b625856795eab4b5e7b66ac27 and exported verified git bundle from f5de1dba8a91aa67fc5c0db38 |
| 13 | `cli-otp-wait-and-extract-01` | CLI OTP 2.0：plume otp 验证码过滤、裸码管道输出、剪贴板复制与实时等待（--wait） | `c5848899` | rust-only+clippy | 500.3s | Implemented CLI OTP 2.0 (plume otp) with --service, --max-age, --latest, --raw, --copy, --wait, --fresh-only, --timeout, and --limit; added unit and mock-daemon tests; verified file-line limits, cargo |
| 14 | `mcp-security-privacy-and-tempmail-01` | MCP 3.2：安全审计、隐私域名策略与临时邮箱（TempMail）Agent 工具集 | `171d00eb` | rust-only+clippy | 300.2s | Implemented MCP 3.2 security audit, privacy domain policy, and TempMail agent tools and resources in crates/plume-cli/src/mcp/security_ops.rs with mock-backend unit tests in security_ops_tests.rs, min |
| 15 | `daily-briefing-action-deck-01` | 每日简报 2.0：可交互「晨间清零行动台」与 Markdown 导出 | `9f67b2ac` | swift-only | 429.8s | Completed Daily Briefing 2.0 (Interactive Morning Catch-Up Action Deck & Markdown Export) via TDD: added pure-Swift `DailyBriefingActionEngine` (deduplicated progress, Hide Handled filtering, section  |
| 16 | `mcp-security-daemon-e2e-hardening-01` | MCP 3.2 安全审计与临时邮箱工具集真实守护进程端到端集成测试加固 | `a659203a` | rust-only+clippy | 207.4s | Exposed CliRpcBackend publicly with CliRpcBackend::new in crates/plume-cli/src/mcp/mod.rs, added 5 live-daemon Unix-socket E2E integration tests in crates/plume-cli/tests/mcp_security_e2e.rs covering  |
| 17 | `compose-slash-keyboard-navigation-01` | 写信窗口斜杠短语建议栏键盘导航（↑/↓ 选择、Return/Tab 插入、Esc 收起） | `3ecf715f` | swift-only | 386.1s | Completed compose-slash-keyboard-navigation-01 via TDD: added wrap-around selection index helpers (`clampedSelectionIndex`, `moveSelectionIndex`, `selectedTemplate`) to `ComposeSnippetEngine`, added E |
| 18 | `followup-radar-autoselect-and-feed-rich-html-01` | 跟进雷达自动聚焦逾期项与订阅阅读流内联富文本渲染 | `8c3dc071` | swift-only | 616.4s | 完成票据 followup-radar-autoselect-and-feed-rich-html-01：实现 FollowUpRadarEngine.preferredInitialSelection 自动聚焦最紧急逾期/到期跟进项并补齐 FollowUpRadarL10n 与 FollowUpRadarBarView 快捷键提示及自动选中接线；实现 SubscriptionFeedBodyMo |
| 19 | `compose-footer-bar-responsive-layout-01` | 写信窗口底部操作栏三档响应式紧凑布局优化 | `bcc97fc0` | swift-only | 465.9s | 完成单票 compose-footer-bar-responsive-layout-01：在 PlumeModels 新增三档密度模型 ComposeFooterDensityTier（.regular / .compactSecondary / .compactAllSecondary）及确定性宽度预算 helper recommendedTier(...)，按 TDD 红绿循环补齐 Compo |
| 20 | `compose-preview-parser-and-snoozed-bar-polish-01` | 写信实时预览解析器抽离加固与稍后提醒窄列分桶栏自动滚动抛光 | `4f69b3c4` | swift-only | 335.9s | Completed ticket compose-preview-parser-and-snoozed-bar-polish-01: extracted pure-Swift ComposeMarkdownPreviewParser into PlumeModels with fixes for paragraph-to-ordered-list/horizontal-rule boundarie |
| 21 | `storage-space-hogs-cleanup-01` | 本地存储「空间大户分析器」与选择性缓存释放（Storage Space Hogs & Cache Eviction） | `1a919580` | full+clippy | 628.0s | Implemented Local Storage Space Hogs Analyzer & Selective Cache Eviction end-to-end across Rust (plume-core, plume-protocol, plume-store, plume-daemon) and SwiftUI (PlumeModels, PlumeClient, StorageSp |
| 22 | `command-palette-smart-actions-01` | 命令面板（⌘K）自然语言参数化动作引擎（Snooze / Follow-up / Label / Move / Compose 即时执行） | `10437064` | swift-only | 469.3s | 完成命令面板（⌘K）自然语言参数化动作引擎与 UI 集成：在 PlumeModels 中新增零延迟中英双语解析器 CommandPaletteSmartActionEngine（支持 snooze/later/稍后/延后、followup/follow-up/remind/跟进/提醒、label/tag/标签、move/mv/移动、compose/mail/to/写信 五类意图，复用 SmartS |
| 23 | `reader-outbound-link-inspector-01` | 阅读器外链安全审计与一键净化提取抽屉（Outbound Link Inspector & Clean-Copy Drawer） | `43ae70b2` | swift-only | 514.8s | 已完成单票 reader-outbound-link-inspector-01（阅读器外链安全审计与一键净化提取抽屉）：1) 在 PlumeModels 新增零第三方依赖、零网络请求的 MessageLinkInspectorEngine（HTML <a href> 与纯文本裸链提取、常见追踪参数剥离、本地去重、锚文本域名伪装/Punycode/短链/明文 HTTP 风险分级、Markdown 汇 |
| 24 | `mcp-outbox-and-receipts-ops-01` | MCP 3.3：定时发件箱管控、票据报销汇总与合规审校 Prompt 集 | `a6fc1f96` | rust-only+clippy | 516.7s | Implemented MCP 3.3 scheduled outbox control (plume_list_outbox, plume_cancel_outbox), deterministic receipt expense aggregation (plume_expense_summary with pure-Rust extract_currency_amount), MCP res |
| 25 | `multi-select-batch-workbench-01` | 多选邮件智能批处理工作台（选区发件人细分、批量稍后提醒与 Markdown 摘要导出） | `e84ac3f9` | swift-only | 404.9s | Implemented Multi-Selection Batch Intelligence & Action Workbench (`MultiSelectBatchEngine`, `MultiSelectBatchL10n`, `MultiSelectBatchWorkbenchView`, and `MessageDetailView+States.swift` wiring) with  |
| 26 | `cli-contacts-vip-and-dossier-01` | CLI 联系人、VIP 与发件人档案命令集（plume contacts） | `e0605361` | rust-only+clippy | 833.0s | Implemented the `plume contacts` CLI subcommand (`list`, `dossier`, `vip`, `prefs`) in `crates/plume-cli` with strict email validation/normalization, mutually exclusive flag checks (`ExitCode::Usage`) |
| 27 | `duplicate-message-detector-and-cleaner-01` | 本地重复邮件扫描与安全去重器（Rust 末份保护去重引擎 + 设置页清理卡片） | `0edd6f39` | full+clippy | 393.6s | 端到端完成本地重复邮件检测与末份保护安全去重器（duplicate-message-detector-and-cleaner-01）：在 plume-core 新增 DuplicateCopyInfo/DuplicateMessageGroup/DuplicateScanReport/DuplicateCleanupResult 与文件夹优先级/去重键规范化逻辑；在 plume-store 实现事 |
| 28 | `sent-reply-status-radar-01` | 已发送视图「回复状态雷达」分诊条与一键跟踪/催办工作流 | `c21fc846` | full+clippy | 635.8s | Completed ticket sent-reply-status-radar-01: implemented SentReplyRadarEngine and SentReplyRadarL10n (100% EN/ZH-Hans parity), SentReplyRadarBarView and MessageListView wiring (--view sent triage stri |
| 29 | `saved-view-visual-query-builder-01` | 智能视图「可视化查询构建器、精选模板库与实时本地命中预估」 | `ab0fa9a2` | swift-only | 457.1s | 已完成单票 saved-view-visual-query-builder-01：新增 SavedViewQueryBuilderEngine（6 个精选模板、双向布尔筛选开关、7d/30d 时间窗口、带引号与大小写去重的 from:/label: 快速追加、单 Chip 移除及本地邮件命中实时评估）、SavedViewQueryBuilderL10n（EN/ZH-Hans 100% 键与占位符对 |
| 30 | `sidebar-folder-filter-and-account-unread-rollup-01` | 侧边栏文件夹/标签快速过滤条与多账户未读聚合胶囊（Sidebar Quick Filter & Account Unread Rollup） | `3fefc1f3` | swift-only | 390.6s | Implemented the pure-Swift Sidebar Quick Filter & Multi-Account Unread Rollup feature: added `SidebarFilterEngine` (bilingual Smart Folder, Saved View, Custom Label, and Account/Folder case- and diacr |
| 31 | `settings-ai-provider-presets-and-privacy-badge-01` | AI 设置页一键服务商预设（Ollama / DeepSeek / OpenAI 等）与本地隐私端点徽章 | `bf0a06fa` | swift-only | 610.8s | Implemented the pure-Swift AI provider preset & endpoint privacy engine (AiProviderPresetEngine), bilingual EN/ZH-Hans localization dictionary (AiProviderPresetL10n), Atelier SwiftUI preset strip/priv |
| 32 | `reader-thread-participants-radar-01` | 详情页会话参与者雷达：外部域名预警条与可交互参与者浮层 | `22764109` | swift-only | 74.3s (salvage) | Implemented reader-thread-participants-radar-01 via TDD: added pure-Swift ThreadParticipantsAnalyzer (deduplication, role/message-count aggregation, corporate external vs org-root subdomain classifica |
| 33 | `tempmail-hub-otp-and-lifecycle-01` | TempMail Hub 2.0：最新验证码 Hero 横幅、生命周期筛选、生成即复制与过期清理 | `408ee858` | swift-only | 143.5s (salvage) | Implemented TempMail Hub 2.0 end-to-end across PlumeModels, PlumeApp, and PlumeModelsTests: pure-Swift lifecycle organizer & demo showcase data (TempMailHubOrganizer, TempMailHubPreferencesStore), 100 |
| 34 | `compose-propose-meeting-times-01` | 写信窗口原生「提议会议时段」与双时区日程选择器 | `82290b80` | swift-only | 155.4s (salvage) | Implemented compose-propose-meeting-times-01 end-to-end: deterministic availability engine and dual-timezone bilingual formatter (ComposeMeetingTimesEngine.swift), 100%-parity EN/ZH-Hans localization  |
| 35 | `privacy-redacted-share-and-forward-01` | 隐私脱敏导出与安全转发（PII Redaction Studio）：本地敏感信息识别、打码预览与安全转发/复制 | `d47fdc01` | swift-only | 143.5s (salvage) | Implemented the 100% local PII & Secret Redaction Studio (`MessageRedactionEngine`, `MessageRedactionL10n`, `MessageRedactionSheetView`, `MessageDetailView+Redaction`) and wired the `Redact & Share…`  |
| 36 | `life-trackers-entities-hub-01` | 跨收件箱物流、行程与账单聚合中心（Packages, Trips & Bills Hub） | `e30bb940` | swift-only | 92.0s (salvage) | Implemented Cross-Inbox Packages, Trips & Bills Hub (TrackersHubEngine, TrackersHubL10n, TrackersHubSheetView, SidebarView+Sections entry row, AppStore+HubsAndSearch candidate loader & jump helper, an |
| 37 | `inbox-triage-sprint-deck-01` | 极速收件箱清零冲刺模式（Inbox Zero Speed-Triage Deck） | `7f3fd129` | swift-only | 170.8s (salvage) | Implemented Inbox Zero Speed-Triage Deck (inbox-triage-sprint-deck-01): pure-Swift deterministic TriageSprintEngine & TriageSprintSession state machine, 100%-parity EN/ZH-Hans TriageSprintL10n, Atelie |
| 38 | `calendar-invite-conflict-radar-01` | 日历邀请冲突雷达、日程迷你时间轴与一键冲突改期 | `4234b842` | swift-only | 113.5s (salvage) | Completed ticket calendar-invite-conflict-radar-01: implemented pure-Swift CalendarConflictEngine (overlap/tight-buffer/all-day/cancelled evaluation, workday free-slot finder, normalized mini day-time |
| 39 | `rules-conflict-auditor-and-simulator-01` | 智能邮件规则冲突审计器与实时沙盒模拟器 | `082e12f3` | swift-only | 83.7s (salvage) | Implemented pure-Swift MailRuleAuditor engine, EN/ZH MailRuleAuditorL10n dictionary, Atelier Settings RulesAuditorAndSimulatorView embedded in SettingsView+Rules.swift, and MailRuleAuditorTests unit t |
| 40 | `mcp-agent-dossier-rules-and-outbox-01` | MCP 3.1：AI Agent 发件人档案、发件箱/规则审计、线程静音与 VIP 治理闭环 | `c4f5881a` | rust-only+clippy | 184.7s (salvage) | 完成 MCP 3.1 治理闭环（mcp-agent-dossier-rules-and-outbox-01）：新增 governance.rs 与 governance_tests.rs，实现 5 个只读工具（plume_sender_profile、plume_list_outbox、plume_list_rules、plume_list_saved_searches、plume_storage |
| 41 | `otp-vault-command-bar-01` | 验证码实时倒计时指挥台（OTP Vault）：最新有效码 Hero 卡片、复制后自动归档与过期批量清理 | `f33ad64f` | swift-only | 144.8s (salvage) | Implemented OTP Vault Live Command Bar (`otp-vault-command-bar-01`) with pure-Swift `OtpVaultEngine` (fresh/recent/expired classification with future-timestamp clamping, activeFirst/newest sorting, 6/ |
| 42 | `screener-domain-batch-and-rules-01` | 首次发件人筛选器 2.0：按域名分组批量筛选、智能意图标签与一键批量放行/归流/拦截 | `852da7d1` | swift-only | 108.2s (salvage) | Completed screener-domain-batch-and-rules-01 via TDD: implemented ScreenerBatchEngine (0ms deterministic intent classification, multi-token search & filter chips, corporate domain grouping with consum |
| 43 | `focus-held-notifications-triage-01` | 专注模式「暂存通知分级收口与批量分拣」（Focus Catch-Up Triage） | `5a68ee29` | swift-only | 82.3s (salvage) | Completed ticket focus-held-notifications-triage-01 via TDD: implemented FocusCatchUpEngine & FocusCatchUpL10n in PlumeModels, added removeHeldNotifications(ids:) and in-memory seedDemoHeldIfNeeded to |
| 44 | `ui-compose-audit-insights-polish-01` | 写信短语清理与 Demo 对齐、安全审计定位邮件及洞察高噪卡片响应式网格 | `ece056d3` | swift-only | 32.4s (salvage) | 完成单票 ui-compose-audit-insights-polish-01 的全部 4 项界面清理与交互打磨：移除 ComposeWindowView+Toolbar.swift 中未使用的 slashExpansionBar 死代码；将 ReplyTemplatesPopover 切换为 ComposeSnippetEngine.effectiveTemplates 并在展示层面保护只读  |
| 45 | `cli-stream-dedup-and-audit-rpc-01` | CLI 事件流去重重构与 plume audit 接入守护进程批量安全审计 RPC | `5116f0e7` | rust-only+clippy | 201.0s (salvage) | 完成单票 cli-stream-dedup-and-audit-rpc-01：抽取共享模块 crates/plume-cli/src/event_stream.rs 统一 Unix socket (events.subscribe) 与 HTTP SSE (/events) 流传输、SseDecoder 及 check_subscribe_ack，将 watch.rs 降至 503 行、otp_c |
| 46 | `rag-window-parity-and-demo-clock-hardening-01` | RAG 时间窗上限对齐（1..=8760）与 Demo 午夜边界时间戳加固 | `33ee5e19` | rust-only+clippy | 84.4s (salvage) | Aligned `plume ask` (`crates/plume-cli/src/agent_cmds.rs`) and MCP `plume_ask_inbox` (`crates/plume-cli/src/mcp/inbox_ops.rs`) `window_hours` clamping and schema metadata to `1..=8760` (matching `plum |
| 47 | `ask-inbox-sender-autocomplete-and-ledger-pagination-01` | 向收件箱提问联系人自动补全、可交互作用域芯片重跑与票据台账全量分页加载 | `95ca70c2` | swift-only | 81.5s (salvage) | Completed ticket ask-inbox-sender-autocomplete-and-ledger-pagination-01: added AskInboxScopeFacet/AskInboxScopeChipItem, activeFacetChips(localeCode:), removing(_:), and AskInboxSenderSuggester in Ask |
| 48 | `daily-briefing-state-hydration-01` | 每日简报后端状态水合：BriefingItem 旗标同步与晨间行动台进度持久化 | `5ed5dc79` | full+clippy | 48.7s (salvage) | 完成 daily-briefing-state-hydration-01 端到端交付：在 Rust 端 BriefingItem 新增向后兼容的 is_read/is_starred/is_snoozed/is_archived 旗标并于 sanitize_briefing_result、build_demo_daily_briefing 及缓存命中路径自动锚定本地候选状态；在 Swift 端 B |
| 49 | `otp-sse-wait-and-clipboard-hardening-01` | CLI OTP HTTP SSE --wait 传输与剪贴板子进程运行时测试加固 | `a8c795fe` | rust-only+clippy | 13.0s (salvage) | Completed ticket otp-sse-wait-and-clipboard-hardening-01: exposed pub(crate) fn run_clipboard_cmd in crates/plume-cli/src/otp_cmd.rs (756 lines), added deterministic local TCP HTTP/1.1 SSE --wait test |
| 50 | `sender-dossier-full-mailbox-colleagues-01` | 发件人档案全邮箱同域同事发现：Rust 跨文件夹聚合查询与 Swift 关系引擎合并 | `d84e1d82` | full+clippy | 181.0s (salvage) | Completed sender-dossier-full-mailbox-colleagues-01 via TDD: added SenderColleague and backward-compatible SenderProfile.colleagues in plume-core, implemented full-mailbox cross-folder colleague disco |
| 51 | `cli-ask-and-mcp-ops-test-parity-01` | CLI plume ask 过滤边界与 MCP 3.0 工具/资源测试闭环加固 | `2345b848` | rust-only+clippy | 61.1s (salvage) | 完成单票 cli-ask-and-mcp-ops-test-parity-01：在 crates/plume-cli/src/mcp/tests.rs 中补全 MCP 3.0 工具分层权限断言、只读拦截与分派测试 (mcp_inbox_ops_permission_gating_and_dispatch) 及 3 个新资源 URI 读取测试 (mcp_inbox_ops_resources_rea |
| 52 | `needs-reply-sla-triage-bar-01` | 待回复 SLA 分诊条与批量清理工作台（Needs Reply SLA & Triage Bar） | `caaf4147` | full+clippy | 211.1s (salvage) | Implemented the Needs Reply SLA & Triage Bar (`needs-reply-sla-triage-bar-01`): pure-Swift `NeedsReplySlaEngine` and `NeedsReplySlaL10n` (EN/ZH-Hans parity), Atelier `NeedsReplySlaBarView` with horizo |
| 53 | `contacts-frequent-senders-and-domain-groups-01` | 通讯录 2.0：高频未收录发件人发现与同域批量 VIP 提权（Contacts Frequent Senders & Domain Groups） | `218a2efd` | swift-only | 98.7s (salvage) | Completed ticket contacts-frequent-senders-and-domain-groups-01: implemented pure-Swift ContactsDiscoveryEngine (automated/noreply filtering, frequency+recency ranking, --demo fallback candidates, org |
| 54 | `cli-export-markdown-and-notes-01` | CLI 知识库沉淀导出：plume export --format markdown（YAML Frontmatter、HTML→Markdown、引用清洗与会话合并） | `77858b87` | rust-only+clippy | 14.8s (salvage) | Implemented CLI knowledge-base Markdown export (`plume export --format markdown` / `md`) with YAML frontmatter escaping, deterministic HTML-to-Markdown conversion, `--strip-quotes` trailing quote clea |
| 55 | `drafts-readiness-and-triage-bar-01` | 草稿箱「就绪度分诊条」与批量陈旧草稿清理（Drafts Readiness & Stale Triage Bar） | `96f8d091` | full+clippy | 179.5s (salvage) | 已完成 drafts-readiness-and-triage-bar-01（commit 724ff0f1332da3cabb0e77109b8fc21816542e90），并导出校验隔离 bundle：/Users/jiabinfeng/.gemini/antigravity/brain/da248422-0979-434a-bd46-637706888ea1/scratch/bundles/ |
| 56 | `compose-clarity-and-reading-coach-01` | 写信窗口「可读性与篇幅实时教练」与多端阅读时长估算（Compose Clarity & Reading Coach） | `ee17f85a` | swift-only | 100.8s (salvage) | 已完成单票 compose-clarity-and-reading-coach-01：实现纯 Swift 零依赖的 ComposeClarityEngine（双语阅读时长估算、移动端主题预览与分级、RFC 3676 签名与引用块剥离、占位符/密段落/长主题/过度强调检测及安全句末拆段）、完整 EN/ZH-Hans 本地化 ComposeClarityL10n、ComposeClarityPopov |
| 57 | `signature-studio-and-reply-defaults-01` | 设置页多签名工作室与「新邮件 vs 回复/转发」默认签名策略 | `094d15d0` | swift-only | 84.1s (salvage) | Implemented Signature Studio and context-aware New vs. Reply/Forward signature defaults (`signature-studio-and-reply-defaults-01`): added pure-Swift models, variable interpolation (`{{name}}`, `{{emai |
| 58 | `thread-timeline-filter-and-digest-01` | 会话时间轴 2.0：未读/附件/参与者筛选、线程内检索与 Markdown 纪要复制 | `61842b86` | swift-only | 85.2s (salvage) | Implemented Thread Timeline 2.0 (thread-timeline-filter-and-digest-01) using TDD: added ThreadTimelineInsightsL10n (100% EN/ZH-Hans parity), ThreadTimelineInsightsEngine (thread metrics, participant d |
| 59 | `mcp-automation-and-offline-ops-01` | MCP 3.4：自动化规则、归档保留策略与离线队列运维闭环 | `1b8b7c80` | rust-only+clippy | 106.7s (salvage) | Implemented MCP 3.4 Automation Rules, Retention Policies, and Offline Queue Operations in crates/plume-cli/src/mcp/automation_ops.rs (4 ReadOnly tools, 4 Triage-gated tools, and 3 ReadOnly resources)  |
| 60 | `compose-attachment-budget-and-safety-bar-01` | 写信窗口「附件体积预算仪表条、敏感后缀预警与快速管理」 | `2b5d6485` | swift-only | 165.7s (salvage) | Implemented compose-attachment-budget-and-safety-bar-01: added pure-Swift `ComposeAttachmentBudgetEngine` (25 MiB quota tiering at 75%/100%, 20 MiB strict-provider advisory, errored attachment exclusi |
| 61 | `cli-attachments-and-receipts-ops-01` | CLI 附件检索、批量安全下载与票据报销导出（plume attachments） | `e9325a0b` | rust-only+clippy | 16.4s (salvage) | Implemented `plume attachments` (`list`, `download`, `receipts`) in crates/plume-cli with #![forbid(unsafe_code)], zero new external dependencies, strict filename path-traversal sanitization and colli |
| 62 | `compose-identity-mismatch-guard-01` | 写信窗口「发件身份自动匹配与外部域防误发横幅」 | `2fc7b5b3` | swift-only | 107.1s (salvage) | Implemented Compose Identity & Audience Guard (compose-identity-mismatch-guard-01): pure-Swift ComposeIdentityMatcher engine with RFC 5322 recipient parsing, freemail suppression, tie-broken account s |

## 已剥离黑名单
（暂无）
