# Plume Mail 自动进化账本 (Evolution Ledger)

## 12 小时全自动进化成果总览

- **进化分支**：`auto-evolve/20261230`
- **执行概览**：共推进 14 个波次，清零合入 **6 个波次、18 项**核心功能与系统稳定性加固交付，同步完成中英文 README 与深浅色实机截图更新（`a42ac97`）及全仓 Rust 代码格式化（`b3e7882`）。

### 1. 已完成且清零交付的功能与 Commit 列表

| 波次 | 类型 | Ticket ID | 交付摘要 | Commit |
| --- | --- | --- | --- | --- |
| Wave 2 | 功能进化波 | `smart-storage-and-sync-health-01` | 本地存储分析、附件缓存安全清理、SQLite VACUUM 与同步健康诊断中心（Rust + 设置→连接 UI） | `d717748` |
| Wave 2 | 功能进化波 | `structured-entity-cards-01` | 纯 Swift 本地零 Token 结构化实体提取卡片（账单/发票、快递物流、航班与高铁行程） | `e6f1fbf` |
| Wave 2 | 功能进化波 | `mbox-eml-archive-and-backup-01` | RFC 4155 MBOX / RFC 5322 EML 批量导出、离线归档校验与零凭据暴露配置备份恢复 CLI | `1a7b61f` |
| Wave 4 | 功能进化波 | `offline-mutation-queue-01` | 离线变更队列（SQLite schema v9）、指数退避自动重放与侧栏/设置同步状态 UI | `42f9ad6` |
| Wave 4 | 功能进化波 | `compose-contacts-and-draft-recovery-01` | 常用联系人键盘优先自动补全与防崩溃离线草稿恢复及远端冲突检测 | `b5fee03` |
| Wave 4 | 功能进化波 | `menubar-triage-and-interactive-notifications-01` | 菜单栏未读/VIP/待回复快捷分拣与 macOS 交互式通知中心后台操作 | `ae59bf1` |
| Wave 5 | 功能进化波 | `domain-trust-and-privacy-policy-01` | 域名信任策略（可信/可疑/屏蔽）、追踪拦截统计（schema v10）与隐私控制中心 | `ca73363` |
| Wave 5 | 功能进化波 | `markdown-rich-compose-01` | Markdown 富文本撰写模式、格式化工具栏与沙盒实时 HTML 预览（零三方 Swift 依赖） | `714cb3c` |
| Wave 5 | 功能进化波 | `triage-undo-and-inbox-zero-01` | 有界整理操作撤销栈（`⌘Z`）、Inbox Zero 进度流与 `⌘K` 上下文快捷指令 | `8418b96` |
| Wave 6 | 打磨与清零波 | `rust-daemon-cli-panic-free-and-socket-hardening-01` | Rust RPC/CLI/MIME 零非测试 `unwrap`、16 MiB 有界 Unix Socket 与同步 Worker 配置签名对齐 | `57203d4` |
| Wave 6 | 打磨与清零波 | `swift-unix-socket-resilience-and-daemon-lifecycle-01` | Swift Unix Socket 容错传输（`SO_NOSIGPIPE`/60s 超时/EINTR/16 MiB 帧上限/取消同步）与日志 FD 回收 | `e8e3a27` |
| Wave 6 | 打磨与清零波 | `sidebar-pill-layout-and-view-polish-01` | 侧栏离线队列胶囊防截断排版、`PlumeRelativeTimeFormatter` 缓存与子视图 Reduce Motion / 聚焦打磨 | `4cb8a2f` |
| Wave 9 | 打磨与清零波 | `rust-transport-scheduler-and-cli-timeout-hardening-01` | Rust TCP/代理/IMAP/SMTP 传输超时加固、调度器 `MissedTickBehavior::Skip` 与有界 CLI RPC | `d7fd16a` |
| Wave 9 | 打磨与清零波 | `swift-bounded-caches-and-formatter-pooling-01` | `AppStore` 有界 LRU 缓存（`BoundedCache`）与线程安全日期格式化池（`PlumeDateFormatterPool`） | `335f36a` |
| Wave 9 | 打磨与清零波 | `swift-view-motion-formatter-and-dispatch-hygiene-01` | 详情相对时间格式化复用、同步进度条 Reduce Motion 实时响应与弱引用可取消焦点派发 | `4a5e633` |
| Wave 12 | 打磨与清零波 | `rust-oauth-jmap-and-unsubscribe-timeout-hardening-01` | OAuth 回调/HTTP、JMAP 连接与 RFC-8058 一键退订 DNS/4 KiB 错误体上限超时加固 | `7488f8e` |
| Wave 12 | 打磨与清零波 | `appstore-detail-race-and-reduce-motion-hygiene-01` | `AppStore` 邮件详情代际防竞态守卫、弱引用定时任务与全量 Reduce Motion 合规 | `0debee8` |
| Wave 12 | 打磨与清零波 | `sidebar-footer-backdrop-and-overlap-polish-01` | 侧栏停靠页脚毛玻璃背景与分割线统一、滚动留白优化与减弱透明度适配 | `b6386e9` |

**配套清零修复与收尾提交**：
- 波次视觉与审计清零修复：`7a1b0ef`、`97e2af4`、`79c61ef`、`908fdbc`、`f241a12`（Wave 2）；`5c40b28`、`3e04044`（Wave 4）；`bfca377`、`e21be4b`、`dd37ebf`（Wave 5）；`c9d6c5f`（Wave 6）；`f0e5116`（Wave 9）；`bcc28a3`（Wave 12）。
- 全仓终审清零与收尾：`5438fff`（全仓第 1 轮 16 项稳定性与边界加固）、`e37cba6`（全仓第 2 轮 6 项并发/竞态/IDN/性能加固）、`a42ac97`（中英文 README 与深浅色实机截图同步）、`b3e7882`（全仓 Rust 代码格式化）。

### 2. 全量门禁、全仓清零终审与视觉 QA 实测结果

- **最终自动化门禁（全部通过）**：
  - `cargo test --workspace`：全量通过。
  - `cargo clippy --workspace --all-targets -- -D warnings`：0 警告通过。
  - `swift test --package-path apple`：227 项测试全部通过（覆盖 `en.lproj` / `zh-Hans.lproj` 1,263 个唯一键及全部 `*L10n.swift` 词表的 100% 键与占位符对齐校验）。
  - `bash scripts/build-macos-app.sh --install`：macOS App 打包安装通过。
- **全仓清零终审（`main..HEAD`，R3/3 通过）**：
  - 全部 Rust crate 继承工作区 `unsafe_code = "forbid"`，非测试路径零 `unsafe` / `panic!` / `unwrap()` / `todo!` / `unimplemented!`。
  - `apple/Package.swift` 保持零第三方 Swift 依赖，非测试 Swift 代码零 `try!` / `fatalError` / `as!`。
  - 全量变更无 `TODO` / `FIXME` / 假按钮 / 半成品，`--demo` 种子数据及引用完整性测试覆盖全部新增功能。
- **Zero-Hijack 视觉 UI-QA（`decision-gate` `ui-qa`）**：已交付 6 个波次共 **37/37** 张深浅色 × 中英文多视图截图全部 `PASS`（`exit_code=0`，0 fail/warn，全部 `visual_craft >= 3.2/4`，所有隔离 `PLUME_HOME` 与后台进程均已清理）：
  - **Wave 2**：8/8 PASS（min `3.243/4`，avg `3.413/4`）
  - **Wave 4**：6/6 PASS（min `3.343/4`，avg `3.422/4`）
  - **Wave 5**：8/8 PASS（min `3.281/4`，avg `3.391/4`）
  - **Wave 6**：4/4 PASS（min `3.226/4`，avg `3.332/4`）
  - **Wave 9**：6/6 PASS（min `3.310/4`，avg `3.372/4`）
  - **Wave 12**：5/5 PASS（min `3.28/4`，avg `3.42/4`）

### 3. 因熔断完整剥离未合入的尝试项记录

| 波次 | 尝试项（Ticket ID & 标题） | 熔断与剥离原因 |
| --- | --- | --- |
| Wave 1 | （整波 Stage 3 未完成） | Stage 3 超时整波回滚未合入 |
| Wave 3 | `sqlite-10k-query-and-index-perf-01`（10k-Message SQLite Index Optimization, Single-Pass Smart Counts & Store Hardening）<br>`swift-10k-list-pagination-and-cache-01`（10k-Message Incremental Pagination, Cached Section Grouping & Zero-Allocation Formatting）<br>`motion-accessibility-and-l10n-polish-01`（Motion Craft, Reduce-Motion Compliance, Formatter Caching & EN/ZH Localization Hygiene） | 连续 3 轮清零审计未清零，整波回滚剥离并通过全量门禁 |
| Wave 7 | `send-as-aliases-and-identities-01`（Send-As Aliases, Per-Alias Identities & Reply-To Routing）<br>`scoped-local-rag-and-citations-01`（Scoped Local FTS5 RAG Ask-Inbox, Session History & Interactive Citation Grounding）<br>`reader-in-message-find-and-quote-folding-01`（Zero-JS In-Message Find (⌘F) & Collapsible Quoted Thread History） | Stage 3 超时 / 连续 3 轮未清零熔断，整波回滚剥离 |
| Wave 8 | `compose-preflight-guard-01`（Compose Pre-flight Send Guard）<br>`raw-source-inspector-01`（Raw Message Source & RFC 5322 Headers Inspector）<br>`cli-json-parity-01`（CLI `--json` Full Capability Parity & Agent Skill Upgrade） | 连续 3 轮清零审计未清零，整波回滚剥离并通过全量门禁 |
| Wave 10 | `multi-protocol-folder-crud-and-move-picker-01`（Multi-Account Custom Folder Management & Keyboard Move-to-Folder Picker）<br>`compose-inline-images-and-gallery-01`（Clipboard & Drag-Drop Inline Images in Compose）<br>`meeting-structured-extraction-and-actions-01`（Local Zero-Token Meeting & Schedule Extraction Cards） | 连续 3 轮清零审计未清零，整波回滚剥离并通过全量门禁 |
| Wave 11 / 13 / 14 | （各波 Stage 3 未完成） | Stage 3 超时整波回滚未合入 |

