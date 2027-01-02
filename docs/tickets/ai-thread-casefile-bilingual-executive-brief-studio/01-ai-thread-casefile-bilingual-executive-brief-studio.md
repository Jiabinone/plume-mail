# Ticket: AI Thread Case File Bilingual Executive Brief & Multilingual Dossier Studio

- **ID**: `ai-thread-casefile-bilingual-executive-brief-studio-01`
- **Spec**: `docs/specs/ai-thread-casefile-bilingual-executive-brief-studio.md`
- **Target Modules**: `PlumeReaderKit`, `PlumeReaderUI`

## Fast-Dev Zero-Compile Delivery Contract (MUST FOLLOW)
- **DO NOT** write unit tests or test files.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Focus on producing clean, warning-free, Swift 6 compilable production code with strict `Sendable` / `@MainActor` discipline, exact EN/ZH-Hans L10n key symmetry, and rich `--demo` offline fixtures.
- Self-check line counts with `wc -l` across every modified/created file to guarantee **every file is <= 800 lines** (keep `ThreadCaseFileSheetView.swift` <= 745 lines and all new files <= 750 lines).

## Owned Paths (Strict — Do Not Modify Any Other Files)
1. `apple/Sources/PlumeReaderKit/ThreadCaseFileAiModels.swift` (NEW)
2. `apple/Sources/PlumeReaderKit/ThreadCaseFileAiEngine.swift` (NEW)
3. `apple/Sources/PlumeReaderKit/ThreadCaseFileAiL10n.swift` (NEW)
4. `apple/Sources/PlumeReaderKit/ThreadCaseFileEngine+AiBrief.swift` (NEW)
5. `apple/Sources/PlumeReaderUI/Views/ThreadCaseFileSheetView.swift` (MODIFY — minimal wiring only!)
6. `apple/Sources/PlumeReaderUI/Views/ThreadCaseFileSheetView+AiBrief.swift` (NEW)
7. `apple/Sources/PlumeReaderUI/Views/ThreadCaseFileAiBriefDrawerView.swift` (NEW)
8. `apple/Sources/PlumeReaderUI/Views/ThreadCaseFileAiHandoffSheetView.swift` (NEW)

## Implementation Checklist

### 1. `PlumeReaderKit` Pure Domain Layer
- **`ThreadCaseFileAiModels.swift`**:
  - Define `public` `Sendable`, `Codable`, `Equatable` types:
    - `ThreadCaseFileAiAudience` (`executiveHandoff`, `legalAudit`, `vendorDispute`, `projectSignoff`)
    - `ThreadCaseFileAiDecision` (`id`, `messageIndex`, `speaker`, `summary`, `impact`)
    - `ThreadCaseFileAiCommitment` (`id`, `owner`, `obligation`, `deadlineOrAmount`, `messageIndex`)
    - `ThreadCaseFileAiRisk` (`id`, `severity`, `detail`)
    - `ThreadCaseFileAiStance` (`id`, `participant`, `stance`)
    - `ThreadCaseFileAiFactCheck` (`validCitations`, `invalidCitations`, `verifiedFigures`, `unmatchedFigures`, `isHealthy`)
    - `ThreadCaseFileAiBrief` (`audience`, `targetLanguage`, `headline`, `executiveSummary`, `decisions`, `commitments`, `openRisks`, `participantStances`, `factCheck`, `wasPiiRedacted`, `generatedAtTs`, `isDemoFallback`)
    - `ThreadCaseFileAiSecondaryBrief` (`languageCode`, `headline`, `executiveSummary`) — used for side-by-side bilingual cover injection.
    - `ThreadCaseFileHandoffIntent` (`executiveBriefing`, `legalEscalation`, `clientSignoff`, `vendorAuditFollowup`)
    - `ThreadCaseFileHandoffTone` (`formal`, `concise`, `diplomatic`)
    - `ThreadCaseFileHandoffDraft` (`subject`, `body`, `backTranslation`, `targetLanguage`, `intent`, `tone`, `factCheck`, `isDemoFallback`)
    - `ThreadCaseFileAiCacheEnvelope` & `ThreadCaseFileTurnsCacheEnvelope`.
- **`ThreadCaseFileAiEngine.swift`**:
  - Build compact thread digest strictly from `document.entries` (so `options.redactPII` is automatically respected before any AI call), capping <= 20 messages / <= 10,000 chars.
  - Deterministic FNV-1a 64-bit hash & cache keys (`casefile_ai_brief:...` and `casefile_ai_turns:...`) with 24-hour TTL.
  - Responses API prompt builders (`buildBriefPrompt(...)`, `buildHandoffPrompt(...)`) with `TranslationGlossaryEntry` rules and strict JSON output format.
  - Fault-tolerant JSON parser stripping markdown code fences / reasoning tags, plus deterministic local heuristic fallback when AI is unavailable.
  - `[SEG N]` batch encoder/decoder (`encodeTurnsForTranslation`, `decodeTranslatedTurns`) for translating selected thread turns via `aiTranslateText`, with single-segment safety handling.
  - Citation & Numeric Fact Guard (`verifyBriefFacts(brief:entries:)`) validating `[#N]` bounds (`1...entries.count`) and matching monetary/date tokens against source entry bodies.
  - Rich `--demo` offline fixtures (`demoBrief(...)`, `demoSecondaryBrief(...)`, `demoTranslatedTurns(...)`, `demoHandoffDraft(...)`) covering EN and ZH-Hans cleanly.
