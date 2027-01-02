# Reader Translation Fidelity QA, Blind Back-Translation & Omission/Drift Auditor Studio

## 1. 背景与痛点
跨语言处理高风险来信（合同条款、报价单、法务通知、投融资条款、技术 SLA 或医疗/税务函件）时，机器翻译与 LLM 翻译最危险的隐患并非“语句不够优雅”，而是**静默语义失真**：
- 漏翻某个否定词或例外条件（`not` / `unless` / `except` / `without`）；
- 义务强度被悄悄软化或夸大（`shall` / `must` 被译成“可以/建议”）；
- 关键数字、币种、日期或百分比在长段翻译中发生串数或遗漏；
- 已锁定的专业术语词库（`TranslationGlossaryStore`）未严格落地。

现有阅读器已支持多语体对比（`TranslationCompare`）与段落精修（`TranslationSegmentRefiner`），但缺少一个**专门面向译文准确度与风险校验的“AI 译文质检官 + 盲回译核验 + 一键热修补”闭环工作室**。

## 2. 产品目标与核心能力

### 2.1 零 Token 本地确定性预检 (`TranslationFidelityQaEngine.swift`)
打开工作室或执行质检时，首先毫秒级完成 4 项本地确定性校验（零 API 延迟，离线也可用）：
1. **数字 / 金额 / 日期 / 百分比一致性校验**：抽取原文与当前译文中的数值、币种、百分比与日期标记，识别原文存在但译文缺失或偏差的条目。
2. **否定与条件极性守卫**：检测原文段落中的强否定/例外词（`not`, `never`, `unless`, `except`, `without`, `neither`, `非`, `不`, `除非`, `ない`, `nicht`, `sans`），核验对应译文段落是否保留相应否定或例外极性。
3. **段落漏翻与长度塌陷检测**：比对源段落与译文段落数量及字符比例，标记疑似漏段或大幅截断段落。
4. **术语词库落地审计**：扫描 `TranslationGlossaryStore.shared` 中所有已启用词条，验证原文命中词条是否按锁定译名准确出现。

### 2.2 AI 深度语义质检与盲回译核验 (`ai.complete_text` / Responses API)
- 将原文 + 当前译文 + 命中的术语规则 + 本地预检线索打包发往 `store.client.completeAiText(...)`（经 Daemon `AiScenario::Translation` 路由及 Responses API 执行），返回结构化 JSON 质检报告：
  - **可信度总分（0–100）**与风险分级（`verified` / `review_recommended` / `critical_risk`）；
  - **按严重度排序的 `TranslationQaFinding` 列表**，覆盖 5 类问题：`polarity_flip`（否定/极性反转）、`omission`（漏翻/漏段）、`numeric_drift`（数字/币种/日期偏差）、`modality_shift`（义务/语气强弱偏移）、`glossary_drift`（术语漂移）；
  - 每条发现提供：**原文摘录**、**当前译文摘录**、**盲回译（Blind Back-Translation，把当前译文直译回源语以一眼暴露偏差）**、**双语风险解释（EN + ZH）**、以及**建议修正译文片段（`suggestedReplacement`）**与可选**建议锁定术语**。
- **一键外科式热修补与术语锁定**：
  - 用户可点击单条「应用修正」或顶部「一键应用全部高危修正」，直接将修正译文精确替换回当前邮件译文状态（`store.translatedText` / 译文缓存），并通过 `store.client.setCachedTranslation` 持久化，无需整封重译。
  - 若发现涉及术语漂移，支持一键「锁定至术语词库」写入 `TranslationGlossaryStore.shared`。
  - 支持一键「复制双语质检核验报告（Markdown）」，方便贴入审阅记录或团队沟通。

### 2.3 低噪挂载与 `--demo` 体验
- **挂载点**：`MessageDetailView+Translation.swift` 的 `inlineTranslationCapsule` 中，在现有 `BilingualMetricsNormalizerButtonView` 旁新增一个极简图标按钮 `TranslationFidelityQaTriggerView(store: store, detail: detail)`（带轻量风险状态点，零冗余文字，绝不触碰在途 `MessageDetailView+Toolbar.swift`）。
- **`--demo` 开箱即用**：在 `--demo` 模式或未配置实时 AI 时，基于当前邮件（或内置高质量外语商务合同演示样本）生成确定性 3 条真实感双语质检发现（含 1 条 Critical 否定/例外漏翻、1 条 Warning 义务强度 `must`→`may` 偏移、1 条 Info 术语漂移），完整体验盲回译对比、一键热修补译文与术语锁定交互。

## 3. 技术与架构红线
- 零第三方 Swift 依赖；全部纯逻辑与模型放 `PlumeReaderKit`，视图放 `PlumeReaderUI`，`MessageDetailView+Translation.swift` 仅增加 ≤ 12 行接线。
- 单文件严格 ≤ 800 行；EN/ZH 双语键在 `TranslationFidelityQaL10n.swift` 中 100% 对称。