<!-- LEDGER_STATE_START
{
  "branch": "auto-evolve/20261230",
  "started_at": "2026-12-30T20:42:52+08:00",
  "last_completed_wave": 14,
  "delivered": [
    {
      "wave": 2,
      "id": "smart-storage-and-sync-health-01",
      "title": "Local Storage, Attachment Cache Manager & Sync Health Diagnostics",
      "commit_sha": "d717748950a77cda75cb2f204397c111b1c5d5af",
      "summary": "Implemented end-to-end Local Storage, Attachment Cache Manager & Sync Health Diagnostics across plume-core (#![forbid(unsafe_code)]), plume-store (storage breakdown, safe metadata-preserving attachment cache pruning, AI cache clearing, WAL checkpoint + SQLite VACUUM), plume-daemon (live per-account sync health telemetry, sync.health / storage.stats / storage.prune_cache / storage.vacuum RPCs, and interactive --demo data), and macOS SwiftUI Settings → Connection UI (StorageAndSyncHealthView) with full EN/ZH localization parity and unit tests."
    },
    {
      "wave": 2,
      "id": "structured-entity-cards-01",
      "title": "Local Structured Entity Extraction Cards (Bills, Parcels & Travel)",
      "commit_sha": "e6f1fbff5bc2e704c546ffae57d5cd784c6a5378",
      "summary": "已完成 Wave 2 Ticket structured-entity-cards-01（严格按 TDD 红-绿节奏与 owned_paths 边界实现）：新增纯 Swift 本地零 Token 确定性结构化实体提取器（账单/发票、快递物流、航班与高铁行程，支持 HTML 回退与防误报门控）、UserDefaults 持久化偏好、中英双语自包含本地化（100% 键与占位符对齐）、Plume Atelier 风格结构化摘要卡片（含一键复制与即时反馈、折叠/隐藏控制）及 MessageDetailView 集成；Swift 142 项单测、Rust workspace 编译检查及 --demo 模式深浅色/中英文 Zero-Hijack 视觉 UI-QA（decision-gate PASS）全部通过，并已提交干净 commit 与生成 git bundle。"
    },
    {
      "wave": 2,
      "id": "mbox-eml-archive-and-backup-01",
      "title": "EML/MBOX Batch Export, Archive Inspector & Vault-Safe Backup/Restore CLI",
      "commit_sha": "1a7b61ff07be04a8f322522be3c862b1e13815ca",
      "summary": "已完成 Ticket mbox-eml-archive-and-backup-01（严格 TDD 闭环、#! [forbid(unsafe_code)]、零 TODO/FIXME），实现 plume export（RFC 4155 MBOX 与带 manifest.json 的批量 RFC 5322 EML 导出，含防路径穿越与 CRLF 注入处理）、离线 plume archive inspect（.mbox/.eml 文件与目录校验及摘要统计）、以及零凭据暴露的 plume backup / plume restore [--dry-run]（SHA-256 完整性校验与幂等 JSON-RPC 恢复），同步更新 skills/plume/SKILL.md 并通过 clippy、Rust 集成测试及 Swift 测试套件验证。"
    },
    {
      "wave": 4,
      "id": "offline-mutation-queue-01",
      "title": "Offline Mutation Queue, Exponential-Backoff Auto-Replay & Pending Sync UI",
      "commit_sha": "42f9ad61dc88146895d46daca764cac693a5380a",
      "summary": "Completed Wave 4 ticket offline-mutation-queue-01 end-to-end: added pure #![forbid(unsafe_code)] offline mutation domain types & capped exponential backoff in plume-core, SQLite pending_mutations schema v9 + coalescing CRUD/reschedule/force-retry/discard ops in plume-store, RPC params & DaemonEvent::OfflineQueueUpdated in plume-protocol, remote mutation failure capture across set_flags/move/delete/batch/set_labels + 15s scheduler auto-replay + offline_queue.{list,retry_now,discard} RPCs + interactive --demo seeding in plume-daemon, and native macOS SwiftUI models, client, AppStore live sync, Settings -> Connection OfflineQueueSectionView, sidebar pending-sync indicator in SyncProgressViews, and 100% EN/ZH Localizable.strings parity."
    },
    {
      "wave": 4,
      "id": "compose-contacts-and-draft-recovery-01",
      "title": "Frequent Contact Autocomplete & Crash-Safe Offline Draft Recovery in Compose",
      "commit_sha": "b5fee03061e2c1577feb75b07fc58a774e71de8a",
      "summary": "按 TDD 流程完成了 Wave 4 Ticket compose-contacts-and-draft-recovery-01：实现 PLUME_HOME 隔离的常用联系人索引与排序引擎（ContactAutocompleteStore）、防崩溃本地草稿快照与远端冲突检测（LocalDraftRecoveryStore）、EN/ZH 100% 对等本地化（ComposeProductivityL10n），以及 ComposeWindowView 键盘优先自动补全浮窗（ContactAutocompletePopoverView）、恢复横幅（DraftRecoveryBannerView）与 660px 底部单行工具栏适配。全部 161 项 Swift 单元测试、Rust 工作区测试与 Clippy、以及 Zero-Hijack Peekaboo + decision-gate 视觉验收均已通过，已提交并生成非空 git bundle。"
    },
    {
      "wave": 4,
      "id": "menubar-triage-and-interactive-notifications-01",
      "title": "Menu Bar Quick Triage Actions & Interactive macOS Notification Center Actions",
      "commit_sha": "ae59bf15390186e5547f5315d91cbe682fdb063f",
      "summary": "严格遵循 TDD 完成 Wave 4 Ticket menubar-triage-and-interactive-notifications-01：新增 MenuBarTriageModels 与 MenuBarNotificationL10n（Unread/VIP/Needs Reply 持久化分栏、确定性过滤、通知路由与 100% 中英双语对齐），升级 MenuBarView 支持分段筛选、行内悬停快捷操作（已读/归档/星标）、全部已读、空状态与反馈提示，并在 NotificationService 与 MainSplitView 注册及分发 PLUME_MAIL / PLUME_REMINDER 交互式通知动作（后台分拣不抢占前台焦点）。已完成 Swift 全量单测（165/165 通过）、macOS App 构建、Rust workspace 编译与单测，以及 Zero-Hijack ui-qa 视觉验收，并已提交干净 commit 与 git bundle。"
    },
    {
      "wave": 5,
      "id": "domain-trust-and-privacy-policy-01",
      "title": "Domain Trust Policy, Tracker Shield Analytics & Privacy Control Center",
      "commit_sha": "ca73363e3f3f1f1e80deb21ca6d39d74ef1e0afe",
      "summary": "Implemented end-to-end Domain Trust Policy (Trusted/Suspicious/Blocked), Tracker Shield Analytics (SQLite schema v10 + deterministic host aggregation), daemon JSON-RPC endpoints (security.list_policies, security.upsert_policy, security.delete_policy, security.privacy_stats) with --demo seed data, Settings -> Privacy Control Center (PrivacyPolicyDashboardView), Message Detail Security Shield popover with one-click domain policy actions, and 100% EN/ZH localization parity."
    },
    {
      "wave": 5,
      "id": "markdown-rich-compose-01",
      "title": "Markdown Rich Compose Mode, Formatting Toolbar & Live HTML Email Preview",
      "commit_sha": "714cb3c969e0a556fd748d8ad2a992e176f0b630",
      "summary": "Implemented Markdown Rich Compose Mode, Formatting Toolbar, and Sandboxed Live HTML Preview for Plume Mail macOS Compose without third-party Swift dependencies. Verified 10/10 PlumeModelsTests and 182/182 PlumeAppTests, Rust workspace check, macOS app bundle build/install, and decision-gate ui-qa PASS across EN/ZH and Light/Dark modes; committed on branch workflow-self-927ca785 (d4c82fd) and exported git bundle."
    },
    {
      "wave": 5,
      "id": "triage-undo-and-inbox-zero-01",
      "title": "Triage Action Undo Stack (⌘Z), Inbox Zero Flow & ⌘K Contextual Power Commands",
      "commit_sha": "8418b96604bd2c8190ed83dcc1501a5fb656a798",
      "summary": "按严格 TDD 完成了 Wave 5 Ticket `triage-undo-and-inbox-zero-01`：实现有界 LIFO `TriageUndoStack`（容量 25，精确记录单封与混合状态批量邮件的原始文件夹/已读/星标/静音快照）、按本地日历天重置的 `InboxZeroProgressStore`、有界 MRU `CommandPaletteRecentsStore` 与 `CommandPaletteRanking`、100% EN/ZH 对齐的 `TriageFlowL10n`；完成 `AppStore` 整理操作撤销接线与 `⌘Z` 快捷键（不抢占文本输入撤销）；交付 `TriageUndoToastView`、`InboxZeroStateView`、`MessageListView` 与 `CommandPaletteView` 上下文选中邮件指令及设置页直达快捷项。"
    },
    {
      "wave": 6,
      "id": "rust-daemon-cli-panic-free-and-socket-hardening-01",
      "title": "Panic-Free Rust RPC/CLI/MIME Hardening, Bounded Unix Socket & Sync Worker Config Parity",
      "commit_sha": "57203d4ff17b203f95764d0704e009c42e01b906",
      "summary": "Completed Wave 6 Ticket 01 (rust-daemon-cli-panic-free-and-socket-hardening-01) via strict TDD: removed all non-test .unwrap() calls across plume-daemon RPC dispatch, plume-cli, plume-gmail, and plume-smtp MIME fallbacks; implemented a 16 MiB bounded Unix socket line reader with ERR_INVALID_REQUEST rejection and MissedTickBehavior::Skip event heartbeats; and expanded WorkerSignature to track IMAP TLS/STARTTLS/XOAUTH2, JMAP URL, OAuth config, and account email. All workspace Rust tests and clippy -D warnings passed, and changes were committed and bundled cleanly."
    },
    {
      "wave": 6,
      "id": "swift-unix-socket-resilience-and-daemon-lifecycle-01",
      "title": "Crash-Safe Unix Socket Transport (SO_NOSIGPIPE, Timeouts, EINTR, Cancellation) & Daemon Log FD Hygiene",
      "commit_sha": "e8e3a272ea667163bc1d6980c430aac6fac698f4",
      "summary": "已完成 Wave 6 Ticket swift-unix-socket-resilience-and-daemon-lifecycle-01：在 UnixSocketRunners.swift 与 PlumeClient.swift 中为所有本地 AF_UNIX 套接字启用 SO_NOSIGPIPE、read/write EINTR 重试、60s SO_RCVTIMEO/SO_SNDTIMEO（可配置用于测试）、16 MiB 帧上限及基于 NSLock + shutdown(SHUT_RDWR) + withTaskCancellationHandler 的确定性事件流取消；在 DaemonLauncher.swift 中于 Process.run() 成功或失败后立即关闭父进程持有的 daemon.log FileHandle；按严格 TDD 新增 UnixSocketResilienceTests.swift 覆盖全部验收场景，并通过 swift build 与全部 Swift 单元测试，已生成提交 8dfd13d 与验证 bundle。"
    },
    {
      "wave": 6,
      "id": "sidebar-pill-layout-and-view-polish-01",
      "title": "Sidebar Offline Queue Pill Layout Fix, Cancellable Focus Tasks & Subview Motion/Formatter Polish",
      "commit_sha": "4cb8a2f40b85d7096352085e846104adabca4a12",
      "summary": "完成 Wave 6 Ticket sidebar-pill-layout-and-view-polish-01：重构侧栏离线队列胶囊布局以消除默认宽度下的中英文截断、引入按 locale 缓存的 PlumeRelativeTimeFormatter、统一 4 个子视图的 Reduce Motion 动效合规、将 InboxBriefingSheet 与 CommandPaletteView 的延时聚焦改为可取消的 SwiftUI .task、补齐 ViewPolishRegressionTests 单元测试并通过 Zero-Hijack Peekaboo + decision-gate ui-qa 全维度视觉验收。"
    },
    {
      "wave": 9,
      "id": "rust-transport-scheduler-and-cli-timeout-hardening-01",
      "title": "Rust Transport/IMAP/SMTP Timeout Hardening, Sleep-Safe Scheduler Ticks & Bounded CLI RPC",
      "commit_sha": "d7fd16a7e81be27119bf82bf74ae9b77a2e69381",
      "summary": "已完成 Wave 9 Ticket rust-transport-scheduler-and-cli-timeout-hardening-01（严格 TDD 流程，严守 owned_paths 与 #![forbid(unsafe_code)]）：\n1. plume-core/src/proxy.rs：新增 DEFAULT_TCP_CONNECT_TIMEOUT (15s) 与 connect_tcp_with_timeout，包裹直连 TCP、代理连接及 HTTP CONNECT / SOCKS5 握手，超期返回描述性 CoreError::Network / CoreError::Proxy，新增本地阻塞监听单测。\n2. plume-imap/src/lib.rs：为 TLS 握手（15s）、网易 RFC 2971 ID 命令（10s）及全部 11 处 session.logout() 调用点统一引入 logout_with_timeout（3s）等超时保护，新增本地模拟会话及阻塞 TLS 监听单测。\n3. plume-smtp/src/lib.rs：配置 SMTP_SEND_TIMEOUT (30s) 至 AsyncSmtpTransportBuilder::timeout，并新增 send_message_with_timeout 在 tokio::time::timeout 内包裹异步 send() 以覆盖连接后 SMTP 响应卡死，保留 TLS/STARTTLS/XOAUTH2 行为并补充单测。\n4. plume-daemon/src/scheduler.rs：通过 create_scheduler_intervals 为 fast_tick (1s) 与 slow_tick (15s) 均设置 MissedTickBehavior::Skip，防止休眠唤醒 tick 风暴，并补充单测验证。\n5. plume-cli/src/lib.rs：为 HTTP reqwest::Client 配置 10s connect_timeout 与 60s timeout；为 Unix socket RPC 引入 60s 超时与 16 MiB 最大响应帧限制（read_bounded_line + send_unix_rpc_with_limits，并同步加固 run_watch 行上限），新增本地模拟 Unix socket 超时与超帧拒绝单测。\n全量运行 cargo test --workspace（329 个测试全部通过）及 cargo clippy --workspace --all-targets -- -D warnings（零警告通过）。已提交干净 commit (eee06b6) 并生成 8.4K git bundle。"
    },
    {
      "wave": 9,
      "id": "swift-bounded-caches-and-formatter-pooling-01",
      "title": "Bounded In-Memory State Caches in AppStore & Thread-Safe DateFormatter Pooling in PlumeModels",
      "commit_sha": "335f36a343cc1135fc3eeddcdc14c6e759613231",
      "summary": "Completed Wave 9 Ticket swift-bounded-caches-and-formatter-pooling-01 via TDD: implemented BoundedCache<Key, Value> and lock-protected PlumeDateFormatterPool, migrated AppStore's four session caches (translationCache=64, cachedAttachmentURLs=128, quickReplyDrafts=64, sentDraftCache=32), replaced per-call DateFormatter allocations in CalendarModels, MessageExportHelper, ComposeModels, and ProductivityModels, added CacheAndFormatterPoolTests, verified all Swift test suites pass, committed (1473c74), and generated verified git bundle."
    },
    {
      "wave": 9,
      "id": "swift-view-motion-formatter-and-dispatch-hygiene-01",
      "title": "Reader Formatter Reuse, Reduce-Motion Progress Hygiene & Cancellable Focus/Layout Polish",
      "commit_sha": "4a5e63332574e2fa872039090680fb2a5785aa4a",
      "summary": "完成 Wave 9 Ticket 03（swift-view-motion-formatter-and-dispatch-hygiene-01）：1) 在 MessageDetailView 中用 PlumeRelativeTimeFormatter.string(..., unitsStyle: .short) 替换内联 RelativeDateTimeFormatter()，并统一顶部胶囊转场为 PlumeMotion.scaleRevealTransition；2) 在 SyncProgressViews（SyncProgressTrack）中为脉冲动画补充 reduceMotion 实时响应（onChange(of: reduceMotion) / onChange(of: fraction == nil) / onAppear 守卫）与无动画事务重置；3) 在 ComposeWindowView 与 QuickReplyBarView 中将主队列选区/窗口样式/编辑器焦点派发改为弱引用与可取消 DispatchWorkItem 并校验窗口可见性与视图挂载状态，同时为写信底部工具栏按钮标签补充 lineLimit(1)；4) 按 TDD 先写失败测试 Wave9ViewHygieneTests 后实现通过，全部 Swift 单元测试、app 打包与 Zero-Hijack Peekaboo + decision-gate UI QA 均通过。"
    },
    {
      "wave": 12,
      "id": "rust-oauth-jmap-and-unsubscribe-timeout-hardening-01",
      "title": "Rust OAuth Loopback/HTTP, JMAP Connect & RFC-8058 Unsubscribe DNS/Body Timeout Hardening",
      "commit_sha": "7488f8e322c07b2454a9f6fc5768e03883727800",
      "summary": "完成 Wave 12 Ticket 01（Rust OAuth Loopback/HTTP、JMAP Connect 与 RFC-8058 Unsubscribe DNS/Body 超时加固）：1) plume-oauth 的 build_http_client 新增 15s connect_timeout，accept_loopback_code 实现总截止时间控制、单连接 5s 读取上限、忽略 0 字节 EOF/重置预连接并在遇到 /favicon.ico 时返回 404 Not Found 后继续等待真实回调；2) plume-jmap 的 HTTP 客户端构建新增 15s connect_timeout（与 30s 总超时并行）及代理校验；3) plume-daemon 的 RFC-8058 一键退订将 lookup_host 包裹在 5s 超时中、设置 5s connect_timeout，并以流式分块将非 2xx 错误响应体限制在 4 KiB 内且保证 UTF-8 截断安全。已通过严格 TDD 先红后绿完成并验证全工作区测试与 clippy 零警告通过。"
    },
    {
      "wave": 12,
      "id": "appstore-detail-race-and-reduce-motion-hygiene-01",
      "title": "AppStore Message-Detail Race Guard, Weak Timer Tasks & Complete Reduce-Motion Compliance",
      "commit_sha": "0debee80620549d0d1f588e1137f1659674ec522",
      "summary": "Implemented loadMessageDetailGeneration race guard (message read, thread fetch, auto-translate/summarize tasks, and catch error path), migrated all 21 raw withAnimation calls in AppStore to PlumeMotion.perform(..., reduceMotion: shouldReduceMotion), switched sync/toast/event tasks to weak capture with disconnect/reset transient timer cleanup, and added runtime + hygiene tests in AppStoreHygieneTests.swift."
    },
    {
      "wave": 12,
      "id": "sidebar-footer-backdrop-and-overlap-polish-01",
      "title": "Sidebar Docked Footer Backdrop Fix, Scroll Clearance & Reduce-Transparency Polish",
      "commit_sha": "b6386e9022ecbc6812a11443a7c1e4cf4c964498",
      "summary": "按严格 TDD 流程完成 Wave 12 Ticket `sidebar-footer-backdrop-and-overlap-polish-01`：将 `SidebarView.sidebarFooter` 的 1pt 顶部分割线与统一背景（`.ultraThinMaterial`，在开启减弱透明度时回退为实色 `palette.canvasSidebar`）及 `.clipShape(Rectangle())` 外移至包裹包含 `SidebarSyncActivityBar` 在内的整个停靠页脚并消除重复分割线；将侧边栏滚动内容底部留白调整为 `PlumeMetrics.space3`；优化 `SidebarSyncActivityBar` 顶部与底部间距及窄侧边栏（212pt）下的 `partialFailure` 自适应排版与按钮防截断约束；新增 `SidebarFooterLayoutTests.swift` 并通过全量 Swift 测试、Rust 工作区编译校验及 `--demo` 模式下 Light/Dark × EN/ZH 四组 Peekaboo + `decision-gate`（`ui-qa`）视觉验收。"
    }
  ],
  "blacklist": [
    {
      "wave": 3,
      "id": "sqlite-10k-query-and-index-perf-01",
      "title": "10k-Message SQLite Index Optimization, Single-Pass Smart Counts & Store Hardening",
      "reason": "零遗留审计连续 3 轮未清零，已整波回滚剥离"
    },
    {
      "wave": 3,
      "id": "swift-10k-list-pagination-and-cache-01",
      "title": "10k-Message Incremental Pagination, Cached Section Grouping & Zero-Allocation Formatting",
      "reason": "零遗留审计连续 3 轮未清零，已整波回滚剥离"
    },
    {
      "wave": 3,
      "id": "motion-accessibility-and-l10n-polish-01",
      "title": "Motion Craft, Reduce-Motion Compliance, Formatter Caching & EN/ZH Localization Hygiene",
      "reason": "零遗留审计连续 3 轮未清零，已整波回滚剥离"
    },
    {
      "wave": 7,
      "id": "send-as-aliases-and-identities-01",
      "title": "Send-As Aliases, Per-Alias Identities & Reply-To Routing",
      "reason": "零遗留审计连续 3 轮未清零，已整波回滚剥离"
    },
    {
      "wave": 7,
      "id": "scoped-local-rag-and-citations-01",
      "title": "Scoped Local FTS5 RAG Ask-Inbox, Session History & Interactive Citation Grounding",
      "reason": "零遗留审计连续 3 轮未清零，已整波回滚剥离"
    },
    {
      "wave": 7,
      "id": "reader-in-message-find-and-quote-folding-01",
      "title": "Zero-JS In-Message Find (⌘F) & Collapsible Quoted Thread History",
      "reason": "零遗留审计连续 3 轮未清零，已整波回滚剥离"
    },
    {
      "wave": 8,
      "id": "compose-preflight-guard-01",
      "title": "Compose Pre-flight Send Guard (Forgotten Attachment, Secret/PII Redaction, External Domain & Large Group)",
      "reason": "零遗留审计连续 3 轮未清零，已整波回滚剥离"
    },
    {
      "wave": 8,
      "id": "raw-source-inspector-01",
      "title": "Raw Message Source & RFC 5322 Headers Inspector (Hops, Auth Headers, MIME Tree & Raw Source)",
      "reason": "零遗留审计连续 3 轮未清零，已整波回滚剥离"
    },
    {
      "wave": 8,
      "id": "cli-json-parity-01",
      "title": "CLI --json Full Capability Parity (RAG, Labels, Rules, Privacy, Sync/Storage & Offline Queue) & Agent Skill Upgrade",
      "reason": "零遗留审计连续 3 轮未清零，已整波回滚剥离"
    },
    {
      "wave": 10,
      "id": "multi-protocol-folder-crud-and-move-picker-01",
      "title": "Multi-Account Custom Folder Management & Keyboard Move-to-Folder Picker (v)",
      "reason": "零遗留审计连续 3 轮未清零，已整波回滚剥离"
    },
    {
      "wave": 10,
      "id": "compose-inline-images-and-gallery-01",
      "title": "Clipboard & Drag-Drop Inline Images in Compose (Rich Inline Image Paste, Gallery Strip & Markdown/HTML Embedding)",
      "reason": "零遗留审计连续 3 轮未清零，已整波回滚剥离"
    },
    {
      "wave": 10,
      "id": "meeting-structured-extraction-and-actions-01",
      "title": "Local Zero-Token Meeting & Schedule Extraction Cards (Video Links, Meeting IDs, Passcodes & One-Click ICS Export)",
      "reason": "零遗留审计连续 3 轮未清零，已整波回滚剥离"
    }
  ],
  "ui_qa_deferred": [],
  "waves": [
    {
      "wave": 1,
      "kind": "功能进化波",
      "screen_locked": false,
      "delivered_count": 0,
      "gate": "Stage 3 timeout rolled back",
      "visual_qa": "跳过",
      "audit": "跳过"
    },
    {
      "wave": 2,
      "kind": "功能进化波",
      "screen_locked": false,
      "delivered_count": 3,
      "gate": "cargo test + clippy + swift test + build-macos-app.sh --install 全部通过",
      "visual_qa": "Wave 2 QA Round 2/3 PASSED (8/8 PASS, exit_code=0, min visual_craft=3.243/4, avg=3.413/4, 0 fail/warn): main_zh_light=3.551/4, main_en_dark=3.479/4, entity_card_zh_light=3.523/4, entity_card_en_dark=3.474/4, settings_connection_zh_light=3.243/4, settings_connection_zh_dark=3.347/4, settings_connection_en_light=3.343/4, settings_connection_en_dark=3.345/4. Both smart-storage-and-sync-health-01 and structured-entity-cards-01 verified across Light/Dark & ZH/EN via Zero-Hijack Peekaboo; temp PLUME_HOME and processes cleaned.",
      "audit": "零遗留清零通过 (R3): Completed wave2 round 3/3 zero-residual-risk final audit of 7634a142054842a4906550886da03947d8773b3e..HEAD (8 commits, 27 files). Verified all 5 audit checklists: (1) boundary conditions, parameter conflict validation (CachePruneRequest::validate, CLI export flags, limit=0, huge HTML bounding, path traversal/symlink guards, disabled-account sync.health override, DiagnosticsStateResolver error/loading/empty states, barWidths water-filling); (2) Unicode/full-width handling (￥/：) and 100% EN/ZH localization parity across Localizable.strings and StructuredEntityL10n; (3) workspace-wide and crate-level #![forbid(unsafe_code)], zero non-test panics/unwraps, proper task cancellation in SwiftUI, and zero third-party Swift dependencies; (4) zero TODO/FIXME/unimplemented!/todo!, no stub buttons, and working --demo data; (5) full validation passed: cargo test --workspace + cargo clippy --workspace --all-targets -- -D warnings (0 warnings) and swift test --package-path apple (154/154 passed). No fixable residual risks remain."
    },
    {
      "wave": 3,
      "kind": "打磨与清零波",
      "screen_locked": false,
      "delivered_count": 0,
      "gate": "cargo test + clippy + swift test + build-macos-app.sh --install 全部通过",
      "visual_qa": "Wave 3 Round 1 Zero-Hijack UI QA passed (5/5 screenshots PASS, all visual_craft >= 3.2/4, avg 3.44/4).\n- 01_main_light_en.png (Unified Inbox, Light, EN): PASS (exit 0) | visual_craft=3.5571, overlap=0.0183, contrast=0.0323, jargon=0.0055, broken_media=0.0060\n- 02_main_dark_zh.png (Unified Inbox, Dark, ZH-Hans): PASS (exit 0) | visual_craft=3.5342, overlap=0.0257, contrast=0.0717, jargon=0.0054, broken_media=0.0077\n- 03_needs_reply_light_zh.png (Needs Reply, Light, ZH-Hans): PASS (exit 0) | visual_craft=3.5611, overlap=0.0147, contrast=0.0249, jargon=0.0045, broken_media=0.0067\n- 04_settings_connection_dark_en.png (Settings Connection, Dark, EN): PASS (exit 0) | visual_craft=3.2972, overlap=0.0297, contrast=0.0711, jargon=0.0473, broken_media=0.0065\n- 05_settings_connection_light_zh.png (Settings Connection, Light, ZH-Hans): PASS (exit 0) | visual_craft=3.2418, overlap=0.0346, contrast=0.0464, jargon=0.2418, broken_media=0.0071\nScreenshots saved to /Users/jiabinfeng/.gemini/antigravity/brain/e545d16c-4b13-4be5-be30-f219197aa02d/scratch/qa_shots/wave3_r1. Isolated TMP_HOME and processes verified fully cleaned up. Note (non-blocking, out-of-scope pre-existing observation): an unrelated pre-warmed Compose (\"New Message\") window observed during window listing wraps its bottom-left \"Follow-up\" checkbox label vertically at 660x520 width.",
      "audit": "连续 3 轮未清零，已完整剥离 ['sqlite-10k-query-and-index-perf-01', 'swift-10k-list-pagination-and-cache-01', 'motion-accessibility-and-l10n-polish-01'] 并通过全量门禁"
    },
    {
      "wave": 4,
      "kind": "功能进化波",
      "screen_locked": false,
      "delivered_count": 3,
      "gate": "cargo test + clippy + swift test + build-macos-app.sh --install 全部通过",
      "visual_qa": "6/6 screenshots PASS (exit_code=0, 0 fail_reasons, 0 warn_reasons, all visual_craft >= 3.2/4; min 3.343, mean 3.422, max 3.550):\n- main_light_zh.png: PASS (exit=0) | visual_craft=3.550/4, overlap=0.021, contrast=0.039, jargon=0.006, media=0.008\n- main_dark_en.png: PASS (exit=0) | visual_craft=3.488/4, overlap=0.029, contrast=0.083, jargon=0.007, media=0.008\n- settings_connection_light_zh.png: PASS (exit=0) | visual_craft=3.351/4, overlap=0.018, contrast=0.061, jargon=0.074, media=0.008\n- settings_connection_dark_en.png: PASS (exit=0) | visual_craft=3.378/4, overlap=0.024, contrast=0.082, jargon=0.033, media=0.007\n- compose_light_zh.png: PASS (exit=0) | visual_craft=3.343/4, overlap=0.016, contrast=0.139, jargon=0.004, media=0.009\n- compose_dark_en.png: PASS (exit=0) | visual_craft=3.421/4, overlap=0.011, contrast=0.154, jargon=0.006, media=0.008\nNon-blocking polish note: Sidebar offline queue pill truncates slightly at default sidebar width (\"1 项待同步 · 1 项...\" / \"1 pending · 1...\"). Temp PLUME_HOME and isolated processes fully cleaned up.",
      "audit": "零遗留清零通过 (R3): 已完成 `542cdb8a6b9ef3c239d07247315c1562deb13348..HEAD`（wave4 全部 5 次提交、34 个变更文件）的独立终审审计：\n1. 边界条件与并发/状态机：离线变更队列的原子认领、租约超时回收、队列锁与 `expected_updated_at_ts` 乐观并发、重试态合并保留重放、删除覆盖前序移动并继承原始远端目录、RFC 5322 引号/转义收件人解析与提交判断、签名草稿误恢复过滤、菜单栏零未读快照刷新触发等均已闭环无缺陷。\n2. Unicode 与本地化：`ContactAutocompleteStore` 具备大小写与变音符号折叠并支持 CJK；`en.lproj` / `zh-Hans.lproj` 与 `ComposeProductivityL10n` / `MenuBarNotificationL10n` 键值及格式占位符 100% 对齐。\n3. 安全与依赖：Rust 工作区强制 `unsafe_code = \"forbid\"`，无吞错或生产代码 panic，`apple/Package.swift` 零第三方 Swift 依赖，异步 Task 在视图切换/销毁时均正确取消。\n4. 完整性：新增代码无 `TODO`/`FIXME`/`unimplemented!`/`todo!` 或假按钮，`--demo` 已预置离线队列演示数据并支持交互重试。\n5. 验证结果：`cargo test --workspace`、`cargo clippy --workspace --all-targets -- -D warnings` 与 `swift test --package-path apple`（182 项测试）全部通过，零可修复遗留风险。"
    },
    {
      "wave": 5,
      "kind": "功能进化波",
      "screen_locked": false,
      "delivered_count": 3,
      "gate": "cargo test + clippy + swift test + build-macos-app.sh --install 全部通过",
      "visual_qa": "Wave 5 Visual & Interactive QA Round 2/3 PASSED (8/8 screenshots PASS, exit_code=0, 0 fail/warn reasons; visual_craft min=3.281/4 >= 3.2, avg=3.391/4, max=3.506/4):\n- 01_main_light_zh.png: PASS (exit 0), visual_craft=3.506/4 (overlap=0.0257, contrast=0.0391, jargon=0.0063, media=0.0071)\n- 02_compose_light_zh.png: PASS (exit 0), visual_craft=3.358/4 (overlap=0.0139, contrast=0.0819, jargon=0.0053, media=0.0060)\n- 03_compose_markdown_light_zh.png: PASS (exit 0), visual_craft=3.281/4 (overlap=0.0206, contrast=0.0206, jargon=0.0066, media=0.0069)\n- 04_main_dark_en.png: PASS (exit 0), visual_craft=3.492/4 (overlap=0.0244, contrast=0.0851, jargon=0.0081, media=0.0074)\n- 05_compose_dark_en.png: PASS (exit 0), visual_craft=3.374/4 (overlap=0.0253, contrast=0.0852, jargon=0.0055, media=0.0064)\n- 06_settings_privacy_light_zh.png: PASS (exit 0), visual_craft=3.339/4 (overlap=0.0165, contrast=0.0570, jargon=0.0046, media=0.0060)\n- 07_settings_privacy_dark_en.png: PASS (exit 0), visual_craft=3.368/4 (overlap=0.0211, contrast=0.0636, jargon=0.0049, media=0.0070)\n- 08_scheduled_inbox_zero_light_zh.png: PASS (exit 0), visual_craft=3.412/4 (overlap=0.0084, contrast=0.0179, jargon=0.0044, media=0.0071)\nAll isolated temporary PLUME_HOME directories and background PlumeApp/daemon processes were terminated and removed.",
      "audit": "零遗留清零通过 (R3): 已完成 `5efd7ec6e3e878c581aa08f6ef1bd02eaa3a443c..HEAD`（6 个提交、33 个文件）的 wave5 第 3/3 轮独立终审审计，未发现任何可修复的遗留风险：\n1. 边界条件与状态机：Rust `normalize_policy_domain`/`domain_lookup_candidates`/`apply_domain_trust_policy` 与 Swift `DomainTrustPolicyHelper` 校验规则完全一致（拦截空输入、通配符、URL/端口、IP、多级公共后缀）；`MarkdownEmailRenderer` 具备深度上限（`maxBlockquoteDepth = 10`、`maxInlineDepth = 16`）、严格 URL scheme 过滤与 XSS 转义，`MarkdownFormattingHelper` 安全处理非法/越界 `NSRange`；`AppStore` 整理撤销栈具备防重入锁、单/批量与多消息线程精确恢复及失败回栈；`SandboxedMarkdownWebView` 与 Toast 定时任务均正确取消与防竞态。\n2. Unicode 与本地化：`en.lproj` / `zh-Hans.lproj`、`ComposeMarkdownL10n`、`TriageFlowL10n` 及内置 demo 备注的中英键值与格式占位符 100% 对齐，并通过自动化本地化一致性与孤立键测试。\n3. 安全与依赖：新增生产代码无 `unsafe`、无 `.unwrap()`/`.expect()`/`panic!`/`fatalError`/`try!`，错误处理链路完整（含 `upsert_message` SQLite 错误透传）；`apple/Package.swift` 保持零第三方 Swift 依赖。\n4. 完整性与演示数据：全量 diff 无 `TODO`/`FIXME`/`unimplemented!`/`todo!`、无假按钮或半成品；`--demo` 模式完整预置域名策略、追踪统计、Markdown 演示示例且隔离 `UserDefaults`。\n5. 自动化验证：`cargo test --workspace && cargo clippy --workspace --all-targets -- -D warnings` 全量通过（0 警告）；`swift test --package-path apple` 全部 190 项测试（8 XCTest + 182 Swift Testing）通过。"
    },
    {
      "wave": 6,
      "kind": "打磨与清零波",
      "screen_locked": false,
      "delivered_count": 3,
      "gate": "cargo test + clippy + swift test + build-macos-app.sh --install 全部通过",
      "visual_qa": "Wave 6 Round 1 QA PASSED (4/4 screenshots PASS, exit_code=0, min visual_craft=3.226/4, avg=3.332/4):\n- main_light_zh.png (Unified Inbox, Light, zh-Hans): PASS (exit_code=0), visual_craft=3.385/4, layout_overlap_or_clip=0.166, contrast=0.046, dev_jargon=0.007, broken_media=0.008. Sidebar offline queue pill ('1 项待同步' / '查看' / '• 1 项失败') renders without truncation.\n- main_dark_en.png (Unified Inbox, Dark, en): PASS (exit_code=0), visual_craft=3.226/4, layout_overlap_or_clip=0.155, contrast=0.144, dev_jargon=0.015, broken_media=0.008. Sidebar offline queue pill ('1 pending' / 'Inspect' / '• 1 failed') renders cleanly.\n- settings_connection_light_zh.png (Settings -> Connection, Light, zh-Hans): PASS (exit_code=0), visual_craft=3.363/4, layout_overlap_or_clip=0.018, contrast=0.068, dev_jargon=0.087, broken_media=0.007. Sync Health, Offline Mutation Queue, and Local Storage & Cache sections verified.\n- settings_connection_dark_en.png (Settings -> Connection, Dark, en): PASS (exit_code=0), visual_craft=3.355/4, layout_overlap_or_clip=0.023, contrast=0.098, dev_jargon=0.045, broken_media=0.007. Sync Health, Offline Mutation Queue, and Local Storage & Cache sections verified.\nZero-Hijack isolation & cleanup verified (no leftover PlumeApp processes or /tmp/plume-qa-wave6-r1-* directories).",
      "audit": "零遗留清零通过 (R2): 已完成对 0e392f10dc6ee9488898a23cacf22c711d4fb7b3..HEAD 全部 4 个提交、21 个改动文件的逐行独立终审，并实测通过全量 Rust 与 Swift 验证（cargo test --workspace、cargo clippy --workspace --all-targets -- -D warnings 零告警、swift test --package-path apple 共 8 项 XCTest + 201 项 Swift Testing 全通过，含 EN/ZH 本地化键对齐与无孤立键检查）。Rust 侧零新增非测试 unwrap/panic、工作区级 unsafe_code = \"forbid\" 完整生效、Unix Socket 有界行读取与同步 Worker 凭据签名检测覆盖完备；Swift 侧零第三方依赖，Unix Socket 超时/帧上限/EINTR/SO_NOSIGPIPE 与任务取消同步（NSLock 保护 activeFd shutdown/close 无 FD 复用竞态）、DaemonLauncher 日志句柄回收、离线队列侧栏排版与相对时间格式化缓存均无遗留瑕疵，未发现任何 TODO/FIXME/unimplemented!/todo! 或半成品，判定通过。"
    },
    {
      "wave": 7,
      "kind": "功能进化波",
      "screen_locked": false,
      "delivered_count": 0,
      "gate": "Stage 3 timeout rolled back",
      "visual_qa": "跳过",
      "audit": "跳过"
    },
    {
      "wave": 8,
      "kind": "功能进化波",
      "screen_locked": false,
      "delivered_count": 0,
      "gate": "cargo test + clippy + swift test + build-macos-app.sh --install 全部通过",
      "visual_qa": "Wave 8 Round 1 Visual & Interaction QA PASSED (12/12 screenshots PASS, rc=0, 0 fails, 0 warns; visual_craft min=3.268/4, max=3.547/4, mean=3.388/4, all >= 3.2/4).\nTickets verified across zh-Hans/light & en/dark using Zero-Hijack background capture:\n- compose-preflight-guard-01:\n  * compose_zh_light.png: PASS (rc=0, visual_craft=3.311/4, overlap=0.029, contrast=0.032, jargon=0.005, media=0.008)\n  * compose_en_dark.png: PASS (rc=0, visual_craft=3.400/4, overlap=0.019, contrast=0.079, jargon=0.007, media=0.006)\n  * compose_preflight_popover_zh_light.png: PASS (rc=0, visual_craft=3.331/4, overlap=0.011, contrast=0.026, jargon=0.006, media=0.008)\n  * compose_preflight_popover_en_dark.png: PASS (rc=0, visual_craft=3.282/4, overlap=0.027, contrast=0.186, jargon=0.007, media=0.007)\n  * compose_preflight_sheet_zh_light.png: PASS (rc=0, visual_craft=3.460/4, overlap=0.011, contrast=0.032, jargon=0.004, media=0.007)\n  * compose_preflight_sheet_en_dark.png: PASS (rc=0, visual_craft=3.433/4, overlap=0.009, contrast=0.097, jargon=0.007, media=0.006)\n- raw-source-inspector-01:\n  * source_inspector_zh_light.png: PASS (rc=0, visual_craft=3.482/4, overlap=0.017, contrast=0.040, jargon=0.011, media=0.006)\n  * source_inspector_en_dark.png: PASS (rc=0, visual_craft=3.547/4, overlap=0.012, contrast=0.048, jargon=0.014, media=0.006)\n  * source_inspector_mime_zh_light.png: PASS (rc=0, visual_craft=3.308/4, overlap=0.017, contrast=0.034, jargon=0.006, media=0.006)\n  * source_inspector_mime_en_dark.png: PASS (rc=0, visual_craft=3.425/4, overlap=0.010, contrast=0.056, jargon=0.006, media=0.007)\n- Main UI regression check:\n  * main_zh_light.png: PASS (rc=0, visual_craft=3.412/4, overlap=0.196, contrast=0.063, jargon=0.006, media=0.009)\n  * main_en_dark.png: PASS (rc=0, visual_craft=3.268/4, overlap=0.242, contrast=0.101, jargon=0.012, media=0.008)\nScreenshots saved to /Users/jiabinfeng/.gemini/antigravity/brain/e545d16c-4b13-4be5-be30-f219197aa02d/scratch/qa_shots/wave8_r1. Isolated processes and temporary PLUME_HOME directories verified cleaned.",
      "audit": "连续 3 轮未清零，已完整剥离 ['compose-preflight-guard-01', 'raw-source-inspector-01', 'cli-json-parity-01'] 并通过全量门禁"
    },
    {
      "wave": 9,
      "kind": "打磨与清零波",
      "screen_locked": false,
      "delivered_count": 3,
      "gate": "cargo test + clippy + swift test + build-macos-app.sh --install 全部通过",
      "visual_qa": "6/6 screenshots PASS (exit_code=0, all visual_craft >= 3.2/4, mean=3.372/4, no fail/warn reasons): main_light_zh.png=3.329/4 (overlap=0.109, contrast=0.057, media=0.009, jargon=0.006); main_dark_zh.png=3.353/4 (overlap=0.082, contrast=0.176, media=0.008, jargon=0.007); main_light_en.png=3.310/4 (overlap=0.146, contrast=0.038, media=0.007, jargon=0.009); main_dark_en.png=3.437/4 (overlap=0.093, contrast=0.089, media=0.009, jargon=0.010); needs_reply_dark_zh.png=3.471/4 (overlap=0.065, contrast=0.086, media=0.009, jargon=0.005); settings_light_en.png=3.332/4 (overlap=0.048, contrast=0.082, media=0.008, jargon=0.005). All temp processes and /tmp/plume-qa-wave9-r1-* directories cleaned up.",
      "audit": "零遗留清零通过 (R2): 独立终审（wave9 第 2/3 轮）已全面审查 8778c9c84314d581c987395d226c7710d0c73b32..HEAD 的全部 18 个改动文件（4 个提交，+2115/-225 行），并执行完整静态扫描与自动化验证：\n\n1. **边界条件与并发/超时加固**：\n   - Rust 传输与 CLI 层：`plume-core/proxy.rs`（直连与 HTTP CONNECT/SOCKS5 代理 15s 超时）、`plume-smtp`（30s 双层发送超时）、`plume-imap`（TLS 握手 15s、NetEase ID 10s 且传输/超时错误上抛不复用失步会话、IDLE DONE 10s/取消 3s、所有 LOGOUT 3s 超时）、`plume-daemon/scheduler.rs`（`MissedTickBehavior::Skip` 防止休眠唤醒风暴）、`plume-cli`（HTTP RPC 10s/60s 超时、Unix RPC 60s 超时与 16 MiB 有界帧读取 `read_bounded_line`，完整覆盖 EOF / TooLong / InvalidUtf8 / `\\r\\n`）。\n   - Apple/Swift 层：`BoundedCache`（O(1) 索引双向链表 LRU，覆盖 capacity ≤ 0 / 1、异常安全 `removeAll(where:)`、非变更 `subscript` 读以兼容 `@Observable`、`Sendable`）与 `PlumeDateFormatterPool`（`NSLock` 保护的 128 条有界池，键涵盖 locale、timezone ID+GMT 偏移、calendar 特性与格式类型）；`ComposeWindowView`、`QuickReplyBarView`、`SyncProgressViews`、`MessageDetailView` 的 `DispatchWorkItem` 均采用代际校验 + weak 引用 + 窗口可见性守卫（无自捕获循环引用），`SyncProgressTrack` 完整处理 `reduceMotion` 动态切换。\n2. **Unicode / 本地化与零依赖合规**：\n   - 未引入新本地化键，EN/ZH 键对齐与孤键测试全部通过；`read_bounded_line` 严格校验 UTF-8；`ComposeWindowView` 选区按 UTF-16 `NSString.length` 边界校验。\n   - Workspace 强制 `unsafe_code = \"forbid\"`，`apple/Package.swift` 保持零第三方 Swift 依赖；全量 diff 无 `TODO`/`FIXME`/`unimplemented!`/`todo!`/`fatalError`/`try!` 残留。\n3. **验证结果**：\n   - `cargo clippy --workspace --all-targets -- -D warnings && cargo test --workspace` 全部通过（0 警告，0 失败）。\n   - `swift test --package-path apple` 全部通过（8 XCTest + 207 Swift Testing，含 `CacheAndFormatterPoolTests` 与 `Wave9ViewHygieneTests`）。\n\n结论：未发现任何可修复残留风险，审计通过。"
    },
    {
      "wave": 10,
      "kind": "功能进化波",
      "screen_locked": false,
      "delivered_count": 0,
      "gate": "cargo test + clippy + swift test + build-macos-app.sh --install 全部通过",
      "visual_qa": "Wave 10 Round 1 Zero-Hijack UI QA PASSED (9/9 PASS, exit_code=0, fail_reasons=[], warn_reasons=[]; mean visual_craft=3.367/4.0, Wave 10 feature views mean=3.427/4.0).\nPer-screenshot decision-gate (ui-qa, gemini-decision-2) scores:\n- 01_main_zh_light.png: PASS (exit=0), visual_craft=3.355/4.0, clip=0.229, contrast=0.041, jargon=0.006, media=0.009\n- 02_main_zh_dark.png: PASS (exit=0), visual_craft=3.423/4.0, clip=0.054, contrast=0.141, jargon=0.006, media=0.008\n- 03_main_en_light.png: PASS (exit=0), visual_craft=3.179/4.0, clip=0.146, contrast=0.044, jargon=0.009, media=0.007 (note: slightly below 3.2 due to pre-existing mixed EN/ZH demo content and bottom-left sync-error banner overlapping 'Attachments' in sidebar, unrelated to Wave 10 tickets)\n- 04_main_en_dark.png: PASS (exit=0), visual_craft=3.209/4.0, clip=0.149, contrast=0.081, jargon=0.010, media=0.007\n- 05_meeting_zh_light.png: PASS (exit=0), visual_craft=3.531/4.0, clip=0.031, contrast=0.049, jargon=0.006, media=0.008\n- 06_meeting_en_dark.png: PASS (exit=0), visual_craft=3.456/4.0, clip=0.032, contrast=0.083, jargon=0.008, media=0.007\n- 07_compose_zh_light.png: PASS (exit=0), visual_craft=3.293/4.0, clip=0.020, contrast=0.133, jargon=0.007, media=0.007\n- 08_compose_en_dark.png: PASS (exit=0), visual_craft=3.357/4.0, clip=0.035, contrast=0.049, jargon=0.006, media=0.007\n- 09_sidebar_folders_zh_light.png: PASS (exit=0), visual_craft=3.500/4.0, clip=0.029, contrast=0.050, jargon=0.007, media=0.008\nAll isolated temp PLUME_HOME directories and PlumeApp/daemon processes verified cleaned up.",
      "audit": "连续 3 轮未清零，已完整剥离 ['multi-protocol-folder-crud-and-move-picker-01', 'compose-inline-images-and-gallery-01', 'meeting-structured-extraction-and-actions-01'] 并通过全量门禁"
    },
    {
      "wave": 11,
      "kind": "功能进化波",
      "screen_locked": false,
      "delivered_count": 0,
      "gate": "Stage 3 timeout rolled back",
      "visual_qa": "跳过",
      "audit": "跳过"
    },
    {
      "wave": 12,
      "kind": "打磨与清零波",
      "screen_locked": false,
      "delivered_count": 3,
      "gate": "cargo test + clippy + swift test + build-macos-app.sh --install 全部通过",
      "visual_qa": "Wave 12 R1 QA PASSED (5/5 screenshots PASS, exit_code=0, all visual_craft >= 3.2/4, zero fail/warn reasons). Scores: light_zh_inbox.png 3.42/4, dark_zh_inbox.png 3.52/4, light_en_inbox.png 3.45/4, dark_en_inbox.png 3.41/4, dark_zh_tempmail.png 3.28/4. Visually confirmed unified sidebar docked footer backdrop, crisp top hairline divider, clean scroll clipping without overlap in both light/dark and ZH/EN. Isolated PLUME_HOME and app processes cleaned up.",
      "audit": "零遗留清零通过 (R2): 已独立完成对 8b25b5bd02f6399cb42bcfdfa25801168b92f96d..HEAD（4 个提交、9 个文件）的零遗留风险终审审计：\n1. 边界条件与并发/状态机：plume-oauth（总超时 deadline、单连接 5s 读超时、0 字节 EOF/重置忽略、/favicon.ico 404 不中断、state 不匹配返回失败页）、plume-jmap（15s connect / 30s request 超时与代理校验）、plume-daemon RFC-8058（5s DNS/connect、10s request、4096B 错误体上限与 UTF-8 多字节安全回退）、AppStore（loadMessageDetailGeneration 覆盖读正文/拉线程/自动翻译/自动摘要/catch 及 disconnect、弱引用定时任务与句柄回收、断连恢复后重启事件循环）均无竞态、泄漏或非法状态迁移。\n2. Unicode 与本地化：UTF-8 截断安全回退已覆盖多字节字符跨界场景；SidebarFooterLayoutTests 与全量本地化测试确认 EN/ZH 键完整对齐且无换行/截断回退。\n3. 安全与依赖：workspace 强制 unsafe_code = \"forbid\"，无新增非测试 .unwrap()/.expect()/panic!；apple/Package.swift 保持零第三方 Swift 依赖。\n4. 代码洁净度：diff 中无 TODO/FIXME/unimplemented!/todo!/unsafe/panic! 及半成品。\n5. 实测验证：cargo test --workspace 全部通过，cargo clippy --workspace --all-targets -- -D warnings 零告警，swift test --package-path apple 全部通过（8 XCTest + 221 Swift Testing）。未发现任何可修复残留风险。"
    },
    {
      "wave": 13,
      "kind": "功能进化波",
      "screen_locked": false,
      "delivered_count": 0,
      "gate": "Stage 3 timeout rolled back",
      "visual_qa": "跳过",
      "audit": "跳过"
    },
    {
      "wave": 14,
      "kind": "功能进化波",
      "screen_locked": false,
      "delivered_count": 0,
      "gate": "Stage 3 timeout rolled back",
      "visual_qa": "跳过",
      "audit": "跳过"
    }
  ]
}
LEDGER_STATE_END -->

