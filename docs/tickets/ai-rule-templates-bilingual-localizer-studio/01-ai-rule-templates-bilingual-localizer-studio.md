# Ticket 01: AI Rule Templates Multilingual Keyword Expander, NL Customizer & Live Match Studio

- **ID**: `ai-rule-templates-bilingual-localizer-studio-01`
- **Spec**: `docs/specs/ai-rule-templates-bilingual-localizer-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true` (`--open-settings rules --lang en --appearance dark`, `--open-settings rules --lang zh-Hans --appearance light`)

## 1. Goal
为 `Settings -> Rules` 中的 `RuleTemplatesGalleryView`（当前 503 行）集成 **AI 跨语言规则模板关键词扩展、自然语言定制与双语命中演练工作室**，让内置单语模板一键进化为覆盖中/英/日/韩/德/法/西的多语种智能规则，安装前即可在真实邮件列表上双语 Dry-Run 演练并防误伤，随后一键安装生效或送入规则编辑器微调。

## 2. Owned Paths (Strict Scope)
仅允许新建/修改以下文件，严禁触碰任何其他路径：
- `apple/Sources/PlumeTriageKit/RuleTemplatesAiModels.swift` (new)
- `apple/Sources/PlumeTriageKit/RuleTemplatesAiEngine.swift` (new)
- `apple/Sources/PlumeTriageKit/RuleTemplatesAiL10n.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/RuleTemplatesGalleryView.swift` (modify, keep ≤ 565 lines)
- `apple/Sources/PlumeTriageUI/Views/RuleTemplatesGalleryView+AiLocalizer.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/RuleTemplatesAiDrawerView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/RuleTemplatesAiStudioSheetView.swift` (new)

## 3. Implementation Requirements

### 3.1 Domain Layer (`PlumeTriageKit`) — 全部对外符号声明为 `public`
1. **`RuleTemplatesAiModels.swift`**（仅 `import Foundation` / `import PlumeModels`）：
   - 定义 `RuleTemplateAiLanguagePack`（7 语种：`en`, `zh-Hans`, `ja`, `ko`, `de`, `fr`, `es`）、`RuleTemplateAiRiskLevel`（`low`, `moderate`, `high`）。
   - 定义 `RuleTemplateAiConditionDiff`（含 `id`, `field: RuleConditionField`, `op: RuleConditionOp`, `value: String`, `languageCode: String`, `isFromBaseTemplate: Bool`, `isEnabledByDefault: Bool`, `bilingualReason: String`）。
   - 定义 `RuleTemplateAiMatchSample`（含 `messageId`, `subject`, `sender`, `matchedConditionValues: [String]`, `detectedLanguage: String`, `potentialFalsePositive: Bool`, `explanation: String`）。
   - 定义 `RuleTemplateAiFactCheck`（含 `emptyWildcardBlockedCount`, `validConditionCount`, `validActionCount`, `warnings: [String]`）与 `RuleTemplateAiLocalizedPlan`（含 `templateId`, `localizedRuleName`, `ruleSummary`, `selectedLanguages`, `customPrompt`, `matchMode: RuleMatchMode`, `conditionDiffs`, `actions: [RuleAction]`, `stopProcessing: Bool`, `riskLevel`, `safetyAdvice`, `matchSamples`, `factCheck`, `usedLiveAi`, `generatedAtTs`, `isDemoData`）。
2. **`RuleTemplatesAiEngine.swift`**：
   - 实现 FNV-1a 64-bit 缓存键（前缀 `rule_templates_ai_v1:`，融合 `template.id`、排序后的目标语种集合、自然语言微调指令、UI 语言与术语表指纹）与 6 小时 TTL 编解码。
   - 实现多语种领域关键词扩展词典与确定性本地编译器 `buildLocalPlan(template:languages:customPrompt:messages:localeCode:glossaryEntries:)`：针对内置模板（账单发票、订阅、物流、VIP、安全/验证码、日程等）精准扩展多语种关键词条件并解析自然语言中的排除/标记动作意图。
   - 实现结构化 AI 提示词构造（`buildLocalizationPrompt`）与容错 JSON 解析器，并支持合并 `ai.parse_mail_rule` 返回的条件/动作与 `ai.translate_text` 的双语解释。
   - 实现 Fact Guard `verifyAndSanitize(plan:baseTemplate:)`: 过滤空值/空白 `RuleCondition.value`（防止误匹配全箱邮件），验证 `RuleAction` 至少保留 1 条且需参数动作具备非空 `value`，记录校验统计。
   - 实现本地 Dry-Run 匹配器 `simulateMatches(conditions:matchMode:messages:localeCode:)`（支持 `from`, `fromDomain`, `to`, `subject`, `body`, `hasAttachment`, `category`, `hasUnsubscribe` 评估并标记潜在误伤）与 `materializeMailRule(from:enabledConditionIds:priority:)` 构建标准 `MailRule`。
   - 实现 7 语种 Markdown 规则策略说明导出与高质量 EN / ZH-Hans `--demo` 演示数据。
