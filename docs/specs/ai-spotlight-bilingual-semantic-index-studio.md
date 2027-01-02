# AI Bilingual Spotlight Semantic Enrichment & Recall Studio

## Problem Statement
Plume Mail indexes recent emails into macOS CoreSpotlight (`SpotlightIndexingService` + `SpotlightSettingsSectionView`), enabling system-wide `Cmd+Space` discovery. However, raw `SpotlightSearchableRecord` entries only index source-language subjects, snippets, and sender metadata. For bilingual and cross-border users, searching macOS Spotlight in Chinese (e.g. `发票`, `合同`, `签证`, `续费`) misses English, Japanese, or German emails (`Q3 Cloud Invoice #4821`, `MSA Renewal`, `出張ビザ招待状`), and searching in English misses CJK threads.

## Goals
- Build a pure-Swift AI bilingual Spotlight semantic enrichment, persistence, and recall-simulation engine in `PlumeProductivityKit` (`SpotlightAiBilingualModels.swift`, `SpotlightAiBilingualEngine.swift`, `SpotlightAiBilingualL10n.swift`).
- Upgrade `SpotlightIndexingService` (`PlumeAppCore/Services/SpotlightIndexingService.swift`) to merge persisted AI bilingual search keywords, translated title aliases, and privacy-compliant bilingual snippets into `SpotlightSearchableRecord` during `syncMessages` and `reindexNow` — while keeping `--demo` mode 100% in-memory (`InMemorySpotlightIndexBackend`) so real macOS Spotlight and `UserDefaults` are never touched.
- Strictly honor `SpotlightIndexingPreferences.privacySubjectAndSenderOnly`: when Privacy Mode is ON, AI enrichment prompts NEVER send email snippets/bodies (only subject, sender, and labels), and indexed `contentDescription` never leaks body snippets.
- Mount a compact AI Bilingual Enrichment status & launch strip inside `SpotlightSettingsSectionView` (Settings → General → macOS Spotlight) opening `SpotlightAiBilingualStudioSheetView`, featuring:
  1. **Batch AI Cross-Language Keyword & Alias Enricher** powered by `store.client.aiCompleteText(system:prompt:scenario:"translation", outputLanguage:..., responseFormat:"json", glossary:TranslationGlossaryStore.shared.rpcGlossaryParams)` with selectable target language pairs (`zh-Hans ↔ en`, `zh-Hans ↔ en ↔ ja`, `en ↔ de/fr/es`, etc.) and glossary term fidelity;
  2. **Interactive Before vs. After Spotlight Recall Simulator** (`SpotlightAiBilingualRecallProbeView`) where users type or click sample cross-language queries (e.g. `发票`, `invoice`, `签证`, `contract`) and immediately compare raw CoreSpotlight hits vs. AI-enriched hits with highlighted matched cross-language keyword chips;
  3. **Per-Message Keyword Curation & One-Click Apply to Spotlight**: toggle/remove individual AI keywords, verify privacy & numeric/ID preservation guard badges, and apply enrichments immediately into `SpotlightIndexingService`.

## Design
### 1. Domain Kit (`PlumeProductivityKit`)
- **`SpotlightAiBilingualModels.swift`**:
  - `SpotlightBilingualLanguagePack`: `.zhEn`, `.zhEnJa`, `.enDeFr`, `.enEsKo` with display labels and ISO language codes.
  - `SpotlightBilingualEnrichmentEntry`: `Codable`, `Equatable`, `Sendable`, `Identifiable` (`id == messageId`) storing `messageId`, `detectedLanguage`, `bilingualTitle`, `crossLanguageKeywords: [String]`, `bilingualSnippet: String?`, `semanticCategory: String`, `privacySubjectOnly: Bool`, `enrichedAt: Date`, `source: SpotlightEnrichmentSource` (`.ai` / `.localFallback`).
  - `SpotlightAiRecallHit`: `messageId`, `subject`, `senderDisplay`, `matchedRawFields: [String]`, `matchedAiKeywords: [String]`, `isRawMatch: Bool`, `isEnrichedMatch: Bool`.
  - `SpotlightAiRecallProbeReport`: `query`, `rawHitCount`, `enrichedHitCount`, `netGainCount`, `hits: [SpotlightAiRecallHit]`.
  - `SpotlightAiEnrichmentStore`: lightweight `UserDefaults` JSON store (`plume.spotlight.ai_enrichments.v1`) that stays completely in-memory when `isDemoMode == true`.
