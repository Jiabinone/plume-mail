# Spec: Compose Native-Notes to Idiomatic Foreign Email Architect & Bilingual Builder Studio (`ai-compose-bullets-to-bilingual-email-architect-studio-01`)

## 1. 背景与痛点
跨语言办公用户在撰写英文、日文、德文、法文、韩文或西班牙语商务邮件时，最高频的真实路径并不是“先写一篇完整母语长文再逐句翻译”，而是：
- 脑中只有 3–5 条零散的母语要点（例如：“1. 感谢上周演示；2. Q3 预算需压到 4.5 万美元以内；3. 问下周三东京时间 14:00 能否签约；4. 语气礼貌但坚定，保留退路”）；
- 现有 Compose 翻译工作室面向“已有完整草稿的翻译与润色”，缺少**从零散母语要点（Bullet Notes）一步架构成地道目标语完整邮件（主题 + 称呼 + 分段正文 + 明确行动号召 + 落款）的 AI 架构工作室**；
- 用户同时担心 AI 遗漏某条关键要点、篡改预算/日期数字、破坏专业术语词库，或在外语措辞里不慎做出过度承诺。

## 2. 产品目标与核心能力
1. **结构化模型（`PlumeComposeKit/ComposeBulletsArchitectModels.swift`）**：
   - `ComposeAudienceRelationship`：`.executive`（高管/投资人）、`.client`（客户/合作伙伴）、`.peer`（跨国同事）、`.vendor`（供应商/谈判方）、`.coldOutreach`（初次陌生破冰）。
   - `ComposeCulturalStyle`：`.usDirect`（美式直截了当）、`.ukDiplomatic`（英式委婉外交）、`.japaneseKeigo`（日语商务敬语）、`.germanFormalSie`（德语正式 Sie 体）、`.chineseFormal`（中文正式公函）、`.neutralGlobal`（国际通用商务）。
   - `ComposeDraftBrevity`：`.crispExecutive`（极简高管版）、`.warmConsultative`（温和协商版）、`.firmBoundary`（坚定底线版）。
   - `ComposeBulletCoverageItem`：`id`、`bulletIndex`、`originalBullet`、`covered: Bool`、`mappedParagraphIndex: Int?`、`noteEn`、`noteZh`。
   - `ComposeBilingualParagraphPair`：`id`、`index`、`targetLanguageText`（地道外语段落）、`backTranslationText`（用户母语逐段回译）。
   - `ComposeNumericFactCheckItem`：`token`（如 `$45,000`、`14:00 JST`）、`presentInGenerated: Bool`、`isHallucinatedInGenerated: Bool`。
   - `ComposeBulletsArchitectResult`：`targetLanguage: TranslationTargetLanguage`、`relationship`、`culturalStyle`、`brevity`、`generatedSubject`、`subjectBackTranslation`、`paragraphs: [ComposeBilingualParagraphPair]`、`bulletCoverage: [ComposeBulletCoverageItem]`、`factChecks: [ComposeNumericFactCheckItem]`、`appliedGlossaryTerms: [String]`、`etiquetteNoteEn`、`etiquetteNoteZh`、`source`（`.liveAi` / `.localFallback` / `.demo`）、`latencyMs`。
2. **真实 Responses API 架构引擎 + 术语词库注入 + 要点/数字事实守卫（`PlumeComposeKit/ComposeBulletsArchitectEngine.swift`）**：
   - `parseUserBullets(from rawNotes: String) -> [String]`：智能切分编号列表、短横线/项目符号或换行要点，同时支持把当前编辑器里已输入的零散笔记一键带入。
   - `buildPrompt(...)`：组装收件人上下文（`to` / 现有 `subject`）、用户母语要点列表、目标语言、关系层级、文化礼仪、篇幅风格，并自动透传已启用的 `TranslationGlossaryEntry`（调用 `toRpcParam()`）给 `store.client.aiCompleteText(system:prompt:scenario:"draft", outputLanguage:..., responseFormat:"json", glossary:...)`。
   - `parseResponse(...)` + **确定性事实与覆盖守卫**：
     - 校验每个用户要点在返回 JSON 中的覆盖映射；
     - 抽取用户原始要点与生成外语正文中的所有数字、金额、日期、时间与百分比，双向核对是否漏写或幻觉新增数字；
     - 自动标记命中了哪些锁定的术语词库词条。
   - 提供确定性本地回退与 `--demo` 预设要点模板（一键填入「跨国 SaaS 预算谈判」「日企客户改期致歉」「高管项目里程碑汇报」3 组双语快捷要点），确保开箱即可流畅演示与体验。
3. **100% EN / ZH-Hans 双语本地化（`PlumeComposeKit/ComposeBulletsArchitectL10n.swift`）**：
   - 完整覆盖触发条、要点输入框占位符、关系层级、文化礼仪、篇幅风格、要点覆盖徽章、数字事实守卫、段落对照视图、一键插入与回译提示。
4. **原生 Atelier SwiftUI 交互（`PlumeComposeUI` + `ComposeWindowView+EditorAndActions.swift` 最小挂载）**：
   - `ComposeBulletsArchitectTriggerBarView`（`PlumeComposeUI/Views/ComposeBulletsArchitectTriggerBarView.swift`）：轻薄精致的内联动作条（带「要点生成外语邮件」主胶囊与快捷预设提示），仅在 `ComposeWindowView+EditorAndActions.swift` 的 `composeBodyStudio` 顶部新增 ~18 行挂载（严禁触碰在途占用的 `ComposeWindowView+Header.swift`、`ComposeWindowView+Toolbar.swift` 以及接近红线的 `ComposeWindowView.swift`）。
   - `ComposeBulletsArchitectStudioSheetView`（`PlumeComposeUI/Views/ComposeBulletsArchitectStudioSheetView.swift`，`880×640`）：
     - 左侧控制与要点区：多行母语要点编辑器（支持一键导入当前草稿 / 3 组快捷场景模板）+ 目标语言选择器 + 关系层级 / 文化礼仪 / 篇幅风格选择器 + 已启用术语词库数量徽章 + 主按钮「AI 架构外语邮件」；
     - 右侧双语核验输出区：
       - 生成主题（附母语回译与「应用主题」开关）；
       - 文化礼仪提示卡（说明本稿采用何种敬语/礼仪策略）；
       - 逐段**目标语 + 母语回译**对照卡片（支持逐段复制）；
       - **要点覆盖清单**（每条要点显示 `✓ 已覆盖` / `⚠ 需补充`）+ **数字/日期事实守卫条**；
       - 底栏 3 种风格一键切换重试 + **一键「插入正文（保留签名）」**（通过 `ComposeSignatureHelper` 无损保留现有邮件签名，并自动更新主题与 `suggestedTranslateLanguage`）。

## 3. 架构与红线约束
- 零第三方 Swift 依赖；不修改 `ComposeWindowView.swift`、`ComposeWindowView+Header.swift`、`ComposeWindowView+Toolbar.swift`；
- 每个新文件与改动文件严格 ≤ 800 行（`ComposeWindowView+EditorAndActions.swift` 当前 610 行，增量 ≤ 25 行）；
- `PlumeComposeKit`（`public`）与 `PlumeComposeUI`（`package`）严格分层，显式 `import`，完整支持 Light/Dark 双色板与 `accessibilityReduceMotion`。
