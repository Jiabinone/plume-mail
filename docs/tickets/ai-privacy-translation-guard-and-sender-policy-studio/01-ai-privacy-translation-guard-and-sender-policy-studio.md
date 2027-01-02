# Ticket: ai-privacy-translation-guard-and-sender-policy-studio-01

## 目标
实现「隐私与云端翻译数据边界 AI 审计官与发件人策略守卫工作室（Privacy & Cloud-Translation Data-Boundary AI Auditor & Sender Policy Guard Studio）」，嵌入 `SettingsView+ConnectionPrivacy.swift` 的 `PrivacySettingsTab`，帮助用户识别敏感域名误入云端自动翻译、写信云端翻译暴露与高追踪风险远程图片白名单，通过零正文上传的 `ai.complete_text`（Responses API）生成双语审计报告与合规备忘，并提供一键加固闭环。

## 严格边界与路径所有权
仅允许新建或修改以下 `owned_paths`，严禁改动其他文件（严禁触碰 `SettingsView+AI.swift` 或 `PrivacyPolicyDashboardView.swift`）：
- 新建 `apple/Sources/PlumePrivacyKit/PrivacyTranslationGuardModels.swift`
- 新建 `apple/Sources/PlumePrivacyKit/PrivacyTranslationGuardL10n.swift`
- 新建 `apple/Sources/PlumePrivacyKit/PrivacyTranslationGuardEngine.swift`
- 新建 `apple/Sources/PlumePrivacyUI/Views/PrivacyTranslationGuardCardView.swift`
- 新建 `apple/Sources/PlumePrivacyUI/Views/PrivacyTranslationGuardStudioSheetView.swift`
- 修改 `apple/Sources/PlumeApp/Views/SettingsView+ConnectionPrivacy.swift`（当前 438 行，仅新增卡片挂接，控制总行数 ≤ 455）

## 架构与实现要点
1. **`PlumePrivacyKit` 纯模型与确定性扫描引擎**（仅 `import Foundation` 与 `import PlumeModels`，对外符号用 `public`）：
   - `PrivacyTranslationGuardModels.swift`：
     - `PrivacyTranslationGuardSeverity`（`.high`, `.medium`, `.low`）；
     - `PrivacyTranslationGuardRiskKind`（`.confidentialCloudAutoTranslate`, `.composeCloudExposure`, `.trackerTrustedImageSender`, `.globalAutoTranslateUnguarded`）；
     - `PrivacyTranslationGuardActionKind`（`.pinOnDeviceSystemTranslation`, `.disableAutoTranslate`, `.enableComposeLocalOnly`, `.revokeTrustedSender`）；
     - `PrivacyTranslationDomainCategory`（`.finance`, `.legal`, `.hrPayroll`, `.healthcare`, `.securityAuth`, `.marketingTracker`, `.general`）；
     - `PrivacyTranslationGuardFinding`（`id`, `kind`, `severity`, `targetIdentifier`（发件人或全局标识）, `domainCategory`, `title`, `detail`, `recommendedAction`）；
     - `PrivacyTranslationGuardSnapshot`（`score: Int` 0–100, `cloudAiActive: Bool`, `globalAutoTranslateEnabled: Bool`, `composeTranslateLocalOnly: Bool`, `confidentialSenderCount: Int`, `riskyTrustedSenderCount: Int`, `findings: [PrivacyTranslationGuardFinding]`）；
     - `PrivacyTranslationGuardAiReport`（`headlineEn`, `headlineZh`, `summaryEn`, `summaryZh`, `recommendations: [PrivacyTranslationGuardAiTip]`, `policyBriefEn`, `policyBriefZh`, `usedDemoFallback: Bool`）。
   - `PrivacyTranslationGuardL10n.swift`：完整 EN / ZH-Hans 对称本地化表（`string(_:localeCode:)` 与 `format(_:localeCode:_:)`）。
   - `PrivacyTranslationGuardEngine.swift`：
     - `classifyDomainCategory(addressOrDomain:subjectHint:)`：通过本地关键词/域名规则识别金融银行、法务合规、HR/薪资、医疗、账号安全与营销追踪域；
     - `scan(aiConfig:autoTranslateForeign:preferredEngine:composeTranslateLocalOnly:senderPreferences:trustedSenders:messages:isDemo:localeCode:)`：计算风险清单与 0–100 健康分；当 `isDemo == true` 且用户列表尚无风险样本时，自动补充 3 条逼真的演示扫描项以便开箱预览；
     - `buildAuditPrompt(snapshot:localeCode:)`：**严格脱敏**——仅传递风险类型、域名类别、脱敏域名后缀与布尔策略状态，严禁包含任何邮件正文或个人敏感凭据；要求输出严格 JSON；
     - `parseAiReport(_:snapshot:localeCode:)`：健壮剥离 code fence 解析 JSON；
     - `buildDemoAiReport(snapshot:localeCode:)`：在 `--demo` 未启用真实 AI 时生成高质量双语审计报告与 EN/ZH 内部 AI 翻译数据边界策略备忘录 Markdown。
