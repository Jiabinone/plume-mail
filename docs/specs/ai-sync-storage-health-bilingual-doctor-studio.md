# AI Sync & Storage Health Bilingual Doctor, Root-Cause Translator & IT Escalation Studio

## 1. Problem & User Value

`StorageAndSyncHealthView` (Settings → Connection & Privacy / Diagnostics) displays live `SyncHealthReport` (per-account IMAP/Gmail/Graph/JMAP states, consecutive errors, backoff timers, raw server errors) and `StorageBreakdown` (`totalDiskBytes`, `dbBytes`, `walBytes`, `cachedBodyBytes`, `cachedAttachmentBytes`, `aiCacheBytes`, `metadataAndIndexBytes`, per-account totals).

When an overseas corporate Exchange, Gmail, Fastmail JMAP, or custom IMAP server fails with cryptic protocol messages (e.g., `NO [AUTHENTICATIONFAILED]`, `429 Too Many Requests`, `TLS handshake EOF`, `UIDVALIDITY mismatch`, `IDLE connection reset`) or local SQLite/attachment/AI-cache storage balloons:

1. Non-native or non-technical users cannot decipher raw English protocol errors or tell whether to refresh OAuth, regenerate an app password, wait out a rate-limit backoff, or check a corporate VPN/proxy;
2. Users lack a clear bilingual storage optimization plan explaining which segment (`attachments`, `bodies`, `aiCache`, `WAL/metadata`) is driving disk footprint and what safe steps reclaim the most space;
3. Escalating a recurring sync error to an overseas IT helpdesk or mail administrator requires writing a structured, privacy-safe (secret-redacted) support ticket in the admin's language with accurate error codes, timestamps, and protocol metadata.

This feature adds a native, zero-dependency **AI Sync & Storage Health Bilingual Doctor Studio** directly inside `StorageAndSyncHealthView`.

## 2. Core Capabilities

### 2.1 Pure-Swift Domain Engine (`PlumePrivacyKit`)
- **`SyncStorageAiDoctorModels.swift`**:
  - `SyncStorageAiHealthGrade` (`healthy`, `degraded`, `critical`)
  - `SyncStorageAiRootCauseCategory` (`authExpired`, `rateLimitBackoff`, `tlsOrNetwork`, `protocolDrift`, `storageBloat`, `walOrCacheGrowth`, `healthy`)
  - `SyncStorageAiAccountDiagnosis`: `accountId`, `displayName`, `email`, `protocolName`, `state`, `category`, `rawError`, `rootCauseZh`, `rootCauseEn`, `remediationStepsZh: [String]`, `remediationStepsEn: [String]`, `urgency`
  - `SyncStorageAiStorageRecommendation`: `id`, `segmentKind: StorageSegmentKind`, `bytes: UInt64`, `sharePercent: Int`, `titleZh`, `titleEn`, `actionHintZh`, `actionHintEn`, `estimatedReclaimBytes: UInt64`
  - `SyncStorageAiDiagnosticReport`: `healthScore` (0–100), `grade`, `failingAccountCount`, `backoffAccountCount`, `totalDiskBytes`, `summaryZh`, `summaryEn`, `accountDiagnoses: [SyncStorageAiAccountDiagnosis]`, `storageRecommendations: [SyncStorageAiStorageRecommendation]`, `factGuard: SyncStorageAiFactGuardReport`, `reasoningSummary`, `isDemoFallback`
  - `SyncStorageAiItTicketDraft`: `targetLanguage: TranslationTargetLanguage`, `audienceTone` (`itHelpdesk`, `mailAdmin`, `vendorSupport`), `subject`, `body`, `backTranslationSubject`, `backTranslationBody`, `redactedSensitiveCount: Int`, `factGuard: SyncStorageAiFactGuardReport`, `isDemoFallback`
  - `SyncStorageAiFactGuardReport`: deterministic check ensuring account domains, protocol names (`IMAP`/`Gmail`/`Graph`/`JMAP`), numeric error codes (`429`, `535`, etc.), backoff seconds, and byte figures remain faithful while any bearer tokens / passwords / long hex secrets are strictly scrubbed before sending to AI or exporting.
- **`SyncStorageAiDoctorL10n.swift`**:
  - Complete `en` and `zh-Hans` dictionaries with strict 1:1 key parity under `sync_doctor_ai.*`.
