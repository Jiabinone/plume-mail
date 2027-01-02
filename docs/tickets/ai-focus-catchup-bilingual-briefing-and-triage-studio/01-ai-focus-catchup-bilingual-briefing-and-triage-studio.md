# Ticket: ai-focus-catchup-bilingual-briefing-and-triage-studio-01

## 目标
为专注模式暂存通知面板（`FocusHeldTriageSectionView`）交付 **AI Focus Catch-Up Bilingual Briefing, Smart Release Triage & Return-to-Desk Reply Studio**，实现复工双语总览、外文通知标题双语对照、三桶智能分拣一键批处理，以及带回译核验与事实保真的跨语言复工确认回复。

## 严格开发约束（极速零编译模式）
1. **严禁编写单元测试、严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**。
2. **文件行数硬红线**：所有新建与修改的 `.swift` 文件**必须 ≤ 800 行**（建议 ≤ 720 行），仅可用 `wc -l` 静态检查。
3. **零第三方依赖**、**严格 Swift 6 并发安全（`Sendable` / `@MainActor`）**、**严禁写入任何真实 API Key**。
4. **EN / zh-Hans 100% 键对称**：`FocusCatchUpAiL10n.swift` 中 EN 与 zh-Hans 键集合完全一致。
5. **严禁修改 `SieveStudioSheetView*` 等在途文件**，仅修改本票列出的 `owned_paths`。

## Owned Paths
- `apple/Sources/PlumeTriageKit/FocusCatchUpAiModels.swift`（新建）
- `apple/Sources/PlumeTriageKit/FocusCatchUpAiEngine.swift`（新建）
- `apple/Sources/PlumeTriageKit/FocusCatchUpAiL10n.swift`（新建）
- `apple/Sources/PlumeTriageUI/Views/FocusHeldTriageSectionView.swift`（修改）
- `apple/Sources/PlumeTriageUI/Views/FocusHeldTriageSectionView+AiBriefing.swift`（新建）
- `apple/Sources/PlumeTriageUI/Views/FocusCatchUpAiDrawerView.swift`（新建）
- `apple/Sources/PlumeTriageUI/Views/FocusCatchUpAiTriageSheetView.swift`（新建）

## 详细实现步骤

### 1. `PlumeTriageKit/FocusCatchUpAiModels.swift`
定义 `public` 且 `Sendable` / `Codable` 模型：
- `FocusAiTriageBucket`: `.interruptNow`, `.replyLater`, `.safeArchive`
- `FocusAiRecommendedAction`: `.openNow`, `.markRead`, `.archive`, `.snooze1h`
- `FocusAiReplyIntent`: `.acknowledgeWithEta`, `.quickHandoff`, `.politeDefer`
- `FocusAiReplyTone`: `.concise`, `.warm`, `.formal`
- `FocusAiItemAssessment`: `id`（即 `HeldNotificationRecord.id`）, `bucket: FocusAiTriageBucket`, `urgencyScore: Int` (0–100), `detectedLanguage: String`, `bilingualSubjectGloss: String?`, `rationale: String`, `recommendedAction: FocusAiRecommendedAction`, `suggestedEtaHint: String?`
- `FocusAiCatchUpBrief`: `headline: String`, `executiveSummary: String`, `targetLanguage: TranslationTargetLanguage`, `assessments: [FocusAiItemAssessment]`, `glossaryAppliedCount: Int`, `isHeuristicFallback: Bool`, `isDemo: Bool`, `generatedAtTs: Int64`
- `FocusAiFactGuardResult`: `checkedTokens: [String]`, `preservedTokens: [String]`, `missingTokens: [String]`, `isClean: Bool`
- `FocusAiReturnReplyDraft`: `messageId: String`, `recipientEmail: String`, `recipientName: String`, `intent: FocusAiReplyIntent`, `tone: FocusAiReplyTone`, `targetLanguage: TranslationTargetLanguage`, `subject: String`, `body: String`, `backTranslationSubject: String?`, `backTranslationBody: String?`, `factGuard: FocusAiFactGuardResult`, `isDemo: Bool`, `generatedAtTs: Int64`
- `FocusAiCacheEnvelope`: 含 `brief: FocusAiCatchUpBrief`, `cachedAtTs: Int64`（TTL 1 小时 = 3600s）。

