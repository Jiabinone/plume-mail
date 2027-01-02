# Ticket 02: Compose Confidential Watermark AI Sensitivity Classifier & Bilingual NDA Stamp Studio

## 模式与严格纪律（必读）
- **极速零编译模式**：**严禁编写任何单元测试，严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**。专注交付高质量、可直接通过编译的生产代码，严格核对 Swift 6 并发/可见性（`package`/`public`）、文件行数红线（每个文件 ≤ 800 行）与双语键对称。
- **严禁写入任何真实 API Key**；严禁引入任何第三方 Swift 依赖；严禁修改 `owned_paths` 以外的文件。

## 实施步骤

### 1. 模型与双语本地化（`PlumeComposeKit`）
1. 新建 `apple/Sources/PlumeComposeKit/ComposeWatermarkAiModels.swift`（≤ 240 行）：
   - `WatermarkSensitivityTier`（`internalUse`, `confidential`, `strictlyConfidentialNda`, `boardRestricted`, `legalPrivileged`），含 SF Symbol 名称、推荐默认透明度与角度映射。
   - `WatermarkNoticeTone`（`standardBusiness`, `strictNda`, `boardRestricted`）。
   - `WatermarkSensitiveCue`（`id`, `category`, `excerpt`, `explanation`）。
   - `WatermarkAiRecommendation`（`stampText`, `includeRecipient`, `includeDate`, `opacity`, `rotationDegrees`, `tiled`）。
   - `ComposeWatermarkAiReport`（`tier`, `riskScore`, `externalAudienceWarning`, `rationale`, `cues`, `recommendation`, `targetLanguage`, `tone`, `bilingualNoticeTitle`, `bilingualNoticeTarget`, `bilingualNoticeBackTranslation`, `culturalLegalNote`, `usedLiveAi`, `generatedAt`）。
   - `ComposeWatermarkAiInput`（封装附件元数据、提取文本片段、草稿主题/正文、收件人提示、目标语与语气）。
2. 新建 `apple/Sources/PlumeComposeKit/ComposeWatermarkAiL10n.swift`（≤ 300 行）：
   - 完整 EN / ZH-Hans 对称本地化词典，覆盖敏感等级、语气选项、抽屉、工作室弹窗、按钮、风险警告与成功提示。

### 2. AI 分级与双语声明引擎（`PlumeComposeKit`）
1. 新建 `apple/Sources/PlumeComposeKit/ComposeWatermarkAiEngine.swift`（≤ 440 行）：
   - 使用系统原生 `PDFKit` 提供安全轻量的 `extractPdfTextPreview(data:maxChars:)`（仅提取前 2 页文本并截断至 1200 字符，失败安全返回空字符串）。
   - 提供 `analyzeAndRecommend(input:localeCode:client:isDemo:aiEnabled:) async -> ComposeWatermarkAiReport`：
     - 构造面向 Responses API 的严格 JSON system/user prompt，调用 `client.aiCompleteText(system:prompt:scenario:"analysis", outputLanguage:..., responseFormat:"json", glossary:...)`。
     - 稳健解析 JSON（兼容 Markdown code fence 剥离、字段回退与安全边界钳制：opacity 0.08...0.45、rotation -60...60、stampText 长度裁剪确保矢量水印不溢出）。
     - 当处于 demo 模式且未启用 AI，或远端调用不可用需要演示兜底时，基于附件文本/收件人域名/所选目标语（支持 `zh-Hans`, `en`, `ja`, `ko`, `de`, `fr`, `es`）生成高可信、带真实回译核验的确定性报告。
   - 提供 `applyRecommendation(_:to:)` 辅助函数，把 `WatermarkAiRecommendation` 无损映射回 `WatermarkOptions`。

### 3. UI 抽屉、工作室弹窗与行预算整理（`PlumeComposeUI`）
1. 新建 `apple/Sources/PlumeComposeUI/Views/ComposeWatermarkAiDrawerView.swift`（≤ 240 行）：
   - 紧凑 Atelier 内联卡片：展示「AI 敏感分级与双语水印」入口；未分析时展示一键分析按钮；分析完成后展示分级徽章、风险分、推荐水印文本预览、外部受众提醒、一键「应用推荐水印」按钮与「打开双语保密工作室」按钮。
2. 新建 `apple/Sources/PlumeComposeUI/Views/ComposeWatermarkAiStudioSheetView.swift`（≤ 440 行）：
   - 完整交互工作室弹窗（`680x560`）：
     - 顶部目标语选择器（`zh-Hans`, `en`, `ja`, `ko`, `de`, `fr`, `es`）与法务语气切换胶囊 + 重新分析按钮；
     - 敏感分级与外部受众风险横幅 + 命中的敏感线索列表；
     - 推荐双语水印预览条 + 一键「应用水印设置到预览」按钮；
     - 双栏对照「目标语保密与禁止转发声明」与「母语回译核验」，底部提供「复制双语声明」与「插入邮件正文」（调用 `onInsertCoverNote`）按钮。
3. 新建 `apple/Sources/PlumeComposeUI/Views/ComposeWatermarkPopoverView+AiGuard.swift`（≤ 220 行）：
   - 从 `ComposeWatermarkPopoverView.swift` 迁入 `applyToSelectedAttachment()` 与 `footerSection`（确保原文件行数显著下降至 ≤ 720 行），并添加 `aiGuardSection`、`runAiWatermarkAnalysis()`、`applyAiRecommendation(_:)` 与 `.sheet(isPresented: $showAiStudioSheet)` 联动逻辑。
4. 更新 `apple/Sources/PlumeComposeUI/Views/ComposeWatermarkPopoverView.swift`（最终必须 ≤ 720 行）：
   - 为 `ComposeWatermarkChipButton` 和 `ComposeWatermarkPopoverView` 新增可选参数（默认 `nil` / `""` 保持向后兼容）：`store: AppStore? = nil`、`composeSubject: String = ""`、`composeBody: String = ""`、`onInsertCoverNote: ((String) -> Void)? = nil`。
   - 添加内部状态（`aiReports: [UUID: ComposeWatermarkAiReport]`、`isAnalyzingAi: Bool`、`aiError: String?`、`selectedAiTargetLang: TranslationTargetLanguage`、`selectedAiTone: WatermarkNoticeTone`、`showAiStudioSheet: Bool`）并将需要被 `+AiGuard.swift` 扩展访问的属性去掉 `private`（改为 internal）。
   - 在 `body` 中 `controlsCard` 附近挂载 `aiGuardSection`。
5. 更新 `apple/Sources/PlumeComposeUI/Views/ComposeAttachmentBudgetBarView.swift`（当前 739 行，仅增 ~4 行至 ≤ 750 行）：
   - 在调用 `ComposeWatermarkChipButton(...)` 处透传 `store: store`, `composeSubject: composeSubject`, `composeBody: composeBody`, `onInsertCoverNote: onInsertCoverNote`。

## 完成标准（零编译自检清单）
- 所有新建与修改文件均在 `owned_paths` 范围内且每个文件严格 ≤ 800 行（特别核对 `ComposeWatermarkPopoverView.swift` ≤ 720 行、`ComposeAttachmentBudgetBarView.swift` ≤ 750 行）。
- 遵循 `ComposePdfEncryptPopoverView+AiHandover.swift` 的既有架构模式与 Swift 6 `package` 可见性规则。
- EN / ZH-Hans 本地化键 100% 对称，`--demo`（搭配 `PLUME_DEMO_ATTACHMENTS=budget`）下打开写信窗口水印弹窗即可一键体验 AI 分级、实时预览更新与双语保密声明插入正文。