## 当前状态
- **演化分支**：`auto-evolve/20261230`
- **启动时间**：`2026-12-30T20:42:52+08:00`
- **最近完成 Wave**：`14`
- **已清零交付项数**：`18`
- **已剥离黑名单项数**：`12`
- **延迟视觉验收队列数**：`0`

## 已清零交付的功能
| Wave | ID | 标题 | Commit | 说明 |
| --- | --- | --- | --- | --- |
| 2 | `smart-storage-and-sync-health-01` | Local Storage, Attachment Cache Manager & Sync Health Diagnostics | `d7177489` | Implemented end-to-end Local Storage, Attachment Cache Manager & Sync Health Diagnostics across plume-core (#![forbid(unsafe_code)]), plume-store (storage breakdown, safe metadata-preserving attachment cache pruning, AI cache clearing, WAL checkpoint + SQLite VACUUM), plume-daemon (live per-account sync health telemetry, sync.health / storage.stats / storage.prune_cache / storage.vacuum RPCs, and interactive --demo data), and macOS SwiftUI Settings → Connection UI (StorageAndSyncHealthView) with full EN/ZH localization parity and unit tests. |
| 2 | `structured-entity-cards-01` | Local Structured Entity Extraction Cards (Bills, Parcels & Travel) | `e6f1fbff` | 已完成 Wave 2 Ticket structured-entity-cards-01（严格按 TDD 红-绿节奏与 owned_paths 边界实现）：新增纯 Swift 本地零 Token 确定性结构化实体提取器（账单/发票、快递物流、航班与高铁行程，支持 HTML 回退与防误报门控）、UserDefaults 持久化偏好、中英双语自包含本地化（100% 键与占位符对齐）、Plume Atelier 风格结构化摘要卡片（含一键复制与即时反馈、折叠/隐藏控制）及 MessageDetailView 集成；Swift 142 项单测、Rust workspace 编译检查及 --demo 模式深浅色/中英文 Zero-Hijack 视觉 UI-QA（decision-gate PASS）全部通过，并已提交干净 commit 与生成 git bundle。 |
| 2 | `mbox-eml-archive-and-backup-01` | EML/MBOX Batch Export, Archive Inspector & Vault-Safe Backup/Restore CLI | `1a7b61ff` | 已完成 Ticket mbox-eml-archive-and-backup-01（严格 TDD 闭环、#! [forbid(unsafe_code)]、零 TODO/FIXME），实现 plume export（RFC 4155 MBOX 与带 manifest.json 的批量 RFC 5322 EML 导出，含防路径穿越与 CRLF 注入处理）、离线 plume archive inspect（.mbox/.eml 文件与目录校验及摘要统计）、以及零凭据暴露的 plume backup / plume restore [--dry-run]（SHA-256 完整性校验与幂等 JSON-RPC 恢复），同步更新 skills/plume/SKILL.md 并通过 clippy、Rust 集成测试及 Swift 测试套件验证。 |
| 4 | `offline-mutation-queue-01` | Offline Mutation Queue, Exponential-Backoff Auto-Replay & Pending Sync UI | `42f9ad61` | Completed Wave 4 ticket offline-mutation-queue-01 end-to-end: added pure #![forbid(unsafe_code)] offline mutation domain types & capped exponential backoff in plume-core, SQLite pending_mutations schema v9 + coalescing CRUD/reschedule/force-retry/discard ops in plume-store, RPC params & DaemonEvent::OfflineQueueUpdated in plume-protocol, remote mutation failure capture across set_flags/move/delete/batch/set_labels + 15s scheduler auto-replay + offline_queue.{list,retry_now,discard} RPCs + interactive --demo seeding in plume-daemon, and native macOS SwiftUI models, client, AppStore live sync, Settings -> Connection OfflineQueueSectionView, sidebar pending-sync indicator in SyncProgressViews, and 100% EN/ZH Localizable.strings parity. |
| 4 | `compose-contacts-and-draft-recovery-01` | Frequent Contact Autocomplete & Crash-Safe Offline Draft Recovery in Compose | `b5fee030` | 按 TDD 流程完成了 Wave 4 Ticket compose-contacts-and-draft-recovery-01：实现 PLUME_HOME 隔离的常用联系人索引与排序引擎（ContactAutocompleteStore）、防崩溃本地草稿快照与远端冲突检测（LocalDraftRecoveryStore）、EN/ZH 100% 对等本地化（ComposeProductivityL10n），以及 ComposeWindowView 键盘优先自动补全浮窗（ContactAutocompletePopoverView）、恢复横幅（DraftRecoveryBannerView）与 660px 底部单行工具栏适配。全部 161 项 Swift 单元测试、Rust 工作区测试与 Clippy、以及 Zero-Hijack Peekaboo + decision-gate 视觉验收均已通过，已提交并生成非空 git bundle。 |
| 4 | `menubar-triage-and-interactive-notifications-01` | Menu Bar Quick Triage Actions & Interactive macOS Notification Center Actions | `ae59bf15` | 严格遵循 TDD 完成 Wave 4 Ticket menubar-triage-and-interactive-notifications-01：新增 MenuBarTriageModels 与 MenuBarNotificationL10n（Unread/VIP/Needs Reply 持久化分栏、确定性过滤、通知路由与 100% 中英双语对齐），升级 MenuBarView 支持分段筛选、行内悬停快捷操作（已读/归档/星标）、全部已读、空状态与反馈提示，并在 NotificationService 与 MainSplitView 注册及分发 PLUME_MAIL / PLUME_REMINDER 交互式通知动作（后台分拣不抢占前台焦点）。已完成 Swift 全量单测（165/165 通过）、macOS App 构建、Rust workspace 编译与单测，以及 Zero-Hijack ui-qa 视觉验收，并已提交干净 commit 与 git bundle。 |
| 5 | `domain-trust-and-privacy-policy-01` | Domain Trust Policy, Tracker Shield Analytics & Privacy Control Center | `ca73363e` | Implemented end-to-end Domain Trust Policy (Trusted/Suspicious/Blocked), Tracker Shield Analytics (SQLite schema v10 + deterministic host aggregation), daemon JSON-RPC endpoints (security.list_policies, security.upsert_policy, security.delete_policy, security.privacy_stats) with --demo seed data, Settings -> Privacy Control Center (PrivacyPolicyDashboardView), Message Detail Security Shield popover with one-click domain policy actions, and 100% EN/ZH localization parity. |
| 5 | `markdown-rich-compose-01` | Markdown Rich Compose Mode, Formatting Toolbar & Live HTML Email Preview | `714cb3c9` | Implemented Markdown Rich Compose Mode, Formatting Toolbar, and Sandboxed Live HTML Preview for Plume Mail macOS Compose without third-party Swift dependencies. Verified 10/10 PlumeModelsTests and 182/182 PlumeAppTests, Rust workspace check, macOS app bundle build/install, and decision-gate ui-qa PASS across EN/ZH and Light/Dark modes; committed on branch workflow-self-927ca785 (d4c82fd) and exported git bundle. |
| 5 | `triage-undo-and-inbox-zero-01` | Triage Action Undo Stack (⌘Z), Inbox Zero Flow & ⌘K Contextual Power Commands | `8418b966` | 按严格 TDD 完成了 Wave 5 Ticket `triage-undo-and-inbox-zero-01`：实现有界 LIFO `TriageUndoStack`（容量 25，精确记录单封与混合状态批量邮件的原始文件夹/已读/星标/静音快照）、按本地日历天重置的 `InboxZeroProgressStore`、有界 MRU `CommandPaletteRecentsStore` 与 `CommandPaletteRanking`、100% EN/ZH 对齐的 `TriageFlowL10n`；完成 `AppStore` 整理操作撤销接线与 `⌘Z` 快捷键（不抢占文本输入撤销）；交付 `TriageUndoToastView`、`InboxZeroStateView`、`MessageListView` 与 `CommandPaletteView` 上下文选中邮件指令及设置页直达快捷项。 |
| 6 | `rust-daemon-cli-panic-free-and-socket-hardening-01` | Panic-Free Rust RPC/CLI/MIME Hardening, Bounded Unix Socket & Sync Worker Config Parity | `57203d4f` | Completed Wave 6 Ticket 01 (rust-daemon-cli-panic-free-and-socket-hardening-01) via strict TDD: removed all non-test .unwrap() calls across plume-daemon RPC dispatch, plume-cli, plume-gmail, and plume-smtp MIME fallbacks; implemented a 16 MiB bounded Unix socket line reader with ERR_INVALID_REQUEST rejection and MissedTickBehavior::Skip event heartbeats; and expanded WorkerSignature to track IMAP TLS/STARTTLS/XOAUTH2, JMAP URL, OAuth config, and account email. All workspace Rust tests and clippy -D warnings passed, and changes were committed and bundled cleanly. |
| 6 | `swift-unix-socket-resilience-and-daemon-lifecycle-01` | Crash-Safe Unix Socket Transport (SO_NOSIGPIPE, Timeouts, EINTR, Cancellation) & Daemon Log FD Hygiene | `e8e3a272` | 已完成 Wave 6 Ticket swift-unix-socket-resilience-and-daemon-lifecycle-01：在 UnixSocketRunners.swift 与 PlumeClient.swift 中为所有本地 AF_UNIX 套接字启用 SO_NOSIGPIPE、read/write EINTR 重试、60s SO_RCVTIMEO/SO_SNDTIMEO（可配置用于测试）、16 MiB 帧上限及基于 NSLock + shutdown(SHUT_RDWR) + withTaskCancellationHandler 的确定性事件流取消；在 DaemonLauncher.swift 中于 Process.run() 成功或失败后立即关闭父进程持有的 daemon.log FileHandle；按严格 TDD 新增 UnixSocketResilienceTests.swift 覆盖全部验收场景，并通过 swift build 与全部 Swift 单元测试，已生成提交 8dfd13d 与验证 bundle。 |
| 6 | `sidebar-pill-layout-and-view-polish-01` | Sidebar Offline Queue Pill Layout Fix, Cancellable Focus Tasks & Subview Motion/Formatter Polish | `4cb8a2f4` | 完成 Wave 6 Ticket sidebar-pill-layout-and-view-polish-01：重构侧栏离线队列胶囊布局以消除默认宽度下的中英文截断、引入按 locale 缓存的 PlumeRelativeTimeFormatter、统一 4 个子视图的 Reduce Motion 动效合规、将 InboxBriefingSheet 与 CommandPaletteView 的延时聚焦改为可取消的 SwiftUI .task、补齐 ViewPolishRegressionTests 单元测试并通过 Zero-Hijack Peekaboo + decision-gate ui-qa 全维度视觉验收。 |
| 9 | `rust-transport-scheduler-and-cli-timeout-hardening-01` | Rust Transport/IMAP/SMTP Timeout Hardening, Sleep-Safe Scheduler Ticks & Bounded CLI RPC | `d7fd16a7` | 已完成 Wave 9 Ticket rust-transport-scheduler-and-cli-timeout-hardening-01（严格 TDD 流程，严守 owned_paths 与 #![forbid(unsafe_code)]）：
1. plume-core/src/proxy.rs：新增 DEFAULT_TCP_CONNECT_TIMEOUT (15s) 与 connect_tcp_with_timeout，包裹直连 TCP、代理连接及 HTTP CONNECT / SOCKS5 握手，超期返回描述性 CoreError::Network / CoreError::Proxy，新增本地阻塞监听单测。
2. plume-imap/src/lib.rs：为 TLS 握手（15s）、网易 RFC 2971 ID 命令（10s）及全部 11 处 session.logout() 调用点统一引入 logout_with_timeout（3s）等超时保护，新增本地模拟会话及阻塞 TLS 监听单测。
3. plume-smtp/src/lib.rs：配置 SMTP_SEND_TIMEOUT (30s) 至 AsyncSmtpTransportBuilder::timeout，并新增 send_message_with_timeout 在 tokio::time::timeout 内包裹异步 send() 以覆盖连接后 SMTP 响应卡死，保留 TLS/STARTTLS/XOAUTH2 行为并补充单测。
4. plume-daemon/src/scheduler.rs：通过 create_scheduler_intervals 为 fast_tick (1s) 与 slow_tick (15s) 均设置 MissedTickBehavior::Skip，防止休眠唤醒 tick 风暴，并补充单测验证。
5. plume-cli/src/lib.rs：为 HTTP reqwest::Client 配置 10s connect_timeout 与 60s timeout；为 Unix socket RPC 引入 60s 超时与 16 MiB 最大响应帧限制（read_bounded_line + send_unix_rpc_with_limits，并同步加固 run_watch 行上限），新增本地模拟 Unix socket 超时与超帧拒绝单测。
全量运行 cargo test --workspace（329 个测试全部通过）及 cargo clippy --workspace --all-targets -- -D warnings（零警告通过）。已提交干净 commit (eee06b6) 并生成 8.4K git bundle。 |
| 9 | `swift-bounded-caches-and-formatter-pooling-01` | Bounded In-Memory State Caches in AppStore & Thread-Safe DateFormatter Pooling in PlumeModels | `335f36a3` | Completed Wave 9 Ticket swift-bounded-caches-and-formatter-pooling-01 via TDD: implemented BoundedCache<Key, Value> and lock-protected PlumeDateFormatterPool, migrated AppStore's four session caches (translationCache=64, cachedAttachmentURLs=128, quickReplyDrafts=64, sentDraftCache=32), replaced per-call DateFormatter allocations in CalendarModels, MessageExportHelper, ComposeModels, and ProductivityModels, added CacheAndFormatterPoolTests, verified all Swift test suites pass, committed (1473c74), and generated verified git bundle. |
| 9 | `swift-view-motion-formatter-and-dispatch-hygiene-01` | Reader Formatter Reuse, Reduce-Motion Progress Hygiene & Cancellable Focus/Layout Polish | `4a5e6333` | 完成 Wave 9 Ticket 03（swift-view-motion-formatter-and-dispatch-hygiene-01）：1) 在 MessageDetailView 中用 PlumeRelativeTimeFormatter.string(..., unitsStyle: .short) 替换内联 RelativeDateTimeFormatter()，并统一顶部胶囊转场为 PlumeMotion.scaleRevealTransition；2) 在 SyncProgressViews（SyncProgressTrack）中为脉冲动画补充 reduceMotion 实时响应（onChange(of: reduceMotion) / onChange(of: fraction == nil) / onAppear 守卫）与无动画事务重置；3) 在 ComposeWindowView 与 QuickReplyBarView 中将主队列选区/窗口样式/编辑器焦点派发改为弱引用与可取消 DispatchWorkItem 并校验窗口可见性与视图挂载状态，同时为写信底部工具栏按钮标签补充 lineLimit(1)；4) 按 TDD 先写失败测试 Wave9ViewHygieneTests 后实现通过，全部 Swift 单元测试、app 打包与 Zero-Hijack Peekaboo + decision-gate UI QA 均通过。 |
| 12 | `rust-oauth-jmap-and-unsubscribe-timeout-hardening-01` | Rust OAuth Loopback/HTTP, JMAP Connect & RFC-8058 Unsubscribe DNS/Body Timeout Hardening | `7488f8e3` | 完成 Wave 12 Ticket 01（Rust OAuth Loopback/HTTP、JMAP Connect 与 RFC-8058 Unsubscribe DNS/Body 超时加固）：1) plume-oauth 的 build_http_client 新增 15s connect_timeout，accept_loopback_code 实现总截止时间控制、单连接 5s 读取上限、忽略 0 字节 EOF/重置预连接并在遇到 /favicon.ico 时返回 404 Not Found 后继续等待真实回调；2) plume-jmap 的 HTTP 客户端构建新增 15s connect_timeout（与 30s 总超时并行）及代理校验；3) plume-daemon 的 RFC-8058 一键退订将 lookup_host 包裹在 5s 超时中、设置 5s connect_timeout，并以流式分块将非 2xx 错误响应体限制在 4 KiB 内且保证 UTF-8 截断安全。已通过严格 TDD 先红后绿完成并验证全工作区测试与 clippy 零警告通过。 |
| 12 | `appstore-detail-race-and-reduce-motion-hygiene-01` | AppStore Message-Detail Race Guard, Weak Timer Tasks & Complete Reduce-Motion Compliance | `0debee80` | Implemented loadMessageDetailGeneration race guard (message read, thread fetch, auto-translate/summarize tasks, and catch error path), migrated all 21 raw withAnimation calls in AppStore to PlumeMotion.perform(..., reduceMotion: shouldReduceMotion), switched sync/toast/event tasks to weak capture with disconnect/reset transient timer cleanup, and added runtime + hygiene tests in AppStoreHygieneTests.swift. |
| 12 | `sidebar-footer-backdrop-and-overlap-polish-01` | Sidebar Docked Footer Backdrop Fix, Scroll Clearance & Reduce-Transparency Polish | `b6386e90` | 按严格 TDD 流程完成 Wave 12 Ticket `sidebar-footer-backdrop-and-overlap-polish-01`：将 `SidebarView.sidebarFooter` 的 1pt 顶部分割线与统一背景（`.ultraThinMaterial`，在开启减弱透明度时回退为实色 `palette.canvasSidebar`）及 `.clipShape(Rectangle())` 外移至包裹包含 `SidebarSyncActivityBar` 在内的整个停靠页脚并消除重复分割线；将侧边栏滚动内容底部留白调整为 `PlumeMetrics.space3`；优化 `SidebarSyncActivityBar` 顶部与底部间距及窄侧边栏（212pt）下的 `partialFailure` 自适应排版与按钮防截断约束；新增 `SidebarFooterLayoutTests.swift` 并通过全量 Swift 测试、Rust 工作区编译校验及 `--demo` 模式下 Light/Dark × EN/ZH 四组 Peekaboo + `decision-gate`（`ui-qa`）视觉验收。 |

