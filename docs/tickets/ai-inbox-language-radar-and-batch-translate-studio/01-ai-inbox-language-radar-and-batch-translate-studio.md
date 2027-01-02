# Ticket: ai-inbox-language-radar-and-batch-translate-studio-01

## 目标
在收件箱列表翻译控件（`ListTranslationControlView.swift`）中新增「多语种雷达与按语种批译工作室（Inbox Language Radar & Selective Batch Translation Studio）」，提供实时多语种分布统计、按语种定向批译、真实 `ai.complete_text`（Responses API）外语高优脉搏简报 + 点击直达邮件，以及高频外语发件人「始终双语自动翻译 / 永不翻译」一键策略闭环。

## 严格边界与路径所有权
仅允许新建或修改以下 `owned_paths`，严禁改动其他文件（严禁触碰 `MessageListView+Toolbar.swift`、`MessageDetailView+Toolbar.swift` 或 `SmartFolderFiling*`）：
- 新建 `apple/Sources/PlumeTriageKit/InboxLanguageRadarModels.swift`
- 新建 `apple/Sources/PlumeTriageKit/InboxLanguageRadarL10n.swift`
- 新建 `apple/Sources/PlumeTriageKit/InboxLanguageRadarEngine.swift`
- 新建 `apple/Sources/PlumeTriageUI/Views/InboxLanguageRadarStripView.swift`
- 新建 `apple/Sources/PlumeTriageUI/Views/InboxLanguageRadarStudioSheetView.swift`
- 修改 `apple/Sources/PlumeTriageUI/Views/ListTranslationControlView.swift`（当前 448 行，新增菜单入口、紧凑雷达条嵌入与 sheet 状态，控制总行数 ≤ 510）

## 架构与实现要点
1. **`PlumeTriageKit` 纯模型与统计引擎**（仅 `import Foundation` 与 `import PlumeModels`，对外符号用 `public`）：
   - `InboxLanguageRadarModels.swift`：
     - `InboxDetectedLanguage`（`zhHans`, `en`, `ja`, `ko`, `de`, `fr`, `es`, `other`，含 ISO code、短徽章码 `ZH/EN/JA/KO/DE/FR/ES`、本地化名称与对应的 `TranslationTargetLanguage`）；
     - `InboxLanguageBucket`（语种、总条数、未读数、VIP 数、已缓存译文数、占比 `Double`、`messageIds: [String]`）；
     - `InboxForeignSenderCandidate`（发件人邮箱、姓名、主语种、邮件数、未读数、示例主题、当前 `autoTranslate: Bool?`）；
     - `InboxLanguageCensus`（总邮件数、目标母语、外语邮件总数、buckets、foreignSenders、foreignMessageIds）；
     - `InboxLanguagePulseUrgency`（`.urgent` / `.actionNeeded` / `.fyi`）；
     - `InboxLanguagePulseHighlight`（`messageId`、`languageCode`、`senderLabel`、`titleBilingual`、`summaryBilingual`、`urgency`、`recommendedAction`）；
     - `InboxLanguageSenderPolicyTip`（`senderAddress`、`recommendedAutoTranslate: Bool`、`rationale`）；
     - `InboxLanguagePulseResult`（`executiveHeadline`、`executiveSummary`、`highlights`、`senderPolicyTips`、`usedDemoFallback`）。
   - `InboxLanguageRadarL10n.swift`：完整 EN / ZH-Hans 对称本地化表（`string(_:localeCode:)` 与 `format(_:localeCode:_:)`）。
   - `InboxLanguageRadarEngine.swift`：
     - `detectLanguage(subject:snippet:)`：基于 Unicode 字符集（假名优先判日文、谚文判韩文、汉字判中文）与西欧特征词/变音符（德/法/西）判别语言，兜底英文；
     - `buildCensus(messages:targetLanguage:cachedMessageIds:senderPreferencesByAddress:)`：统计完整多语种分布、缓存命中数与高频外语发件人列表；
     - `buildPulsePrompt(census:messages:targetLanguage:localeCode:)`：将最多 20 封优先外语邮件（含 `id`、发件人、检测语种、未读/VIP 标记、主题与摘要）编排为结构化 JSON Prompt；
     - `parsePulseResponse(_:validMessageIds:)`：剥离 code fence 解析 JSON 并校验 `messageId` 归属；
     - `buildDemoPulse(census:messages:localeCode:)`：在 `--demo` 未启用真实 AI 时，基于当前 `messages` 动态生成贴合真实列表内容的双语脉搏简报与发件人策略建议。
2. **`PlumeTriageUI` 视图层**（`import SwiftUI`, `import PlumeModels`, `import PlumeClient`, `import PlumeAppCore`, `import PlumeTriageKit`，公开符号用 `package`）：
   - `InboxLanguageRadarStripView.swift`：
     - 轻量紧凑横条，展示前 3–4 个语种占比小胶囊（例如 `EN 5 · JA 2 · ZH 3`）及「语种雷达」小按钮，使用 `ViewThatFits` 或紧凑流式截断保证中栏窄宽度下零裁切；点击触发回调打开 Studio。
   - `InboxLanguageRadarStudioSheetView.swift`：
     - `760x560` 3 标签 Atelier 工作室：
       - Tab 1（语种分布与定向批译）：顶部可视化横向多色占比条 + 可多选语种卡片（默认勾选所有非母语外语桶）+「仅翻译所选语种」按钮（筛选出所选语种的 `[MessageSummary]`，开启 `InboxListTranslationController.shared.setEnabled(true)` 并调用 `await InboxListTranslationController.shared.syncVisibleMessages(filteredMessages, store: store, forceRefresh: false)`，实时展示翻译进度）；
       - Tab 2（AI 外语脉搏简报）：点击「生成 AI 跨语种脉搏」调用 `store.client.aiCompleteText(system:prompt:scenario:"analysis", outputLanguage:..., responseFormat:"json", glossary: glossaryParams)`（`--demo` 未开 AI 时无缝走 `buildDemoPulse`），渲染总览卡片 + 按紧急度着色的双语条目卡片，每条提供「打开此邮件」按钮调用 `store.selectSingleMessage(item.messageId)` 并关闭弹窗；
       - Tab 3（发件人翻译策略雷达）：展示高频外语发件人列表与 AI 推荐标签，提供「始终双语译」「永不译」「重置」按钮，直接调用 `await store.rememberSenderTranslationPreference(for: senderAddr, autoTranslate: true/false, displayMode: .bilingual, engine: nil)` 与 `await store.resetSenderPreference(for: senderAddr)`。
3. **挂接 `ListTranslationControlView.swift`**：
   - 在 `ListTranslationControlView` 新增 `@State private var showLanguageRadarSheet = false`，在 `menuContent` 顶部插入打开工作室的菜单项（含外语计数），并挂载 `.sheet(isPresented: $showLanguageRadarSheet)`；
   - 在 `ListTranslationStatusBannerView` 中，当 `controller.isEnabled` 且 `store.messages` 存在 ≥ 2 个语种时渲染 `InboxLanguageRadarStripView` 并支持直接拉起 `InboxLanguageRadarStudioSheetView`。

## 硬性规范（极速零编译模式）
- **严禁编写单元测试，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`**；
- 专注写出严谨、零语法/类型/访问级别错误的生产代码，严格检查 `public` / `package` 访问修饰符、Swift 6 `Sendable` 合规与 `import` 完整性；
- 每个生产文件严格 ≤ 800 行，零第三方 Swift 依赖，严禁留假按钮/占位 stub 或写入任何真实 API Key；
- 完成后直接提交代码交付。