- **`ThreadCaseFileAiL10n.swift`**:
  - Complete `en` and `zh-Hans` localization tables with 100% matching key sets and `string(_:localeCode:)` / `format(_:localeCode:_:)` helpers.
- **`ThreadCaseFileEngine+AiBrief.swift`**:
  - Inspect `ThreadCaseFileEngine.swift`'s HTML output structure (especially `<body>`, `.cover`, `.entry` / message markers) so injection works deterministically and cleanly!
  - Implement `injectAiIntoHTML(baseHTML:entries:brief:secondaryBrief:translatedTurnsByMessageId:includeBrief:includeTranslations:localeCode:)`:
    - Escapes EVERY AI string with `ThreadCaseFileEngine.escapeHTML(...)`.
    - Injects a print-ready light-paper `.ai-exec-brief` section (monolingual or 2-column side-by-side bilingual cover when `secondaryBrief != nil`) right after cover/header (or at top of `<main>` / `<body>`) with clean `@media print` CSS rules (`break-inside: avoid`).
    - When `includeTranslations == true`, injects styled `.ai-turn-translation` callout blocks for translated entries cleanly into the HTML document.
  - Implement `buildAugmentedMarkdown(document:brief:secondaryBrief:translatedTurnsByMessageId:includeBrief:includeTranslations:localeCode:)` returning enriched Markdown with AI Executive Brief + bilingual turn translations.

### 2. `PlumeReaderUI` Views & Wiring
- **`ThreadCaseFileSheetView.swift`** (currently 702 lines — keep changes compact, <= 35 lines!):
  - Change needed `private` members (`options`, `selectedMessages`, `document`, `localeCode`, `isDemoActive`, `palette`, `reduceMotion`, `dismiss`, `showFeedback`) to `internal` so `+AiBrief.swift` compiles cleanly.
  - Add compact `@State` hooks (`showAiBriefDrawer`, `aiAudience`, `aiTargetLanguage`, `includeAiBriefInExport`, `includeBilingualCover`, `includeAiTurnsInExport`, `aiBrief`, `aiSecondaryBrief`, `aiTranslatedTurns`, `isRunningAiBrief`, `isTranslatingTurns`, `aiBriefError`, `aiTask`, `showAiHandoffSheet`).
  - Place `aiBriefHeaderButton` in `headerBar`, `aiBriefDrawerSlot` above the main split/preview area, cancel `aiTask` in `onDisappear`, attach `.sheet(isPresented: $showAiHandoffSheet)` for `ThreadCaseFileAiHandoffSheetView`, and route preview/PDF/Print/Copy-Markdown through `effectiveExportHTML` / `effectiveExportMarkdown` defined in `+AiBrief.swift`.
- **`ThreadCaseFileSheetView+AiBrief.swift`**:
  - Implement `effectiveExportHTML` and `effectiveExportMarkdown` calling `ThreadCaseFileEngine.injectAiIntoHTML` / `buildAugmentedMarkdown`.
  - Implement `runAiCaseBrief(forceRefresh:)` and `runAiTranslateTurns(forceRefresh:)` using `TranslationGlossaryStore.shared`, SQLite KV cache (`translationCacheGet` / `translationCacheSet`), Responses API via `store.client.aiDraftReply(messageId: anchorId, ...)` (with `aiTranslateText` fallback if anchor unavailable), optional secondary-language bilingual cover translation (`aiTranslateText`), and rich `--demo` offline behavior.
- **`ThreadCaseFileAiBriefDrawerView.swift`**:
  - Plume Atelier collapsible panel (compact height so preview stays visible) with audience chips, target language menu (7 languages), switches for **"Embed Brief in PDF/MD"**, **"Bilingual Cover"**, and **"Translate Turns Inline"**, tabbed/compact sections for Summary / Decisions / Commitments / Risks & Stances, PII-redacted badge, Fact Guard pill, **"Draft Handoff Email"** CTA, and disabled-AI Settings CTA.
- **`ThreadCaseFileAiHandoffSheetView.swift`**:
  - 740x560 modal studio with intent/tone/language selectors, Responses API generation + automatic back-translation verification (`aiTranslateText`), Fact Guard status badge, editable Subject & Body, Copy Draft, and **Open in Compose** (`store.prepareNewCompose()` + populate draft fields + `openWindow(id: "compose")`).

## Verification (Zero-Compile Mode)
- Read `ThreadCaseFileEngine.swift` (HTML rendering part) and `ThreadCaseFileSheetView.swift` (preview/export part) before coding so HTML injection markers and `AppStore` compose APIs match 100%.
- Verify every modified/created file is <= 800 lines via `wc -l` (`ThreadCaseFileSheetView.swift` <= 745 lines).
- Verify 100% key parity between `en` and `zh-Hans` in `ThreadCaseFileAiL10n.swift`.
- **Do NOT** run `swift build`, `swift test`, `cargo check`, or `scripts/check-file-lines.sh`.