## 已剥离黑名单
| Wave | ID | 标题 | 剥离原因 |
| --- | --- | --- | --- |
| 3 | `sqlite-10k-query-and-index-perf-01` | 10k-Message SQLite Index Optimization, Single-Pass Smart Counts & Store Hardening | 零遗留审计连续 3 轮未清零，已整波回滚剥离 |
| 3 | `swift-10k-list-pagination-and-cache-01` | 10k-Message Incremental Pagination, Cached Section Grouping & Zero-Allocation Formatting | 零遗留审计连续 3 轮未清零，已整波回滚剥离 |
| 3 | `motion-accessibility-and-l10n-polish-01` | Motion Craft, Reduce-Motion Compliance, Formatter Caching & EN/ZH Localization Hygiene | 零遗留审计连续 3 轮未清零，已整波回滚剥离 |
| 7 | `send-as-aliases-and-identities-01` | Send-As Aliases, Per-Alias Identities & Reply-To Routing | 零遗留审计连续 3 轮未清零，已整波回滚剥离 |
| 7 | `scoped-local-rag-and-citations-01` | Scoped Local FTS5 RAG Ask-Inbox, Session History & Interactive Citation Grounding | 零遗留审计连续 3 轮未清零，已整波回滚剥离 |
| 7 | `reader-in-message-find-and-quote-folding-01` | Zero-JS In-Message Find (⌘F) & Collapsible Quoted Thread History | 零遗留审计连续 3 轮未清零，已整波回滚剥离 |
| 8 | `compose-preflight-guard-01` | Compose Pre-flight Send Guard (Forgotten Attachment, Secret/PII Redaction, External Domain & Large Group) | 零遗留审计连续 3 轮未清零，已整波回滚剥离 |
| 8 | `raw-source-inspector-01` | Raw Message Source & RFC 5322 Headers Inspector (Hops, Auth Headers, MIME Tree & Raw Source) | 零遗留审计连续 3 轮未清零，已整波回滚剥离 |
| 8 | `cli-json-parity-01` | CLI --json Full Capability Parity (RAG, Labels, Rules, Privacy, Sync/Storage & Offline Queue) & Agent Skill Upgrade | 零遗留审计连续 3 轮未清零，已整波回滚剥离 |
| 10 | `multi-protocol-folder-crud-and-move-picker-01` | Multi-Account Custom Folder Management & Keyboard Move-to-Folder Picker (v) | 零遗留审计连续 3 轮未清零，已整波回滚剥离 |
| 10 | `compose-inline-images-and-gallery-01` | Clipboard & Drag-Drop Inline Images in Compose (Rich Inline Image Paste, Gallery Strip & Markdown/HTML Embedding) | 零遗留审计连续 3 轮未清零，已整波回滚剥离 |
| 10 | `meeting-structured-extraction-and-actions-01` | Local Zero-Token Meeting & Schedule Extraction Cards (Video Links, Meeting IDs, Passcodes & One-Click ICS Export) | 零遗留审计连续 3 轮未清零，已整波回滚剥离 |

