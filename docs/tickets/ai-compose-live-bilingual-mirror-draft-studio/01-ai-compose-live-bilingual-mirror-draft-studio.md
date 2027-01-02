# Ticket: ai-compose-live-bilingual-mirror-draft-studio-01

## Objective
Build the **Compose Live Bilingual Mirror-Draft & Paragraph-Lock Studio** in `PlumeComposeKit`, `PlumeComposeUI`, and mount its trigger in `ComposeWindowView+Toolbar.swift`.

## Fast Zero-Compile Mode Notice (STRICT)
- **DO NOT write unit tests**.
- **DO NOT run** `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Produce clean, compiling Swift 6 production code, keep every file **≤ 800 lines**, ensure 100% EN/ZH localization parity, zero third-party dependencies, and rich `--demo` fallback behavior.

## Owned Paths (Do Not Edit Outside These Paths)
- `apple/Sources/PlumeComposeKit/ComposeLiveMirrorModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeLiveMirrorL10n.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeLiveMirrorEngine.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeLiveMirrorButtonView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeLiveMirrorParagraphRowView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeLiveMirrorStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift`

## Implementation Tasks

### 1. Models & Session State (`PlumeComposeKit/ComposeLiveMirrorModels.swift`)
- Define `ComposeMirrorRegister` (`businessNeutral`, `executiveConcise`, `warmCollaborative`, `formalDiplomatic`), `ComposeMirrorApplyMode` (`targetOnly`, `bilingualStacked`, `bilingualInterleaved`), `ComposeMirrorParagraphState` (`idle`, `synced`, `dirty`, `translating`, `locked`, `manualOverride`, `error`).
- Define `ComposeMirrorParagraph`: `id: UUID`, `index: Int`, `sourceText: String`, `targetText: String`, `lastSyncedSourceHash: String?`, `isLocked: Bool`, `isManuallyEdited: Bool`, `isTranslating: Bool`, `errorMessage: String?`, `factWarnings: [String]`, `matchedGlossaryTerms: [String]`, `missingGlossaryTerms: [String]`.
- Define `ComposeMirrorSessionSnapshot`: `sessionId: UUID`, `targetLanguage: TranslationTargetLanguage`, `register: ComposeMirrorRegister`, `syncSubject: Bool`, `autoSyncEnabled: Bool`, `sourceSubject: String`, `targetSubject: String`, `lastSyncedSubjectHash: String?`, `paragraphs: [ComposeMirrorParagraph]`, `lastSyncedAt: Date?`.
- Provide `@MainActor public final class ComposeLiveMirrorSessionCache` (`static let shared`) caching snapshots per compose `sessionId` (bounded to last 8 compose sessions).

### 2. Localization (`PlumeComposeKit/ComposeLiveMirrorL10n.swift`)
- Complete symmetric EN (`en`) and Simplified Chinese (`zh-Hans`) tables covering button labels, tooltips, studio header, register titles, paragraph badges (`Synced`, `Dirty`, `Locked`, `Manual`, `Syncing`), fact-guard warnings, glossary badges, apply modes, empty states, and status hints.

### 3. Engine (`PlumeComposeKit/ComposeLiveMirrorEngine.swift`)
- `splitIntoParagraphs(_ text: String) -> [String]` preserving paragraph structure cleanly.
- `contentHash(_ text: String) -> String` (normalized trimmed whitespace hash for dirty detection).
- `seedSession(sessionId: UUID, subject: String, body: String, suggestedTarget: TranslationTargetLanguage, localeCode: String, isDemo: Bool) -> ComposeMirrorSessionSnapshot`: restores cached session if present and unchanged, or seeds from current compose draft (or realistic multilingual business email demo paragraphs when `body` is empty in demo mode).
- `buildDirtySyncPrompt(...) -> (system: String, user: String)`:
  - Packages ONLY unlocked dirty paragraphs (and dirty subject if `syncSubject`) with explicit `[SUBJ]` / `[SEG N]` delimiters.
  - Injects enabled `TranslationGlossaryStore.shared` term rules and register instructions so the Responses API / Chat Completions model returns clean `[SUBJ]` / `[SEG N]` aligned output without extra chatter.
- `parseSegmentedResponse(_ raw: String, expectedIndices: [Int]) -> (subject: String?, segments: [Int: String])` with resilient fallback when markers are slightly varied.
- `auditParagraphFidelity(source: String, target: String, glossary: [TranslationGlossaryEntry]) -> (factWarnings: [String], matchedTerms: [String], missingTerms: [String])`:
  - Extracts numeric tokens (amounts, percentages, dates, counts) from source and flags any missing numeric tokens in target.
  - Checks active glossary source terms present in `source` against `target`.
- `composeFinalBody(paragraphs: [ComposeMirrorParagraph], mode: ComposeMirrorApplyMode, localeCode: String) -> String` and `composeBilingualMarkdown(...) -> String`.
- `demoTranslate(subject: String?, segments: [(Int, String)], target: TranslationTargetLanguage, register: ComposeMirrorRegister) -> (subject: String?, segments: [Int: String])`: deterministic realistic translations for `--demo` mode when no live AI API is configured.

### 4. SwiftUI Views (`PlumeComposeUI` & `ComposeWindowView+Toolbar.swift`)
- `ComposeLiveMirrorButtonView.swift`:
  - Compact Atelier toolbar button (`rectangle.split.2x1` + badge when mirror session has active locked/dirty paragraphs) opening `ComposeLiveMirrorStudioSheetView` via `.sheet`.
  - Passes `store: AppStore`, `onDraftMutated: () -> Void`.
- `ComposeLiveMirrorParagraphRowView.swift`:
  - Renders a single aligned paragraph pair (`P1`, `P2`...) side-by-side:
    - Header strip: paragraph index pill, sync status pill, glossary hit pills, numeric fact warning badge (if any), and compact action buttons (`Re-translate`, `Lock/Unlock`, `Delete`).
    - Left native `TextEditor` (editing marks paragraph dirty and schedules optional auto-sync debounce).
    - Right target `TextEditor` (editing sets `isManuallyEdited = true` and prompts/enables lock protection).
- `ComposeLiveMirrorStudioSheetView.swift`:
  - Header bar: title, target language menu, register menu, `Auto-Sync` toggle, `Sync Subject` toggle, live fidelity summary pills (Glossary hits, Fact-Guard status, Dirty count), primary **"Sync Dirty (N)"** button (calls `store.client.aiCompleteText(system:user:scenario: "compose")` when AI is enabled, or demo fallback in `--demo`).
  - Synced Subject split row (when `syncSubject` is on).
  - Scrollable list of `ComposeLiveMirrorParagraphRowView` + "+ Add Paragraph" button.
  - Footer action bar: Apply mode picker (`Target Only` / `Bilingual Stacked` / `Interleaved`), **"Copy Markdown"** button, and primary **"Apply to Draft"** button writing back into `store.composeState.subject` & `store.composeState.body` and invoking `onDraftMutated()`.
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift`:
  - Add `ComposeLiveMirrorButtonView(store: store, onDraftMutated: { draftSaved = false; scheduleDraftAutosave() })` cleanly in `secondaryActionButtons(tier:)` (currently 544 lines, will stay ~554 lines ≤ 800).

## Acceptance Criteria
1. All new Swift files compile cleanly with explicit imports (`import PlumeModels`, `import PlumeAppCore`, `import PlumeComposeKit`, `import PlumeComposeUI`), zero third-party dependencies, and every file ≤ 800 lines.
2. Editing a single native paragraph marks ONLY that paragraph dirty; locked target paragraphs are preserved verbatim during "Sync Dirty".
3. Real AI mode invokes `ai.complete_text` (`scenario: "compose"`) with glossary injection; `--demo` mode provides instant realistic multilingual mirror drafting without errors.
4. Both EN and ZH-Hans locales render cleanly without truncation or missing keys.
