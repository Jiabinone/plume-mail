# AI Multilingual FTS5 Search Recall & Cross-Language Index Doctor Studio

## 1. Problem & User Value

`SearchIndexHealthEntryCardView` and `SearchIndexHealthSheetView` (Settings → Connection → Local Search Index Health) expose raw SQLite FTS5 telemetry (`tokenizer`, `coveragePct`, `missingFtsCount`, `orphanFtsCount`, `driftCount`, `bodyCachedCount`, `shadowTables`, per-account coverage).

For bilingual and multilingual users (EN / ZH / JA / KO / DE / FR), raw SQLite metrics fail to answer the practical questions that actually cause missed emails:
1. **Multilingual Tokenizer Blind Spots**: Users do not know what `unicode61` vs `trigram` vs `porter` means for Chinese/Japanese substring recall, hyphenated invoice IDs, or mixed-language threads.
2. **Actionable Maintenance Guidance**: When an account has uncached bodies, missing FTS rows, or orphan drift, users are unsure whether to run `Integrity Check`, `Optimize`, or a full `Rebuild` — and want a plain-language ZH/EN diagnosis of the blast radius and expected recall gain.
3. **Cross-Language Query & Synonym Verification**: Users want to test a natural-language ZH/EN/JA search intent (e.g., *"查一下上季度东京供应商的清关发票或报价单"*) and immediately obtain an FTS5-safe cross-language query pack (synonyms across scripts, CJK-safe terms, sender/domain filters) that they can copy or run directly in mailbox search.

This feature embeds a zero-dependency **AI Multilingual FTS5 Search Recall & Cross-Language Index Doctor Studio** directly into `SearchIndexHealthEntryCardView` and `SearchIndexHealthSheetView` (zero overlap with `StorageAndSyncHealthView.swift`).

## 2. Core Capabilities

### 2.1 Pure-Swift Domain Engine (`PlumePrivacyKit`)
- **`SearchIndexAiDoctorModels.swift`**:
  - `SearchIndexAiSeverity`: `optimal`, `advisory`, `critical`
  - `SearchIndexAiFindingKind`: `cjkTokenizerBoundaryRisk`, `missingFtsCoverageGap`, `uncachedBodyBlindSpot`, `orphanIndexDrift`, `integrityFailure`, `shadowTableBloat`
  - `SearchIndexAiFinding`: `id`, `severity`, `kind`, `titleZh`, `titleEn`, `detailZh`, `detailEn`, `recommendedAction: SearchIndexAction?`
  - `SearchIndexAiDiagnosisReport`: `recallScore` (0–100), `overallSeverity`, `tokenizerProfileZh`, `tokenizerProfileEn`, `cjkRecallGrade` (`high`, `medium`, `limited`), `findings: [SearchIndexAiFinding]`, `executiveSummaryZh`, `executiveSummaryEn`, `recommendedMaintenanceSequence: [SearchIndexAction]`, `isDemoFallback`
  - `SearchIndexAiQueryPack`: `originalIntent`, `compiledQuery` (FTS5 / Plume search query string), `primaryKeywordsZh: [String]`, `primaryKeywordsEn: [String]`, `cjkFallbackTerms: [String]`, `explanationZh`, `explanationEn`, `factGuard: SearchIndexAiFactGuardReport`, `reasoningSummary`, `isDemoFallback`
  - `SearchIndexAiFactGuardReport`: deterministic verifier checking that explicit email addresses, domains, numbers/invoice IDs, and quoted tokens from the user's intent survive intact in `compiledQuery`.
  - `SearchIndexAiQueryPreset`: 4 curated multilingual test intents (Cross-Language Invoice/Receipt Recall, Bilingual Contract & NDA Redlines, Japanese/Chinese Vendor Shipment Lookup, Unread VIP Action Follow-Ups).
- **`SearchIndexAiDoctorL10n.swift`**:
  - Complete `en` and `zh-Hans` dictionaries with strict 1:1 key parity under `fts_ai.*`.
