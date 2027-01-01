# Spec: 退信与投递失败（DSN / RFC 3464）诊断与联系人卫生雷达 (`bounce-ndr-recovery-radar`)

## 1. 背景与痛点
Plume Mail 已具备发送前可投递性雷达（`compose-deliverability-spam-radar`）、本地出箱失败恢复台（`outbox-failed-delivery-recovery`）及个性化群发工坊（`compose-mail-merge-studio`），但对 **SMTP 接收后再退回的远端退信 / NDR（Non-Delivery Report / RFC 3464 `message/delivery-status` / `MAILER-DAEMON` / 中文系统退信）** 尚无任何解析、诊断或联系人卫生治理能力。重度用户、创始人和外联团队在面对 `550 5.1.1 User unknown`、`552 5.2.2 Mailbox full`、`451 4.4.1 Greylisted`、`554 5.7.26 DMARC reject` 等退信邮件时，只能在收件箱中手工翻找并反复误发死链邮箱。

## 2. 核心设计（100% 纯本地、零第三方依赖）
### 2.1 数据模型（`BounceRecoveryModels.swift`）
- `BounceFailureKind`（`String`, `CaseIterable`, `Codable`, `Sendable`）：
  - `.hardBounce`（永久退信：`550`/`5.1.1`/`5.1.2`/`user unknown`/`不存在`）
  - `.mailboxFull`（对方邮箱已满：`552`/`452`/`5.2.2`/`quota`/`空间不足`）
  - `.policyBlock`（安全策略拒收：`554`/`5.7.1`/`5.7.26`/`SPF`/`DKIM`/`DMARC`/`blocked`）
  - `.softBounce`（临时退信/可重试：`4xx`/`4.4.x`/`4.2.1`/`greylist`/`timeout`/`暂无法投递`）
  - `.unknown`（未分类退信通知）
- `BounceResolutionState`: `.open` / `.suppressed` / `.resolved`
- `BounceDiagnosticItem`: `{ id, messageId, accountId, bounceSender, failedRecipient, originalSubject, smtpStatusCode, enhancedStatusCode, remoteMta, failureKind, diagnosticReason, recommendedActionKey, receivedAtTs, resolutionState, isDemoSample }`
- `BounceSummary`: `{ totalCount, hardCount, softCount, mailboxFullCount, policyBlockCount, suppressedCount, resolvedCount, openCount }`
- `BounceExportFormat`: `.csv` / `.markdown`

### 2.2 纯确定性 RFC 3464 + 中英双语退信解析引擎（`BounceRecoveryEngine.swift`）
- **严格防误报检测（`isBounceMessage`）**：
  - 优先匹配退信发件人（`mailer-daemon`, `postmaster@`, `mail-delivery`, `bounce@`, `ndr@`）；或主题同时命中标准退信模式（`Delivery Status Notification`, `Undelivered Mail Returned`, `Mail delivery failed`, `Failure Notice`, `系统退信`, `退信通知`, `邮件无法投递`, `邮件被退回`）。
  - 普通邮件即使正文出现 “bounce” 或 “550” 若不满足发件人+主题/DSN 结构条件，绝不误报。
- **结构化提取（`parseBounce`）**：
  - 从正文/摘录提取 `failedRecipient`（支持 `Final-Recipient: rfc822; addr`, `Original-Recipient:`, `<addr>`, `收件人：` 及中英退信模板，过滤 `mailer-daemon`/`postmaster`/自身账号地址）；
  - 提取 3 位 SMTP 状态码（`4xx`/`5xx`）与 RFC 3463 增强状态码（`[245]\.\d{1,3}\.\d{1,3}`）；
  - 提取 `Remote-MTA` / `Diagnostic-Code` / `originalSubject`；
  - 映射到 `BounceFailureKind` 与可执行建议键。