2. **`PlumePrivacyUI` 视图层**（`import SwiftUI`, `import AppKit`, `import PlumeModels`, `import PlumeClient`, `import PlumeAppCore`, `import PlumePrivacyKit`，公开符号用 `package`）：
   - `PrivacyTranslationGuardCardView.swift`：
     - 使用 `SettingsSectionCard` 风格与 Plume Atelier 配色呈现边界健康分徽章、敏感云译/追踪白名单/写信本地锁定三枚紧凑状态胶囊，及「打开 AI 翻译隐私边界审计台」按钮（点击以 `.sheet` 弹出 `PrivacyTranslationGuardStudioSheetView`）。
   - `PrivacyTranslationGuardStudioSheetView.swift`：
     - `760x560` 3 标签工作室：
       - Tab 1（数据边界风险雷达）：健康分概览 + 逐条风险卡片（含「切换本机翻译」「永不自动翻译」「开启写信本机翻译」「撤回图片白名单」一键按钮）+ 顶部「一键应用全部推荐加固」按钮；调用真实 `store` 方法：
         - `await store.rememberSenderTranslationPreference(for: target, autoTranslate: true, displayMode: .bilingual, engine: .system)`
         - `await store.rememberSenderTranslationPreference(for: target, autoTranslate: false, displayMode: nil, engine: nil)`
         - `store.setComposeTranslateLocalOnly(true)`
         - `await store.untrustSender(target)`
         执行后立即重新扫描并刷新分数与已加固状态；
       - Tab 2（AI 双语合规审计）：展示「零邮件正文上传（Zero-Body Telemetry）」绿色隐私锁徽章，点击「运行 AI 双语边界审计」调用 `store.client.aiCompleteText(system:prompt:scenario:"analysis", outputLanguage:..., responseFormat:"json")`（`--demo` 且未开 AI 时自动回退 `buildDemoAiReport`），呈现双语评估与按风险等级排列的行动卡片；
       - Tab 3（双语隐私策略备忘）：支持 `中文 / English / 双语对照` 分段切换展示 Markdown 策略备忘录，一键复制至剪贴板（`NSPasteboard.general`）带已复制动效反馈。
3. **挂接 `SettingsView+ConnectionPrivacy.swift`**：
   - 在 `PrivacySettingsTab` 的 `compose_translate_section` 下方插入 `PrivacyTranslationGuardCardView(store: store)`。

## 硬性规范（极速零编译模式）
- **严禁编写单元测试，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`**；
- 专注写出严谨、零语法/类型/访问级别错误的生产代码，严格检查 `public` / `package` 访问修饰符、Swift 6 `Sendable` 合规与 `import` 完整性；
- 每个生产文件严格 ≤ 800 行，零第三方 Swift 依赖，严禁留假按钮/占位 stub 或写入任何真实 API Key；
- 完成后直接提交代码交付。