3. **`RuleTemplatesAiL10n.swift`**：
   - 完整 EN 与 ZH-Hans 本地化字典，确保所有键 100% 对称、零缺失。

### 3.2 UI Layer (`PlumeTriageUI`)
1. **`RuleTemplatesGalleryView.swift`**（严格控制改动 ≤ 45 行）：
   - 添加 AI 状态（选定模板、扩展方案、加载态、抽屉展开态、Studio 弹窗态、安装反馈提示）；
   - 在画廊顶部操作区添加紧凑型 AI 入口按钮（`AI Multilingual` / `AI 多语种扩展`），并在每个 `templateCard` 底部操作行增加轻量化 `sparkles` 快捷图标按钮以直接针对该模板打开 AI 扩展；
   - 在画廊内容区挂载 `ruleTemplatesAiDrawerSection` 与 `.sheet(isPresented: $showRuleTemplatesAiStudio)`。
2. **`RuleTemplatesGalleryView+AiLocalizer.swift`**：
   - 实现 `runTemplateAiLocalization(template:languages:customPrompt:forceRefresh:)`：
     - 启用 `TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: locale)`；
     - 非 demo 下先查 `store.client.getTranslationCache(key:)`；
     - 在线模式结合 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)`（传 `TranslationGlossaryStore.shared.rpcGlossaryParams`）及在有自定义自然语言指令时辅以 `store.client.aiParseMailRule(prompt:accountId:)`；经过 Fact Guard 校验和 Dry-Run 匹配（非 demo 下可选尝试 `store.previewMailRule(draftRule, limit: 8)` 丰富命中计数，失败自动回退本地模拟）后写入缓存（demo 跳过持久化）；
   - 实现 `installLocalizedRulePlan(_:enabledConditionIds:)`：计算 `nextPriority = Int((store.mailRules.map(\.priority).max() ?? 0) + 10)`，构造 `MailRule` 并调用 `await store.saveMailRule(rule)`，成功后展示清晰的双语状态提示；
   - 实现 `openLocalizedPlanInEditor(_:enabledConditionIds:)`：构造 `MailRule` 并调用 `store.openNewRuleEditor(template: rule)`，让用户在现有可视化规则编辑器中继续精细调整。
3. **`RuleTemplatesAiDrawerView.swift`** & **`RuleTemplatesAiStudioSheetView.swift`**：
   - 遵循 Plume Atelier 风格，完美支持 Light/Dark 与 `accessibilityReduceMotion`。
   - Studio 弹窗尺寸 `780 × 580`，包含 Tab 1「多语种关键词扩展与自然语言定制」（支持语种包切换、自然语言微调输入、条件逐条开关）与 Tab 2「实时邮箱命中演练与 7 语种策略文档」（展示命中样例、误伤风险标识、Markdown 一键复制、以及底部「一键安装规则」与「在规则编辑器中打开」按钮）。

## 4. Constraints & Delivery Discipline (Fast Zero-Compile Mode)
- **严禁编写单元测试**；**严禁运行** `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`。
- **自觉保证一次可编译**：仔细确认 `MailRule`（注意 `priority: Int`）、`RuleCondition`、`RuleConditionField`、`RuleConditionOp`、`RuleAction`、`RuleActionKind`、`RuleMatchMode`、`MailRuleTemplate`、`store.saveMailRule(_:)`、`store.openNewRuleEditor(template:)`、`store.previewMailRule(_:limit:)`、`store.client.aiParseMailRule`、`store.client.aiTranslateText`、`store.client.getTranslationCache`、`store.client.setTranslationCache`、`TranslationGlossaryStore.shared` 的真实签名与模块导入。
- **文件行数红线**：每个文件严格 ≤ 800 行。
- 严禁写入真实 API Key 或留假按钮/stub。
