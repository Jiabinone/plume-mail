# Ticket 01: `followup-radar-autoselect-and-feed-rich-html-01`

## 目标
消化挂账 `[followup-radar-and-nudge-01]` 与 `[subscription-newsletter-feed-reader-01]`：
1. `--view follow_up` 进入无选中项时自动选中最紧急逾期/即将到期邮件，并补充快捷键提示；
2. `--view subscriptions` Feed 模式展开卡片支持「纯文本 / Rich HTML」内联切换，并拆分独立视图文件为 `SubscriptionFeedView.swift` 减负。

## 涉及文件（`owned_paths`）
- `apple/Sources/PlumeModels/FollowUpRadarEngine.swift`
- `apple/Sources/PlumeModels/FollowUpRadarL10n.swift`
- `apple/Sources/PlumeApp/Views/FollowUpRadarBarView.swift`
- `apple/Tests/PlumeModelsTests/FollowUpRadarEngineTests.swift`
- `apple/Sources/PlumeModels/SubscriptionFeedEngine.swift`
- `apple/Sources/PlumeModels/SubscriptionFeedL10n.swift`
- `apple/Sources/PlumeApp/State/SubscriptionFeedController.swift`
- `apple/Sources/PlumeApp/Views/SubscriptionFeedView.swift`
- `apple/Sources/PlumeApp/Views/SubscriptionFeedRichBodyView.swift`
- `apple/Tests/PlumeModelsTests/SubscriptionFeedEngineTests.swift`
- `docs/specs/followup-radar-autoselect-and-feed-rich-html.md`
- `docs/tickets/followup-radar-autoselect-and-feed-rich-html/01-followup-radar-autoselect-and-feed-rich-html.md`

## 实施步骤
1. **Follow-Up Radar 模型与本地化**：
   - 在 `FollowUpRadarEngine.swift` 新增 `preferredInitialSelection(in:nowTs:)`（优先最早 `.overdue`，次选最早 `.dueToday`，再次最早 `.upcoming`）。
   - 在 `FollowUpRadarL10n.swift` 更新/新增 EN 与 ZH-Hans 快捷键提示键。
   - 在 `FollowUpRadarBarView.swift` 的 `extension MessageListView` 中为 `followUpRadarBar` 增加自动选中逻辑（仅当 `store.selectedMessageIds.isEmpty` 时触发），并在按钮 tooltip 与空选提示中展示快捷键提示。
2. **Subscription Feed 内联富文本**：
   - 在 `SubscriptionFeedEngine.swift` 新增 `SubscriptionFeedBodyMode`、`resolvedRichHtml(sanitizedHtml:rawHtml:)` 与 `hasRichHtmlBody(...)`；在 `SubscriptionFeedL10n.swift` 补齐 EN/ZH-Hans 键。
   - 在 `SubscriptionFeedController.swift` 缓存 `expandedHtmlById` 与 `bodyModeById`，并提供读写方法。
   - 新建 `apple/Sources/PlumeApp/Views/SubscriptionFeedRichBodyView.swift` 实现 `SubscriptionFeedExpandedBodyView` 与基于原生 `WKWebView` 的 `SubscriptionFeedInlineWebView`（浅/深色样式适配、默认拦截远程图片、外链用 `NSWorkspace.shared.open` 打开、JS 动态测高 `120...960pt`）。
   - 在 `SubscriptionFeedView.swift` 中替换展开正文块为 `SubscriptionFeedExpandedBodyView(...)`，确保行数明显低于 800 行。
3. **单元测试**：
   - 在 `FollowUpRadarEngineTests.swift` 增加 `preferredInitialSelection` 优先级与空列表测试及 EN/ZH 键对齐断言。
   - 在 `SubscriptionFeedEngineTests.swift` 增加 `SubscriptionFeedBodyMode`、`resolvedRichHtml` 与 EN/ZH 键对齐断言。

## 验证命令
```bash
swift test --package-path apple --disable-xctest --filter "FollowUpRadarEngineTests|SubscriptionFeedEngineTests"
bash scripts/check-file-lines.sh
```
