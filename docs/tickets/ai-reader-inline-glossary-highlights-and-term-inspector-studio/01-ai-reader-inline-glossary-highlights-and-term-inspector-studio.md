# Ticket 01: Reader Inline Bilingual Glossary Highlighter, Drift Inspector & Live Term Refiner

## 0. 执行模式红线（必须遵守）
- **极速零编译模式**：本轮为非验收轮，**严禁编写单元测试，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build`、`scripts/check-file-lines.sh` 等编译/测试/检查命令**。
- 专注一次写出高质量、类型完备、可直接编译的生产代码；严控每个新建与修改文件均 `<= 800` 行；确保 `en` / `zh-Hans` 双语键 100% 对称且 `--demo` 模式下开箱可演示。

## 1. 交付范围（Owned Paths）
仅允许新建或修改以下文件（严禁越界修改任何其他文件）：
- `apple/Sources/PlumeReaderKit/InlineGlossaryHighlightModels.swift`（新建）
- `apple/Sources/PlumeReaderKit/InlineGlossaryHighlightL10n.swift`（新建）
- `apple/Sources/PlumeReaderKit/InlineGlossaryHighlightEngine.swift`（新建）
- `apple/Sources/PlumeAppCore/Views/EmailWebView+GlossaryHighlights.swift`（新建）
- `apple/Sources/PlumeAppCore/Views/EmailWebView.swift`（增量接入 ≤ 35 行，保持总行数 `<= 750`）
- `apple/Sources/PlumeReaderUI/Views/ReaderGlossaryHighlightsRibbonView.swift`（新建）
- `apple/Sources/PlumeReaderUI/Views/ReaderGlossaryTermInspectorPopoverView.swift`（新建）
- `apple/Sources/PlumeApp/Views/MessageDetailView+GlossaryHighlights.swift`（新建）
- `apple/Sources/PlumeApp/Views/MessageDetailView+Translation.swift`（增量接入 ≤ 30 行）
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift`（增量接入 ≤ 18 行，保持总行数 `<= 780`）

## 2. 详细实现步骤

### Step 1: `PlumeReaderKit` 行内术语模型、L10n 与检测引擎
1. `InlineGlossaryHighlightModels.swift`：
   - 定义 `public enum InlineGlossaryMatchStatus: String, Codable, Sendable, CaseIterable`（`.matchedTarget`, `.preservedOriginal`, `.drift`）。
   - 定义 `public struct InlineGlossaryDescriptor: Identifiable, Hashable, Sendable`（传给 `EmailWebView` DOM 脚本：含 `id`, `glossaryId`, `sourceTerm`, `expectedTarget`, `preserveOriginal`, `caseSensitive`, `status`, `highlightToken`, `note`）。
   - 定义 `public struct InlineGlossaryTermAudit: Identifiable, Hashable, Sendable`（含 `glossaryId`, `sourceTerm`, `targetTerm`, `preserveOriginal`, `note`, `status`, `occurrenceCount`, `paragraphIndex`, `sourceParagraph`, `translatedParagraph`, `highlightToken`）。
   - 定义 `public struct InlineGlossaryAuditReport: Equatable, Sendable`（含 `items: [InlineGlossaryTermAudit]`, `matchedCount`, `preservedCount`, `driftCount`, `descriptors: [InlineGlossaryDescriptor]`）。
   - 定义 `public struct InlineGlossaryClickEvent: Equatable, Sendable`（含 `glossaryId`, `matchedText`, `paragraphExcerpt`, `anchorX`, `anchorY`）及 `public struct InlineGlossaryFocusTarget: Equatable, Sendable`（`glossaryId`, `occurrenceIndex`, `nonce`）。
2. `InlineGlossaryHighlightL10n.swift`：
   - 提供 `public enum InlineGlossaryHighlightL10n`（`en` 与 `zh-Hans` 双语字典键完全对称，含状态徽章、丝带计数、检查器标题、流式精校按钮、思考过程折叠标题、应用修复成功提示、词库即时编辑表单、空状态与 `--demo` 提示文案）。
