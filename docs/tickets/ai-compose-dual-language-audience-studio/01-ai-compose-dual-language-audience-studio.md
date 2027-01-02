# Ticket: ai-compose-dual-language-audience-studio-01

## 目标
实现「写信多语种受众双语合成工作室（Compose Multi-Recipient Dual-Language & Split-Audience AI Studio）」，挂载在 `ComposeWindowView+Toolbar.swift` 的 `secondaryActionButtons` 中，帮助用户在面对混语种收件人或跨国双语公告时，通过真实 `ai.complete_text`（Responses API）一键生成文化敬语得体、数字/金额/日期/链接一致的双语对照邮件或分语种副本，并一键回填草稿。

## 严格边界与路径所有权
仅允许新建或修改以下 `owned_paths`，严禁改动其他文件（尤其严禁触碰 `ComposeWindowView+EditorAndActions.swift`）：
- 新建 `apple/Sources/PlumeComposeKit/ComposeDualLanguageAudienceModels.swift`
- 新建 `apple/Sources/PlumeComposeKit/ComposeDualLanguageAudienceL10n.swift`
- 新建 `apple/Sources/PlumeComposeKit/ComposeDualLanguageAudienceEngine.swift`
- 新建 `apple/Sources/PlumeComposeUI/Views/ComposeDualLanguageAudienceButtonView.swift`
- 新建 `apple/Sources/PlumeComposeUI/Views/ComposeDualLanguageAudienceStudioSheetView.swift`
- 修改 `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift`（当前 536 行，仅新增按钮挂接，控制总行数 ≤ 560）

## 架构与实现要点
1. **`PlumeComposeKit` 纯模型与引擎层**（仅 `import Foundation` 与 `import PlumeModels`，所有对外类型/成员用 `public`）：
   - `ComposeDualLanguageAudienceModels.swift`：
     - `ComposeAudienceRecipientLanguage`（收件人邮箱、展示名、探测语种 `TranslationTargetLanguage`、推断依据标签）；
     - `ComposeDualLanguageLayout`（`.stackedBilingual` / `.executiveSummaryDual` / `.splitPerAudience`）；
     - `ComposeDualLanguageTone`（`.executive` / `.warmBusiness` / `.formalHonorific`）；
     - `ComposeDualLanguageSection`（`languageCode`、`languageLabel`、`salutation`、`body`、`etiquetteNote`、`culturalChecks`）；
     - `ComposeDualLanguageFactParityIssue` 与 `ComposeDualLanguageFactParityReport`（检查源草稿 vs 各语种译本的数字、货币金额、日期、URL 一致性）；
     - `ComposeDualLanguageSynthesisResult`（`dualSubject`、`sections`、`combinedBody`、`factParity`、`usedDemoFallback`、`glossaryCount`）。
   - `ComposeDualLanguageAudienceL10n.swift`：
     - 完整 EN / ZH-Hans 对称字典（`string(_:localeCode:)` 与 `format(_:localeCode:_:)`），确保所有按钮、弹窗标题、提示语、版式、错误态均有精准中英文文案。
   - `ComposeDualLanguageAudienceEngine.swift`：
     - `detectAudience(to:cc:bcc:defaultPrimary:)`：使用 `AccountOnboardingHelper.parseRecipientAddresses` 解析收件人，结合姓名 Unicode 脚本（CJK/日文假名/韩文谚文）与域名 ccTLD（`.jp`/`.cn`/`.tw`/`.de`/`.fr`/`.kr`/`.es` 等）输出每个收件人语言与推荐主/副语种；
     - `buildPrompt(subject:body:primary:secondary:tertiary:layout:tone:recipients:isMarkdown:localeCode:)`：构造要求严格 JSON 输出的 System + User Prompt，强调文化礼仪适配、称呼敬语、专有名词与数字零丢失；
     - `parseResponse(_:rawSubject:rawBody:layout:isMarkdown:glossaryCount:)`：健壮剥离 Markdown code fence 并解析 JSON，合成规范双语排版 `combinedBody`，并执行确定性 `auditFactParity(sourceText:sections:)`（正则提取金额、数字、ISO/常见日期、URL，对比缺失项）；
     - `buildDemoResult(...)`：在 `--demo` 未配置真实 AI 时生成逼真的中/英/日双语合成与事实守卫结果；同时提供 2 套 `--demo` 示例草稿/受众快捷预设（空草稿时可一键试玩）。
2. **`PlumeComposeUI` 视图层**（`import SwiftUI`, `import AppKit`, `import PlumeModels`, `import PlumeClient`, `import PlumeAppCore`, `import PlumeComposeKit`，公开给 `PlumeApp` 的视图与 `init` 使用 `package` 访问级别）：
   - `ComposeDualLanguageAudienceButtonView.swift`：
     - 接收 `@Bindable package var store: AppStore`、`package let isMarkdown: Bool`、`package let compact: Bool`、`package let onDraftMutated: () -> Void`；
     - 实时通过 `ComposeDualLanguageAudienceEngine.detectAudience` 统计混语种数，检测到 ≥ 2 语种时在紧凑胶囊上显示细腻角标；点击以 `.sheet` 打开 `ComposeDualLanguageAudienceStudioSheetView`。
   - `ComposeDualLanguageAudienceStudioSheetView.swift`：
     - `760x560` Atelier 风格工作室，支持：
       - 顶部探测到的多语种收件人胶囊栏 + 空草稿快捷示例填充；
       - 主语种 / 副语种 / 可选第三语种 Picker、版式分段器、敬语语气选择器、术语词库开关（展示 `TranslationGlossaryStore.shared.enabledCount`）；
       - 触发真实 AI：`store.client.aiCompleteText(system:prompt:scenario:"translation", outputLanguage:..., responseFormat:"json", glossary: glossaryParams)`（当 `--demo` 且 `!store.settings.ai.enabled` 时无缝走 `buildDemoResult`）；
       - 3 视图预览 Tab：「合并双语正文」「分语种礼仪卡片（支持单语种复制/单独替换正文）」「事实一致守卫报告」；
       - 底部「同时更新双语主题」开关、复制合并全文、`应用到草稿`（写入 `store.composeState.body` 与可选 `store.composeState.subject` 并调用 `onDraftMutated()` 后关闭弹窗）。
3. **挂接 `ComposeWindowView+Toolbar.swift`**：
   - 在 `secondaryActionButtons(tier:)` 中追加 `ComposeDualLanguageAudienceButtonView(store: store, isMarkdown: formatMode == .markdown, compact: tier == .compactAllSecondary, onDraftMutated: { draftSaved = false; scheduleDraftAutosave() })`。

## 硬性规范（极速零编译模式）
- **严禁编写单元测试，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`**；
- 专注写出严谨、零语法/类型/访问级别错误的生产代码，严格检查 `public` / `package` 访问修饰符、Swift 6 `Sendable` 合规与 `import` 完整性；
- 每个生产文件严格 ≤ 800 行，零第三方 Swift 依赖，严禁留假按钮/占位 stub 或写入任何真实 API Key；
- 完成后直接提交代码交付。