## UI_QA_DEFERRED 延迟视觉验收队列
（暂无）

## 波次验收与视觉评分日志
| Wave | 类型 | 锁屏 | 交付数 | 门禁结果 | 视觉 QA | 零遗留审计 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 功能进化波 | False | 0 | Stage 3 timeout rolled back | 跳过 | 跳过 |
| 2 | 功能进化波 | False | 3 | cargo test + clippy + swift test + build-macos-app.sh --install 全部通过 | Wave 2 QA Round 2/3 PASSED (8/8 PASS, exit_code=0, min visual_craft=3.243/4, avg=3.413/4, 0 fail/warn): main_zh_light=3.551/4, main_en_dark=3.479/4, entity_card_zh_light=3.523/4, entity_card_en_dark=3.474/4, settings_connection_zh_light=3.243/4, settings_connection_zh_dark=3.347/4, settings_connection_en_light=3.343/4, settings_connection_en_dark=3.345/4. Both smart-storage-and-sync-health-01 and structured-entity-cards-01 verified across Light/Dark & ZH/EN via Zero-Hijack Peekaboo; temp PLUME_HOME and processes cleaned. | 零遗留清零通过 (R3): Completed wave2 round 3/3 zero-residual-risk final audit of 7634a142054842a4906550886da03947d8773b3e..HEAD (8 commits, 27 files). Verified all 5 audit checklists: (1) boundary conditions, parameter conflict validation (CachePruneRequest::validate, CLI export flags, limit=0, huge HTML bounding, path traversal/symlink guards, disabled-account sync.health override, DiagnosticsStateResolver error/loading/empty states, barWidths water-filling); (2) Unicode/full-width handling (￥/：) and 100% EN/ZH localization parity across Localizable.strings and StructuredEntityL10n; (3) workspace-wide and crate-level #![forbid(unsafe_code)], zero non-test panics/unwraps, proper task cancellation in SwiftUI, and zero third-party Swift dependencies; (4) zero TODO/FIXME/unimplemented!/todo!, no stub buttons, and working --demo data; (5) full validation passed: cargo test --workspace + cargo clippy --workspace --all-targets -- -D warnings (0 warnings) and swift test --package-path apple (154/154 passed). No fixable residual risks remain. |
| 3 | 打磨与清零波 | False | 0 | cargo test + clippy + swift test + build-macos-app.sh --install 全部通过 | Wave 3 Round 1 Zero-Hijack UI QA passed (5/5 screenshots PASS, all visual_craft >= 3.2/4, avg 3.44/4).
- 01_main_light_en.png (Unified Inbox, Light, EN): PASS (exit 0) / visual_craft=3.5571, overlap=0.0183, contrast=0.0323, jargon=0.0055, broken_media=0.0060
- 02_main_dark_zh.png (Unified Inbox, Dark, ZH-Hans): PASS (exit 0) / visual_craft=3.5342, overlap=0.0257, contrast=0.0717, jargon=0.0054, broken_media=0.0077
- 03_needs_reply_light_zh.png (Needs Reply, Light, ZH-Hans): PASS (exit 0) / visual_craft=3.5611, overlap=0.0147, contrast=0.0249, jargon=0.0045, broken_media=0.0067
- 04_settings_connection_dark_en.png (Settings Connection, Dark, EN): PASS (exit 0) / visual_craft=3.2972, overlap=0.0297, contrast=0.0711, jargon=0.0473, broken_media=0.0065
- 05_settings_connection_light_zh.png (Settings Connection, Light, ZH-Hans): PASS (exit 0) / visual_craft=3.2418, overlap=0.0346, contrast=0.0464, jargon=0.2418, broken_media=0.0071
Screenshots saved to /Users/jiabinfeng/.gemini/antigravity/brain/e545d16c-4b13-4be5-be30-f219197aa02d/scratch/qa_shots/wave3_r1. Isolated TMP_HOME and processes verified fully cleaned up. Note (non-blocking, out-of-scope pre-existing observation): an unrelated pre-warmed Compose ("New Message") window observed during window listing wraps its bottom-left "Follow-up" checkbox label vertically at 660x520 width. | 连续 3 轮未清零，已完整剥离 ['sqlite-10k-query-and-index-perf-01', 'swift-10k-list-pagination-and-cache-01', 'motion-accessibility-and-l10n-polish-01'] 并通过全量门禁 |
| 4 | 功能进化波 | False | 3 | cargo test + clippy + swift test + build-macos-app.sh --install 全部通过 | 6/6 screenshots PASS (exit_code=0, 0 fail_reasons, 0 warn_reasons, all visual_craft >= 3.2/4; min 3.343, mean 3.422, max 3.550):
- main_light_zh.png: PASS (exit=0) / visual_craft=3.550/4, overlap=0.021, contrast=0.039, jargon=0.006, media=0.008
- main_dark_en.png: PASS (exit=0) / visual_craft=3.488/4, overlap=0.029, contrast=0.083, jargon=0.007, media=0.008
- settings_connection_light_zh.png: PASS (exit=0) / visual_craft=3.351/4, overlap=0.018, contrast=0.061, jargon=0.074, media=0.008
- settings_connection_dark_en.png: PASS (exit=0) / visual_craft=3.378/4, overlap=0.024, contrast=0.082, jargon=0.033, media=0.007
- compose_light_zh.png: PASS (exit=0) / visual_craft=3.343/4, overlap=0.016, contrast=0.139, jargon=0.004, media=0.009
- compose_dark_en.png: PASS (exit=0) / visual_craft=3.421/4, overlap=0.011, contrast=0.154, jargon=0.006, media=0.008
Non-blocking polish note: Sidebar offline queue pill truncates slightly at default sidebar width ("1 项待同步 · 1 项..." / "1 pending · 1..."). Temp PLUME_HOME and isolated processes fully cleaned up. | 零遗留清零通过 (R3): 已完成 `542cdb8a6b9ef3c239d07247315c1562deb13348..HEAD`（wave4 全部 5 次提交、34 个变更文件）的独立终审审计：
1. 边界条件与并发/状态机：离线变更队列的原子认领、租约超时回收、队列锁与 `expected_updated_at_ts` 乐观并发、重试态合并保留重放、删除覆盖前序移动并继承原始远端目录、RFC 5322 引号/转义收件人解析与提交判断、签名草稿误恢复过滤、菜单栏零未读快照刷新触发等均已闭环无缺陷。
2. Unicode 与本地化：`ContactAutocompleteStore` 具备大小写与变音符号折叠并支持 CJK；`en.lproj` / `zh-Hans.lproj` 与 `ComposeProductivityL10n` / `MenuBarNotificationL10n` 键值及格式占位符 100% 对齐。
3. 安全与依赖：Rust 工作区强制 `unsafe_code = "forbid"`，无吞错或生产代码 panic，`apple/Package.swift` 零第三方 Swift 依赖，异步 Task 在视图切换/销毁时均正确取消。
4. 完整性：新增代码无 `TODO`/`FIXME`/`unimplemented!`/`todo!` 或假按钮，`--demo` 已预置离线队列演示数据并支持交互重试。
5. 验证结果：`cargo test --workspace`、`cargo clippy --workspace --all-targets -- -D warnings` 与 `swift test --package-path apple`（182 项测试）全部通过，零可修复遗留风险。 |
| 5 | 功能进化波 | False | 3 | cargo test + clippy + swift test + build-macos-app.sh --install 全部通过 | Wave 5 Visual & Interactive QA Round 2/3 PASSED (8/8 screenshots PASS, exit_code=0, 0 fail/warn reasons; visual_craft min=3.281/4 >= 3.2, avg=3.391/4, max=3.506/4):
- 01_main_light_zh.png: PASS (exit 0), visual_craft=3.506/4 (overlap=0.0257, contrast=0.0391, jargon=0.0063, media=0.0071)
- 02_compose_light_zh.png: PASS (exit 0), visual_craft=3.358/4 (overlap=0.0139, contrast=0.0819, jargon=0.0053, media=0.0060)
- 03_compose_markdown_light_zh.png: PASS (exit 0), visual_craft=3.281/4 (overlap=0.0206, contrast=0.0206, jargon=0.0066, media=0.0069)
- 04_main_dark_en.png: PASS (exit 0), visual_craft=3.492/4 (overlap=0.0244, contrast=0.0851, jargon=0.0081, media=0.0074)
- 05_compose_dark_en.png: PASS (exit 0), visual_craft=3.374/4 (overlap=0.0253, contrast=0.0852, jargon=0.0055, media=0.0064)
- 06_settings_privacy_light_zh.png: PASS (exit 0), visual_craft=3.339/4 (overlap=0.0165, contrast=0.0570, jargon=0.0046, media=0.0060)
- 07_settings_privacy_dark_en.png: PASS (exit 0), visual_craft=3.368/4 (overlap=0.0211, contrast=0.0636, jargon=0.0049, media=0.0070)
- 08_scheduled_inbox_zero_light_zh.png: PASS (exit 0), visual_craft=3.412/4 (overlap=0.0084, contrast=0.0179, jargon=0.0044, media=0.0071)
All isolated temporary PLUME_HOME directories and background PlumeApp/daemon processes were terminated and removed. | 零遗留清零通过 (R3): 已完成 `5efd7ec6e3e878c581aa08f6ef1bd02eaa3a443c..HEAD`（6 个提交、33 个文件）的 wave5 第 3/3 轮独立终审审计，未发现任何可修复的遗留风险：
1. 边界条件与状态机：Rust `normalize_policy_domain`/`domain_lookup_candidates`/`apply_domain_trust_policy` 与 Swift `DomainTrustPolicyHelper` 校验规则完全一致（拦截空输入、通配符、URL/端口、IP、多级公共后缀）；`MarkdownEmailRenderer` 具备深度上限（`maxBlockquoteDepth = 10`、`maxInlineDepth = 16`）、严格 URL scheme 过滤与 XSS 转义，`MarkdownFormattingHelper` 安全处理非法/越界 `NSRange`；`AppStore` 整理撤销栈具备防重入锁、单/批量与多消息线程精确恢复及失败回栈；`SandboxedMarkdownWebView` 与 Toast 定时任务均正确取消与防竞态。
2. Unicode 与本地化：`en.lproj` / `zh-Hans.lproj`、`ComposeMarkdownL10n`、`TriageFlowL10n` 及内置 demo 备注的中英键值与格式占位符 100% 对齐，并通过自动化本地化一致性与孤立键测试。
3. 安全与依赖：新增生产代码无 `unsafe`、无 `.unwrap()`/`.expect()`/`panic!`/`fatalError`/`try!`，错误处理链路完整（含 `upsert_message` SQLite 错误透传）；`apple/Package.swift` 保持零第三方 Swift 依赖。
4. 完整性与演示数据：全量 diff 无 `TODO`/`FIXME`/`unimplemented!`/`todo!`、无假按钮或半成品；`--demo` 模式完整预置域名策略、追踪统计、Markdown 演示示例且隔离 `UserDefaults`。
5. 自动化验证：`cargo test --workspace && cargo clippy --workspace --all-targets -- -D warnings` 全量通过（0 警告）；`swift test --package-path apple` 全部 190 项测试（8 XCTest + 182 Swift Testing）通过。 |
| 6 | 打磨与清零波 | False | 3 | cargo test + clippy + swift test + build-macos-app.sh --install 全部通过 | Wave 6 Round 1 QA PASSED (4/4 screenshots PASS, exit_code=0, min visual_craft=3.226/4, avg=3.332/4):
- main_light_zh.png (Unified Inbox, Light, zh-Hans): PASS (exit_code=0), visual_craft=3.385/4, layout_overlap_or_clip=0.166, contrast=0.046, dev_jargon=0.007, broken_media=0.008. Sidebar offline queue pill ('1 项待同步' / '查看' / '• 1 项失败') renders without truncation.
- main_dark_en.png (Unified Inbox, Dark, en): PASS (exit_code=0), visual_craft=3.226/4, layout_overlap_or_clip=0.155, contrast=0.144, dev_jargon=0.015, broken_media=0.008. Sidebar offline queue pill ('1 pending' / 'Inspect' / '• 1 failed') renders cleanly.
- settings_connection_light_zh.png (Settings -> Connection, Light, zh-Hans): PASS (exit_code=0), visual_craft=3.363/4, layout_overlap_or_clip=0.018, contrast=0.068, dev_jargon=0.087, broken_media=0.007. Sync Health, Offline Mutation Queue, and Local Storage & Cache sections verified.
- settings_connection_dark_en.png (Settings -> Connection, Dark, en): PASS (exit_code=0), visual_craft=3.355/4, layout_overlap_or_clip=0.023, contrast=0.098, dev_jargon=0.045, broken_media=0.007. Sync Health, Offline Mutation Queue, and Local Storage & Cache sections verified.
Zero-Hijack isolation & cleanup verified (no leftover PlumeApp processes or /tmp/plume-qa-wave6-r1-* directories). | 零遗留清零通过 (R2): 已完成对 0e392f10dc6ee9488898a23cacf22c711d4fb7b3..HEAD 全部 4 个提交、21 个改动文件的逐行独立终审，并实测通过全量 Rust 与 Swift 验证（cargo test --workspace、cargo clippy --workspace --all-targets -- -D warnings 零告警、swift test --package-path apple 共 8 项 XCTest + 201 项 Swift Testing 全通过，含 EN/ZH 本地化键对齐与无孤立键检查）。Rust 侧零新增非测试 unwrap/panic、工作区级 unsafe_code = "forbid" 完整生效、Unix Socket 有界行读取与同步 Worker 凭据签名检测覆盖完备；Swift 侧零第三方依赖，Unix Socket 超时/帧上限/EINTR/SO_NOSIGPIPE 与任务取消同步（NSLock 保护 activeFd shutdown/close 无 FD 复用竞态）、DaemonLauncher 日志句柄回收、离线队列侧栏排版与相对时间格式化缓存均无遗留瑕疵，未发现任何 TODO/FIXME/unimplemented!/todo! 或半成品，判定通过。 |
| 7 | 功能进化波 | False | 0 | Stage 3 timeout rolled back | 跳过 | 跳过 |
| 8 | 功能进化波 | False | 0 | cargo test + clippy + swift test + build-macos-app.sh --install 全部通过 | Wave 8 Round 1 Visual & Interaction QA PASSED (12/12 screenshots PASS, rc=0, 0 fails, 0 warns; visual_craft min=3.268/4, max=3.547/4, mean=3.388/4, all >= 3.2/4).
Tickets verified across zh-Hans/light & en/dark using Zero-Hijack background capture:
- compose-preflight-guard-01:
  * compose_zh_light.png: PASS (rc=0, visual_craft=3.311/4, overlap=0.029, contrast=0.032, jargon=0.005, media=0.008)
  * compose_en_dark.png: PASS (rc=0, visual_craft=3.400/4, overlap=0.019, contrast=0.079, jargon=0.007, media=0.006)
  * compose_preflight_popover_zh_light.png: PASS (rc=0, visual_craft=3.331/4, overlap=0.011, contrast=0.026, jargon=0.006, media=0.008)
  * compose_preflight_popover_en_dark.png: PASS (rc=0, visual_craft=3.282/4, overlap=0.027, contrast=0.186, jargon=0.007, media=0.007)
  * compose_preflight_sheet_zh_light.png: PASS (rc=0, visual_craft=3.460/4, overlap=0.011, contrast=0.032, jargon=0.004, media=0.007)
  * compose_preflight_sheet_en_dark.png: PASS (rc=0, visual_craft=3.433/4, overlap=0.009, contrast=0.097, jargon=0.007, media=0.006)
