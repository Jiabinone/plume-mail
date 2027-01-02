# Spec: Newsletter Feed AI Bilingual Reader & Cross-Issue Digest Studio

## 1. 背景与用户痛点
Plume Mail 的 `SubscriptionFeedView`（`--view subscriptions`）提供了类似 HEY "The Feed" 的单栏杂志式订阅通讯阅读体验，但目前在跨语言与 AI 精读场景存在明显空白：
1. **外文 Newsletter 无法在订阅流内直接双语精读**：跨国职场与技术用户订阅了大量英文/日文周刊（如 Cloud Weekly、Substack、行业研报），当前只能展开纯原文或跳回单封邮件再开翻译，割裂了沉浸式流式阅读体验。
2. **缺少单期高密度 AI 要点提炼卡片**：长通讯动辄 5–10 分钟阅读时长，用户希望在流里一键生成「双语标题 + TL;DR + 3–5 条关键洞见 + 节省时长」并复制为 Markdown 笔记。
3. **缺少跨刊双语精选编译工作室**：面对 5+ 期未读外文通讯，用户希望一键将当前可见未读刊物编译成一份按主题聚合的「跨刊双语杂志简报」，并自动复用用户配置的专业术语词库（`TranslationGlossaryStore`）。

## 2. 核心架构设计

### 2.1 数据模型与缓存协议（`apple/Sources/PlumeReaderKit/NewsletterAiModels.swift`）
- `NewsletterBilingualDisplayMode`：`bilingual`（双语对照）、`translationOnly`（仅译文）、`originalOnly`（仅原文）。
- `NewsletterAiBrief`（`Codable, Sendable, Equatable`）：
  - `messageId: String`、`sourceLanguage: String`、`targetLanguage: String`
  - `translatedHeadline: String`、`tldr: String`、`keyTakeaways: [String]`、`topicTags: [String]`
  - `readingMinutesSaved: Int`、`generatedAtTs: Int64`、`latencyMs: Int`、`isDemoFallback: Bool`、`fromCache: Bool`
- `NewsletterBilingualParagraph`（`Codable, Sendable, Identifiable, Equatable`）：`index: Int`、`original: String`、`translated: String`。
- `NewsletterBilingualIssue`（`Codable, Sendable, Equatable`）：
  - `messageId: String`、`targetLanguage: String`、`translatedSubject: String`、`paragraphs: [NewsletterBilingualParagraph]`、`glossaryAppliedCount: Int`、`generatedAtTs: Int64`、`latencyMs: Int`、`isDemoFallback: Bool`、`fromCache: Bool`。
- `NewsletterCrossIssueTheme` & `NewsletterCrossIssueDigest`（`Codable, Sendable, Equatable`）：
  - 主题分组 `themeTitle`、`summary`、`mustReadItems: [NewsletterDigestHighlight]`（含 `messageId`、`senderName`、`translatedTitle`、`whyItMatters`）、`targetLanguage`、`analyzedIssueCount`、`latencyMs`、`isDemoFallback`。

### 2.2 AI 提示词构建、术语注入与容错解析引擎（`apple/Sources/PlumeReaderKit/NewsletterAiEngine.swift`）
- **语言识别与段落切分**：
  - `detectPrimaryLanguage(text:)` 轻量检测 EN/ZH/JA/KO/FR/DE/ES，帮助自动判断是否外文刊物；
  - `splitBodyParagraphs(_ rawBody: String, maxParagraphs: Int = 22, maxChars: Int = 9000) -> [String]` 清洗多余空行/页脚噪声并按自然段切分，超长刊物安全截断并标记截断提示。
- **术语词库自动注入**：
  - 读取 `TranslationGlossaryStore.shared.activeEntries(matchingText:)`（或全部启用的条目筛选命中的前 12 条），以确定性约束段附加到翻译/要点提示词，确保行业专有名词与产品名翻译一致。
- **单期 AI 要点 Prompt & 容错解析**：
  - 使用 `<untrusted_newsletter>` 包裹刊物标题、发件人与正文防止 Prompt Injection，要求输出严格 JSON（`translated_headline`, `tldr`, `key_takeaways`, `topic_tags`, `source_language`）；
  - `parseBriefResponse(_ raw: String, ...)` 自动剥离 Markdown code fence 并提取 JSON 对象，若 LLM 返回非标准文本则优雅降级提取要点行，绝不崩溃或留空白。
