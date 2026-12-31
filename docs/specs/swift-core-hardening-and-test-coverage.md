# Swift 核心文本处理加固与 App 层异步测试补齐（`swift-core-hardening-and-test-coverage`）

## 1. 背景与目标
近期交付的多项原生客户端能力（Read-Aloud TTS、Quick Reply Smart Chips、`G` 双键跳转和弦、订阅中心批量清理）在 `CLOSING_CLEANUP_QUEUE` 中遗留了 4 项清晰、高价值的模型鲁棒性与测试覆盖债：
1. **Read-Aloud 富文本引用块剥离不足**：`EmailReadAloudExtractor.stripHtml(_:includeQuotes:)` 目前仅剥离 `<blockquote>` 标签，对于 Gmail、Outlook、Yahoo、Apple Mail、Thunderbird 等常见客户端生成的嵌套 `<div class="gmail_quote">`、`yahoo_quoted`、`OutlookMessageHeader`、`AppleMailQuote`、`moz-cite-prefix` 等引用容器尚未清理，导致朗读长回复链时仍会念出历史引用正文。
2. **Quick Reply 日历/服务发件人称呼提取过度跳过**：`SmartReplyChipEngine.extractHumanGreetingName(from:)` 目前遇到含 `(` / `（` 的显示名直接返回 `nil`，导致诸如 `"Lin Zhiyao (Calendar)"`、`"Alex Chen（飞书日历）"` 这类真实组织者发出的日程邀请邮件无法生成个性化称呼（`Hi Lin,` / `Lin Zhiyao`）。
3. **`GoToChordController` 缺少 App 层异步单测**：超时自动取消（可注入短 `timeoutDuration` 避免慢测）、`⌘/⌃/⌥/⇧` 修饰键放行、`Esc`（keyCode 53）消费事件取消以及和弦导航路由尚无 `PlumeAppTests` 回归覆盖。
4. **`AppStore+SubscriptionBulk` 缺少 mock `PlumeClient` 异步集成单测**：批量归档、批量退订（含部分失败、静默 vs 手动链接统计、发件人偏好刷新）、防重入并发保护（`isUnsubscribingSender`）及自动归档规则去重创建尚无 AppStore 层异步回归测试。

本规格不改动任何 UI 布局或第三方依赖，专注补齐上述两项确定性模型增强与两套高速异步单元测试。

## 2. 技术设计

### 2.1 `EmailReadAloudExtractor` 常见邮件客户端 Quote 容器剥离（`EmailReadAloudModels.swift`）
- 在 `EmailReadAloudExtractor.stripHtml(_:includeQuotes:)` 中，当 `includeQuotes == false` 时，除剥离 `<blockquote>` 外，新增对常见客户端 quote 容器块（`div` / `section` / `span` / `p`）的嵌套平衡剥离器 `stripQuotedHtmlContainers(_:)`：
  - 目标 `class` / `id` 关键词（大小写不敏感，按词边界/子串匹配属性值）：
    - `gmail_quote`、`gmail_attr`、`yahoo_quoted`、`OutlookMessageHeader`、`divRplyFwdMsg`、`AppleMailQuote`、`moz-cite-prefix`、`protonmail_quote`
  - **严格嵌套深度追踪（不用脆弱单层正则）**：
    - 扫描匹配到的起始标签（如 `<div ... class="... gmail_quote ...">`)，记录标签名（如 `div`），随后向后扫描同名开/闭标签（忽略自闭合），维护 `depth` 计数器直至 `depth == 0` 闭合该容器整块替换为 `\n`；若 HTML 畸形未闭合，安全截断至文档末尾，绝不死循环或卡死。
  - 当 `includeQuotes == true` 时保持原样保留 quote 内容。

### 2.2 `SmartReplyChipEngine` 组织者称呼括号后缀清洗（`SmartReplyChipsModels.swift`）
- 升级 `SmartReplyChipEngine.extractHumanGreetingName(from:)`：
  - 定义可安全剥离的尾随括号服务后缀白名单（大小写不敏感）：`calendar`、`google calendar`、`outlook calendar`、`feishu calendar`、`lark calendar`、`zoom`、`teams`、`meet`、`slack`、`notion`、`github`、`jira`、`linear`、`figma`、`via ...`、`日历`、`飞书日历`、`钉钉日历`、`企业微信`、`会议`、`通知`。
  - 当 `rawName` 末尾包含 `(...)` 或 `（...）` 且括号内容命中上述服务后缀白名单（或以 `via ` 开头）时，剥离该括号后缀并修剪前后空白，再用剩余的人名走既有非人名黑名单检查与中英文人名提取逻辑（例如 `"Lin Zhiyao (Calendar)"` → `"Lin"`、`"林知遥（飞书日历）"` → `"林知遥"`）。
  - 若括号内容非服务后缀（例如公司/部门/未知标签如 `"ACME Support (Billing)"`），保持保守策略返回 `nil` 或由既有 `nonHumanDisplayNameTokens` 拦截，避免误把机器账号当人名。

### 2.3 `GoToChordControllerTests`（`apple/Tests/PlumeAppTests/GoToChordControllerTests.swift`）
- 使用 Swift Testing（`@Test` / `@MainActor`）覆盖：
  1. `g` 激活后按 `i` / `s` / `t` / `d` / `a` 等合法第二键返回 `.navigate(target)` 并重置 `isArmed == false`。
  2. 注入短超时（如 `timeoutDuration: .milliseconds(80)`），激活后等待 150ms 自动重置 `isArmed == false`；且在超时前成功导航或按 `Esc` 后，先前定时任务被取消不会误伤下一次 `g` 激活。
  3. 未激活时带 `⌘`/`⌃`/`⌥`/`⇧` 修饰键按 `g` 返回 `.ignored` 且保持 `isArmed == false`；已激活时按 `⌘K` 等主修饰键立即取消和弦并返回 `.ignored` 放行给系统快捷键。
  4. 已激活时按 `Esc`（`keyCode == 53`）返回 `.cancelled(consumeEvent: true)`；按未知键返回 `.cancelled(consumeEvent: false)`。

### 2.4 `SubscriptionBulkStoreTests`（`apple/Tests/PlumeAppTests/SubscriptionBulkStoreTests.swift`）
- 参照 `PlumeAppTests` 既有 mock `PlumeClient` / 临时 Unix socket 或 mock RPC 注入模式，测试 `AppStore+SubscriptionBulk.swift` 的完整异步编排：
  1. `batchArchiveSubscriptionSenders`: 地址大小写去重、累计 `archivedMessagesTotal`、部分 RPC 失败时正确统计 `processedCount` / `failedCount` 并弹出 `subs_bulk.toast.batch_partial_failed` toast，结束后恢复 `isUnsubscribingSender == nil`。
  2. `batchUnsubscribeSubscriptionSenders`: 正确区分 `silentUnsubscribedCount`（如 `one_click_post` / `mailto_queued`）与 `manualActionCount`（`open_url` / `open_mailto`），传递 `archiveExisting`，并刷新订阅列表、计数与 `senderPreferences`。
  3. `createAutoArchiveRuleForSubscriptionSender`: 规则不存在时调用 `upsertMailRule` 并刷新 `mailRules`；规则已存在时跳过写入并弹出 `subs_bulk.toast.rule_already_exists` toast。

## 3. 非目标
- 不修改任何 SwiftUI View 文件或窗口布局；
- 不新增第三方依赖；
- 所有生产文件 ≤ 800 行、测试文件 ≤ 1,000 行。
