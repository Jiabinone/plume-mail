# Attachments Hub AI Multi-Document Synthesizer & Bilingual Comparison Matrix Studio

## 1. 背景与痛点
当前附件中心（`--view attachments`，`AttachmentsHubListView` / `AttachmentsHubDetailView`）已具备单文件 AI 摘要翻译（`AttachmentAiStudioCardView`）、同名两版本对比（`AttachmentVersionDiffSheetView`）与收据台账（`ReceiptExpenseLedgerSheetView`），但面对跨国商务中常见的**多附件文档包**（例如：英文供应商报价单 PDF + 日文服务协议 MSA PDF + 中文交付排期表 CSV/PDF），用户仍无法一键横向综合多份异构、异语种附件，难以快速发现跨文档金额/币种/账期/截止日冲突，也缺乏一键生成双语综合汇报或跨语言追问邮件的闭环能力。

## 2. 产品目标与核心能力
在 `AttachmentsHubListView` 顶部工具条（与 `ReceiptExpenseLedger` / `AttachmentVersionDiff` 并列）新增 Atelier 风格 `AI 跨文档编译`（`AI Cross-Doc Brief`）入口，并在 `PlumeAttachmentsKit` + `PlumeAttachmentsUI` 实现完整的多附件 AI 双语综合比对工作室：

1. **多文档快速编组与文本水合（2–8 份附件）**：
   - 支持从当前可见附件列表多选 2–8 份文档，提供一键快捷编组：「同会话全部附件」「当前筛选前 5 份」「文档/PDF 优先」「清除选择」。
   - 自动读取 `AttachmentContentIndexStore` 已提取正文（未索引时优雅降级使用文件名、MIME 类型、大小、来源邮件主题与发件人元数据，并提示用户可触发索引）。
   - 自动检测每份文档主语种（EN / ZH / JA / KO / DE / FR / ES）。

2. **真实 Responses API 跨文档综合编译与双语对照矩阵**：
   - 经由 `store.api.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` 发送结构化 JSON 提示词，自动注入当前启用的 `TranslationGlossaryStore` 术语锁（`TranslationGlossaryParam`），输出严格 JSON 并具备容错 Markdown/代码块剥离解析。
   - **双语执行摘要（Executive Bilingual Synthesis）**：同时提供用户界面语种摘要 + 可选目标语种（`ZH/EN/JA/KO/FR/DE/ES`）平行译文，支持原文/双语切换。
   - **横向比对矩阵（Comparison Matrix）**：逐文档结构化对比 `scope`（范围）、`commercialTerms`（金额/币种/账期）、`keyDates`（截止日/交付节点）、`riskLevel`（low/medium/high）、`detectedLanguage` 与 `bilingualHighlight`。
   - **跨文档冲突与缺口雷达（Discrepancy & Missing Deliverable Radar）**：自动高亮文档间不一致项（如报价单写 `$48,000 / Net-30` 而 SOW 写 `¥7,200,000 / Net-45`，或合同附件缺少签字页/SLA 附表），按严重度分层展示。

3. **确定性 Fact Guard 事实守卫 & 术语锁核验**：
   - 纯 Swift 确定性提取全部源附件中的金额/币种、日期、百分比、版本号与订单/合同编号，核验 AI 综合结果与草拟邮件中是否存在遗漏或数字漂移，并在 UI 明确标出通过/告警徽章。

4. **一键双语综合汇报 / 供应商追问邮件闭环**：
   - 支持 3 种跨语言外发场景：`executivePackageBrief`（内部高管双语汇总结论）、`vendorDiscrepancyClarification`（供应商差异澄清追问）、`signOffChecklist`（法务/采购核验清单）。
   - 支持目标语种选择 + **即时回译核验条（Back-Translation Verification）**，一键「在写信窗口打开（`store.openCompose(...)`）」或「复制双语 Markdown 报告」。

5. **FNV-1a 6 小时 SQLite KV 持久化缓存 & 高保真 `--demo` 多语种演示夹具**：
   - 按选中附件 ID + 内容摘要哈希 + 目标语种 + 术语词库指纹生成 FNV-1a 缓存键（前缀 `att_hub_crossdoc_v1:`），经由 `getTranslationCache` / `setTranslationCache` 读写 6 小时 TTL 缓存，支持「强制重新分析」。
   - 在 `--demo` 模式（或未启用实时 AI 时）提供高保真 3 文档跨语种演示包（EN `Acme_Cloud_MSA_2027.pdf` + JA `Tokyo_Vendor_Quote_Q1.pdf` + ZH `Q1_交付排期与验收标准.csv`），预置真实感跨币种/账期冲突与双语回译演示，且启用实时 AI 时无缝走真实 Responses API。

## 3. 架构与模块划分
- **`PlumeAttachmentsKit`**（纯 Swift 业务逻辑，全部 `public`）：
  - `AttachmentsHubAiModels.swift`：文档输入项、比对矩阵行、冲突告警、Fact Guard 报告、草稿模式枚举、综合结果与 6h TTL 缓存信封模型。
  - `AttachmentsHubAiEngine.swift`：语种识别、文档裁剪与上下文打包、结构化 JSON Prompt 构造、容错解析器、确定性 Fact Guard 数值/币种/日期核验、FNV-1a 缓存编解码、Markdown 导出器与 `--demo` 多语种演示数据引擎。
  - `AttachmentsHubAiL10n.swift`：完整对称的 `en` / `zh-Hans` 双语字典与格式化辅助。
- **`PlumeAttachmentsUI`**（纯 SwiftUI 视图，全部 `package`）：
  - `AttachmentsHubAiMatrixDrawerView.swift`：紧凑嵌入式双语摘要 + 冲突计数条 + Fact Guard 徽章 + 横向比对卡片视图。
  - `AttachmentsHubAiSynthesizerSheetView.swift`：主工作室 Sheet（左侧多选文档清单与快捷编组栏 + 右侧双语摘要/矩阵/冲突/双语外发草稿与回译核验标签页），采用 Plume Atelier 视觉规范（`PlumeGlassCard`、`PlumeMetrics`、`PlumeTypography`、`plumePalette`、`PlumeMotion`）。
- **`PlumeApp` 极薄接线**：
  - `AttachmentsHubView+AiCrossDoc.swift`：按钮构建与 Sheet 挂载扩展。
  - `AttachmentsHubView.swift`：仅新增 `@State private var showAiCrossDocStudio = false`、在 `AttachmentFlowLayout` 中追加 `aiCrossDocButton` 及 `.sheet(isPresented: $showAiCrossDocStudio)`（严控行数 ≤ 540 行）。

## 4. 非功能与红线约束
- 零第三方 Swift 依赖；不使用 `@_exported import`；严格单文件 ≤ 800 行；所有新建与修改文件符合 Swift 6 `Sendable` / `@MainActor` 并发安全；严禁写入任何真实 API Key；EN/ZH 双语键 100% 对称。
