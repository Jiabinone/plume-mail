# AI Translation Glossary Architect, Mailbox Term Miner & Live Fidelity Sandbox Studio

## 1. Background & Problem Statement
Plume Mail already supports streaming bilingual email translation with user-defined glossary rules (`TranslationGlossaryStore` & `TranslationGlossarySheetView`). However, users currently have to discover and type every brand name, internal acronym, technical identifier, and legal/finance term manually, cannot edit existing rows inline or share/back up glossaries as JSON, have no way to detect conflicting or substring-masking rules (e.g., `API` colliding with `API Gateway`), and cannot verify whether an AI translation model actually respected their enabled glossary rules before re-translating full threads.

## 2. Product Goals
Upgrade `TranslationGlossarySheetView` into an end-to-end **AI Translation Glossary Architect & Live Fidelity Studio** backed by Plume Mail's `Responses API (/responses)` pipeline:
1. **AI Context-Aware Term Miner**: Mine candidate terminology directly from the currently open email or up to 12 recent mailbox threads, recommending `Keep Original` vs `Force Target Translation` with bilingual context notes, occurrence counts, and 1-click individual or batch import into `TranslationGlossaryStore`.
2. **AI Natural-Language Domain Pack Generator**: Let users describe any industry, project, or language pair in EN/ZH (e.g. `"Cross-border SaaS legal & cloud infrastructure EN↔ZH"`) and generate a curated 8–12 entry bilingual glossary pack ready for selective import.
3. **Deterministic + AI Glossary Conflict & Hygiene Auditor**: Audit active entries in `TranslationGlossaryStore` for case-insensitive duplicates, substring-prefix masking risks, blank/inconsistent target rules, overly generic stopwords, and unnatural literal mappings—with 1-click safe auto-fixes.
4. **Live Side-by-Side Glossary Fidelity Sandbox**: Test active glossary rules on the current email excerpt or pasted sample text by running live translation **With Active Glossary** vs **Baseline (No Glossary)**, complete with deterministic **Term Preservation Guard** badges (verified matched vs missing expected terms).
5. **Inline Row Editing & JSON Import/Export**: Close the core glossary usability gap by allowing inline editing of existing rows (`TranslationGlossaryStore.updateEntry`) and clipboard/file JSON import/export with deduplicated merge.

## 3. Architecture & Module Ownership
All pure Swift models, prompt builders, parsers, deterministic auditors, and EN/zh-Hans strings live in `PlumeReaderKit`; all SwiftUI views live in `PlumeReaderUI`; `PlumeApp` only passes `store` and active message context from `MessageDetailView+Translation.swift`. Zero third-party Swift dependencies.

### 3.1 `PlumeReaderKit`
- `GlossaryAiModels.swift`:
  - `GlossaryMessageContext`: lightweight `Sendable` snapshot (`messageId`, `subject`, `sender`, `bodyExcerpt`, `detectedLanguageHint`) passed from the reader.
  - `GlossaryMiningScope`: `.currentEmail` | `.recentMailbox`.
  - `GlossaryTermCandidate`: `id`, `source`, `suggestedTarget`, `preserveOriginal`, `category` (`brand`, `acronym`, `technical`, `legalFinance`, `personOrg`), `rationale`, `sampleSnippet`, `confidence` (`high`/`medium`), `alreadyInGlossary`.
  - `GlossaryAuditIssue`: `id`, `severity` (`critical`/`warning`/`info`), `kind` (`duplicateSource`, `substringMasking`, `emptyTarget`, `genericStopword`, `inconsistentCase`, `literalDrift`), `affectedEntryIds`, `affectedTerms`, `explanation`, `suggestedFixSummary`, `canAutoFix`.
  - `GlossaryAuditReport`: `healthScore` (0...100), `summary`, `issues`, `sourceMode` (`ai` / `heuristic` / `demo`), `generatedAt`.
  - `GlossarySandboxComparison`: `sampleText`, `targetLanguage`, `withGlossaryText`, `baselineText`, `termChecks: [GlossaryTermVerification]`, `preservedCount`, `expectedCount`, `sourceMode`.
  - `GlossaryTermVerification`: `entryId`, `sourceTerm`, `expectedSurface`, `preserveOriginal`, `matchedInOutput`.
  - `GlossaryAiCacheEnvelope<Payload: Codable & Sendable>`: versioned 12-hour TTL SQLite KV cache envelope (`glossary_ai_v1:<mode>:<lang>:<fp>`).
