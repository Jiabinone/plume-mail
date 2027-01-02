# Ticket 01: Reader AI Bilingual Phrasebook, Idiom Coach & Expression Vault Studio

## Objective
Build Plume Mail's **Reader AI Bilingual Phrasebook, Idiom Coach & Expression Vault Studio** in `PlumeReaderKit` and `PlumeReaderUI`, mounted cleanly from `MessageDetailView+Toolbar.swift`, so cross-language users can mine reusable business idioms and diplomatic phrasing from any email via AI, inspect cultural register guidance and fill-in-the-blank templates, save favorites to a persistent local vault, insert directly into Reply/Compose, and export Markdown or Anki TSV study decks.

## Fast-Dev Mode Rules (STRICT)
- **DO NOT** write unit tests.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Deliver complete, cleanly structured, compilable production code with zero placeholders/stubs, zero third-party Swift packages, full EN/ZH L10n symmetry, rich `--demo` data, and every file strictly ≤ 800 lines.

## Owned Paths (Do NOT edit outside this list)
- `apple/Sources/PlumeReaderKit/BilingualPhrasebookModels.swift` (new)
- `apple/Sources/PlumeReaderKit/BilingualPhrasebookStore.swift` (new)
- `apple/Sources/PlumeReaderKit/BilingualPhrasebookEngine.swift` (new)
- `apple/Sources/PlumeReaderKit/BilingualPhrasebookL10n.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/BilingualPhrasebookButtonView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/BilingualPhrasebookStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Toolbar.swift`

## Implementation Plan

### 1. Models (`apple/Sources/PlumeReaderKit/BilingualPhrasebookModels.swift`)
- Define `Sendable`, `Codable`, `Equatable`, `Identifiable` types with `package` visibility:
  - `PhrasebookRegister: String, CaseIterable, Identifiable, Codable, Sendable`:
    - `.executive`, `.diplomatic`, `.negotiation`, `.technical`, `.warmFollowUp`, `.legalCaution`
    - Include `sfSymbol` and `localizedTitle(localeCode:)` helpers.
  - `BilingualPhraseEntry: Identifiable, Codable, Equatable, Sendable`:
    - `id: String`
    - `expression: String` (authentic foreign phrase / idiom)
    - `sourceLanguage: String` (e.g. `"EN"`, `"JA"`, `"DE"`, `"ZH"`)
    - `nativeTranslation: String` (natural equivalent in explanation language)
    - `nuanceExplanation: String` (subtext / pragmatic tone)
    - `usageGuidance: String` (when to use effectively)
    - `avoidWhen: String` (cultural or tone pitfall)
    - `reusableTemplate: String` (slot template e.g. `"Gentle nudge on [topic] ahead of [date]."`)
    - `exampleSentence: String`
    - `exampleTranslation: String`
    - `register: PhrasebookRegister`
    - `sourceSubject: String`
    - `sourceSender: String`
    - `savedAtTs: Int64`
    - `isFavorite: Bool`
  - `PhrasebookExtractionResult: Equatable, Sendable`:
    - `messageId: String`, `detectedLanguage: String`, `toneSummary: String`, `entries: [BilingualPhraseEntry]`, `usedDemoFallback: Bool`.
  - `PhrasebookStudioTab: String, CaseIterable, Identifiable, Sendable`: `.mineEmail`, `.vault`.

### 2. Persistent Vault Store (`apple/Sources/PlumeReaderKit/BilingualPhrasebookStore.swift`)
- `@Observable @MainActor package final class BilingualPhrasebookStore`:
  - `package static let shared = BilingualPhrasebookStore()`
  - `package var entries: [BilingualPhraseEntry] = []`
  - Demo-isolated persistence (`Application Support/PlumeMail/bilingual-phrasebook.json` for real mode; isolated in-memory curated demo expressions for `--demo` mode so real user data stays untouched).
  - `configureForMode(isDemo: Bool, localeCode: String)` seeding 5 authentic multilingual business expressions in demo mode (e.g., executive diplomatic pushback in EN, polite Japanese vendor follow-up `お手数をおかけしますが`, crisp contract hedge `"subject to mutual sign-off"`, warm escalation `"looping in leadership to unblock"`, formal Chinese closing `顺祝商祺`).
  - CRUD helpers: `save(_ entry: BilingualPhraseEntry)`, `isSaved(expression: String) -> Bool`, `toggleFavorite(id: String)`, `remove(id: String)`, `filteredEntries(query:register:favoritesOnly:)`.