3. `InlineGlossaryHighlightEngine.swift`：
   - 实现 `analyze(detail: MessageDetail, translation: EmailTranslationResult?, entries: [TranslationGlossaryEntry], isDemoMode: Bool) -> InlineGlossaryAuditReport`：
     - 过滤启用条目并按 `sourceTerm.count` 降序去重；
     - 扫描 `detail.summary.subject`、`detail.textBody` 及 `translation?.paragraphs`；
     - 精确判断 `.matchedTarget` / `.preservedOriginal` / `.drift`；
     - 在 `isDemoMode` 且用户词库为空或当前演示邮件未命中时，自动合并 3 条贴合当前邮件内容的演示词条（覆盖 matched/preserved/drift 三态），确保 `--demo` 直观可见。
   - 实现 `buildRefinerPrompt(item: InlineGlossaryTermAudit, targetLanguage: TranslationTargetLanguage, uiLocaleCode: String) -> (system: String, prompt: String)`，约束输出简洁双语用法说明与 `REVISED_PARAGRAPH:` 标记段落，并提供 `extractRevisedParagraph(from rawText: String) -> String?` 纯函数解析器。
   - 实现 `buildAttributedText(_ text: String, descriptors: [InlineGlossaryDescriptor]) -> AttributedString`，供纯文本译文/双语视图高亮使用。

### Step 2: `EmailWebView` 安全 DOM 行内术语高亮与点击桥接
1. `EmailWebView+GlossaryHighlights.swift`：
   - 在 `WKContentWorld.defaultClient` 下实现 `applyGlossaryHighlightsIfNeeded(descriptors: [InlineGlossaryDescriptor], in webView: WKWebView)`：
     - 先清除旧 `.plume-glossary-hit` 节点并 `normalize()` 恢复原 DOM 文本节点，确保重复刷新幂等无嵌套；
     - 使用 `TreeWalker(NodeFilter.SHOW_TEXT)` 遍历正文，跳过 `SCRIPT/STYLE/NOSCRIPT/CODE/PRE/TEXTAREA/INPUT` 及 `A` 内部非法嵌套风险节点；
     - 按最长词优先顺序在文本节点中将命中片段替换为 `<mark class="plume-glossary-hit plume-glossary-<status>" data-glossary-id="..." data-glossary-token="...">`；
     - 为 `document.body` 安装单次防重入 click 代理，点击 `.plume-glossary-hit` 时向 `window.webkit.messageHandlers.plumeGlossaryHit.postMessage(...)` 回传 `glossaryId`、`matchedText`、`paragraphExcerpt` 及相对视口坐标 `anchorX`/`anchorY`。
   - 实现 `focusGlossaryHighlight(target: InlineGlossaryFocusTarget, in webView: WKWebView, reduceMotion: Bool)`：查找所有 `[data-glossary-id="<id>"]`，按 `occurrenceIndex % count` 滚动居中并短暂添加 `.plume-glossary-hit-pulse` 高亮类。
   - 提供静态 CSS 字符串 `glossaryHighlightCSS`（支持亮/暗模式与 `.plume-glossary-matchedTarget` / `.plume-glossary-preservedOriginal` / `.plume-glossary-drift` 虚线下划线与点击手型光标）。
2. `EmailWebView.swift`（严控增量 ≤ 35 行）：
   - 添加 3 个带默认值的可选入参：`package var glossaryHighlights: [InlineGlossaryDescriptor] = []`、`package var focusGlossaryTarget: InlineGlossaryFocusTarget? = nil`、`package var onSelectGlossaryHit: ((InlineGlossaryClickEvent) -> Void)? = nil`；
   - 在 `makeNSView` 注册 `"plumeGlossaryHit"` messageHandler（与现有 `"plumeSelection"` 对称，并在 `dismantleNSView` 清理），将 `Self.glossaryHighlightCSS` 注入现有 style 块；
   - 在 `Coordinator` 的 `userContentController(_:didReceive:)` 中解析 `"plumeGlossaryHit"` 回调 `onSelectGlossaryHit`，在 `didFinish` 与 `updateNSView`（当 descriptor 签名或 focus nonce 变化时）调用 `applyGlossaryHighlightsIfNeeded` 与 `focusGlossaryHighlight`。

