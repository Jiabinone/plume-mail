# Ticket 01: 订阅中心搜索、噪音频次排序与批量清理工作台

- **ID**: `subscription-hub-bulk-cleanup-01`
- **Spec**: `docs/specs/subscription-hub-bulk-cleanup.md`
- **Complexity**: `standard`
- **Touches UI**: `true` (`--view subscriptions`)

## 任务范围与文件清单（Owned Paths）
1. **新建** `apple/Sources/PlumeModels/SubscriptionBulkCleanupModels.swift`
   - 实现 `SubscriptionSortOption`、`SubscriptionEngagementTier`、`SubscriptionHubFilterEngine`、`SubscriptionBulkSelectionStats`、`SubscriptionBulkActionResult`。
2. **新建** `apple/Sources/PlumeModels/SubscriptionBulkCleanupL10n.swift`
   - 实现独立 EN/ZH 词典及 `allKeys` 列表供测试校验。
3. **新建** `apple/Sources/PlumeApp/State/AppStore+SubscriptionBulk.swift`
   - 实现 `batchArchiveSubscriptionSenders`、`batchUnsubscribeSubscriptionSenders`、`createAutoArchiveRuleForSubscriptionSender`（复用现有 `PlumeClient` RPC，保证 `--demo` 与真实模式一致工作）。
4. **新建** `apple/Sources/PlumeApp/Views/SubscriptionHubView+BulkBar.swift`
   - 实现紧凑搜索/排序/多选工具条、底部多选批量操作栏（含批量退订二次确认）与行内阅读率健康度微条。
5. **修改** `apple/Sources/PlumeApp/Views/SubscriptionHubView.swift`
   - 接入搜索词、排序选项、多选状态及 `SubscriptionHubFilterEngine`，保持文件 < 500 行。
6. **修改** `apple/Sources/PlumeApp/Views/SubscriptionHubView+Detail.swift`
   - 在 `senderStudioCard` 动作区新增「创建自动归档规则」按钮，保持文件 < 600 行。
7. **新建** `apple/Tests/PlumeModelsTests/SubscriptionBulkCleanupTests.swift`
   - 覆盖筛选/排序/噪音分级/统计计算及 EN/ZH 词典完整性测试。

## 约束与红线
- 严禁修改 `owned_paths` 以外的任何文件（尤其不要修改 `Localization.swift` 或 `AppStore.swift`）。
- 零第三方 Swift 依赖；生产文件 ≤ 800 行，测试文件 ≤ 1,000 行。
- 使用 `PlumeMetrics` / `PlumeTypography` / `PlumeMotion` / `palette` 保持与现有 Atelier UI 一致，所有按钮均须有真实交互，禁止假按钮。

## 完成定义（DoD）
- `swift test --package-path apple --filter SubscriptionBulkCleanupTests` 通过；
- `bash scripts/build-macos-app.sh --fast --install` 编译安装通过；
- `bash scripts/check-file-lines.sh` 通过；
- Zero-Hijack 后台截图验收 `--demo --view subscriptions`（浅色/深色至少各 1 组）经 `decision-gate ui-qa` 判定通过。
