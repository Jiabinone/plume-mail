# Ticket: ai-fts5-multilingual-search-recall-doctor-studio-01

## Goal
Implement the **AI Multilingual FTS5 Search Recall & Cross-Language Index Doctor Studio** in `PlumePrivacyKit` and `PlumePrivacyUI`, integrated into `SearchIndexHealthEntryCardView` and `SearchIndexHealthSheetView` (`--open-settings connection`) without touching `StorageAndSyncHealthView.swift`.

## Scope & Owned Paths
- `docs/specs/ai-fts5-multilingual-search-recall-doctor-studio.md`
- `docs/tickets/ai-fts5-multilingual-search-recall-doctor-studio/01-ai-fts5-multilingual-search-recall-doctor-studio.md`
- `apple/Sources/PlumePrivacyKit/SearchIndexAiDoctorModels.swift` (new)
- `apple/Sources/PlumePrivacyKit/SearchIndexAiDoctorL10n.swift` (new)
- `apple/Sources/PlumePrivacyKit/SearchIndexAiDoctorEngine.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/SearchIndexAiDoctorDrawerView.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/SearchIndexAiDoctorSheetView.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/SearchIndexHealthSheetView+AiDoctor.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/SearchIndexHealthSheetView.swift` (modified — add `import PlumePrivacyKit`, extract `shadowTablesCard`/`errorStateView`/`copyMarkdownReport` into `+AiDoctor.swift` so this file shrinks below ~660 lines)

## Implementation Plan
1. **Domain Models (`PlumePrivacyKit/SearchIndexAiDoctorModels.swift`)**:
   - Define `SearchIndexAiSeverity`, `SearchIndexAiCjkGrade`, `SearchIndexAiFindingKind`, `SearchIndexAiFinding`, `SearchIndexAiDiagnosisReport`, `SearchIndexAiQueryPack`, `SearchIndexAiFactGuardReport`, and `SearchIndexAiQueryPreset` (4 presets).
2. **Bilingual L10n (`PlumePrivacyKit/SearchIndexAiDoctorL10n.swift`)**:
   - Provide `SearchIndexAiDoctorL10n` with 100% 1:1 key parity across `en` and `zh-Hans` under `fts_ai.*`.
3. **Pure-Swift Engine (`PlumePrivacyKit/SearchIndexAiDoctorEngine.swift`)**:
   - Implement `diagnoseLocally(report:localeCode:)` computing `recallScore` (0–100), CJK tokenizer recall grade (`trigram` vs `unicode61`/`porter`), missing FTS coverage gaps, uncached body blind spots, orphan drift, integrity failures, and shadow table bloat.
   - Implement strict-JSON prompt builders for `aiTranslateText` (Responses API compatible + Glossary locking), resilient JSON parsers, deterministic Fact Guard (`verifyFactGuard(intent:pack:)`), FNV-1a 64-bit 6h SQLite KV cache codec, bilingual Markdown diagnostic brief exporter, and deterministic `--demo` fallbacks.
4. **SwiftUI Drawer & Studio Sheet (`PlumePrivacyUI`)**:
   - Create `SearchIndexAiDoctorDrawerView.swift`: collapsible inline card showing Multilingual Recall Score, CJK Tokenizer Grade pill, top finding with 1-click maintenance action, and **"Open AI Search Recall Doctor"** button.
   - Create `SearchIndexAiDoctorSheetView.swift` (`840×600`): 3 tabs (Multilingual Index & Tokenizer Diagnosis with 1-click `Integrity Check`/`Optimize`/`Rebuild`; Cross-Language Query & Synonym Lab with 4 chips, `aiTranslateText` + 6h cache + Fact Guard, Copy & **"Apply to Mailbox Search"**; Bilingual Index Audit Export Markdown preview + Copy).
   - Create `SearchIndexHealthSheetView+AiDoctor.swift` and update `SearchIndexHealthSheetView.swift`: add `import PlumePrivacyKit`, move `shadowTablesCard`, `errorStateView`, and `copyMarkdownReport` into `+AiDoctor.swift` (changing `private` → `internal` on shared members as needed), add a compact AI Recall badge on `SearchIndexHealthEntryCardView` (directly visible in `--open-settings connection`), and wire `SearchIndexAiDoctorDrawerView` + `SearchIndexAiDoctorSheetView` inside `SearchIndexHealthSheetView`.

## Guardrails (Fast Zero-Compile Dev Mode)
- **Zero overlap with `StorageAndSyncHealthView.swift`**: Do NOT modify `StorageAndSyncHealthView.swift`.
- **Zero tests & zero build/check commands**: Do NOT write unit test files and do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this non-QA turn; focus purely on clean, compilable Swift 6 production code.
- Keep every new and modified `.swift` file strictly ≤ 800 lines; zero third-party dependencies; zero hardcoded API keys.
- Ensure every button is wired end-to-end with real state updates and `--demo` safety.