- `GlossaryAiEngine.swift`:
  - `buildTermMiningDigest(activeContext:recentMessages:scope:existingEntries:)`: builds compact bounded prompt digest (≤ 6,000 chars) + FNV-1a 64-bit fingerprint.
  - `buildTermMiningPrompt(...)` & `buildDomainPackPrompt(brief:targetLanguage:existingEntries:uiLocale:)`: strict JSON-only prompts instructing Responses API to return structured candidates with bilingual rationale and respect existing entries.
  - `buildGlossaryPromptHeader(entries:)` & `buildBaselinePrompt(...)`: builds `[GLOSSARY RULES]` instruction for live sandbox comparison using `ai.translate_text`.
  - `parseTermCandidates(from:existingEntries:)` & `parseAiAuditEnrichment(from:)`: fence-tolerant, brace-balanced JSON parsers with graceful fallback.
  - `auditDeterministically(entries:localeCode:)`: pure-Swift conflict & hygiene detector (case-insensitive duplicates, substring prefix overlaps where a shorter enabled term is a substring of a longer enabled term, missing target when `preserveOriginal == false`, overly generic 1-2 char non-acronym stopwords).
  - `evaluateTermPreservation(sampleText:translatedText:entries:)`: deterministic Term Preservation Guard checking every enabled glossary rule whose `source` appears in `sampleText` (case-insensitive word/substring match) against `translatedText` (`source` if `preserveOriginal`, else `target`).
  - `exportEntriesJson(_:)` & `decodeEntriesJson(_:)`: clean pretty-printed JSON serialization + tolerant import parser.
  - `demoMinedCandidates(scope:targetLanguage:localeCode:)`, `demoDomainPack(brief:targetLanguage:localeCode:)`, `demoSandboxComparison(sampleText:targetLanguage:entries:localeCode:)`: rich bilingual offline fixtures for `--demo` and AI-disabled heuristic fallback.
- `GlossaryAiL10n.swift`:
  - 100% symmetric `en` and `zh-Hans` localization dictionary (`glossary_ai.*`) with `string(_:localeCode:)` and `format(_:localeCode:_:)`.

### 3.2 `PlumeReaderUI` & `PlumeApp`
- `TranslationGlossarySheetView.swift`:
  - Accepts optional `store: AppStore? = nil` and `activeMessageContext: GlossaryMessageContext? = nil` (preserving backwards-compatible defaults).
  - Adds compact header pill buttons: **AI Architect** (toggles collapsible `GlossaryAiArchitectDrawerView`), **Live Sandbox** (opens `GlossaryAiSandboxSheetView`), and **JSON Menu** (Import / Export JSON).
  - Adds inline row editing mode on each glossary row (edit source, target, preserve-original toggle, and note in place via `glossaryStore.updateEntry`).
- `TranslationGlossarySheetView+AiArchitect.swift`:
  - Coordinates Responses API calls (`store.client.aiDraftReply` anchored to `activeMessageContext?.messageId ?? store.messages.first?.id` with `store.client.aiTranslateText` fallback), SQLite KV cache (`getTranslationCache` / `setTranslationCache`, skipped for `--demo` writes), privacy policy checks (`store.isCloudAiBlockedByPrivacy` / local-vs-cloud badge), batch import into `TranslationGlossaryStore`, auto-fix application, and JSON file/clipboard import-export.
- `GlossaryAiArchitectDrawerView.swift`:
  - Compact collapsible Plume Atelier drawer inside `TranslationGlossarySheetView` with 3 sub-tabs:
    1. **Mine Terms**: Scope picker (`Current Email` / `Recent Mailbox`), Target Language picker (7 languages), `Mine with AI` CTA, selectable candidate cards with `Keep Original` / `Force Target` badge, category pill, bilingual rationale, and `Import Selected (N)`.
    2. **Domain Pack**: Natural-language domain brief input + 4 bilingual quick-chip presets (`SaaS Legal & Cloud`, `Finance & M&A`, `Hardware & Supply Chain`, `Product & Design`), `Generate Pack` CTA, and selective import.
    3. **Conflict Audit**: Health score ring/pill, severity-grouped issues (`Duplicate`, `Substring Masking`, `Empty Target`, `Stopword`), and 1-click `Auto-Fix` / `Deduplicate` actions.
- `GlossaryAiSandboxSheetView.swift`:
  - Focused 780×560 modal sheet for testing enabled glossary rules on live text:
    - Sample text editor + `Load Active Email Excerpt` button + Target Language picker (7 languages) + `Run Side-by-Side Test`.
    - Side-by-side cards: **With Active Glossary** (with highlighted matched/missing term fidelity pills and exact preservation ratio `matched / expected`) vs **Baseline (No Glossary)**.
    - 1-click `Copy Glossary Translation` and `Re-run After Editing Rules`.
- `MessageDetailView+Translation.swift`:
  - Passes `store: store` and `activeMessageContext` built from the open `detail` into `TranslationGlossarySheetView(...)`.

## 4. Privacy, Caching & Demo Isolation
- In `--demo` mode (`isDemoMode == true`), all AI actions produce rich deterministic bilingual demo results immediately without requiring external API credentials or mutating real `UserDefaults` / SQLite KV cache.
- When Cloud AI is disabled outside `--demo`, deterministic Conflict Audit, JSON Import/Export, Inline Editing, and local heuristic Term Mining continue to work cleanly alongside an explicit **Open AI Settings** CTA.
- All live AI results use 12h SQLite KV caching keyed by FNV-1a digest of inputs + target language + glossary fingerprint.

## 5. File-Size & Quality Constraints
- Every created or modified `.swift` file must remain strictly **≤ 800 lines** (target ≤ 720 lines).
- Zero third-party Swift packages; Swift 6 strict concurrency (`Sendable`, `@MainActor`) throughout; 100% EN/zh-Hans L10n key parity.