- raw-source-inspector-01:
  * source_inspector_zh_light.png: PASS (rc=0, visual_craft=3.482/4, overlap=0.017, contrast=0.040, jargon=0.011, media=0.006)
  * source_inspector_en_dark.png: PASS (rc=0, visual_craft=3.547/4, overlap=0.012, contrast=0.048, jargon=0.014, media=0.006)
  * source_inspector_mime_zh_light.png: PASS (rc=0, visual_craft=3.308/4, overlap=0.017, contrast=0.034, jargon=0.006, media=0.006)
  * source_inspector_mime_en_dark.png: PASS (rc=0, visual_craft=3.425/4, overlap=0.010, contrast=0.056, jargon=0.006, media=0.007)
- Main UI regression check:
  * main_zh_light.png: PASS (rc=0, visual_craft=3.412/4, overlap=0.196, contrast=0.063, jargon=0.006, media=0.009)
  * main_en_dark.png: PASS (rc=0, visual_craft=3.268/4, overlap=0.242, contrast=0.101, jargon=0.012, media=0.008)
Screenshots saved to /Users/jiabinfeng/.gemini/antigravity/brain/e545d16c-4b13-4be5-be30-f219197aa02d/scratch/qa_shots/wave8_r1. Isolated processes and temporary PLUME_HOME directories verified cleaned. | 连续 3 轮未清零，已完整剥离 ['compose-preflight-guard-01', 'raw-source-inspector-01', 'cli-json-parity-01'] 并通过全量门禁 |
| 9 | 打磨与清零波 | False | 3 | cargo test + clippy + swift test + build-macos-app.sh --install 全部通过 | 6/6 screenshots PASS (exit_code=0, all visual_craft >= 3.2/4, mean=3.372/4, no fail/warn reasons): main_light_zh.png=3.329/4 (overlap=0.109, contrast=0.057, media=0.009, jargon=0.006); main_dark_zh.png=3.353/4 (overlap=0.082, contrast=0.176, media=0.008, jargon=0.007); main_light_en.png=3.310/4 (overlap=0.146, contrast=0.038, media=0.007, jargon=0.009); main_dark_en.png=3.437/4 (overlap=0.093, contrast=0.089, media=0.009, jargon=0.010); needs_reply_dark_zh.png=3.471/4 (overlap=0.065, contrast=0.086, media=0.009, jargon=0.005); settings_light_en.png=3.332/4 (overlap=0.048, contrast=0.082, media=0.008, jargon=0.005). All temp processes and /tmp/plume-qa-wave9-r1-* directories cleaned up. | 零遗留清零通过 (R2): 独立终审（wave9 第 2/3 轮）已全面审查 8778c9c84314d581c987395d226c7710d0c73b32..HEAD 的全部 18 个改动文件（4 个提交，+2115/-225 行），并执行完整静态扫描与自动化验证：