### Step 3: `PlumeReaderUI` 丝带与交互式术语检查器
1. `ReaderGlossaryHighlightsRibbonView.swift`：
   - 紧凑 Atelier 丝带，展示图标、命中统计徽章（含琥珀色漂移角标）、术语芯片横滑列表（点击打开检查器并定位正文）、`上一处/下一处` 跳转按钮、以及“隐藏高亮”开关。
2. `ReaderGlossaryTermInspectorPopoverView.swift`：
   - 接收 `store: AppStore`、`detail: MessageDetail`、`item: InlineGlossaryTermAudit`、`activeTranslation: EmailTranslationResult?` 及回调 `onApplyRevisedParagraph: (Int, String) -> Void`、`onJumpOccurrence: (Int) -> Void`、`onGlossaryRuleChanged: () -> Void`。
   - 顶部展示源术语、目标译法/保留原文状态、合规徽章、出现次数与 Prev/Next 跳转；
   - 中段展示原文/译文对照摘录及 **AI 语境解析与段落精校**区：调用 `AiCompleteStreamHub.shared.start(client:store.client, prompt:..., system:..., scenario:.translation, outputLanguage:..., injectStoredGlossary:true)`，实时展示流式回答、可折叠 Responses API 思考轨迹（`hub.reasoningText`）、TTFT/吞吐遥测胶囊与停止按钮；流式完成解析出修正段落后启用 **「应用到当前译文」** 按钮；
   - 底部提供折叠式「即时微调术语规则」区（可改目标译法、切换保留原文、保存并同步 `TranslationGlossaryStore.shared` + `store.client.upsertTranslationGlossary(...)`）。

### Step 4: `PlumeApp` 阅读器集成
1. `MessageDetailView+GlossaryHighlights.swift`：
   - 管理行内高亮开关状态（使用独立 `@Observable` 轻状态协调器 `ReaderGlossaryHighlightSession.shared`，避免向 `MessageDetailView.swift` 堆砌过多 `@State` 属性，严控 `MessageDetailView.swift` 行数！）；
   - 计算当前 `InlineGlossaryAuditReport`，处理 `onSelectGlossaryHit`、跳转索引循环、将修正段落原地更新到 `store.activeTranslation`（含更新 `paragraphs` 与重建 `translatedHtml` / `bilingualHtml`）并异步持久化到 `store.client.setTranslationCache(...)`；
   - 提供 `glossaryHighlightsTogglePill(_:)`、`glossaryHighlightsRibbon(_:)` 与 `glossaryInspectorSheet(_:)` 视图扩展。
2. `MessageDetailView+Translation.swift`（≤ 30 行改动）：
   - 在 `inlineTranslationCapsule` 尾部放置 `glossaryHighlightsTogglePill(detail)`；
   - 在译文丝带区挂载 `glossaryHighlightsRibbon(detail)`；
   - 在 `bilingualBodyView` / `translatedBodyView` 中当高亮开启时应用 `InlineGlossaryHighlightEngine.buildAttributedText(...)`。
3. `MessageDetailView.swift`（≤ 18 行改动）：
   - 向两处 `EmailWebView(...)` 传入 `glossaryHighlights`、`focusGlossaryTarget`、`onSelectGlossaryHit`，并挂载 `.sheet(item: ...)` 展示 `ReaderGlossaryTermInspectorPopoverView`。

## 3. 完成标准（自检清单，严禁运行编译/测试脚本）
- [ ] 所有新建与编辑文件均严格 `<= 800` 行，未引入任何第三方 Swift 依赖；
- [ ] 严格遵守 `PlumeReaderKit` / `PlumeAppCore` / `PlumeReaderUI` / `PlumeApp` 的 `import` 与 `public`/`package` 访问级别规范；
- [ ] `InlineGlossaryHighlightL10n` 中 `en` 与 `zh-Hans` 键 100% 一一对应，无硬编码中文/英文漏译；
- [ ] `EmailWebView` 在 `allowsContentJavaScript = false` 下通过 `WKContentWorld.defaultClient` 安全完成高亮与点击回传，重复切换邮件/译文模式不产生重复 `<mark>` 嵌套或 handler 泄漏；
- [ ] 流式段落精校复用 `AiCompleteStreamHub.shared`，离开检查器时优雅取消未完成流；`--demo` 模式下可直接看到三态高亮与一键流式修复闭环。
