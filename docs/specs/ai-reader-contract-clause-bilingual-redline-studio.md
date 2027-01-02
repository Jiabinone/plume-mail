# Spec: Reader AI Contract & Terms Clause Bilingual Risk Decoder & Redline Negotiation Studio (`ai-reader-contract-clause-bilingual-redline-studio-01`)

## 1. 背景与痛点
创始人、法务协作人、供应链/商务负责人与工程师经常在邮箱中收到英文、日文、德文或中文的 NDA、MSA 修订、SaaS 续约/条款更新、雇佣 Offer、供应商 SLA 或采购协议：
- 外语法律条款充斥隐蔽风险（自动续期 60/90 天锁定期、单方调价权、无限责任赔偿、知识产权归属/竞业、强制仲裁/异地管辖、AI 训练数据授权、提前解约违约金）；
- 现有 `AiStructuredFacts` 面向通用事实提取（待办/日期/追踪号），`EmailRevisionAi` 面向两版修订对比，但阅读器仍缺少**面向合同与商业条款的 AI 双语红线解码、市场基准对照与跨语种反提案协商工作室**；
- 用户即使借助普通翻译看懂字面意思，仍难以判断条款是否偏离行业惯例、也难以用对方母语礼貌且专业地起草红线修改反提案（Redline Counter-Proposal）。

## 2. 产品目标与核心能力
1. **7 维合同风险模型与反提案契约（`PlumeReaderKit/ContractRedlineAiModels.swift`）**：
   - `ContractClauseDimension`：`.autoRenewal`、`.liabilityIndemnity`、`.ipExclusivity`、`.priceEscalation`、`.terminationPenalty`、`.dataAiRights`、`.governingLawArbitration`。
   - `ContractClauseRiskLevel`：`.critical`、`.high`、`.moderate`、`.favorable`。
   - `ContractNegotiationStance`：`.collaborative`（合作共赢柔化修改）、`.firmCommercial`（坚定商业底线）、`.legalCounselEscalation`（法务审阅升级）。
   - `ContractClauseAiFinding`：`id`、`dimension`、`riskLevel`、`clauseTitleEn`、`clauseTitleZh`、`verbatimQuote`（原文摘录）、`plainExplanationEn`、`plainExplanationZh`、`marketBenchmarkEn`、`marketBenchmarkZh`、`suggestedRedlineTargetLang`（对方语种建议修改条文）、`suggestedRedlineBackTranslation`（用户母语回译）、`numericTokens: [String]`、`factGuardStatus`（`.verified` / `.unverifiedToken`）、`selectedForCounterProposal: Bool`。
   - `ContractDeadlineMilestone`：`labelEn`、`labelZh`、`rawExpression`、`isVerifiedInSource: Bool`。
   - `ContractRedlineAiReport`：`messageId`、`documentType`（NDA / MSA / SaaS ToS / Offer / Vendor SLA / Commercial Terms）、`overallGrade`（A–F）、`riskScore`（0–100）、`detectedLanguageCode`、`executiveSummaryEn`、`executiveSummaryZh`、`deadlines: [ContractDeadlineMilestone]`、`findings: [ContractClauseAiFinding]`、`source`（`.liveAi` / `.localFallback` / `.demo`）、`latencyMs`。
   - `ContractCounterProposalDraft`：`stance`、`targetLanguage`、`subject`、`targetLanguageBody`、`backTranslationBody`、`coveredFindingIds: [String]`、`unverifiedNumbers: [String]`。
