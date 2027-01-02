# 跨语言撰写、文化语气校准与回译核验工作室（Compose Cross-Language Verify Studio）

## 1. 背景与痛点
跨语言写商务邮件时，最让用户焦虑的两个痛点是：
1. **不知道自己翻出来的英文/日文/德文语气是否得体**：直译往往过于生硬或不合当地商务礼仪（如英文正式商务 vs 友好自然、日语敬语、德语尊称 `Sie`）；
2. **看不懂外语译文里的微妙偏差，不敢点发送**：用母语写好草稿翻成目标语言后，如果不能一键把外语译文**回译（Back-Translate）回自己的母语**核验，很容易把承诺时间、婉拒语气或关键金额传达走样。
此外，用户回复一封英文/日文来信时，常常习惯先用中文起草要点，目前撰写窗口虽然知道 `suggestedTranslateLanguage`，但没有任何主动引导条提示一键「转为对方语言并核验」。

## 2. 产品目标
1. **回复语言智能感知横幅（Auto-Match Recipient Language Banner）**：
   - 当撰写窗口回复外文邮件（`store.composeState.suggestedTranslateLanguage != nil`）且检测到用户正在用不同语言（例如中文）撰写正文时，在编辑器上方轻柔浮现一条可关闭的智能提示横幅：「对方来信为 English，正用简体中文起草 → 一键转为 English（商务得体）并回译核验」。
2. **文化礼仪与语气档位（Cultural Register Calibrator）**：
   - 在撰写翻译面板中提供 5 种邮件语气/礼仪档位芯片：
     - **商务正式（Formal Executive）**：克制、专业、适合客户/高管；
     - **友好自然（Warm & Natural）**：礼貌亲和、适合同事与日常协作；
     - **委婉外交（Diplomatic & Soft）**：缓冲拒绝/催促/延期请求的锋芒；
     - **简洁高效（Crisp & Direct）**：高信息密度、开门见山；
     - **本土敬语（Local Etiquette）**：针对目标语言自动启用本土商务礼仪（如日语敬语 Keigo、德语尊称 Sie、法语 Vous、中文敬语）。
   - 切换档位后直接通过真实 AI（`store.client.aiTranslateText`）传入带文化语气说明的 `targetLanguage` 指令，实时生成符合目标语言商务习惯的译文（底层直连 `Responses API (/responses)`）。
3. **AI 回译核验（Back-Translation Verification）**：
   - 在翻译预览卡片中新增「回译核验（Verify Meaning）」按钮与自动/按需核验区：
   - 调用真实 AI（`store.client.aiTranslateText`）将刚刚生成的目标语言主题与正文**忠实回译回用户的起草母语**，并与目标语言译文上下/分栏对照展示，附带语气说明与风险核对提示（例如自动比对原文与译文中的数字、日期、金额、邮箱地址是否完整保留！）。
   - 保留完整的「替换草稿」、「插入双语对照」、「复制译文」与「撤销恢复」非破坏闭环。
4. **完整 `--demo` 体验与 EN/ZH 双语对称**：
   - 在 `--demo` 未启用真实 AI 时，提供涵盖多语气档位与回译核验的逼真演示输出；所有新增文案集中在 `ComposeCrossLangL10n` 中保持 EN/ZH 完整对称。

## 3. 模块划分与架构设计
- `apple/Sources/PlumeComposeKit/ComposeCrossLangModels.swift`（新建）：
  - `ComposeCulturalRegister`（`formal`, `warm`, `diplomatic`, `concise`, `localEtiquette`）；
  - `ComposeBackTranslationVerification`（`sourceLanguage`, `backTranslatedSubject`, `backTranslatedBody`, `factCheckWarnings: [String]`）；
  - `ComposeReplyLanguageMismatch`（`recipientLanguage`, `draftLanguage`）。
- `apple/Sources/PlumeComposeKit/ComposeCrossLangEngine.swift`（新建）：
  - `aiTargetDirective(target:register:) -> String`：为真实 AI 生成清晰且兼容 `ai.translate_text` 的目标语言与文化礼仪指令；
  - `detectReplyLanguageMismatch(body:subject:suggestedTarget:) -> ComposeReplyLanguageMismatch?`：判断回复草稿是否与对方来信语言不同；
  - `verifyFactualPreservation(original:translated:) -> [String]`：纯本地零延迟核对数字、货币金额、日期时间、URL、邮箱是否在译文中遗漏或篡改；
  - `demoTranslate(subject:body:target:register:)` 与 `demoBackTranslate(subject:body:backTarget:)`：用于 `--demo` 且未启用真实 AI 时的高质量演示。
- `apple/Sources/PlumeComposeKit/ComposeCrossLangL10n.swift`（新建）：
  - 完整 EN / ZH-Hans 双语键。
- `apple/Sources/PlumeComposeUI/Views/ComposeCrossLangVerifyCardView.swift`（新建）：
  - 替代旧的扁平 `translationPreviewPanel` 内容：顶部标题 + 隐私徽章 + 语气档位可切换胶囊条 + 目标译文预览区 + 事实保留核对条（数字/时间无遗漏绿标或差异提醒）+ 可展开的「AI 回译核验」对照卡片（支持一键触发与重新核验）+ 底部「替换草稿 / 插入双语 / 复制」动作行。
- `apple/Sources/PlumeComposeUI/Views/ComposeReplyLanguageBannerView.swift`（新建）：
  - 轻量化单行/自适应提示横幅，检测到母语回复外文来信时呈现一键转换与关闭按钮。
- `apple/Sources/PlumeApp/Views/ComposeWindowView.swift` & `ComposeWindowView+Translation.swift`：
  - 将 `translationPreviewPanel` 委托给 `ComposeCrossLangVerifyCardView`（同时让 `ComposeWindowView+Translation.swift` 更精简，远离 800 行红线）；
  - 在 `ComposeWindowView.swift` 新增少量跨语言核验状态（`selectedCulturalRegister`、`backTranslation`、`isBackTranslating`、`backTranslationError`、`dismissedReplyLanguageBanner`）并挂载 `ComposeReplyLanguageBannerView`；
  - 实现 `runBackTranslationVerification(for preview:)`，调用真实 `store.client.aiTranslateText` 回译至起草母语并执行 `verifyFactualPreservation`。

## 4. 非目标
- 不修改任何 Rust 文件、不修改 `AppStore` 或 `ComposeWindowView+Polish.swift` / `ComposeWindowView+EditorAndActions.swift`；
- 不破坏现有的本地隐私保护开关（`composeTranslateLocalOnly`）与首次云端 AI 确认弹窗逻辑。
