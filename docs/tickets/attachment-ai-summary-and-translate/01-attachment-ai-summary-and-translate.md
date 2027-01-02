# Ticket: attachment-ai-summary-and-translate-01

## 目标
在 Attachments Hub（附件中心）打造**附件 AI 简报、关键事实提取与双语对照翻译工作室（Attachment AI Brief, Key Facts & Bilingual Document Translation Studio）**，打通本地附件文本/OCR 提取、真实 AI 推理（`ai.draft_reply` + `ai.translate_text`，走 Responses API `/responses`）与 SQLite 持久化缓存，并完善 `--demo` 中英文演示体验。

## 严格文件边界（Owned Paths）
只允许创建或修改以下文件，严禁修改任何列表外文件：
- 新建：`apple/Sources/PlumeAttachmentsKit/AttachmentAiStudioModels.swift`
- 新建：`apple/Sources/PlumeAttachmentsKit/AttachmentAiStudioEngine.swift`
- 新建：`apple/Sources/PlumeAttachmentsKit/AttachmentAiStudioL10n.swift`
- 新建：`apple/Sources/PlumeAttachmentsUI/Views/AttachmentAiStudioCardView.swift`
- 新建：`apple/Sources/PlumeAttachmentsUI/Views/AttachmentAiStudioSheetView.swift`
- 修改：`apple/Sources/PlumeApp/Views/AttachmentsHubView+Detail.swift`（严控新增 ≤ 25 行，保持总行数 ≤ 750 行）
- 修改：`crates/plume-daemon/src/rpc/ai_polish_translate.rs`（增强 `handle_ai_translate_text` 的 `[SEG N]` demo 保真，保持总行数 ≤ 580 行）

## 实施步骤
1. **Rust 后端小幅增强（`crates/plume-daemon/src/rpc/ai_polish_translate.rs`）**：
   - 在 `handle_ai_translate_text` 的 `demo_mode` 分支中，检测输入 `body` 是否包含 `[SEG N]` 分段标记；若包含，按每个 `[SEG N]` 段落逐段输出带前缀/目标语种标识的保留结构译文，确保附件双语对照在 demo 模式下逐段精确对齐。
2. **`PlumeAttachmentsKit` 核心逻辑与双语 L10n**：
   - 创建 `AttachmentAiStudioModels.swift`：定义 `AttachmentAiStudioTab`（`.brief` / `.bilingual` / `.ask`）、`AttachmentTranslationDisplayMode`（`.bilingual` / `.translatedOnly` / `.originalOnly`）、`AttachmentAiFactKind`、`AttachmentAiFact`、`AttachmentAiBrief`、`AttachmentBilingualParagraph`、`AttachmentBilingualDocument`、`AttachmentQaTurn` 等 `Codable, Sendable` 模型。
   - 创建 `AttachmentAiStudioEngine.swift`：
     - 实现附件文本自然段切分 `splitIntoParagraphs(_:maxParagraphs:maxChars:)` 与 `[SEG N]` 编解码 `encodeSegments` / `decodeTranslatedSegments`；
     - 实现结构化简报 Prompt 构造 `buildBriefInstruction(...)` 与容错解析 `parseBriefResponse(...)`；
     - 实现附件追问 Prompt 构造 `buildAskInstruction(...)` 与回答解析（含 `evidenceQuote` 原文定位）；
     - 实现 SQLite 缓存键 `briefCacheKey` / `translationCacheKey`；
     - 实现面向 `--demo` 模式的丰富中英文演示简报、逐段双语译文与追问结果（读取实际附件名/分类/已提取正文生成定制结果）。
   - 创建 `AttachmentAiStudioL10n.swift`：完整 EN / `zh-Hans` 双语键对称。
3. **`PlumeAttachmentsUI` 原生界面**：
   - 创建 `AttachmentAiStudioCardView.swift`：嵌入附件详情页的紧凑 Atelier 卡片，支持自动检查并触发 `store.indexSingleAttachment(item)`（若尚未提取文本）、一键生成 AI 简报、一键双语翻译、内联展示 TL;DR & 关键事实芯片、以及打开完整工作室按钮。
   - 创建 `AttachmentAiStudioSheetView.swift`：840×620 三栏标签页工作室（AI 简报与关键事实 / 沉浸式双语对照翻译 / 附件多轮定向追问），含输出语言切换、双语/译文/原文三态切换、一键复制 Markdown 简报与译文、预设追问胶囊、实时加载与错误重试、未配置 AI 引导。
   - 真实 AI 路由逻辑：`store.settings.ai.enabled == true` 时真实调用 `store.client.aiDraftReply` / `store.client.aiTranslateText` 并持久化到 `store.client.setTranslationCache`；`!store.settings.ai.enabled && (store.isDemoMode || store.launchDemoMode)` 时使用演示引擎。
4. **`AttachmentsHubView+Detail.swift` 最小接入**：
   - 新增 `@State private var aiStudioTarget: (item: IndexedAttachmentItem, initialTab: AttachmentAiStudioTab)?`（或轻量 `Identifiable` 包装类型），在详情滚动画布加入 `AttachmentAiStudioCardView`，在顶部 wrapping action bar 增加「AI 解读与翻译」按钮并绑定 `.sheet`。

## 验收与快速验证（高速模式：不写测试、不运行测试）
1. 严禁编写单元测试文件，严禁运行 `cargo test` / `swift test`。
2. 严禁引入任何第三方 Swift 依赖包，严禁违反 Rust `#![forbid(unsafe_code)]`，严禁写入真实 API Key。
3. 执行以下命令全部通过且所有新增/修改文件 ≤ 800 行：
   - `bash scripts/check-file-lines.sh`
   - `cargo check --workspace`
   - `swift build --package-path apple --disable-index-store -debug-info-format none`
