# Ticket 01: AI Offline Queue Bilingual Conflict Strategist & Safe Replay Studio

- **ID**: `ai-offline-queue-bilingual-strategist-studio-01`
- **Spec**: `docs/specs/ai-offline-queue-bilingual-strategist-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true` (`--open-settings connection --lang en --appearance dark`, `--open-settings connection --lang zh-Hans --appearance light`)

## 1. Goal
为 `Settings -> Connection` 中的 `OfflineQueueSectionView`（当前 266 行）构建端到端的 **AI 离线变更队列双语冲突诊断与安全回放工作室**，让用户在断网恢复联机后不再盲点 "Retry All"，能够用双语清晰看懂每条排队/失败变更的报错根因与不可逆风险（尤其是 `deleteMessage`），一键仅回放安全操作，并生成 7 语种排障报告或断网延迟说明草稿。

## 2. Owned Paths (Strict Scope)
仅允许新建/修改以下文件，严禁触碰任何其他路径：
- `apple/Sources/PlumePrivacyKit/OfflineQueueAiModels.swift` (new)
- `apple/Sources/PlumePrivacyKit/OfflineQueueAiEngine.swift` (new)
- `apple/Sources/PlumePrivacyKit/OfflineQueueAiL10n.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/OfflineQueueSectionView.swift` (modify, keep ≤ 340 lines)
- `apple/Sources/PlumePrivacyUI/Views/OfflineQueueSectionView+AiStrategist.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/OfflineQueueAiDrawerView.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/OfflineQueueAiStudioSheetView.swift` (new)

## 3. Implementation Requirements

### 3.1 Domain Layer (`PlumePrivacyKit`) — 全部对外符号声明为 `public`
1. **`OfflineQueueAiModels.swift`**（仅 `import Foundation` / `import PlumeModels`）：
   - 定义 `OfflineQueueAiRiskLevel`（`safeToReplay`, `reviewBeforeReplay`, `staleOrConflictRisk`, `likelyPermanentFailure`）、`OfflineQueueAiRecommendedAction`（`retryNow`, `reviewThenRetry`, `discardDuplicateOrStale`, `reauthThenRetry`）、`OfflineQueueAiLanguage`（7 语种：`zh-Hans`, `en`, `ja`, `ko`, `de`, `fr`, `es`）。
   - 定义 `OfflineQueueAiItemFinding`（含 `itemId`, `kind: OfflineMutationKind`, `status: OfflineMutationStatus`, `accountName`, `folderPath`, `originalSubject`, `translatedSubject`, `isDestructive: Bool`, `riskLevel`, `recommendedAction`, `rootCauseHeadline`, `bilingualExplanation`, `conflictHint`, `attempts`, `maxAttempts`）。
   - 定义 `OfflineQueueAiReplayPhase`（分阶段回放步骤，含 `phaseNumber`, `title`, `rationale`, `itemIds`）、`OfflineQueueAiFactCheck`（核验 `verifiedItemCount`, `destructiveGuardEnforced`, `warnings`）、`OfflineQueueAiAuditReport`（含 `generatedAtTs`, `usedLiveAi`, `summaryHeadline`, `summaryNarrative`, `findings`, `replayPhases`, `factCheck`, `isDemoData`）与 `OfflineQueueAiCatchUpDraft`（含 `language`, `subject`, `body`, `backTranslationSubject`, `backTranslationBody`, `usedLiveAi`）。
2. **`OfflineQueueAiEngine.swift`**：
   - 实现 FNV-1a 64-bit 缓存键（前缀 `offline_queue_ai_v1:`，融合条目 `id`/`status`/`attempts`/`lastError`、UI 语言与术语表指纹）与 6 小时 TTL（21,600 秒）JSON 编解码包装。
   - 实现确定性本地分析器 `analyzeLocally(items:accounts:localeCode:glossaryEntries:)`：识别 `deleteMessage`（强制不可逆警告，绝不标为 `safeToReplay`）、解析常见 IMAP/SMTP/JMAP/Graph 错误（401/OAuth 过期、429 限流、UIDVALIDITY/folder missing、网络超时、重试耗尽），自动生成合理分阶段回放计划。
   - 实现结构化提示词构造（`buildAuditPrompt`、`buildCatchUpPrompt`）与容错 JSON 解析器（兼容 markdown code fence 剥离与字段缺失回退）。
   - 实现 `verifyFacts(report:sourceItems:)` Fact Guard：确保不存在幻觉 `itemId`，且任何 `kind == .deleteMessage` 若被模型误判为 `.safeToReplay` 自动纠正为 `.reviewBeforeReplay` 并记录 `factCheck` 告警。
   - 实现 7 语种本地兜底 Markdown 审计报告与断网致歉说明生成器，以及高质量 EN / ZH-Hans `--demo` 演示数据（`demoQueueItems(localeCode:)` 与 `demoAuditReport(localeCode:)`）。