- **`SpotlightAiBilingualEngine.swift`**:
  - `buildBatchPrompt(messages:languagePack:privacySubjectAndSenderOnly:localeCode:)`: constructs a strict JSON-schema prompt for `ai.complete_text` requesting per-message `message_id`, `detected_language`, `bilingual_title`, `cross_language_keywords` (5–8 concise high-recall terms across the selected language pack), `bilingual_snippet` (omitted/empty when `privacySubjectAndSenderOnly == true`), and `semantic_category`. Explicitly forbids inventing invoice/order IDs or including body content when Privacy Mode is enabled.
  - `parseBatchResponse(rawText:messages:privacySubjectAndSenderOnly:)`: fence-tolerant JSON decoder that sanitizes keywords, strips duplicates, enforces `bilingualSnippet = nil` whenever `privacySubjectAndSenderOnly == true`, and merges cleanly with deterministic fallback entries for any omitted message IDs.
  - `buildDeterministicFallback(messages:languagePack:privacySubjectAndSenderOnly:localeCode:)`: high-craft multilingual rule/dictionary enricher (mapping common finance/invoice/legal/travel/shipping/meeting/security/HR concepts across EN/ZH/JA/DE/FR/ES/KO + preserving numbers/IDs) so `--demo` and offline mode work immediately with realistic recall lift.
  - `applyEnrichments(to records: [SpotlightSearchableRecord], enrichments: [String: SpotlightBilingualEnrichmentEntry], preferences: SpotlightIndexingPreferences) -> [SpotlightSearchableRecord]`: merges deduplicated `crossLanguageKeywords` + `bilingualTitle` into `record.keywords`, and appends `bilingualSnippet` to `contentDescription` ONLY when `!preferences.privacySubjectAndSenderOnly`.
  - `simulateRecall(query:messages:enrichments:preferences:localeCode:) -> SpotlightAiRecallProbeReport`: deterministic case-insensitive substring matcher comparing raw records vs. enriched records so users can verify exact recall lift before committing.
- **`SpotlightAiBilingualL10n.swift`**: complete EN and ZH-Hans key dictionary (`spotlight_ai.*`) with 100% key parity.

### 2. Core Spotlight Service (`PlumeAppCore/Services/SpotlightIndexingService.swift`)
- Add `package private(set) var bilingualEnrichmentsById: [String: SpotlightBilingualEnrichmentEntry]` initialized via `SpotlightAiEnrichmentStore.load(from: defaults, isDemoMode: isDemoMode)`.
- Add `package var enrichedRecordCount: Int` computed helper.
- Inside `syncMessages` and `reindexNow`, pass `targetRecords` through `SpotlightAiBilingualEngine.applyEnrichments(to:enrichments:preferences:)` before diffing and indexing into `backend`.
- Add `package func applyBilingualEnrichments(_ entries: [SpotlightBilingualEnrichmentEntry], messages: [MessageSummary], localeCode: String) async` and `package func clearBilingualEnrichments(messages: [MessageSummary], localeCode: String) async` which persist (when non-demo) and trigger incremental `syncMessages`.
- Keep `SpotlightIndexingService.swift` well under 500 lines.

### 3. Atelier UI (`PlumeProductivityUI`)
- **`SpotlightSettingsSectionView.swift`** + **`SpotlightSettingsSectionView+AiBilingual.swift`**:
  - Add a clean hairline divider and compact AI Bilingual Enrichment strip inside `SpotlightSettingsSectionView` showing enriched count badge, active language pack, Privacy-Safe indicator, and a primary Atelier button (`sparkles`) opening `SpotlightAiBilingualStudioSheetView`.
- **`SpotlightAiBilingualStudioSheetView.swift`**:
  - `820 × 600` Atelier sheet with header (title, privacy mode badge, language pack picker, "Run AI Enrichment" button calling `store.client.aiCompleteText(...)`, and "Apply to Spotlight" CTA).
  - Two-tab segmented workspace:
    1. **Bilingual Index Entries**: filterable list of recent mailbox messages showing source subject, detected language pill, AI bilingual title alias, removable/editable cross-language keyword chips, privacy-safe shield badge, and AI vs. local fallback provenance badge.
    2. **Cross-Language Recall Lab** (`SpotlightAiBilingualRecallProbeView.swift`): search input + quick bilingual probe chips (`发票`, `Invoice`, `合同`, `Visa`, `报销`, `Meeting`), big Before (`Raw Spotlight`) vs. After (`AI Bilingual`) hit-count delta cards, and per-hit breakdown highlighting exactly which AI cross-language keywords rescued each email.

## Non-Goals
- Do not modify `AskInbox*`, `AppStore.swift`, `AppStore+Events.swift`, `Models.swift`, or any Rust crate.
- Do not touch the user's real `CoreSpotlight` index or `UserDefaults` in `--demo` mode.
- Fast-dev zero-compile mode: do not write unit tests or run build/test/line-check commands.