- **`SearchIndexAiDoctorEngine.swift`**:
  - Deterministic local multilingual recall & index analyzer (`diagnoseLocally(report:localeCode:)`): inspects `report.tokenizer` (identifying `trigram` CJK substring support vs `unicode61`/`porter` word-boundary limits), computes `recallScore` (0–100), checks `missingFtsCount`, `bodyCachedCount < messageCount`, `orphanFtsCount`, `integrityOk == false`, and shadow table footprint.
  - Prompt builders (`buildDiagnosisPrompt(report:localReport:glossary:outputLocale:)`, `buildQueryPackPrompt(intent:tokenizer:glossary:outputLocale:)`) targeting strict JSON output via `store.client.aiTranslateText(...)` (Responses API compatible + Glossary locking).
  - Resilient JSON parsers + deterministic Fact Guard verifier (`verifyFactGuard(intent:pack:)`).
  - FNV-1a 64-bit 6-hour SQLite KV cache codec (`fts5_ai_diag_v1_<hash>`, `fts5_ai_query_v1_<hash>`).
  - Bilingual ZH/EN Search Recall & FTS5 Health Audit Markdown exporter (`exportBilingualDiagnosticBrief(report:diagnosis:localeCode:)`).
  - High-fidelity deterministic `--demo` fallback so `--open-settings connection` works immediately offline or in `--demo`.

### 2.2 Native SwiftUI Studio (`PlumePrivacyUI`)
- **`SearchIndexAiDoctorDrawerView.swift`**:
  - Compact collapsible inline AI Recall Doctor banner inside `SearchIndexHealthSheetView` showing the Multilingual Recall Score pill, CJK Tokenizer Grade badge, top diagnostic finding with 1-click recommended maintenance trigger (`runMaintenance`), and **"Open AI Search Recall Doctor"** CTA.
- **`SearchIndexAiDoctorSheetView.swift`** (`840×600` modal sheet):
  - 3 segmented tabs:
    1. **Multilingual Index & Tokenizer Diagnosis**: Side-by-side ZH/EN assessment of `report.tokenizer`, CJK recall grade, per-account coverage blind spots, and 1-click recommended maintenance buttons (`Integrity Check` / `Optimize` / `Rebuild`) wired directly to `onRunMaintenance`.
    2. **Cross-Language Query & Synonym Lab**: Multiline ZH/EN/JA search intent input + 4 quick-intent chips → invokes `store.client.aiTranslateText(...)` (with 6h SQLite KV cache & Glossary locking) → outputs FTS5-ready `compiledQuery`, bilingual ZH/EN synonym chips, CJK fallback terms, Fact Guard badge, and 1-click **"Copy Query"** or **"Apply to Mailbox Search"** (sets `store.searchText = pack.compiledQuery` and triggers search).
    3. **Bilingual Index Audit Export**: Live ZH/EN Markdown diagnostic brief with tokenizer notes, per-account coverage table, and maintenance checklist, with 1-click Copy.
- **`SearchIndexHealthSheetView+AiDoctor.swift` & `SearchIndexHealthSheetView.swift`**:
  - Add `import PlumePrivacyKit` to `SearchIndexHealthSheetView.swift`.
  - Add a compact AI Recall Score badge + sparkle button on `SearchIndexHealthEntryCardView` (visible directly on `--open-settings connection`) and inside `SearchIndexHealthSheetView`'s header bar + scroll body (`SearchIndexAiDoctorDrawerView`).
  - **File-size hygiene**: `SearchIndexHealthSheetView.swift` is currently 724 lines; extract `shadowTablesCard`, `errorStateView`, and `copyMarkdownReport` (~105 lines) into `SearchIndexHealthSheetView+AiDoctor.swift` (adjusting private members referenced by the extension to `internal`) so `SearchIndexHealthSheetView.swift` shrinks to ~650 lines (well below the 800-line redline).

## 3. Privacy, Caching & Demo Isolation
- Does NOT touch `StorageAndSyncHealthView.swift` (100% orthogonal to `ai-sync-storage-health-bilingual-doctor-studio-01`).
- Reuses `PlumeAPIClient` AI RPCs (`aiTranslateText`, `getTranslationCache`, `setTranslationCache`) and existing `SearchIndexHealthReport.demoSample()` in `--demo` mode without mutating real user state.