3. **`OfflineQueueAiL10n.swift`**：
   - 完整 EN 与 ZH-Hans 双语字典，确保所有键 100% 一一对应，零缺键、零硬编码界面文案。

### 3.2 UI Layer (`PlumePrivacyUI`)
1. **`OfflineQueueSectionView.swift`**（严格控制改动 ≤ 45 行）：
   - 新增 `@State` 管理 AI 审计报告、加载态、抽屉展开态、Studio 弹窗态、安全回放执行态与错误提示；
   - 在 `headerAccessory` 放入紧凑型 AI 诊断按钮（使用 `SettingsActionButtonStyle`，避免窄窗挤压标题）；
   - 在卡片主体底部插入 `offlineQueueAiDrawerSection` 与 `.sheet(isPresented: $showOfflineQueueAiStudio)`。
2. **`OfflineQueueSectionView+AiStrategist.swift`**：
   - 实现 `runOfflineQueueAiAudit(forceRefresh:)`：
     - 启用 `TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: store.effectiveLocaleCode)`；
     - 在非 demo 模式下先查 `store.client.getTranslationCache(key:)`（命中且未过期直接返回）；
     - 若真实队列为空且处于 demo 模式，使用 `OfflineQueueAiEngine.demoQueueItems(localeCode:)`；
     - 在线模式调用 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)`（传 `TranslationGlossaryStore.shared.rpcGlossaryParams`），解析并经过 Fact Guard 校验后写入 `store.client.setTranslationCache(key:contentJson:)`（demo 跳过持久化）；失败时静默降级至本地确定性分析器并标注状态。
   - 实现 `replaySafeOfflineMutations()`：仅对真实队列中 AI 判定为 `.safeToReplay` 且非 `.deleteMessage` 的条目依次调用 `await store.retryOfflineMutations(id:)`，demo 模式下更新本地演示反馈而不产生假报错。
   - 实现 `generateCatchUpDraft(language:)` 与 `openCatchUpInCompose(_:)`（调用 `store.prepareNewCompose()` 并填充 `store.composeDraft.subject`、`store.composeDraft.body`、`store.showComposeSheet = true`）。
3. **`OfflineQueueAiDrawerView.swift`** & **`OfflineQueueAiStudioSheetView.swift`**：
   - 遵循 Plume Atelier 设计语言（`@Environment(\.plumePalette)`、`PlumeTypography`、`PlumeMetrics`、`PlumeGlassCard`/`SettingsActionButtonStyle`、暗亮双色对比度达标、`accessibilityReduceMotion` 适配）。
   - Studio 弹窗尺寸 `780 × 580`，包含 Tab 1「风险诊断与安全回放」与 Tab 2「7 语种报告与断网致歉草稿」，支持目标语言切换、回译核验展示、一键复制与一键填入写信窗口。

## 4. Constraints & Delivery Discipline (Fast Zero-Compile Mode)
- **严禁编写单元测试**；**严禁运行** `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`（统一留待每 3 轮的验收轮集中执行）。
- **自觉保证一次可编译**：仔细核对 `import PlumeModels` / `import PlumeAppCore` / `import PlumePrivacyKit` / `import PlumeClient`（若需）、Swift 6 `Sendable` / `@MainActor` 标注、`public` vs `package` 可见性、以及现有符号签名（`OfflineMutationItem`, `OfflineMutationKind`, `OfflineMutationStatus`, `store.offlineQueue`, `store.retryOfflineMutations(id:)`, `store.discardOfflineMutation(id:)`, `store.client.aiTranslateText`, `store.client.getTranslationCache`, `store.client.setTranslationCache`, `TranslationGlossaryStore.shared`）。
- **文件行数红线**：每个新建/修改文件严格控制 ≤ 800 行（建议拆分清晰，单文件 250–650 行）。
- 严禁写入真实 API Key 或留假按钮/stub。
