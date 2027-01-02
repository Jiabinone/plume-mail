# Ticket: ai-compose-bilingual-followup-sequence-architect-studio-01

## 目标
基于 `docs/specs/ai-compose-bilingual-followup-sequence-architect-studio.md`，在 Compose 写信窗口构建 **跨语种多触点跟进序列 AI 架构师与双语节奏工作室**，让用户基于当前草稿一键流式生成 3 步/4 步跨语言跟进序列，逐封回译核验并一键落地为当前草稿 + 后续待发草稿。

## 仅允许新建或修改的文件（Owned Paths）
- `apple/Sources/PlumeComposeKit/ComposeFollowUpSequenceModels.swift`（新建）
- `apple/Sources/PlumeComposeKit/ComposeFollowUpSequenceEngine.swift`（新建）
- `apple/Sources/PlumeComposeKit/ComposeFollowUpSequenceL10n.swift`（新建）
- `apple/Sources/PlumeComposeUI/Views/ComposeFollowUpSequenceButtonView.swift`（新建）
- `apple/Sources/PlumeComposeUI/Views/ComposeFollowUpSequenceCardsView.swift`（新建）
- `apple/Sources/PlumeComposeUI/Views/ComposeFollowUpSequenceStudioSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift`（修改：在 `secondaryActionButtons` 中新增约 5 行接入 `ComposeFollowUpSequenceButtonView`）

## 实现要点
1. **Models & L10n（`PlumeComposeKit`）**：
   - 定义 `FollowUpSequenceGoal`（`.partnershipProposal`, `.vendorEscalation`, `.executiveDecision`, `.recruitingOutreach`, `.renewalConfirmation`）、`FollowUpEscalationCurve`（`.gentleDeferential`, `.balancedExecutive`, `.crispDirect`）、`FollowUpStepCountOption`（`.threeSteps` = 0/+3/+7, `.fourSteps` = 0/+3/+7/+12）、`FollowUpTargetLanguage`（EN/ZH-CN/JA/KO/DE/FR/ES）、`FollowUpPressureLevel`（`.low`, `.moderate`, `.firm`）、`FollowUpSequenceStep`（含 `stepIndex`, `dayOffset`, `roleLabel`, `recommendedWindow`, `subject`, `body`, `backTranslation`, `culturalTip`, `pressureLevel`）、`FollowUpSequenceFactGuard`、`FollowUpSequencePlan`。
   - `ComposeFollowUpSequenceL10n` 实现 100% EN / ZH 对称键（`compose_seq.*`）。
2. **Engine（`ComposeFollowUpSequenceEngine.swift`）**：
   - `buildStreamingSequencePrompt(subject:body:recipients:goal:curve:targetLanguage:nativeLocaleCode:stepCount:)`：构造面向 `ai.complete_text_stream` 的提示词，要求生成指定步数、遵守目标文化商务礼仪、每步携带 `back_translation`、`cultural_tip`、`pressure_level`、`recommended_window` 的结构化 JSON 序列，并明确约束严禁篡改原草稿中的金额、日期与专有名词。
   - `parseSequencePlan(rawText:reasoningTrace:sourceBody:goal:curve:targetLanguage:stepCount:)`：稳健提取并解码 JSON，兼容流式前缀文本与 markdown fence，异常时安全降级不崩溃。
   - `evaluateFactGuard(sourceText:steps:)`：检查原草稿数字/币种/日期锚点在序列各步骤中的保留与一致性。
   - `parseEmailAddresses(from rawList: String) -> [EmailAddress]`：将 `composeState.to/cc/bcc` 解析为 `saveDraft` 所需的 `[EmailAddress]` 数组。
   - `exportMarkdown(plan:localeCode:)` 与 `demoSequencePlan(...)`：提供高度拟真的多语种（含 EN/JA/DE/ZH）3/4 步 `--demo` 序列与思考过程。
3. **UI（`PlumeComposeUI` + `ComposeWindowView+Toolbar.swift`）**：
   - `ComposeFollowUpSequenceButtonView`：仿照 `ComposeBilingualCowriterButtonView` 实现紧凑胶囊按钮与 `.sheet(isPresented: $showStudioSheet)`。
   - `ComposeFollowUpSequenceStudioSheetView`：880×640 Atelier 工作室，顶部配置场景/目标语种/礼仪曲线/步数；接入 `AiCompleteStreamHub.shared.start(client: store.client, prompt: ..., system: ..., scenario: .compose, outputLanguage: ..., injectStoredGlossary: true)` 与 `cancel(using:)`；展示实时流式输出与可折叠 Reasoning Trace 思考轨迹 + TTFT/术语命中遥测条。
   - `ComposeFollowUpSequenceCardsView`：渲染垂直时间轴步骤卡，支持按步骤展开/折叠、目标语与回译双语对照、行内编辑主题与正文、文化压力徽章与单步「应用到当前草稿」按钮。
   - 底部主操作条提供：
     - 「应用第 1 步到草稿」：更新 `store.composeState.subject` 与 `store.composeState.body` 并调用 `onDraftMutated()`；
     - 「保存后续步骤为本地草稿（Step 2..N）」：在真实连接态循环调用 `store.client.saveDraft(accountId:replaceUid:nil, to:..., cc:..., bcc:..., subject:..., textBody:...)`（`--demo` 下同样优雅落库或展示成功提示），并弹出清晰 toast 反馈；
     - 「复制双语剧本 Markdown」。
   - 在 `ComposeWindowView+Toolbar.swift` 的 `secondaryActionButtons` 中添加 `ComposeFollowUpSequenceButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: { draftSaved = false; scheduleDraftAutosave() })`。

## 极速零编译模式红线（必须严格遵守）
- **严禁编写任何单元测试文件，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`**（统一在每 3 轮的验收轮集中编译与验证）。
- 请仔细核对 Swift 6 并发安全、`package`/`public` 导出边界、`PlumeAPIClient.saveDraft` 与 `AiCompleteStreamHub.shared.start` 精确参数签名，保证一次可编译。
- 所有新增与修改文件严格控制在 **≤ 800 行**以内，严禁修改 `ComposeWindowView+Polish.swift` 或 `ComposeWindowView.swift`，严禁留假按钮或真实 API Key。