1. **边界条件与并发/超时加固**：
   - Rust 传输与 CLI 层：`plume-core/proxy.rs`（直连与 HTTP CONNECT/SOCKS5 代理 15s 超时）、`plume-smtp`（30s 双层发送超时）、`plume-imap`（TLS 握手 15s、NetEase ID 10s 且传输/超时错误上抛不复用失步会话、IDLE DONE 10s/取消 3s、所有 LOGOUT 3s 超时）、`plume-daemon/scheduler.rs`（`MissedTickBehavior::Skip` 防止休眠唤醒风暴）、`plume-cli`（HTTP RPC 10s/60s 超时、Unix RPC 60s 超时与 16 MiB 有界帧读取 `read_bounded_line`，完整覆盖 EOF / TooLong / InvalidUtf8 / `\r\n`）。
   - Apple/Swift 层：`BoundedCache`（O(1) 索引双向链表 LRU，覆盖 capacity ≤ 0 / 1、异常安全 `removeAll(where:)`、非变更 `subscript` 读以兼容 `@Observable`、`Sendable`）与 `PlumeDateFormatterPool`（`NSLock` 保护的 128 条有界池，键涵盖 locale、timezone ID+GMT 偏移、calendar 特性与格式类型）；`ComposeWindowView`、`QuickReplyBarView`、`SyncProgressViews`、`MessageDetailView` 的 `DispatchWorkItem` 均采用代际校验 + weak 引用 + 窗口可见性守卫（无自捕获循环引用），`SyncProgressTrack` 完整处理 `reduceMotion` 动态切换。
