# Ticket: AI Sync & Storage Health Bilingual Doctor, Root-Cause Translator & IT Escalation Studio (`ai-sync-storage-health-bilingual-doctor-studio-01`)

## Objective
Implement the end-to-end **AI Sync & Storage Health Bilingual Doctor Studio** in `PlumePrivacyKit` and `PlumePrivacyUI` per `docs/specs/ai-sync-storage-health-bilingual-doctor-studio.md`.

## Owned Paths (Strictly Disjoint)
- `apple/Sources/PlumePrivacyKit/SyncStorageAiDoctorModels.swift` (new)
- `apple/Sources/PlumePrivacyKit/SyncStorageAiDoctorL10n.swift` (new)
- `apple/Sources/PlumePrivacyKit/SyncStorageAiDoctorEngine.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/SyncStorageAiDoctorDrawerView.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/SyncStorageAiDoctorSheetView.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/StorageAndSyncHealthView+AiDoctor.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/StorageAndSyncHealthView.swift` (modify — currently 523 lines, keep strictly ≤ 620 lines)

## Implementation Checklist
1. **Models (`SyncStorageAiDoctorModels.swift`)**:
   - Define `SyncStorageAiHealthGrade`, `SyncStorageAiRootCauseCategory`, `SyncStorageAiTicketAudience`, `SyncStorageAiFactGuardReport`, `SyncStorageAiAccountDiagnosis`, `SyncStorageAiStorageRecommendation`, `SyncStorageAiDiagnosticReport`, and `SyncStorageAiItTicketDraft` (all `public`, `Codable`, `Sendable`, `Equatable`).
   - Strictly match `AccountSyncHealth` / `SyncHealthReport` / `StorageBreakdown` / `StorageSegmentKind` from `PlumeModels/StorageAndHealthModels.swift`.
2. **Localization (`SyncStorageAiDoctorL10n.swift`)**:
   - Implement `public enum SyncStorageAiDoctorL10n` with complete 1:1 `en` and `zh-Hans` parity under `sync_doctor_ai.*`.
3. **Engine (`SyncStorageAiDoctorEngine.swift`)**:
   - Implement `redactSensitiveTokens(in:)` scrubbing Bearer tokens, OAuth secrets, `password=...`, and long hex/API key strings (returning scrubbed text + redaction count).
   - Implement `diagnoseLocally(syncReport:storage:localeCode:)` classifying account sync states/errors and `StorageBreakdown` segment shares into a baseline bilingual diagnostic report.
   - Implement `buildDiagnosisPrompt(...)`, `parseDiagnosisResponse(...)`, `buildItTicketPrompt(...)`, and `parseItTicketResponse(...)`.
   - Implement deterministic `verifyFactGuard(syncReport:storage:generatedText:)`, FNV-1a 64-bit 6h SQLite KV cache helpers, `exportBilingualDiagnosticMarkdown(report:localeCode:)`, and rich `--demo` fixtures (`demoDiagnosticReport(syncReport:storage:localeCode:)`, `demoItTicketDraft(report:account:targetLanguage:audience:localeCode:)`).
4. **Inline Drawer (`SyncStorageAiDoctorDrawerView.swift`)**:
   - Compact collapsible AI Doctor summary strip showing Health Score, failing/backoff counts, top storage driver, Refresh button, and **"Open AI Bilingual Doctor Studio"** CTA.
5. **Studio Sheet (`SyncStorageAiDoctorSheetView.swift`)**:
   - 3-tab `860×620` macOS native sheet:
     - **Sync Error Translator & Bilingual Runbook**: Shows each account's protocol/state badge, scrubbed raw error, side-by-side ZH/EN root cause, ordered bilingual remediation steps, Fact Guard badge, and collapsible AI reasoning summary. Uses SQLite 6h cache (`getTranslationCache`/`setTranslationCache`) + `store.client.aiTranslateText(...)` with `TranslationGlossaryStore.shared.rpcParams()` + graceful `--demo`/local fallback.
     - **Storage Optimization Plan**: Ranked bilingual cleanup recommendations with estimated reclaimable bytes (`PlumeByteFormatter.format`), 1-click **"Refresh Diagnostics"** (`await store.refreshDiagnostics()`), and **"Copy Bilingual Diagnostic Brief (Markdown)"**.
     - **Bilingual IT Escalation Ticket**: Account picker, target language (`EN`/`ZH`/`JA`/`DE`/`FR`), audience tone selector, secret-redaction badge, AI ticket generation + side-by-side ZH/EN back-translation via `aiTranslateText`, Fact Guard check, 1-click **"Copy Ticket"** and **"Open in Compose"** (`store.prepareNewCompose()`, `store.composeState.subject/body/suggestedTranslateLanguage`, `openWindow(id: "compose")`).
6. **Host Wiring (`StorageAndSyncHealthView.swift` + `StorageAndSyncHealthView+AiDoctor.swift`)**:
   - Add compact AI Doctor sparkle pill in `syncHealthCard`'s header accessory (next to Refresh), render `SyncStorageAiDoctorDrawerView` cleanly at the top of `StorageAndSyncHealthView`, and wire `.sheet(isPresented: $showAiDoctorSheet)` presenting `SyncStorageAiDoctorSheetView`.

## Fast Zero-Compile Mode Constraints
- **严禁编写单元测试文件**，**严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build`、`scripts/check-file-lines.sh`**（编译、行数红线与实景 AI/UI 验收将在每 3 轮的集中验收轮统一执行）。
- 自觉保证每个新增与修改的 `.swift` 文件严格 ≤ 800 行，无任何第三方依赖包，无假按钮/占位 stub，无未定义符号或访问控制错误，EN/ZH 词条 1:1 对称。
