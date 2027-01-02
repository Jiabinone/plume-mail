# Spec: AI Smart Folder Filing & Cross-Language Taxonomy Advisor Studio (`ai-smart-folder-filing-bilingual-advisor-studio-01`)

## 1. 背景与痛点
Plume Mail 已具备多协议文件夹同步与移动（`store.folders`、`store.moveMessages`）、AI 标签体系架构师（仅针对 Labels）与邮件规则编辑器，但跨语言重度办公用户仍面临高频痛点：
- 账号下的 IMAP / Gmail / Graph / JMAP 文件夹往往是中英日德混排（如 `Finance/Invoices`、`法务合同`、`クライアント/案件`、`Receipts-2026`），而收到的邮件语种各异；
- 每次手动在几十个文件夹中翻找归档耗时费力，且容易忘记把高频发件人固化为自动归档规则；
- 当现有目录结构缺失合适归档位置时，缺乏基于邮件语义的新建目录建议，也无法一次性对多封收件箱邮件做跨语种批量预分拣。

## 2. 产品目标与核心能力
1. **数据模型与结构化契约（`PlumeTriageKit/SmartFolderFilingAiModels.swift`）**：
   - `SmartFolderFilingMode`：`.currentMessage`（当前邮件智能归档）与 `.inboxBatch`（收件箱批量智能归档预览）。
   - `SmartFolderCandidate`：`folderPath`、`displayName`、`specialUse`、`messageCount`（由真实 `store.folders` 过滤当前账号构造；`--demo` 模式下若账号文件夹稀疏则补充逼真的多语种企业目录树用于演示）。
   - `SmartFolderRecommendation`：`id`、`folderPath`、`folderDisplayName`、`confidence`（0–100）、`matchedLanguageCue`（如 `JA → EN Finance`）、`rationaleEn`、`rationaleZh`、`matchedSignals: [String]`。
   - `SmartFolderMissingGapProposal`：`suggestedPath`、`bilingualName`、`rationaleEn`、`rationaleZh`、`parentPath`。
   - `SmartFolderAutoRuleDraft`：`ruleName`、`matchMode: RuleMatchMode`、`senderDomain`、`subjectKeywords: [String]`、`targetFolderPath`、`summaryEn`、`summaryZh`，并提供 `toMailRule(accountId:)` 转换方法直接对接 `store.saveMailRule(_:)`。
   - `SmartFolderFilingReport`：含 `messageId`、`detectedSourceLanguage`、`recommendations: [SmartFolderRecommendation]`（Top-3）、`missingFolderProposal: SmartFolderMissingGapProposal?`、`autoRuleDraft: SmartFolderAutoRuleDraft?`、`source: AiEngineSource`（`.liveAi` / `.localFallback` / `.demo`）、`latencyMs`、`generatedAt`。
   - `SmartFolderBatchFilingItem`：`id`（`messageId`）、`subject`、`senderLabel`、`detectedLanguage`、`recommendedFolderPath`、`confidence`、`rationaleEn`、`rationaleZh`、`isSelected: Bool`、`isApplied: Bool`。
2. **真实 Responses API 引擎与本地确定性回退（`PlumeTriageKit/SmartFolderFilingAiEngine.swift`）**：
   - 通过现有 `PlumeAPIClient.aiCompleteText(system:prompt:scenario:"triage", outputLanguage:..., responseFormat:"json")` 发起真实 AI 请求（兼容 `/responses` 与 `/chat/completions`，不修改 Rust 后端）：
     - 单封模式：传入发件人、主题、正文摘录（上限 2,400 字符）、检测语种与账号真实文件夹列表，要求返回严格 JSON（Top-3 推荐文件夹、双语理由、缺失目录建议与跨语种自动归档规则草案），且严格校验返回的 `folderPath` 必须命中候选目录（避免幻觉目录路径）。
     - 批量模式：一次结构化调用同时为当前列表最多 8 封邮件匹配最佳目标文件夹与置信度。
   - 确定性本地回退（离线/未配置 AI 时）：内置多语种财务/法务/差旅/技术/客户/招聘关键词与文件夹名语义映射，保证任何状态下都有可靠结果且无假按钮。
   - `--demo` 模式下提供开箱即用的跨语种多目录推荐样本（含中/英/日/德邮件与真实文件夹匹配演示），同时当用户已配置真实 AI 端点时优先触发真实 AI 调用。
3. **100% EN / ZH-Hans 双语本地化（`PlumeTriageKit/SmartFolderFilingAiL10n.swift`）**：
   - 独立 L10n 枚举与 `en` / `zh-Hans` 完整字典，覆盖入口按钮、分段标签、置信度徽章、缺失目录卡片、自动规则卡片、批量分拣动作、成功/错误反馈与无障碍标签。
4. **原生 Atelier SwiftUI 交互（`PlumeTriageUI` + `MessageDetailView+Toolbar.swift` 最小挂载）**：
   - `SmartFolderFilingAiButtonView`（`PlumeTriageUI/Views/SmartFolderFilingAiButtonView.swift`）：紧凑原生图标按钮（`folder.badge.gearshape` + AI 紫微光激活态），自托管 `@State` 弹窗状态，仅在 `MessageDetailView+Toolbar.swift` 的 `detailActionOrganization` 中新增约 12 行挂载（严禁触碰 `MessageDetailView.swift` 或 `MessageDetailView+Translation.swift`）。
   - `SmartFolderFilingAiStudioSheetView`（`PlumeTriageUI/Views/SmartFolderFilingAiStudioSheetView.swift`，`780×580`）：
     - 顶栏：当前邮件主题/发件人语种徽章 + 模式分段器（当前邮件归档 / 收件箱批量预分拣）+ 「重新分析」与关闭按钮；
     - 当前邮件页签：
       - Top-3 推荐文件夹卡片（置信度进度条、跨语种语义匹配标签、EN/ZH 双语理由、匹配线索胶囊、**一键「立即移入」**调用 `store.moveMessages([detail.summary], toFolder:)` 并弹反馈）；
       - 条件展示「缺失目录建议」卡片（建议路径 + 双语命名理由 + 一键复制路径）；
       - 「一键固化为自动归档规则」卡片（预览发件人域名 + 多语种主题关键词 → 移动至目标文件夹，点击直接调用 `store.saveMailRule(...)` 保存真实规则并展示已创建徽章）；
     - 批量预分拣页签：
       - 一键扫描当前收件箱前 8 封邮件，逐行勾选复选框、查看双语理由与目标文件夹、底栏按目标文件夹分组执行 `store.moveMessages(..., toFolder:)` 批量移入。

## 3. 架构与红线约束
- 零第三方 Swift 依赖；不修改 Rust 文件与 `PlumeModels`/`PlumeAppCore` 公共文件；
- 每个新文件与改动文件严格 ≤ 800 行（`MessageDetailView+Toolbar.swift` 当前 419 行，增量 ≤ 20 行）；
- 遵循 Swift 6 `package` 访问控制与显式 `import PlumeTriageKit` / `import PlumeTriageUI`；
- 支持 Light / Dark 双色板（使用 `plumePalette` / `PlumeMetrics` / `PlumeTypography`）与 `accessibilityReduceMotion`。
