# Ticket: reader-selection-translate-and-explain-01

## 目标
为 Plume Mail 邮件阅读器实现**划词即时翻译与 AI 语境释义工作室（Reader Selection Instant Translate & Contextual AI Explain Studio）**，打通真实 AI 接口（`ai.translate_text` + `ai.draft_reply` 走 Responses API `/responses`）与 SQLite 缓存（`translation.cache_get`/`set`），并保证 `--demo` 模式下中英文丝滑可用。

## 严格文件边界（Owned Paths）
只允许创建或修改以下文件，严禁修改任何列表外文件：
- 修改：`apple/Sources/PlumeAppCore/Views/EmailWebView.swift`
- 新建：`apple/Sources/PlumeReaderKit/SelectionTranslateModels.swift`
- 新建：`apple/Sources/PlumeReaderKit/SelectionTranslateEngine.swift`
- 新建：`apple/Sources/PlumeReaderKit/SelectionTranslateL10n.swift`
- 新建：`apple/Sources/PlumeReaderUI/Views/SelectionTranslatePopoverView.swift`
- 新建：`apple/Sources/PlumeApp/Views/MessageDetailView+SelectionTranslate.swift`
- 修改：`apple/Sources/PlumeApp/Views/MessageDetailView.swift`（仅最小化接入回调与 overlay，新增代码严控 ≤ 25 行，总行数严禁超过 770 行）

## 实施步骤
1. **`PlumeReaderKit` 核心模型、引擎与 L10n**：
   - 创建 `SelectionTranslateModels.swift`：定义 `public struct ReaderTextSelection: Equatable, Sendable`、`SelectionAssistMode`、术语条 `SelectionTermNote`、`SelectionExplainResult`、`SelectionTranslateResult`、`SelectionTranslateCachePayload` 及目标语言枚举/选项。
   - 创建 `SelectionTranslateEngine.swift`：
     - 实现稳定缓存键 `cacheKey(mode:text:targetLanguage:messageId:)`；
     - 实现目标语种智能推断（若选中文本主要是中文且默认目标语为中文则自动切换到英文，否则优先用户 `targetLanguage`）；
     - 实现 `buildExplainInstruction(selection:targetLanguage:)`（严格用 `<selected_excerpt>` / `<surrounding_context>` 隔离不可信文本，要求输出包含 `translation`、`contextual_meaning`、`key_terms`、`tone_or_risk_note`、`suggested_reply_angle` 的 JSON）与容错解析 `parseExplainResponse(_:fallbackText:)`；
     - 实现高质量 `--demo` 双语离线兜底 `demoTranslate(...)` 与 `demoExplain(...)`。
   - 创建 `SelectionTranslateL10n.swift`：完整 EN / `zh-Hans` 双语键对称，覆盖所有 UI 文案与无障碍提示。
2. **`EmailWebView.swift` 安全划词桥接**：
   - `import PlumeReaderKit`，新增可选属性 `package var onSelectionChange: ((ReaderTextSelection?) -> Void)? = nil`（默认 `nil`，保持所有现有调用方零破坏）。
   - 严禁修改 `config.defaultWebpagePreferences.allowsContentJavaScript = false`！
   - 在 `WKUserContentController` 中使用 `.defaultClient` 注入只读选区监听脚本，并通过弱引用 `WeakScriptMessageHandler` 桥接到 `Coordinator`，在 `dismantleNSView` 调用 `removeScriptMessageHandler(forName: "plumeSelection", contentWorld: .defaultClient)` 避免 retain cycle。
   - 选区文本长度限制在 2...1600 字符，防抖上报 `ReaderTextSelection`（含 `text`、`surroundingContext`、`normalizedAnchorX/Y`）。
3. **`PlumeReaderUI/Views/SelectionTranslatePopoverView.swift`**：
   - 使用 `PlumePalette`、`PlumeMetrics`、`PlumeTypography`、`PlumeGlassCard`、`PlumePressButtonStyle` 实现原生 macOS Atelier 风格的：
     - 紧凑浮动操作胶囊条（`翻译` / `AI 释义` / `复制` / 关闭）；
     - 可展开双语释义卡片（支持「即时翻译 / AI 语境释义」切换、目标语言选择菜单、原文折叠条、译文/语境解读/术语胶囊/风险提示、复制译文、复制双语、引用回复、重新生成、错误态与未配置 AI 引导）。
4. **`MessageDetailView+SelectionTranslate.swift` 与 `MessageDetailView.swift`**：
   - 在 `MessageDetailView.swift` 添加极少量 `@State` 与在两个 `EmailWebView(...)` 调用处传入 `onSelectionChange`，在正文容器挂 `.overlay(alignment: .topTrailing) { selectionTranslateOverlay(detail) }`，切换邮件时自动重置选区状态。
   - 在 `MessageDetailView+SelectionTranslate.swift` 实现完整端到端流程：
     - 命中 SQLite 缓存（`store.client.getTranslationCache`）秒开并标注「缓存」；
     - `store.settings.ai.enabled == true` 时真实调用 `store.client.aiTranslateText`（翻译模式）与 `store.client.aiDraftReply`（语境释义模式），成功后写入 `store.client.setTranslationCache`；
     - `!store.settings.ai.enabled && (store.isDemoMode || store.launchDemoMode)` 时使用 `SelectionTranslateEngine` 演示数据；
     - 否则展示清晰引导（支持一键跳转设置）。
     - 支持点击「引用并回复」将选中原句+译文组装为回复引文并打开 Compose 窗口（或复制并提示），同时注册 `⌥⌘L` 快捷触发（优先取当前选区，无选区时可对邮件首段核心句快速演示/解析）。

## 验收与快速验证（高速模式：不写测试、不运行测试）
1. 严禁编写单元测试文件，严禁运行 `cargo test` / `swift test`。
2. 严禁引入任何第三方 Swift 依赖包，严禁写入任何真实 API Key。
3. 执行以下命令全部通过且所有新增/修改文件 ≤ 800 行：
   - `bash scripts/check-file-lines.sh`
   - `swift build --package-path apple --disable-index-store -debug-info-format none`