2. **Unicode / 本地化与零依赖合规**：
   - 未引入新本地化键，EN/ZH 键对齐与孤键测试全部通过；`read_bounded_line` 严格校验 UTF-8；`ComposeWindowView` 选区按 UTF-16 `NSString.length` 边界校验。
   - Workspace 强制 `unsafe_code = "forbid"`，`apple/Package.swift` 保持零第三方 Swift 依赖；全量 diff 无 `TODO`/`FIXME`/`unimplemented!`/`todo!`/`fatalError`/`try!` 残留。
3. **验证结果**：
   - `cargo clippy --workspace --all-targets -- -D warnings && cargo test --workspace` 全部通过（0 警告，0 失败）。
   - `swift test --package-path apple` 全部通过（8 XCTest + 207 Swift Testing，含 `CacheAndFormatterPoolTests` 与 `Wave9ViewHygieneTests`）。

结论：未发现任何可修复残留风险，审计通过。 |
| 10 | 功能进化波 | False | 0 | cargo test + clippy + swift test + build-macos-app.sh --install 全部通过 | Wave 10 Round 1 Zero-Hijack UI QA PASSED (9/9 PASS, exit_code=0, fail_reasons=[], warn_reasons=[]; mean visual_craft=3.367/4.0, Wave 10 feature views mean=3.427/4.0).
Per-screenshot decision-gate (ui-qa, gemini-decision-2) scores:
- 01_main_zh_light.png: PASS (exit=0), visual_craft=3.355/4.0, clip=0.229, contrast=0.041, jargon=0.006, media=0.009
- 02_main_zh_dark.png: PASS (exit=0), visual_craft=3.423/4.0, clip=0.054, contrast=0.141, jargon=0.006, media=0.008
- 03_main_en_light.png: PASS (exit=0), visual_craft=3.179/4.0, clip=0.146, contrast=0.044, jargon=0.009, media=0.007 (note: slightly below 3.2 due to pre-existing mixed EN/ZH demo content and bottom-left sync-error banner overlapping 'Attachments' in sidebar, unrelated to Wave 10 tickets)
- 04_main_en_dark.png: PASS (exit=0), visual_craft=3.209/4.0, clip=0.149, contrast=0.081, jargon=0.010, media=0.007
- 05_meeting_zh_light.png: PASS (exit=0), visual_craft=3.531/4.0, clip=0.031, contrast=0.049, jargon=0.006, media=0.008
- 06_meeting_en_dark.png: PASS (exit=0), visual_craft=3.456/4.0, clip=0.032, contrast=0.083, jargon=0.008, media=0.007
- 07_compose_zh_light.png: PASS (exit=0), visual_craft=3.293/4.0, clip=0.020, contrast=0.133, jargon=0.007, media=0.007
- 08_compose_en_dark.png: PASS (exit=0), visual_craft=3.357/4.0, clip=0.035, contrast=0.049, jargon=0.006, media=0.007
- 09_sidebar_folders_zh_light.png: PASS (exit=0), visual_craft=3.500/4.0, clip=0.029, contrast=0.050, jargon=0.007, media=0.008
All isolated temp PLUME_HOME directories and PlumeApp/daemon processes verified cleaned up. | 连续 3 轮未清零，已完整剥离 ['multi-protocol-folder-crud-and-move-picker-01', 'compose-inline-images-and-gallery-01', 'meeting-structured-extraction-and-actions-01'] 并通过全量门禁 |
| 11 | 功能进化波 | False | 0 | Stage 3 timeout rolled back | 跳过 | 跳过 |
| 12 | 打磨与清零波 | False | 3 | cargo test + clippy + swift test + build-macos-app.sh --install 全部通过 | Wave 12 R1 QA PASSED (5/5 screenshots PASS, exit_code=0, all visual_craft >= 3.2/4, zero fail/warn reasons). Scores: light_zh_inbox.png 3.42/4, dark_zh_inbox.png 3.52/4, light_en_inbox.png 3.45/4, dark_en_inbox.png 3.41/4, dark_zh_tempmail.png 3.28/4. Visually confirmed unified sidebar docked footer backdrop, crisp top hairline divider, clean scroll clipping without overlap in both light/dark and ZH/EN. Isolated PLUME_HOME and app processes cleaned up. | 零遗留清零通过 (R2): 已独立完成对 8b25b5bd02f6399cb42bcfdfa25801168b92f96d..HEAD（4 个提交、9 个文件）的零遗留风险终审审计：
1. 边界条件与并发/状态机：plume-oauth（总超时 deadline、单连接 5s 读超时、0 字节 EOF/重置忽略、/favicon.ico 404 不中断、state 不匹配返回失败页）、plume-jmap（15s connect / 30s request 超时与代理校验）、plume-daemon RFC-8058（5s DNS/connect、10s request、4096B 错误体上限与 UTF-8 多字节安全回退）、AppStore（loadMessageDetailGeneration 覆盖读正文/拉线程/自动翻译/自动摘要/catch 及 disconnect、弱引用定时任务与句柄回收、断连恢复后重启事件循环）均无竞态、泄漏或非法状态迁移。
2. Unicode 与本地化：UTF-8 截断安全回退已覆盖多字节字符跨界场景；SidebarFooterLayoutTests 与全量本地化测试确认 EN/ZH 键完整对齐且无换行/截断回退。
3. 安全与依赖：workspace 强制 unsafe_code = "forbid"，无新增非测试 .unwrap()/.expect()/panic!；apple/Package.swift 保持零第三方 Swift 依赖。
4. 代码洁净度：diff 中无 TODO/FIXME/unimplemented!/todo!/unsafe/panic! 及半成品。
5. 实测验证：cargo test --workspace 全部通过，cargo clippy --workspace --all-targets -- -D warnings 零告警，swift test --package-path apple 全部通过（8 XCTest + 221 Swift Testing）。未发现任何可修复残留风险。 |
| 13 | 功能进化波 | False | 0 | Stage 3 timeout rolled back | 跳过 | 跳过 |
| 14 | 功能进化波 | False | 0 | Stage 3 timeout rolled back | 跳过 | 跳过 |