- **扫描与聚合（`scanMessages`, `summarize`, `filter`）**：支持从 `store.messages + store.recentUnreadMessages` 去重扫描并与本地抑制/已解决状态合并。
- **安全导出（`exportCSV`, `exportMarkdown`）**：RFC 4180 CSV 转义（含防公式注入可选前缀或标准双引号转义）及干净 Markdown 审计表（含 `plume://message/<id>` 深度链接）。
- **Demo 展示数据（`demoShowcaseItems(nowTs:localeCode:)`）**：在 `--demo` 且真实扫描列表为空时提供 4 条中英双语高拟真退信样本（`550 5.1.1` 不存在地址、`552 5.2.2` 空间已满、`554 5.7.26` DMARC 拒收、`451 4.4.1` 临时灰名单），确保开箱即可完整体验与视觉验收。

### 2.3 本地状态持久化与 `--demo` 隔离（`BounceRecoveryStore.swift`）
- 管理 `suppressedRecipients: Set<String>`、`resolvedMessageIds: Set<String>` 及备注；
- 支持注入自定义 `UserDefaults`，`--demo` 模式下强制纯内存隔离，绝不污染真实偏好。

### 2.4 EN / ZH-Hans 100% 双语键对齐（`BounceRecoveryL10n.swift`）
- 覆盖卡片标题、分类胶囊、SMTP 诊断说明、操作按钮、导出成功/空态、抑制状态徽章与无障碍标签。

### 2.5 原生 SwiftUI Atelier 界面
1. **`BounceDiagnosticCardView.swift`**：内联渲染于 `MessageDetailView.swift` 的 `messageReadingCanvas` 卡片栈顶部（仅在 `BounceRecoveryEngine.parseBounce` 命中当前邮件时显示，零打扰）。展示退信类型徽章、SMTP/增强状态码等宽胶囊、失败收件人、诊断摘要与操作按钮（复制地址、抑制此地址、修正后重发）。
2. **`BounceRecoverySheetView.swift`**：780×560 Atelier 跨收件箱退信与卫生雷达工坊弹窗：
   - 顶部 KPI 条（总计 / 永久退信 / 邮箱已满 / 策略拒收 / 已抑制）；
   - 分类筛选胶囊 + 搜索框 + 「仅待处理 / 全部」切换；
   - 行卡片支持一键 **复制地址**、**抑制 / 解除抑制**、**标记已处理**、**修正并写信**（直接打开 Compose 窗并预填主题，清空已知坏地址或保留待改）、**定位原退信邮件**；
   - 底部支持 **导出 CSV** 与 **导出 Markdown**（`NSSavePanel` 或复制剪贴板）。
3. **入口接线（严格最小改动）**：
   - `SentReplyRadarBarView.swift`（当前 426 行）：在操作排序行新增紧凑的「退信雷达 / Bounces」按钮并挂载 `BounceRecoverySheetView`；
   - `MessageDetailView.swift`（当前 652 行）：在 `messageReadingCanvas` 卡片栈接入 `BounceDiagnosticCardView`（增量 ≤ 20 行）。

## 3. 非目标（Non-Goals）
- 不修改 Rust crates、SQLite schema 或 daemon RPC；
- 不触碰占用中的 `SidebarView+Sections.swift`、`ComposeWindowView+Toolbar.swift`、`AttachmentsHubView.swift` 或 `ComposeAttachmentBudgetBarView.swift`；
- 不在隔离工单内自动修改远程 SMTP 抑制名单或自动删改联系人通讯录。

## 4. 验证标准
- `BounceRecoveryTests.swift` 覆盖：中英文退信识别、防误报反例（普通邮件含 "bounce"/"550"）、RFC 3464 `Final-Recipient` / 增强状态码提取、5 种失败类型分类矩阵、抑制/已解决 Store 持久化与 `--demo` 隔离、CSV/Markdown 导出转义、EN/ZH L10n 键对称性。
- `bash scripts/check-file-lines.sh` 全绿（所有涉及文件 ≤ 800 行，测试 ≤ 1000 行）。
- `swift build --package-path apple` 与 `swift test --package-path apple --disable-xctest --filter BounceRecoveryTests` 全绿。