### 3. AI Mining & Export Engine (`apple/Sources/PlumeReaderKit/BilingualPhrasebookEngine.swift`)
- `package enum BilingualPhrasebookEngine`:
  - `package static func extractPlainBody(from detail: MessageDetail) -> String`: clean plain text / HTML-stripped body truncated safely (~6,000 chars).
  - `package static func mineExpressions(from detail: MessageDetail, explanationLanguage: TranslationTargetLanguage, client: PlumeAPIClient, aiEnabled: Bool, isDemo: Bool, localeCode: String) async throws -> PhrasebookExtractionResult`:
    - When `aiEnabled`: calls `client.aiCompleteText(system: ..., prompt: ..., scenario: "analysis", outputLanguage: explanationLanguage.aiLanguageCode, responseFormat: "json")` with strict JSON schema requesting 4–6 authentic expressions, nuance, usage guidance, avoid-when warnings, reusable templates, examples, and register tags; strips markdown fences and decodes cleanly.
    - When `!aiEnabled && isDemo`: inspects the email subject/body and returns 4–5 contextually rich demo expressions + bilingual tone summary so `--demo` previews the full studio smoothly.
  - `package static func exportMarkdown(entries: [BilingualPhraseEntry], localeCode: String) -> String`: clean formatted bilingual study sheet grouped with expression, translation, nuance, template, and example.
  - `package static func exportAnkiTsv(entries: [BilingualPhraseEntry]) -> String`: tab-separated `Front\tBack\tTags` flashcards (sanitizing tabs/newlines) ready for direct Anki import.

### 4. Symmetric Localization (`apple/Sources/PlumeReaderKit/BilingualPhrasebookL10n.swift`)
- Complete EN and ZH-Hans dictionary with `package static func string(_ key: String, localeCode: String) -> String` and `format(...)` covering toolbar tooltip, tab titles, register labels, card sections, save/saved states, filter pills, export actions, and empty/error states.

### 5. Reader Toolbar Trigger & Studio Sheet (`PlumeReaderUI`)
- Create `apple/Sources/PlumeReaderUI/Views/BilingualPhrasebookButtonView.swift`:
  - `@MainActor package struct BilingualPhrasebookButtonView: View` receiving `store: AppStore`, `detail: MessageDetail`, `onOpenCompose: () -> Void`.
  - Renders a compact `PlumeIconButton(systemImage: "text.book.closed", ...)` with an optional subtle accent dot when `BilingualPhrasebookStore.shared.entries` is non-empty.
  - Owns `@State private var showStudio = false` and presents `BilingualPhrasebookStudioSheetView` via `.sheet(isPresented: $showStudio)`.
- Create `apple/Sources/PlumeReaderUI/Views/BilingualPhrasebookStudioSheetView.swift`:
  - Clean 860×620 macOS Atelier sheet with header, 2-tab segmented switcher (`Extract from Email` / `My Phrasebook Vault (N)`), and footer bar.
  - **Tab 1 (`Mine Current Email`)**:
    - Controls bar with explanation language picker (`中文`, `English`, `日本語`, etc.) and **"Mine Expressions"** / **"Re-Analyze"** button (auto-triggers once on appear for the current message).
    - Tone summary banner describing the email's pragmatic style.
    - Scrollable cards for each extracted expression:
      - Expression headline + source language badge + register pill + **"Save / Saved"** button;
      - Native translation + nuance & usage guidance + subtle amber **"Avoid When"** caution row;
      - Copyable **Reusable Template** box;
      - Quick actions: **"Copy Expression"**, **"Copy Template"**, **"Insert in Reply"** (starts/opens reply compose with template inserted into `store.composeState.body` and invokes `onOpenCompose()`).
  - **Tab 2 (`My Phrasebook Vault`)**:
    - Search field, register filter pills (`All` + 6 registers), favorites-only star toggle, and export menu (**"Copy Markdown Study Sheet"**, **"Export Anki TSV…"** using `NSSavePanel`);
    - Scrollable vault cards with favorite toggle, copy template, **"Use in Compose"**, and remove button.

### 6. Mount in `apple/Sources/PlumeApp/Views/MessageDetailView+Toolbar.swift`
- Add `import PlumeReaderUI` if not already imported (verify top of file).
- In `detailActionSharing(_ detail: MessageDetail)`, mount `BilingualPhrasebookButtonView(store: store, detail: detail, onOpenCompose: { openWindow(id: "compose") })` right next to `DeepLinkCopyMenuButton` (keeping `MessageDetailView+Toolbar.swift` ~428 lines ≤ 800).

## Acceptance Criteria
1. Opening any email in the Reader (`--view unified_inbox`) and clicking the Phrasebook button in the Reader toolbar opens the 2-tab Bilingual Phrasebook & Idiom Coach studio cleanly.
2. Live AI (`ai.complete_text` via Responses API) and `--demo` mode both mine authentic bilingual idioms, nuances, cautions, and reusable templates, persist saved entries in the Expression Vault, insert templates into Compose/Reply, and export Markdown / Anki TSV.
3. All EN/ZH strings are symmetric; dark/light themes follow Atelier design tokens.
4. Every new and edited file stays strictly ≤ 800 lines with zero third-party packages.
