# Ticket: Reader Translation Fidelity QA, Blind Back-Translation & Omission/Drift Auditor Studio (`ai-reader-bilingual-translation-qa-and-backtranslation-audit-studio-01`)

> **极速零编译开发模式声明**：本轮为非验收轮，**严禁编写单元测试、严禁运行 `cargo test`/`swift test`/`cargo check`/`swift build`/`scripts/check-file-lines.sh`**。请专注编写高内聚、一次可编译的生产代码，严格控制单文件 ≤ 800 行，确保 EN/ZH 双语键 100% 对称及 `--demo` 完整演示交互。

## 1. 目标与边界
在阅读器内联译文胶囊中打造「译文质量 AI 双语质检官与盲回译审计工作室」，严格限定在以下 `owned_paths` 内改动（**严禁触碰 `MessageDetailView+Toolbar.swift`**）：
- `apple/Sources/PlumeReaderKit/TranslationFidelityQaModels.swift`（新建）
- `apple/Sources/PlumeReaderKit/TranslationFidelityQaL10n.swift`（新建）
- `apple/Sources/PlumeReaderKit/TranslationFidelityQaEngine.swift`（新建）
- `apple/Sources/PlumeReaderUI/Views/TranslationFidelityQaTriggerView.swift`（新建）
- `apple/Sources/PlumeReaderUI/Views/TranslationFidelityQaCardsView.swift`（新建）
- `apple/Sources/PlumeReaderUI/Views/TranslationFidelityQaStudioSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/MessageDetailView+Translation.swift`（在 `inlineTranslationCapsule` 中 `BilingualMetricsNormalizerButtonView` 后增加 ≤ 12 行挂载 `TranslationFidelityQaTriggerView`）

## 2. 详细实现要点

### 2.1 数据模型 (`TranslationFidelityQaModels.swift`)
- `TranslationQaSeverity`: `.critical`, `.warning`, `.info`（均带权重扣分与排序优先级）。
- `TranslationQaCategory`: `.polarityFlip`, `.omission`, `.numericDrift`, `.modalityShift`, `.glossaryDrift`。
- `TranslationQaVerdict`: `.verified` (≥85), `.reviewRecommended` (60–84), `.criticalRisk` (<60)。
- `TranslationQaLocalCheckSummary`: `numericMatchCount`, `missingNumbers: [String]`, `negationRiskParagraphs: [Int]`, `lengthCollapseParagraphs: [Int]`, `glossaryCheckedCount`, `glossaryMissedTerms: [String]`。
- `TranslationQaFinding`: `id`, `category`, `severity`, `paragraphIndex`, `sourceExcerpt`, `currentTranslationExcerpt`, `blindBackTranslation`, `explanationZh`, `explanationEn`, `suggestedReplacement`, `glossarySourceTerm: String?`, `glossaryTargetTerm: String?`, `isApplied: Bool`。
- `TranslationQaReport`: `fidelityScore: Int`, `verdict`, `summaryZh`, `summaryEn`, `localChecks`, `findings`, `usedLiveAi: Bool`, `generatedAtTs: Int64`。

### 2.2 双语本地化 (`TranslationFidelityQaL10n.swift`)
- 完整 `en` 与 `zh-Hans` 双语字典，覆盖触发按钮 tooltip、工作室标题、4 项本地确定性体检徽章、5 类问题分类、严重度筛选胶囊、盲回译对比标签、一键应用修正/全部应用/锁定术语/复制报告及空态/错误提示。

### 2.3 引擎与 AI 提示词 (`TranslationFidelityQaEngine.swift`)
- **本地零 Token 确定性体检 (`runLocalPreAudit(source:translated:glossaryTerms:)`)**：
  - 抽取并对比数字/币种/百分比/日期标记；
  - 检测源文否定/条件词与译文极性缺失；
  - 检测段落数与字符比异常塌陷；
  - 校核启用中的 `TranslationGlossaryEntry` 是否落地。
- **AI 深度盲回译与质检 Prompt 构造 & 容错 JSON 解析**：
  - `buildAiAuditPrompt(subject:sourceText:translatedText:targetLanguage:localChecks:glossaryTerms:localeCode:)`：要求模型以严格 JSON 输出 `fidelity_score`、`summary_zh`、`summary_en` 与 `findings` 数组（含 `blind_back_translation` 与 `suggested_replacement`）。
  - `parseAiAuditResponse(_:localChecks:)`：容错提取 Markdown 代码块或裸 JSON，失败时优雅融合本地预检结果回退，绝不崩溃。
- **外科式热修补 (`applyFinding(_:to:)`)**：
  - 优先精确匹配 `currentTranslationExcerpt` 替换为 `suggestedReplacement`；若片段因空白差异未精确命中，按标准化空白或对应段落索引安全替换，并返回更新后译文与是否命中标记。
- **Markdown 质检报告导出 (`buildMarkdownAuditReport(subject:report:localeCode:)`)**。
- **`--demo` 高质量确定性演示报告 (`buildDemoReport(subject:sourceText:translatedText:localChecks:)`)**：
  - 结合当前邮件（或默认跨境合同样本）输出 3 条具象发现（1 条 Critical 否定例外漏翻、1 条 Warning `must`→`may` 语气软化、1 条 Info 术语漂移），支持真实点击热修补与分值回升至 96+。

### 2.4 SwiftUI 触发器与工作室 (`PlumeReaderUI`)
- **`TranslationFidelityQaTriggerView.swift`**：
  - 22×22 轻量图标按钮（`checkmark.shield`），当当前邮件存在译文且本地快速预检发现潜在数值/否定/术语提示时显示柔和角标点，点击弹出 `TranslationFidelityQaStudioSheetView`（参考 `BilingualMetricsNormalizerButtonView` 风格与尺寸）。
- **`TranslationFidelityQaCardsView.swift`**：
  - 拆分可复用的顶部可信度环形/数字评分卡、4 格本地零 Token 体检条、以及单条 `TranslationQaFinding` 对比卡片（三栏/三段清晰呈现：原文摘录 → 当前译文 → 盲回译暴露偏差 → 建议修正，附「应用此修正」与「锁定术语」按钮）。
- **`TranslationFidelityQaStudioSheetView.swift`**：
  - 顶部工具条：可信度评分、模式徽章（Live AI / Demo）、重新深度质检按钮、一键应用全部修正按钮、复制 Markdown 报告按钮；
  - 严重度与分类过滤条；
  - 若当前邮件尚未翻译，提供一键「先执行 AI 翻译并开始质检」引导按钮，不出现空白死胡同；
  - 点击「应用修正」时直接更新当前邮件译文显示状态并尽力写入翻译缓存，同时实时刷新可信度得分与“已应用”绿标。

## 3. 代码质量自查清单（零编译模式）
- [ ] `MessageDetailView+Translation.swift` 仅增加 ≤ 12 行，总行数保持在 ~515 行（远低于 800 行）。
- [ ] 绝不修改 `MessageDetailView+Toolbar.swift`。
- [ ] 所有新建文件均为 `package`/`public` 合理访问级别，每个文件严格 ≤ 800 行，无第三方依赖。
- [ ] `TranslationFidelityQaL10n.swift` 中 EN/ZH 键值 100% 对称。
- [ ] 在 `--demo` + `--view unified_inbox` 下打开邮件译文胶囊即可一键启动完整质检、盲回译与热修补演示。
