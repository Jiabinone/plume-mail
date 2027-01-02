# Ticket: quick-reply-cross-language-ai-reply-01

## 目标
在 `QuickReplyBarView` 中落地「跨语言 AI 自动匹配语种回复 + 即时回译与事实核验」闭环，让用户无需切出阅读页即可用母语写意图或一键触发快捷意图，生成地道目标语回复并实时回译核验后直接发送。

## 允许修改/新建的 `owned_paths`（严禁越界）
- `apple/Sources/PlumeComposeKit/QuickReplyCrossLangModels.swift`（新建）
- `apple/Sources/PlumeComposeKit/QuickReplyCrossLangEngine.swift`（新建）
- `apple/Sources/PlumeComposeKit/QuickReplyCrossLangL10n.swift`（新建）
- `apple/Sources/PlumeComposeUI/Views/QuickReplyAiAssistantBarView.swift`（新建）
- `apple/Sources/PlumeComposeUI/Views/QuickReplyBackTranslationStripView.swift`（新建）
- `apple/Sources/PlumeApp/Views/QuickReplyBarView+AiCrossLang.swift`（新建）
- `apple/Sources/PlumeApp/Views/QuickReplyBarView.swift`（微调挂载，严控总行数 ≤ 780 行）

## 实施清单
1. **模型与引擎（`PlumeComposeKit`）**
   - `QuickReplyCrossLangModels.swift`：定义 `QuickReplyAiTone`（`concise` / `warm` / `formal` / `executive`）、`QuickReplyAiIntentPreset`（`confirmAccept` / `politeDecline` / `askDetails` / `proposeNextStep`）、`QuickReplyFactCheckResult`（抽取数字/日期/金额/邮箱/URL 并比对缺失项）以及 `QuickReplyCrossLangResult`（目标语言、生成正文、回译文本、是否匹配对方语种、是否回退演示模式、原始母语草稿快照）。
   - `QuickReplyCrossLangEngine.swift`：
     - `detectSenderLanguage(for detail: MessageDetail, fallbackUI: String) -> TranslationTargetLanguage`：结合 `EmailTranslationHelper.detectSourceLanguageIdentifier` 识别原邮件语种。
     - `buildDraftInstruction(...) -> String`：将用户母语输入或意图预设、商务语气、`TranslationGlossaryStore.shared` 中启用的术语映射规则与简洁快速回复长度要求组合成精准 prompt 指令。
     - `verifyFactualIntegrity(sourceNote: String, generatedReply: String) -> QuickReplyFactCheckResult`：比对数字、货币金额、日期、邮箱和 URL。
     - `demoGenerateReply(...) -> QuickReplyCrossLangResult`：为 EN / ZH-Hans / JA / DE / FR 等目标语种生成逼真的演示回复与母语回译。
   - `QuickReplyCrossLangL10n.swift`：提供完整对称的 `en` 与 `zh-Hans` 双语字符串表与 `string(_:localeCode:)` / `format(_:localeCode:_:)`。

2. **原生 SwiftUI 组件（`PlumeComposeUI`）**
   - `QuickReplyAiAssistantBarView.swift`：
     - 展示自动识别的「对方语种」胶囊 + 目标语言菜单（含「匹配对方语种」高亮标识）+ 语气菜单；
     - 展示主操作按钮「AI 跨语生成」（支持 `⌥⌘G` 快捷键，输入框有内容时自动切换为「母语意图 → 目标语」并附带「仅直译草稿」菜单项）以及加载态；
     - 当输入框为空时，提供 4 个紧凑 AI 跨语快捷意图胶囊按钮（均支持单行清晰显示、无截断挤压）。
   - `QuickReplyBackTranslationStripView.swift`：
     - 当生成结果的目标语言与用户界面语言不同（或用户主动展开）时，显示紧凑可折叠回译卡片；
     - 展示母语回译正文、事实核验徽章（绿色「事实一致」或琥珀色「待核对 N 项」并可悬浮查看缺失 token）、一键「恢复原稿」与「换语气重写」按钮。

3. **集成挂载（`PlumeApp`）**
   - `QuickReplyBarView+AiCrossLang.swift`：实现 `runQuickReplyAiDraft(intent:translateOnly:)`、`refreshBackTranslation(...)`、`restoreOriginalQuickReplyNote()` 及切换邮件时自动重置目标语种与核验状态；真实 AI 启用时调用 `store.client.aiDraftReply` / `store.client.aiTranslateText`，未启用 AI 且处于 `--demo` 时无缝走 `QuickReplyCrossLangEngine.demoGenerateReply`。
   - `QuickReplyBarView.swift`：仅添加 `@State var crossLangState` 与挂载 `QuickReplyAiAssistantBarView`、`QuickReplyBackTranslationStripView` 及 `onChange(of: messageId)` 重置钩子，保持文件 ≤ 780 行。

## 高速开发验收步骤（严禁写测试或运行 `cargo test` / `swift test`）
1. 运行行数红线检查：`bash scripts/check-file-lines.sh`（全部文件 ≤ 800 行，退出码 0）。
2. 运行快速编译验证：`swift build --package-path apple --disable-index-store -debug-info-format none`（零编译错误、零并发 Sendable 警告错误）。
3. 人工核对 EN / ZH-Hans 词典键 100% 对称、无假按钮、无任何硬编码 API Key。
