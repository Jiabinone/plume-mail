# 跟进雷达自动聚焦最紧急项与订阅阅读流内联富文本渲染规格

## 背景与目标
一次性消化两条高价值 SwiftUI 交互体验挂账，同时为逼近 800 行红线的 `SubscriptionFeedView.swift`（当前 781 行）减负：
1. **跟进雷达（`--view follow_up`）**：进入跟进视图若当前未选中任何邮件，自动聚焦最紧急的逾期项（否则回退今日到期/即将到期最早项），并在分诊条操作按钮与提示中补充轻量快捷键提示（EN/ZH-Hans 双语对齐）。
2. **订阅阅读流（`--view subscriptions`）**：展开单篇 Newsletter 卡片时，除默认轻量的纯文本阅读模式外，若邮件具备净化后的 HTML 正文，支持在卡片内一键切换「纯文本 / 原版排版（Rich HTML）」内联渲染（遵循 Plume 隐私优先原则，默认阻断远程追踪图片，并自适应内容高度）。

## 设计方案

### Part A：跟进雷达自动选中与快捷键提示
1. **纯模型选优算法（`FollowUpRadarEngine.swift`）**：
   - 新增 `public static func preferredInitialSelection(in messages: [MessageSummary], nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> MessageSummary?`。
   - 仅考虑 `followUpAtTs != nil` 的消息，按紧迫度优先级 `.overdue` > `.dueToday` > `.upcoming`，同优先级内按 `followUpAtTs` 升序（最早逾期/最早到期优先）返回第一条。
2. **视图接入（`FollowUpRadarBarView.swift`）**：
   - 在 `extension MessageListView` 的 `followUpRadarBar` 上通过 `.task(id: ...)` 或 `.onAppear` / `.onChange`：当处于 `follow_up` 视图、消息列表非空且 `store.selectedMessageIds.isEmpty` 时，自动调用 `FollowUpRadarEngine.preferredInitialSelection(in: store.messages)` 并选中该消息（不覆盖用户已有选择）。
   - 在 `FollowUpRadarBarView` 的未选中提示文案与操作按钮 `.help(...)` 中加入清晰简洁的快捷键提示（如 `↑/↓` 导航提示及操作提示），新增/更新的键同时写入 `FollowUpRadarL10n.swift` 的 EN 与 ZH-Hans 词典。

### Part B：订阅阅读流展开卡片内联富文本渲染
1. **纯模型渲染模式（`SubscriptionFeedEngine.swift` & `SubscriptionFeedL10n.swift`）**：
   - 新增 `public enum SubscriptionFeedBodyMode: String, CaseIterable, Identifiable, Sendable { case cleanText, richHtml }` 及本地化标题。
   - 新增纯辅助方法 `SubscriptionFeedEngine.hasRichHtmlBody(sanitizedHtml: String?, rawHtml: String?) -> Bool` 与 `resolvedRichHtml(sanitizedHtml: String?, rawHtml: String?) -> String?`（优先 `sanitizedHtml`，过滤空白与纯标签空串）。
   - 在 `SubscriptionFeedL10n.swift` 补齐 EN/ZH-Hans 键（`subs_feed.body_mode.clean`, `subs_feed.body_mode.rich_html`, `subs_feed.body_mode.picker_a11y`）。
2. **控制器缓存（`SubscriptionFeedController.swift`）**：
   - 新增 `var expandedHtmlById: [String: String] = [:]` 与 `var bodyModeById: [String: SubscriptionFeedBodyMode] = [:]`。
   - 在 `toggleExpand(item:store:)` 拉取 `readMessage(id: item.id, allowRemote: false)` 时，同步缓存 `SubscriptionFeedEngine.resolvedRichHtml(sanitizedHtml: detail.sanitizedHtml, rawHtml: detail.htmlBody)`。
   - 提供 `bodyMode(for id: String) -> SubscriptionFeedBodyMode`（默认 `.cleanText`）与 `setBodyMode(_ mode: SubscriptionFeedBodyMode, for id: String)`。
3. **独立内联富文本视图拆分（新建 `SubscriptionFeedRichBodyView.swift`，瘦身 `SubscriptionFeedView.swift`）**：
   - 新建 `apple/Sources/PlumeApp/Views/SubscriptionFeedRichBodyView.swift`，包含：
     - `SubscriptionFeedExpandedBodyView`：当存在富文本 HTML 时在正文上方展示紧凑的 `Clean Text | Rich HTML` 分段切换胶囊；`.cleanText` 保持原纯文本渲染，`.richHtml` 渲染内联 `SubscriptionFeedInlineWebView`。
     - `SubscriptionFeedInlineWebView`（`NSViewRepresentable` 封装原生 `WKWebView`，零第三方依赖）：注入与当前 `PlumePalette` 浅/深色一致的基础 CSS 排版样式、默认禁止远程图片外链加载、拦截链接点击用 `NSWorkspace.shared.open` 在外部浏览器打开，并通过 JS `document.documentElement.scrollHeight` 回调动态调整高度（设合理最小/最大高度上限如 `120...960pt` 防止极端长邮件撑爆布局）。
   - 在 `SubscriptionFeedView.swift` 中用 `SubscriptionFeedExpandedBodyView(...)` 替换原内联展开正文区块，使 `SubscriptionFeedView.swift` 行数从 781 行降至 ~765 行，远离 800 行红线。

## 验收标准
- `swift test --package-path apple --disable-xctest` 通过（覆盖 `preferredInitialSelection`、`SubscriptionFeedBodyMode`/`resolvedRichHtml` 及 EN/ZH 本地化键对齐测试）。
- `bash scripts/check-file-lines.sh` 通过（所有涉及文件严格 ≤ 800 行）。
- `--demo --view follow_up` 进入后默认自动选中最紧急逾期邮件并展示完整操作栏；`--demo --view subscriptions` 切换到 Feed 模式展开带 HTML 的 Newsletter 卡片可流畅切换纯文本与内联富文本模式。