- **`SyncStorageAiDoctorEngine.swift`**:
  - Privacy sanitizer (`redactSensitiveTokens(in:)`) stripping Bearer tokens, OAuth secrets, `password=...`, and long API keys before any AI prompt or IT ticket export.
  - Deterministic local triage (`diagnoseLocally(syncReport:storage:localeCode:)`): classifies `AccountSyncHealth` states/errors and `StorageBreakdown` segments into an immediate baseline report.
  - Structured JSON prompt builders (`buildDiagnosisPrompt(...)`, `buildItTicketPrompt(...)`) with `TranslationGlossaryStore` locking and resilient JSON parsing.
  - Deterministic Fact Guard verifier (`verifyFactGuard(syncReport:storage:generatedText:)`).
  - FNV-1a 64-bit 6-hour SQLite KV cache codec (`sync_doctor_ai_diag_v1_<hash>`, `sync_doctor_ai_ticket_v1_<hash>`).
  - Bilingual Markdown diagnostics report exporter (`exportBilingualDiagnosticMarkdown(report:localeCode:)`).
  - Rich `--demo` diagnostic showcase (including a realistic IMAP auth/rate-limit backoff diagnosis, storage segment breakdown, and bilingual EN/ZH/JA IT helpdesk ticket) so `--open-settings connection` works immediately with zero external setup.

### 2.2 Native SwiftUI Studio (`PlumePrivacyUI`)
- **`SyncStorageAiDoctorDrawerView.swift`**:
  - Compact collapsible inline AI Doctor card placed at the top of `StorageAndSyncHealthView` (above `syncHealthCard`).
  - Displays Health Score badge (`Healthy` / `Degraded` / `Needs Attention`), failing/backoff account pills, top storage driver callout, 1-click **"Run AI Diagnosis"** refresh, and **"Open AI Bilingual Doctor Studio"** CTA.
- **`SyncStorageAiDoctorSheetView.swift`** (`860×620` modal sheet):
  - 3 segmented tabs:
    1. **AI Sync Error Translator & Bilingual Runbook**: Lists every account (prioritizing failing/backoff accounts) with raw protocol error badge, side-by-side ZH/EN root-cause explanation, numbered bilingual remediation checklist, Fact Guard badge, and collapsible AI reasoning summary. Calls `store.client.aiTranslateText(...)` with SQLite 6h cache (`getTranslationCache` / `setTranslationCache`) + Glossary terms, with graceful `--demo` / local fallback.
    2. **Storage Optimization & Quota Plan**: Visual segment breakdown + AI-ranked bilingual cleanup recommendations with estimated reclaimable bytes (`PlumeByteFormatter.format`), 1-click **"Refresh Diagnostics"** (`store.refreshDiagnostics()`), and **"Copy Bilingual Storage & Health Brief (Markdown)"**.
    3. **Privacy-Safe Bilingual IT Escalation Ticket**: Account selector, target language picker (`EN`, `ZH`, `JA`, `DE`, `FR`), audience tone (`IT Helpdesk` / `Mail Admin` / `Provider Support`), secret-redaction confirmation badge, live AI ticket generation + side-by-side ZH/EN back-translation verification, Fact Guard check, 1-click **"Copy Bilingual Ticket"**, and 1-click **"Open in Compose"** (`store.prepareNewCompose()`, sets `store.composeState.subject/body/suggestedTranslateLanguage`, calls `openWindow(id: "compose")`).
- **`StorageAndSyncHealthView+AiDoctor.swift` & `StorageAndSyncHealthView.swift`**:
  - `StorageAndSyncHealthView.swift` is currently 523 lines (277 lines of headroom). Wire a compact AI Doctor pill in `syncHealthCard`'s header accessory, embed `SyncStorageAiDoctorDrawerView` cleanly, and present `SyncStorageAiDoctorSheetView` via `.sheet(isPresented: $showAiDoctorSheet)`.

## 3. Privacy, Caching & Demo Isolation
- All raw server error strings pass through `SyncStorageAiDoctorEngine.redactSensitiveTokens` before leaving the device or entering IT tickets.
- Uses existing `PlumeAPIClient` (`aiTranslateText`, `getTranslationCache`, `setTranslationCache`) and `AppStore` (`syncHealthReport`, `storageBreakdown`, `refreshDiagnostics()`).
- Works smoothly in `--demo` mode with realistic bilingual fixtures without altering real account settings or `UserDefaults`.
