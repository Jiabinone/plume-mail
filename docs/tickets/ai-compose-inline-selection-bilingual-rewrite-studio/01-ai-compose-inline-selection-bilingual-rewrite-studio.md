# Ticket: ai-compose-inline-selection-bilingual-rewrite-studio-01

## 目标
构建「写信局部选区/段落 AI 流式双语改写工作室（Compose Inline Selection & Span-Level AI Bilingual Rewrite Studio）」，让跨语言写信用户无需重改整封邮件：自动捕获写信编辑器当前选中文本（或按自然段精准选取 `¶1..¶N`），通过 `ai.complete_text_stream`（Responses API 实时流式 + 可折叠思考过程）结合上下文执行 5 种局部改写（局部翻译、地道润色、外交降噪、高管精简、母语速记扩写），提供词级 Diff、盲回译核验、数值/术语词库保真守卫，并一键原地精准替换选中范围且保留撤销快照。

## 极速零编译模式约束（务必遵守）
- **严禁编写单元测试文件或测试函数**；
- **严禁执行 `swift test` / `swift build` / `scripts/check-file-lines.sh`**（编译、行数检查与实景 AI/UI 验收将在验收轮统一执行）；
- 自觉保证所有新建/修改生产文件 **≤ 800 行**；
- **严禁触碰 `ComposeWindowView+Toolbar.swift`（已被排队票占用）或 `ComposeWindowView.swift`（已 785 行）**；
- 严禁引入第三方 Swift 依赖，严禁写入真实 API Key。

## 独占修改范围（owned_paths）
1. `apple/Sources/PlumeComposeKit/ComposeSelectionRewriteModels.swift`（新建）
2. `apple/Sources/PlumeComposeKit/ComposeSelectionRewriteEngine.swift`（新建）
3. `apple/Sources/PlumeComposeKit/ComposeSelectionRewriteL10n.swift`（新建）
4. `apple/Sources/PlumeComposeUI/Views/ComposeSelectionRewriteDiffView.swift`（新建）
5. `apple/Sources/PlumeComposeUI/Views/ComposeSelectionRewriteStudioSheetView.swift`（新建）
6. `apple/Sources/PlumeApp/Views/ComposeWindowView+SelectionRewrite.swift`（新建）
7. `apple/Sources/PlumeApp/Views/ComposeWindowView+Polish.swift`（约 +14 行菜单入口与 sheet host 挂载）

## 实现清单
1. **领域模型与引擎 (`PlumeComposeKit`)**:
   - `ComposeSelectionRewriteModels.swift`: 定义 `ComposeSelectionRewriteAction`（`.translate`, `.nativePolish`, `.soften`, `.tighten`, `.expand`）、`ComposeDraftSpan`（含 `id`, `paragraphIndex`, `text`, `utf16Location`, `utf16Length`, `isActiveSelection`, `detectedLanguageCode`）、`ComposeSelectionDiffToken`（`.unchanged`, `.removed`, `.added`）、`ComposeSelectionGuardIssue`、`ComposeSelectionRewriteResult`（含 `rewrittenText`, `backTranslation`, `rationale`, `diffTokens`, `guardIssues`, `matchedGlossaryTerms`）。
   - `ComposeSelectionRewriteEngine.swift`:
     - 实现草稿段落/选区切分器（精确记录 UTF-16 `NSRange` 与前后文上下文片段）及安全原地范围替换函数（校验原选区匹配，不匹配时降级唯一子串定位，避免错位覆盖）；
     - 构建 `ai.complete_text_stream` 系统提示词与用户提示词（携带前后文语境、目标语种、操作模式、可选自定义微调指令与 `TranslationGlossaryStore.shared` 启用术语）；
     - 健壮解析流式完整输出（同时产出目标语改写与母语盲回译）、计算词级 Diff、校验数字/日期/金额与锁定术语是否流失；
     - 提供高质量 `--demo` 示例草稿（含中英混写草稿段）与 5 种操作的确定性流式/即时演示结果。
   - `ComposeSelectionRewriteL10n.swift`: 完整 EN/ZH 对称双语键。
2. **局部流式改写工作室 UI (`PlumeComposeUI`)**:
   - `ComposeSelectionRewriteDiffView.swift`: 接入 `AiCompleteStreamHub.shared`，展示流式实时生成预览、可折叠 Responses API 思考轨迹、TTFT/耗时徽标、停止按钮、词级增删 Diff 高亮条、盲回译核验卡片、以及事实与术语保真守卫徽章。
   - `ComposeSelectionRewriteStudioSheetView.swift`: 880×620 Plume Atelier 工作室窗口，包含左侧/顶部选区与自然段选择器（突出标注「当前编辑器选区」）、5 种局部改写模式切换、目标语种选择器、自定义微指令栏、实时流式对比视图、以及「原地替换选区」/「撤销上次替换」/「载入演示草稿」操作。
3. **Compose 轻量化挂载 (`PlumeApp`)**:
   - `ComposeWindowView+SelectionRewrite.swift`: 参照 `ComposeWindowView+RagGrounding.swift` 实现按 `sessionId` 隔离的 `@MainActor @Observable` 展示桥接（防 `ViewThatFits` 多实例重复弹 sheet）、打开时自动读取 `NSApp.keyWindow?.firstResponder as? NSTextView` 选区（无选区时自动按段落切分）、以及安全原地替换与一键撤销逻辑。
   - `ComposeWindowView+Polish.swift`: 在 `polishMenu` 中新增「局部选区流式双语改写 / Selection & Span Bilingual Rewrite」入口并挂载 `.composeSelectionRewriteSheetHost(...)`（控制增量约 14 行，文件保持 < 705 行）。

## 完成标准
- 全部 7 个文件实现完整，跨模块显式 `import` 精准匹配，零 stub/占位代码；
- EN/ZH 文案键严格对称；`--demo` 下空草稿可一键载入双语演示草稿并完整演练选区改写、Diff、盲回译与原地替换/撤销；
- 真实配置 AI 时通过 `ai.complete_text_stream` 实时流式推送正文与思考轨迹并支持中途取消；
- 所有生产文件 ≤ 800 行。
