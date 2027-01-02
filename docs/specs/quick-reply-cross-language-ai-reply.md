# Quick Reply Cross-Language AI Auto-Reply & Back-Translation Studio

## 1. 背景与目标
`QuickReplyBarView` 是阅读邮件后最高频的即时回复入口，但目前仅支持静态正则短语芯片与本地回复模板，缺乏任何 AI 跨语言写作与语种匹配能力。跨国办公用户收到英文、日文、德文、法文等外语邮件时，不得不切换到完整撰写窗口才能借助 AI 跨语起草与核验。

本规格将内联快速回复栏升级为**「母语意图 → 自动匹配对方语种 AI 代写 → 即时回译核验 → 一键发送」**闭环，让用户在阅读页内 5 秒完成高置信度跨语言回复，同时严格保持单文件行数 ≤ 800 行与零第三方 Swift 依赖。

## 2. 核心用户旅程
1. **自动识别发件人语种与匹配徽章**：
   - 打开任意邮件展开快速回复栏（或查看折叠态提示）时，通过 `EmailTranslationHelper.detectSourceLanguageIdentifier` / `NaturalLanguage` 自动识别原邮件语种（支持 `zh-Hans`、`en`、`ja`、`ko`、`fr`、`de`、`es`）。
   - 默认将回复目标语言锁定为「匹配对方语种（Match Sender Language）」，例如收到英文/日文邮件时自动显示 `对方语言：English · 匹配回复`，并支持一键切换任意目标语言与 4 种商务语气（`简洁 Concise` / `礼貌友好 Warm` / `正式商务 Formal` / `高管直达 Executive`）。
2. **双模式 AI 跨语生成（母语写意图 / 快捷意图芯片 / 直译润色草稿）**：
   - **母语意图代写**：用户在快速回复输入框用母语写下简短要点（例如 `"同意周四下午3点开会，但请先发更新后的报价单"`），点击「AI 跨语生成」（快捷键 `⌥⌘G`），调用守护进程 `store.client.aiDraftReply(messageId:instruction:outputLanguage:)`，将用户母语要点、所选商务语气以及 `TranslationGlossaryStore.shared` 中启用的专业术语词库规则拼装为清晰指令，生成地道目标语回复并写入回复框。
   - **一键 AI 意图芯片**：输入框为空时，提供 4 个跨语言快捷意图动作（`确认收到并同意` / `礼貌婉拒` / `询问更多细节` / `推进下一步`），点击后自动展开回复栏并用对方语种生成贴合邮件上下文的真实回复。
   - **直译我的草稿**：当用户已用母语写完完整回复草稿时，可一键点击「直译草稿」调用 `store.client.aiTranslateText(subject:body:targetLanguage:)`，保留原意转为地道目标语。
   - 保存生成前的原文快照，支持一键「恢复母语原稿（Undo to Note）」。
3. **即时双语回译核验条（Live Back-Translation & Factual Integrity Strip）**：
   - 当生成的目标语言与用户当前 UI 语言（`store.effectiveLocaleCode`）不同时，自动触发回译：
     - AI 已启用时调用 `store.client.aiTranslateText(subject: "", body: generatedReply, targetLanguage: userNativeLanguage)` 将目标语回复回译成用户母语；
     - `--demo` 且未启用真实 AI 时，由 `QuickReplyCrossLangEngine` 提供高质量确定性回译与多语言示例回复（覆盖 EN / ZH / JA / DE / FR）。
   - 在快速回复底栏上方展示紧凑可折叠的「回译核验条」：
     - 展示目标语种 → 母语回译对照文本；
     - 自动执行本地**事实一致性核验**（对比用户母语意图与目标语回复中的阿拉伯数字、日期、金额、邮箱、URL 是否遗漏或篡改），展示绿色「事实一致」或橙色「待核对项」徽章；
     - 提供「切换语气重生成」「恢复原稿」「隐藏核验条」快捷按钮。

## 3. 模块架构与文件拆分
- `apple/Sources/PlumeComposeKit/QuickReplyCrossLangModels.swift`：定义 `QuickReplyAiTone`、`QuickReplyAiIntentPreset`、`QuickReplyCrossLangState`、`QuickReplyFactCheckResult` 等值类型。
- `apple/Sources/PlumeComposeKit/QuickReplyCrossLangEngine.swift`：
  - 发件人语种识别与默认目标语推断（`detectSenderLanguage(for: MessageDetail)`）；
  - 拼接带术语词库（`TranslationGlossaryStore.shared`）和语气/长度约束的 AI 指令（`buildDraftInstruction(...)`）；
  - 本地数字/金额/日期/邮箱/URL 事实一致性核验（`verifyFactualIntegrity(sourceNote:generatedReply:)`）；
  - `--demo` 离线多语种高质量回复与回译生成器（`demoReplyAndBackTranslation(...)`）。
- `apple/Sources/PlumeComposeKit/QuickReplyCrossLangL10n.swift`：完整 EN / ZH-Hans 双语词典（键集合严格对称）。
- `apple/Sources/PlumeComposeUI/Views/QuickReplyAiAssistantBarView.swift`：紧凑型跨语言 AI 工具条（语种匹配选择器、语气选择器、母语意图一键生成/直译草稿按钮、4 个快捷 AI 意图芯片、加载与错误态）。
- `apple/Sources/PlumeComposeUI/Views/QuickReplyBackTranslationStripView.swift`：紧凑可折叠回译核验卡片（母语回译预览、事实核验胶囊、恢复原稿/换语气重试按钮）。
- `apple/Sources/PlumeApp/Views/QuickReplyBarView+AiCrossLang.swift`：承载快速回复跨语言 AI 的异步编排逻辑（真实 RPC 调用 `aiDraftReply` / `aiTranslateText` + `--demo` 回退 + 自动回译 + 切换邮件时状态重置）。
- `apple/Sources/PlumeApp/Views/QuickReplyBarView.swift`：仅增加极少量状态属性与视图挂载点（增量 ≤ 25 行，总行数严控在 760 行以内）。

## 4. 真实 AI 与 `--demo` 行为契约
- **真实 AI 启用（`store.settings.ai.enabled == true`）**：优先走守护进程真实 RPC（`ai.draft_reply` / `ai.translate_text`），自动复用用户配置的 `Responses API (/responses)` 或 `Chat Completions` 或本地 CLI 引擎，不硬编码任何端点或 Key。
- **未配置 AI 的 `--demo` 模式**：完全可用且无报错，依据邮件发件人、主题与用户选择的语种/意图/语气生成逼真目标语回复和对应母语回译，并在副标题注明本地演示提示。
- **未配置 AI 的非 Demo 模式**：友好提示前往「设置 → AI 助手」配置模型端点，不崩溃、不留空状态。

## 5. 非功能与红线约束
- 零第三方 Swift 依赖；全部生产 Swift 文件 ≤ 800 行；严格使用 `PlumeMetrics` / `PlumeTypography` / `PlumePalette` 与 `PlumeMotion`（尊重 `reduceMotion`）。
- 不写、不运行单元测试（高速开发模式）。