- **单期段落级 `[SEG N]` 双语翻译编码/解码**：
  - `encodeSegmentsForTranslation(_ paragraphs: [String]) -> String` 按 `[SEG 0] ... [SEG 1] ...` 打包发给 `ai.translate_text`；
  - `decodeTranslatedSegments(_ rawBody: String, originalParagraphs: [String]) -> [NewsletterBilingualParagraph]` 严格按 `[SEG N]` 回填，若模型漏标锚点则按段落边界顺序兜底对齐。
- **跨刊双语精选编译 Prompt & 解析**：
  - 汇总最多 6 期可见/未读刊物（发件人、主题、摘要与 `[#1]..[#N]` 编号），输出主题聚合 + 必读亮点 JSON，并支持导出干净的 Markdown 双语杂志简报。
- **SQLite 缓存键规范**（复用 `translation.cache_get` / `translation.cache_set`）：
  - 单期要点：`nl_brief:<messageId>:<targetLang>`
  - 单期双语正文：`nl_bilingual:<messageId>:<targetLang>`
- **高质量 `--demo` 离线模式**：
  - 当 `!store.settings.ai.enabled && (store.isDemoMode || store.launchDemoMode)` 时，基于真实 `SubscriptionFeedItem` 的主题、发件人与正文生成逼真的中文/英文要点卡、段落级双语对照与跨刊杂志编译（并标记 `Demo` 徽章），开启真实 AI 时无缝切换至真实 `Responses API (/responses)` 调用。

### 2.3 双语本地化（`apple/Sources/PlumeReaderKit/NewsletterAiL10n.swift`）
- 独立 EN / `zh-Hans` 字典与 `string(_:localeCode:)` / `format(_:localeCode:_:)` helper，保证 EN 与 `zh-Hans` 键 100% 对称。

### 2.4 原生 SwiftUI 视图集成（`PlumeReaderUI`）
- **`NewsletterAiCardOverlayView.swift`**：
  - **单期 AI 要点 Atelier 卡片**：展示双语标题（如与原标题不同）、TL;DR、可编号的关键洞见列表、主题标签胶囊、节省阅读时长、缓存/实时 AI/Demo 徽标、以及「复制 Markdown」「重新生成」「收起」动作。
  - **单期段落级双语精读区**：内置 `双语对照 | 仅译文 | 仅原文` 紧凑分段切换器、目标语言切换菜单、术语库生效数量徽标；双语模式下每段以原文 + 左侧柔色调色条缩进译文展示，排版清爽不拥挤、支持划选复制。
- **`NewsletterCrossIssueDigestSheetView.swift`**（`780 × 580` 原生 Sheet）：
  - 顶部标题、目标输出语言切换菜单、重新编译按钮、一键复制 Markdown 周报按钮、关闭按钮；
  - 展示跨刊主题分组卡片与「必读亮点」行，每行可直接点击「在阅读器中打开」或「标为已读」，同时展示延迟耗时与分析刊物数。
- **`SubscriptionFeedView.swift`**（最小化增量接入，保持总行数 ≤ 700 行）：
  - 在 `stickyFeedTopBar` 增加紧凑「AI 跨刊编译」胶囊按钮，弹出 `NewsletterCrossIssueDigestSheetView`；
  - 在 `SubscriptionFeedIssueCard` 卡片内维护按 `item.id` 隔离的轻状态，在底栏操作芯片增加「AI 要点」与「双语精读」按钮，展开时优先确保已加载完整正文（调用 `controller.toggleExpand` / `store.client.getMessage`）并嵌入 `NewsletterAiCardOverlayView`。

## 3. 安全、约束与兼容
- 零第三方 Swift 依赖；不触碰任何 Rust 文件与已占用在途路径。
- 严格遵守单文件 ≤ 800 行红线。
- 真实 AI 端到端复用 `store.client.aiDraftReply`、`store.client.aiTranslateText`、`store.client.getTranslationCache`、`store.client.setTranslationCache`，直通 `Responses API (/responses)`。