2. **零噪音信号检测 + Responses API 深度解析 + 数字事实守卫（`PlumeReaderKit/ContractRedlineAiEngine.swift`）**：
   - `detectSignal(subject:body:isDemo:)`：轻量确定性门控，检测中英日德合同/协议/条款/自动续期/赔偿/NDA/MSA/Offer/SLA 信号（`--demo` 模式下对首封/含合同特征演示邮件自动点亮横幅并提供完整跨国 SaaS MSA 续约修订演示样本，普通寒暄邮件零打扰）。
   - `buildAuditPrompt(...)` & `parseAuditResponse(...)`：调用 `store.client.aiCompleteText(system:prompt:scenario:"analysis", outputLanguage:..., responseFormat:"json")` 产出结构化 7 维条款审计 JSON；
   - **数字与期限事实守卫（`applyFactGuard(to:sourceText:)`）**：确定性扫描原文中的金额（`$120,000`、`¥500,000`、`EUR 40k`）、百分比（`15%`、`200%`）和期限（`60 days`、`12 months`、`30日`），标记每条 Finding 与 Deadline 的数值是否在原文中真实出现，严防 LLM 幻觉篡改违约金或通知期；
   - `buildCounterProposalPrompt(...)` & `parseCounterProposalResponse(...)`：根据用户勾选的风险条款集合 + 选择的谈判立场 + 目标语种（自动匹配对方邮件语种），调用真实 `ai.complete_text` 生成地道外语反提案邮件（含逐段红线修改建议）与母语回译核验文本；
   - 提供确定性本地启发式回退，确保离线或未配置 AI 时仍可准确标出风险条款与模板化双语反提案。
3. **100% EN / ZH-Hans 双语本地化（`PlumeReaderKit/ContractRedlineAiL10n.swift`）**：
   - 完整覆盖横幅文案、7 大风险维度、4 级严重度、3 种谈判立场、A–F 评级说明、事实守卫徽章、操作按钮与免责提示（明确提示「AI 辅助商业条款审阅，不构成正式法律意见」）。
4. **原生 Atelier SwiftUI 交互（`PlumeReaderUI` + `MessageDetailView+Header.swift` 最小挂载）**：
   - `ContractRedlineAiBannerView`（`PlumeReaderUI/Views/ContractRedlineAiBannerView.swift`）：紧凑阅读器条形徽章/横幅，仅在 `detectSignal` 命中（或 `--demo` 合同演示态）时渲染，显示文档类型标签、初步信号计数与「AI 红线解码」按钮；自托管打开 `ContractRedlineAiStudioSheetView`。
   - `ContractRedlineAiStudioSheetView`（`PlumeReaderUI/Views/ContractRedlineAiStudioSheetView.swift`，`860×640`）：
     - 顶部风险评级 Hero（A–F 评级徽章、文档类型、检出语种、关键截止期胶囊、事实守卫状态）；
     - 筛选栏（按严重度 / 风险维度筛选）；
     - 可勾选条款红线卡片列表：展开展示**原文引用** + **EN/ZH 双语白话影响解释** + **市场基准对照** + **建议红线替换条文与回译** + 勾选复选框（加入反提案）；
     - 底部「跨语种反提案生成器」抽屉/分栏：选择谈判立场 + 目标语种，点击生成后并排展示**目标语反提案邮件**与**母语回译核验**，支持**一键「写入回复草稿」**（调用 `store.prepareReply(detail:replyAll:false)` + 写入 subject/body + `openWindow(id: "compose")`）与一键复制 Markdown 双语审阅简报。
   - 最小挂载：`MessageDetailView+Header.swift`（当前 481 行）的 `detailHeader(_ detail: MessageDetail)` 末尾仅新增 ~14 行挂载 `ContractRedlineAiBannerView`，不触碰 `MessageDetailView.swift`、`MessageDetailView+Toolbar.swift` 或 `MessageDetailView+Translation.swift`。

## 3. 架构与红线约束
- 零第三方 Swift 依赖；不修改 Rust 文件与 `MessageDetailView.swift`；
- 每个新文件与改动文件严格 ≤ 800 行；
- 使用 `PlumeReaderKit`（`public`）与 `PlumeReaderUI`（`package`）清晰分层，显式 `import`，Light/Dark 双色板与 `accessibilityReduceMotion` 完整适配。
