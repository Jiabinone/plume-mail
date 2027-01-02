# Ticket: 跨语言撰写、文化语气校准与回译核验工作室（compose-cross-language-verify-studio-01）

## 目标
将撰写窗口的翻译体验升级为完整的跨语言商务写作闭环：支持 5 档文化礼仪/语气校准、基于真实 AI 的「回译核验（Back-Translation Verification）」、译文关键事实（数字/日期/金额/邮箱）自动核对，以及回复外文邮件时的「母语起草 → 一键转为对方语言并核验」智能提示横幅。

## 规格文档
详见 `docs/specs/compose-cross-language-verify-studio.md`。

## 允许修改/新建的文件（严格限定在 `owned_paths` 内）
- `apple/Sources/PlumeComposeKit/ComposeCrossLangModels.swift`（新建）
- `apple/Sources/PlumeComposeKit/ComposeCrossLangEngine.swift`（新建）
- `apple/Sources/PlumeComposeKit/ComposeCrossLangL10n.swift`（新建）
- `apple/Sources/PlumeComposeUI/Views/ComposeCrossLangVerifyCardView.swift`（新建）
- `apple/Sources/PlumeComposeUI/Views/ComposeReplyLanguageBannerView.swift`（新建）
- `apple/Sources/PlumeApp/Views/ComposeWindowView.swift`
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Translation.swift`

## 实现步骤
1. **跨语言模型、语气指令与事实核对引擎 (`PlumeComposeKit`)**
   - 新建 `ComposeCrossLangModels.swift`：定义 `ComposeCulturalRegister`（`formal` / `warm` / `diplomatic` / `concise` / `localEtiquette`）、`ComposeBackTranslationVerification`、`ComposeReplyLanguageMismatch` 及预览展示模型。
   - 新建 `ComposeCrossLangEngine.swift`：
     - `aiTargetDirective(target:register:)` 构造精确的 `targetLanguage` + 文化礼仪/语气提示串（直传 `ai.translate_text` 驱动真实大模型）；
     - `detectReplyLanguageMismatch(body:subject:suggestedTarget:)` 检测用户是否正用非目标语言撰写外文回复；
     - `verifyFactualPreservation(original:translated:)` 提取原文中的关键数字/时间/货币/URL/邮箱地址，校验是否在译文中被保留，返回缺失项警告列表；
     - `resolveBackTranslationTarget(from:excluding:fallbackLocale:)` 确定回译的母语目标；
     - 提供 `--demo` 未启用 AI 时的多语气与回译演示逻辑。
   - 新建 `ComposeCrossLangL10n.swift`：完整 EN / ZH-Hans 双语文案。
2. **回译核验工作室卡片 & 智能语言提示横幅 (`PlumeComposeUI`)**
   - 新建 `ComposeCrossLangVerifyCardView.swift`：
     - 展示目标语言标题 + 隐私徽章（离线 / 本机 AI / 云端 AI）+ 5 档文化语气快速切换胶囊（点击即以新语气重新翻译）；
     - 展示译文主题/正文预览 + 事实保留核对状态条（全部保留显示绿色确认徽章，有数字/时间遗漏则高亮提示）；
     - 内置「AI 回译核验」区：一键将译文回译回用户母语并并排/上下对照展示，清晰标示回译语言与加载/错误状态；
     - 保留「替换草稿」「插入双语对照」「复制」主次按钮。
   - 新建 `ComposeReplyLanguageBannerView.swift`：
     - 简洁高质感横幅：展示「回复目标语言 vs 当前起草语言」并提供一键「转为目标语言并核验」与关闭按钮。
3. **接入撰写窗口 (`PlumeApp`)**
   - 更新 `ComposeWindowView.swift`：新增 `selectedCulturalRegister`、`backTranslation`、`isBackTranslating`、`backTranslationError`、`backTranslationTask`、`dismissedReplyLanguageBanner` 状态（确保文件总行数 ≤ 800），并在编辑器上方挂载 `ComposeReplyLanguageBannerView`（仅当存在语言错配且未关闭时显示）。
   - 重构 `ComposeWindowView+Translation.swift`：
     - 将 `translationPreviewPanel` 委托给 `ComposeCrossLangVerifyCardView`（瘦身现有 677 行文件，保持充裕行数余量）；
     - `runAiTranslation` 传入 `ComposeCrossLangEngine.aiTargetDirective(target:register:)`，完成后自动执行事实一致性核对；
     - 实现 `runBackTranslationVerification`（尊重本地隐私模式开关，调用真实 `store.client.aiTranslateText` 回译至母语，支持取消和切换会话清理）。

## 硬性约束与验收标准（高速开发模式：不写/不跑单测）
- 严禁编写单元测试文件或运行 `cargo test` / `swift test`；
- 严禁修改任何 Rust 文件、`AppStore` 或 `ComposeWindowView+EditorAndActions.swift`；
- 严禁引入第三方 Swift 依赖；所有修改/新建文件行数 ≤ 800 行；
- 验收命令（必须全部通过）：
  1. `bash scripts/check-file-lines.sh`
  2. `swift build --package-path apple --disable-index-store -debug-info-format none`
