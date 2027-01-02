# Ticket: ai-attachments-hub-cross-doc-bilingual-synthesizer-studio-01

## 目标
基于 [spec](docs/specs/ai-attachments-hub-cross-doc-bilingual-synthesizer-studio.md)，在附件中心（`--view attachments`）交付端到端可用的 **多附件 AI 跨语种综合编译与比对矩阵工作室**。

## 极速零编译模式硬约束
- **严禁编写单元测试文件，严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**（编译、红线检查与实景 AI/UI 验收统一在每 3 轮验收轮集中执行）。
- 专注一次写出**高质量、严格可编译、符合 Swift 6 并发规则**的生产代码；自觉控制每个文件 ≤ 800 行；保证 EN/ZH 所有 L10n 键完全对称；严禁在任何文件中写入真实 API Key 或引入第三方包。

## 仅允许新建/修改的文件（`owned_paths`）
1. `apple/Sources/PlumeAttachmentsKit/AttachmentsHubAiModels.swift`（新建）
2. `apple/Sources/PlumeAttachmentsKit/AttachmentsHubAiEngine.swift`（新建）
3. `apple/Sources/PlumeAttachmentsKit/AttachmentsHubAiL10n.swift`（新建）
4. `apple/Sources/PlumeAttachmentsUI/Views/AttachmentsHubAiMatrixDrawerView.swift`（新建）
5. `apple/Sources/PlumeAttachmentsUI/Views/AttachmentsHubAiSynthesizerSheetView.swift`（新建）
6. `apple/Sources/PlumeApp/Views/AttachmentsHubView+AiCrossDoc.swift`（新建）
7. `apple/Sources/PlumeApp/Views/AttachmentsHubView.swift`（仅最小接线改动）

## 详细实现步骤

### 1. `PlumeAttachmentsKit` 核心模型、引擎与本地化
- **`AttachmentsHubAiModels.swift`**：
  - 定义 `AttachmentsHubAiDocInput`（含 `id`, `filename`, `contentType`, `sizeBytes`, `messageId`, `threadId`, `subject`, `sender`, `extractedText`, `detectedLanguage`）。
  - 定义 `AttachmentsHubAiMatrixRow`（`attachmentId`, `filename`, `detectedLanguage`, `scope`, `commercialTerms`, `keyDates`, `riskLevel`, `translatedTakeaway`）。
  - 定义 `AttachmentsHubAiDiscrepancy`（`id`, `severity`, `category`, `title`, `detail`, `affectedFilenames`, `recommendedResolution`）。
  - 定义 `AttachmentsHubAiFactGuardReport`（`checkedCount`, `preservedCount`, `missingTokens`, `passed`）。
  - 定义 `AttachmentsHubAiOutreachMode`（`executivePackageBrief`, `vendorDiscrepancyClarification`, `signOffChecklist`）与 `AttachmentsHubAiDraftResult`（`subject`, `body`, `targetLanguage`, `backTranslation`, `factGuard`, `usedLiveAi`, `glossaryTermCount`）。
  - 定义 `AttachmentsHubAiSynthesisResult`（`headline`, `executiveSummary`, `parallelSummary`, `targetLanguage`, `matrixRows`, `discrepancies`, `missingDeliverables`, `factGuard`, `usedLiveAi`, `cached`, `generatedAt`）及 6h TTL 缓存信封 `AttachmentsHubAiCacheEnvelope`。