### 2. `PlumeTriageKit/FocusCatchUpAiEngine.swift`
实现纯 Swift 引擎：
- **指纹与缓存键**：`cacheKey(items:targetLanguage:glossaryFingerprint:)` 使用 FNV-1a 64-bit 哈希生成 `focus_catchup:<hex>:<lang>`。
- **确定性语言检测与启发式回退**：`detectPrimaryLanguage(subject:snippet:)`（识别 zh-Hans / ja / ko / en 等）与 `heuristicBrief(items:targetLanguage:localeCode:)`（基于 VIP / NeedsReply / Starred / 紧急词如 urgent/deadline/outage/审批/紧急 自动分三桶打分，保障 AI 关闭或解析异常时始终有可用结果）。
- **Responses API 提示词构造与容错解析**：
  - `buildBriefPrompt(items:targetLanguage:uiLocale:glossaryEntries:)`：打包全部暂存通知（最多 24 条，含 ID、发件人、VIP/NeedsReply/Starred 标记、主题、摘要片段），要求输出严格 JSON（`headline`, `executive_summary`, `assessments: [{id, bucket, urgency_score, detected_language, bilingual_subject_gloss, rationale, recommended_action, suggested_eta_hint}]`）。
  - `buildReturnReplyPrompt(item:intent:tone:targetLanguage:uiLocale:etaText:glossaryEntries:)`：要求生成目标语确认回复、主题及面向 `uiLocale` 的回译 JSON。
  - `parseBriefResponse(_:items:targetLanguage:localeCode:glossaryCount:)` 与 `parseReplyResponse(...)`：支持剔除 ```json 代码块围栏与前后说明文字，解析失败回退确定性结果。
- **Fact Guard**：`verifyFactPreservation(sourceTexts:draftBody:)` 核验日期、金额、单号/编号、邮箱与关键数字是否在回复草稿中被准确保留。
- **`--demo` 离线夹具**：`demoBrief(items:targetLanguage:localeCode:)` 与 `demoReturnReply(...)`，结合实际传入的 `items` 生成逼真、可点击的双语简报、三桶建议与多语种确认回复（中/英完美本地化）。

### 3. `PlumeTriageKit/FocusCatchUpAiL10n.swift`
- 提供 `public enum FocusCatchUpAiL10n`（`string(_:localeCode:)` 与 `format(_:localeCode:_:)`），100% EN / zh-Hans 键对称。

### 4. `PlumeTriageUI/Views/FocusHeldTriageSectionView.swift` & `+AiBriefing.swift`
- 在 `FocusHeldTriageSectionView.swift` 中：
  - 放宽扩展所需成员（`activeFilter`, `classifiedItems`, `summary`, `knownMessages`, `isProcessingBatch`, `feedbackMessage`, `showFeedback(_:)`, `markSingleRead(_:)`, `archiveSingle(_:)`, `snoozeSingleOneHour(_:)`, `resolveSummary(for:)` 等）为 `internal`；
  - 新增 AI 状态（`aiBrief: FocusAiCatchUpBrief?`, `isLoadingAiBrief: Bool`, `aiBriefError: String?`, `aiTargetLanguage: TranslationTargetLanguage`, `isAiDrawerExpanded: Bool`, `showAiTriageSheet: Bool`）；
  - 在 `sectionHeader` 右侧加入紧凑 **AI Catch-Up**（`sparkles`）触发按钮；
  - 当 `!summary.isEmpty` 且 `isAiDrawerExpanded` 时渲染 `FocusCatchUpAiDrawerView`，并在外层挂载 `.sheet(isPresented: $showAiTriageSheet)` 打开 `FocusCatchUpAiTriageSheetView`；
  - 当 `aiBrief` 已就绪且包含某行的 `bilingualSubjectGloss` 时，可在行副标题处轻量化透传展示双语对照译文（保持紧凑不撑爆 popover）。
- 在 `FocusHeldTriageSectionView+AiBriefing.swift` 中：
  - 实现 `runAiCatchUpBrief(forceRefresh:)`：配置 `TranslationGlossaryStore.shared.configureForDemoIfNeeded(...)`，优先查 `store.client.getTranslationCache`，`isDemoActive` 走 `demoBrief`，Live AI 调用 `store.client.aiDraftReply(messageId: anchorId, instruction: ..., outputLanguage: ...)`（`anchorId` 取首个暂存邮件 ID 或 `store.messages.first?.id`），回退 `aiTranslateText` 或 `heuristicBrief`，非 demo 写回 `setTranslationCache`。
  - 实现 `executeAiBatchPlan(actionsById: [String: FocusAiRecommendedAction])`：按动作分类执行真实已读 / 归档 / 推迟 1 小时操作并清理 `controller.removeHeldNotifications(ids:)`，展示完成统计反馈。

### 5. `FocusCatchUpAiDrawerView.swift` & `FocusCatchUpAiTriageSheetView.swift`
- `FocusCatchUpAiDrawerView`：紧凑内联简报卡片，显示 Headline、三桶计数徽章、目标语切换菜单、刷新按钮、**Open AI Studio** 按钮以及 AI 关闭时的 Settings CTA（`store.selectedSettingsTab = .ai; openSettings()`）。
- `FocusCatchUpAiTriageSheetView`（840×600）：
  - 顶部头部栏（标题、目标语选择、Force Refresh、关闭）；
  - 左侧分桶列表（按 `Interrupt Now` / `Reply Later` / `Safe Archive` 分组，带复选框、紧急度徽章、原题+双语译文、AI 理由、可切换推荐动作 Picker、底部一键 **Execute Checked Plan**）；
  - 右侧 Return-to-Desk 跨语言回复工坊（选择目标邮件、意图、语气、可选预计回复时间如 `30 min` / `Today 17:00`、目标语 7 语种、Generate 按钮、目标语主题/正文编辑区、回译核验折叠区、Fact Guard 状态胶囊、Copy 与 **Open in Compose** 按钮调用 `store.prepareNewCompose()` / `store.prepareReply` + `openWindow(id: "compose")`）。

## 静态核对清单（不执行编译与测试命令）
- [ ] `wc -l` 核对 7 个 owned 文件均 **≤ 800 行**。
- [ ] 静态核对 `FocusCatchUpAiL10n.swift` 中 EN 与 zh-Hans 键 100% 一致。
- [ ] 静态核对 `FocusModeController`（`removeHeldNotification(id:)`, `removeHeldNotifications(ids:)`）、`AppStore`（`selectedSettingsTab`, `prepareNewCompose()`, `prepareReply(detail:replyAll:)`, `composeState`）及 `PlumeAPIClient` 签名 100% 匹配。
- [ ] 静态核对零真实 API Key、零假按钮、零第三方依赖。
