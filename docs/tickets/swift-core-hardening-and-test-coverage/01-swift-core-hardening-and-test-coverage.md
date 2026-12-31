# Ticket 01: Swift 核心文本处理加固与 App 层异步测试补齐

- **ID**: `swift-core-hardening-and-test-coverage-01`
- **Spec**: `docs/specs/swift-core-hardening-and-test-coverage.md`
- **Cleanup Targets**: `[0]`, `[12]`, `[17]`, `[30]`
- **Touches UI**: `false`

## Owned Paths
- `apple/Sources/PlumeModels/EmailReadAloudModels.swift`
- `apple/Sources/PlumeModels/SmartReplyChipsModels.swift`
- `apple/Tests/PlumeModelsTests/EmailReadAloudTests.swift`
- `apple/Tests/PlumeModelsTests/SmartReplyChipsTests.swift`
- `apple/Tests/PlumeAppTests/GoToChordControllerTests.swift`
- `apple/Tests/PlumeAppTests/SubscriptionBulkStoreTests.swift`

## 实现步骤
1. **Read-Aloud 嵌套客户端 Quote 容器剥离**：
   - 在 `apple/Sources/PlumeModels/EmailReadAloudModels.swift` 中为 `EmailReadAloudExtractor.stripHtml(_:includeQuotes:)` 实现标签深度配对扫描器 `stripQuotedHtmlContainers(_:)`，在 `includeQuotes == false` 时整块剥离 `class`/`id` 含 `gmail_quote`、`gmail_attr`、`yahoo_quoted`、`OutlookMessageHeader`、`divRplyFwdMsg`、`AppleMailQuote`、`moz-cite-prefix`、`protonmail_quote` 的容器（支持多层嵌套 `<div>` 以及未闭合畸形 HTML 安全收尾）。
   - 在 `apple/Tests/PlumeModelsTests/EmailReadAloudTests.swift` 新增单元测试，验证嵌套 `<div class="gmail_quote"><div>...</div></div>`、Outlook `divRplyFwdMsg`、Apple Mail `AppleMailQuote` 在 `includeQuotes: false` 时被干净剥离，且在 `includeQuotes: true` 时完整保留。
2. **Quick Reply 组织者称呼括号后缀清洗**：
   - 在 `apple/Sources/PlumeModels/SmartReplyChipsModels.swift` 中增强 `extractHumanGreetingName(from:)`：当显示名末尾存在常见日历/协同服务括号后缀（如 `(Calendar)`、`（飞书日历）`、`(Google Calendar)`、`(Zoom)`、`(via Notion)`）时先剥离后缀再提取人名；对非白名单括号或团队/机器人词仍保守返回 `nil`。
   - 在 `apple/Tests/PlumeModelsTests/SmartReplyChipsTests.swift` 补充 `"Lin Zhiyao (Calendar)"`、`"林知遥（飞书日历）"`、`"Alex Chen (via Notion)"` 及机器账号 `"Support Team (Calendar)"` 的回归测试。
3. **`GoToChordController` 异步单测**：
   - 新建 `apple/Tests/PlumeAppTests/GoToChordControllerTests.swift`，覆盖：激活与合法跳转、短 `timeoutDuration` 超时自动取消与重新激活不串扰、修饰键（`⌘`/`⌃`/`⌥`/`⇧`）放行与中断、`Esc`（`keyCode == 53`）消费取消与无效键透传取消。
4. **`AppStore+SubscriptionBulk` 异步集成单测**：
   - 先查阅 `apple/Tests/PlumeAppTests/PlumeAppTests+SubscriptionsAndDaemon.swift` 了解既有 mock RPC/store 构造方式（严禁修改该文件）。
   - 新建 `apple/Tests/PlumeAppTests/SubscriptionBulkStoreTests.swift`，覆盖 `batchArchiveSubscriptionSenders`（去重、成功计数、部分失败容错与 toast）、`batchUnsubscribeSubscriptionSenders`（静默 vs 手动链接统计、发件人偏好刷新）、`createAutoArchiveRuleForSubscriptionSender`（新建与重复拦截）。

## 验收命令
- `swift test --package-path apple --disable-xctest --filter "EmailReadAloudTests|SmartReplyChipsTests|GoToChordControllerTests|SubscriptionBulkStoreTests"`
- `bash scripts/check-file-lines.sh`