- **`AttachmentsHubAiEngine.swift`**：
  - 语种识别：结合 Unicode 标量（假名/谚文/汉字）+ 德法西特征词 + `NaturalLanguage.NLLanguageRecognizer` + `EmailTranslationHelper.detectSourceLanguageIdentifier`。
  - 文本截断与打包：每份文档上限 ~2,200 字符、最多 8 份，总预算 ~14,000 字符；若无提取正文则清晰标注元数据模式。
  - Prompt 构造器：`buildSynthesisPrompt(...)` 与 `buildOutreachDraftPrompt(...)`，注入活跃 `TranslationGlossaryEntry` 术语规则与源文档关键事实列表，要求 `ai.translate_text` 在 `translated_body` 返回严格单对象 JSON。
  - 容错 JSON 解析器：剥离 ```json 围栏与多余前后缀，解析失败时优雅回退至结构化文本解析，绝不崩溃或返回空壳。
  - 确定性 Fact Guard：提取金额/币种（`$`, `€`, `£`, `¥`, `USD`, `JPY`, `CNY`, `EUR`）、ISO/斜杠日期、百分比与合同/单号，校验输出保真度。
  - FNV-1a 64-bit 缓存键与 6 小时 TTL 编解码（`att_hub_crossdoc_v1:...` / `att_hub_draft_v1:...`），仅缓存 `usedLiveAi == true` 的真实 AI 结果。
  - Markdown 双语报告导出器 + 丰富多语种 `--demo` 演示夹具（EN MSA + JA 报价单 + ZH 交付排期表，含真实币种与 Net-30 vs Net-45 冲突）。
- **`AttachmentsHubAiL10n.swift`**：
  - 完整 `en` 与 `zh-Hans` 双语词条，确保两张字典键集合 100% 一致，含 `string(_:localeCode:)` 与 `format(_:localeCode:_:)` 辅助。

### 2. `PlumeAttachmentsUI` 工作室视图
- **`AttachmentsHubAiMatrixDrawerView.swift`**（`package struct`）：
  - 渲染双语执行摘要卡片（支持并排/切换译文）、Fact Guard 保真徽章、冲突告警列表（按 high/medium/low 着色）、缺失交付物提醒与横向比对矩阵卡片。
- **`AttachmentsHubAiSynthesizerSheetView.swift`**（`package struct`）：
  - 双栏或顶栏+主内容 Studio Sheet（约 `860 x 640`）：
    - 顶部标题栏：AI 徽标、已选文档数、目标语种 `TranslationTargetLanguage` 选择器、术语锁徽章（展示 `TranslationGlossaryStore.shared` 启用词条数）、强制刷新按钮、关闭按钮。
    - 文档挑选条/侧栏：展示当前可见附件勾选列表 + 快捷编组胶囊（同会话 / 前 5 份 / PDF 与表格 / `--demo` 演示包），自动从 `AttachmentContentIndexStore` 水合正文。
    - 主区 Tab：`比对与摘要`（`AttachmentsHubAiMatrixDrawerView`）与 `双语汇报/追问草稿`（3 种外发模式切换、实时生成草稿、即时回译核验条、一键「打开写信」调用 `store.openCompose(...)`、一键「复制双语 Markdown」）。
  - 实时 AI 调用逻辑：当 `store.settings.ai.enabled` 时优先查 `store.api.getTranslationCache`，未命中则调用 `store.api.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` 并写回 `setTranslationCache`；失败时给出友好错误提示并保留回退体验；`--demo` 且未开启实时 AI 时立即呈现高保真多语种演示分析，不留任何假按钮。

### 3. `PlumeApp` 极薄接线
- **`AttachmentsHubView+AiCrossDoc.swift`**：实现 `aiCrossDocButton`（使用 `palette.accentAi` / `palette.accentAiSoft` 与 `sparkles` 图标）及 `AttachmentsHubAiSynthesizerSheetView` 构建辅助。
- **`AttachmentsHubView.swift`**：
  - 确保顶部显式 `import PlumeAttachmentsUI` 与 `import PlumeAttachmentsKit`（已有）。
  - 增加 `@State var showAiCrossDocStudio: Bool = false`（使用默认 internal 访问级以便同模块 extension 读取），在 `AttachmentFlowLayout` 放入 `aiCrossDocButton`，并挂载 `.sheet(isPresented: $showAiCrossDocStudio)`。

## 完成自查清单（无需跑命令）
- [ ] 所有文件均在 `owned_paths` 内，未触碰任何其他文件。
- [ ] 所有生产文件自觉控制在 ≤ 800 行，无 `@_exported import`，无第三方依赖。
- [ ] `AttachmentsHubAiL10n` 中 `en` 与 `zh-Hans` 键集完全对称。
- [ ] 支持真实 `store.api.aiTranslateText` + `TranslationGlossaryStore` + SQLite 6h 缓存 + `--demo` 多语种演示。
