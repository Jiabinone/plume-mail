# 订阅中心搜索、噪音频次排序与批量清理工作台（Subscription Hub Search, Noise Sort & Bulk Cleanup）

## 1. 背景与痛点
Plume Mail 已具备跨账号「订阅管理中心」（`SubscriptionHubListView` / `SubscriptionHubDetailView`），可按「全部 / 不活跃 / 已退订」查看订阅发件人并逐一退订或归档。但在拥有数十个新闻简报与推广发件人的真实邮箱中，用户仍面临 3 个高频痛点：
1. **难定位**：无法在订阅列表中按发件人名称、邮箱地址或最新主题进行实时过滤；
2. **难排序**：缺少按「近 30 天频次最高（噪音最大）」「阅读率最低」「未读最多」「字母序」排序，无法一眼挑出最耗精力的低价值订阅；
3. **清理低效**：只能逐个点击发件人处理，缺少「多选模式 + 一键全选不活跃 + 批量归档 / 批量退订并归档」工作流，也无法在详情卡片一键将高频噪音发件人转为自动归档规则。

## 2. 产品目标与非目标
- **目标**：
  - 在 `SubscriptionHubListView` 顶部新增紧凑搜索栏、排序菜单与多选切换按钮；
  - 为订阅发件人引入确定性「噪音/活跃度评分」与紧凑阅读健康度条；
  - 支持多选模式下的「全选不活跃」「批量归档」「批量退订并归档（带二次确认与执行进度/结果统计 Toast）」；
  - 在 `SubscriptionHubDetailView` 的发件人卡片中新增「创建自动归档规则」一键入口，直接基于发件人地址创建（或载入编辑）非破坏性自动归档规则；
  - 完整支持 EN / ZH 双语、`--demo` 演示数据与单元测试，零第三方依赖。
- **非目标**：
  - 不修改 Rust 端 RPC 协议结构（复用现有 `subscriptions.archive_sender`、`subscriptions.unsubscribe`、`rules.upsert`）；
  - 不自动打开外部退订网页（批量退订仅对支持本地静默/RFC 8058 一键退订或本地标记退订的发件人执行静默处理，避免批量弹出大量浏览器标签页）。

## 3. 模型与核心逻辑设计（`PlumeModels`）
### 3.1 `SubscriptionBulkCleanupModels.swift`
- `SubscriptionSortOption: String, CaseIterable, Identifiable, Sendable`:
  - `recent`（最近收到，按 `latestDateTs` 降序）
  - `volumeDesc`（频次最高，按 `recent30dCount` 降序、再按 `totalCount` 降序）
  - `lowestReadRate`（阅读率最低，按 `readRatePct` 升序、再按 `totalCount` 降序）
  - `unreadDesc`（未读最多，按 `unreadCount` 降序、再按 `totalCount` 降序）
  - `nameAsc`（名称 A–Z，按 `displayName` 本地化升序）
- `SubscriptionEngagementTier: String, Sendable, Equatable`:
  - `.unsubscribed`（已退订）
  - `.noisy`（`isInactive` 或 `readRatePct < 20 && recent30dCount >= 4`）
  - `.moderate`（`readRatePct < 60`）
  - `.engaged`（`readRatePct >= 60`）
- `SubscriptionHubFilterEngine`:
  - `static func engagementTier(for sender: SubscriptionSenderSummary) -> SubscriptionEngagementTier`
  - `static func filterAndSort(_ senders: [SubscriptionSenderSummary], filter: SubscriptionFilter, query: String, sort: SubscriptionSortOption) -> [SubscriptionSenderSummary]`
    - 搜索词按空白分词，大小写不敏感匹配 `displayName`、`senderAddr`、`latestSubject`。
  - `static func inactiveSelectableAddresses(in senders: [SubscriptionSenderSummary]) -> Set<String>`
    - 返回当前列表中 `isInactive && !isUnsubscribed` 的发件人地址集合。
- `SubscriptionBulkSelectionStats: Equatable, Sendable`:
  - `selectedCount: Int`、`totalMessageCount: UInt64`、`unreadMessageCount: UInt64`、`oneClickUnsubscribeCount: Int`。
- `SubscriptionBulkActionResult: Equatable, Sendable`:
  - `processedCount: Int`、`failedCount: Int`、`archivedMessagesTotal: UInt64`。

### 3.2 `SubscriptionBulkCleanupL10n.swift`
- 独立自包含 EN/ZH 本地化词典（`SubscriptionBulkCleanupL10n.string(_:localeCode:)` 与 `formatted(_:localeCode:_:)`），不修改共享 `Localization.swift`。

## 4. 状态与交互设计（`PlumeApp`）
### 4.1 `AppStore+SubscriptionBulk.swift`
- `func batchArchiveSubscriptionSenders(_ senderAddrs: [String]) async -> SubscriptionBulkActionResult`
  - 串行或受控并发调用 `client.archiveSubscriptionSender(senderAddr:)`，累计 `processedCount` / `failedCount` / `archivedMessagesTotal`，结束后刷新 `loadSubscriptions()` 与 `refreshCounts()` 并弹出汇总 Toast。
- `func batchUnsubscribeSubscriptionSenders(_ senders: [SubscriptionSenderSummary], archiveExisting: Bool) async -> SubscriptionBulkActionResult`
  - 对选中发件人调用 `client.unsubscribeSender(senderAddr:messageId:archiveExisting:)`，不自动拉起外部浏览器（统计已静默退订与需手动打开网页的数量并提示），结束后刷新订阅列表、计数与发件人偏好。
- `func createAutoArchiveRuleForSubscriptionSender(_ sender: SubscriptionSenderSummary) async`
  - 检查是否已有匹配 `from` 包含 `sender.senderAddr` 的规则；构造非破坏性 `MailRule`（条件：`from contains sender.senderAddr`，动作：`archive` + `mark_read`），调用 `upsertRule` 保存并提示 Toast，同时支持在详情页直接反馈。

### 4.2 `SubscriptionHubView+BulkBar.swift` & `SubscriptionHubView.swift`
- 在 `hubHeader` 下方新增紧凑工具条：
  - 搜索输入框（带清除按钮）+ 排序 `Menu` 胶囊 + 多选切换按钮（`Select` / `Done`）；
- 多选模式下：
  - 列表行左侧展示复选框，点击行切换选中状态；
  - 列表底部停靠毛玻璃 `SubscriptionBulkActionBar`，展示已选数量、涉及邮件数、「全选不活跃」快捷按钮、「批量归档」与「批量退订并归档」（带确认弹窗）以及执行中 `ProgressView`；
- 每行展示极简阅读率微进度条与噪音/健康度语义点色，保持高信息密度与 Apple Atelier 视觉克制。

### 4.3 `SubscriptionHubView+Detail.swift`
- 在 `senderStudioCard` 动作区新增「创建自动归档规则」次级按钮，点击调用 `store.createAutoArchiveRuleForSubscriptionSender(sender)`，避免重复点击。

## 5. 验收标准与测试
1. 单元测试 `SubscriptionBulkCleanupTests.swift` 覆盖：5 种排序稳定结果、大小写不敏感中英文搜索、噪音分级判定、`inactiveSelectableAddresses` 过滤、EN/ZH 本地化键 100% 对齐。
2. 所有修改/新建文件严格遵守 ≤ 800 行（测试 ≤ 1,000 行）红线。
3. 编译通过且 Zero-Hijack `--demo --view subscriptions` 深浅色截图经 `decision-gate ui-qa` 验收通过。
