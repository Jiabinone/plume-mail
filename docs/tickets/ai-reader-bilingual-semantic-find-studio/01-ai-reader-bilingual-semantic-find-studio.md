# Ticket: ai-reader-bilingual-semantic-find-studio-01

## Objective
Implement **Reader Cross-Language AI Semantic Find & Bilingual Passage Decoder Studio** per `docs/specs/ai-reader-bilingual-semantic-find-studio.md`.

## Fast-Dev Mode Constraints (MANDATORY)
- **Non-QA round — DO NOT write unit tests and DO NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.**
- Focus on clean, strictly compilable Swift 6 production code (`Sendable`, `@MainActor`, explicit imports, no `@_exported import`, `public` in `PlumeReaderKit`, `package` in `PlumeAppCore`/`PlumeReaderUI`).
- Keep every created and modified file **≤ 800 lines** (`MessageDetailView.swift` is currently 747 lines—add ≤ 8 lines; `EmailWebView.swift` is currently 677 lines—add ≤ 20 lines and put JS highlight logic in `EmailWebView+SemanticHighlight.swift`).
- Maintain 100% EN (`en`) & ZH (`zh-Hans`) localization parity and rich `--demo` offline fixtures. Never hardcode any API key.

## Owned Paths
- `apple/Sources/PlumeReaderKit/ReaderSemanticFindModels.swift` (new)
- `apple/Sources/PlumeReaderKit/ReaderSemanticFindL10n.swift` (new)
- `apple/Sources/PlumeReaderKit/ReaderSemanticFindEngine.swift` (new)
- `apple/Sources/PlumeAppCore/Views/EmailWebView.swift` (edit — minimal)
- `apple/Sources/PlumeAppCore/Views/EmailWebView+SemanticHighlight.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/ReaderSemanticFindPopoverView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/ReaderSemanticFindStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift` (edit — minimal)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Outline.swift` (edit — minimal)
- `apple/Sources/PlumeApp/Views/MessageDetailView+SemanticFind.swift` (new)
- `docs/specs/ai-reader-bilingual-semantic-find-studio.md`
- `docs/tickets/ai-reader-bilingual-semantic-find-studio/01-ai-reader-bilingual-semantic-find-studio.md`

## Implementation Checklist
1. **`PlumeReaderKit` domain layer**:
   - Create `ReaderSemanticFindModels.swift` with `Sendable`/`Equatable`/`Identifiable` models (`ReaderPassageSegment`, `ReaderSemanticMatchKind`, `ReaderSemanticFactItem`, `ReaderSemanticFindHit`, `ReaderSemanticFindReport`, `ReaderSemanticQueryPreset`).
   - Create `ReaderSemanticFindL10n.swift` with complete EN/ZH strings and format helpers.
   - Create `ReaderSemanticFindEngine.swift`:
     - Paragraph extraction from HTML/plain text (`extractPassages`);
     - Fast local pre-scan (`localPreScan`);
     - Prompt builder (`buildPrompt`) injecting active glossary terms and requiring verbatim `sourceQuote` strings from indexed passages;
     - Tolerant JSON parser + quote validation + deterministic number/date/currency preservation guard (`parseResponse`);
     - Rich deterministic `--demo` generator (`demoReport`) supporting preset & custom Chinese/English queries across demo emails.
2. **`PlumeAppCore` safe WebView highlight bridge**:
   - Add `package var highlightPassageQuote: (quote: String, nonce: Int)? = nil` to `EmailWebView.swift` (keep default `nil` so no other call sites break) and track `lastHighlightPassageNonce` + `semanticHighlightTask` on `Coordinator`.
   - Implement `EmailWebView+SemanticHighlight.swift` executing read-only/DOM-class-only highlighting in `WKContentWorld.defaultClient` (email JS remains disabled), scrolling the matched block into view smoothly (respecting `reduceMotion`) and clearing the highlight ring after 2.4s.
3. **`PlumeReaderUI` Popover & Full Studio Sheet**:
   - Create `ReaderSemanticFindPopoverView.swift`: query text field, target language picker, 5 preset chips, live AI call via `store.client.aiCompleteText(..., scenario: "translation", responseFormat: "json", glossary: ...)`, bilingual direct answer card, ranked hit cards with Jump & Highlight, Copy Bilingual, and Open Studio actions.
   - Create `ReaderSemanticFindStudioSheetView.swift`: full 2-pane studio with query history, side-by-side Original vs Translated excerpt, "Why It Matches", Fact-Guard verification table, one-click **"Lock Term to Glossary"** (`TranslationGlossaryStore`), Jump in Email, Copy Bilingual Citation, and **"Quote & Reply in Sender's Language"** callback.
4. **`PlumeApp` wiring**:
   - In `MessageDetailView.swift`, add `@State var semanticFindScrollTarget: (quote: String, nonce: Int)? = nil` and pass `highlightPassageQuote: semanticFindScrollTarget` to both `EmailWebView` instances (also reset nonce/state on message change if needed via `MessageDetailView+SemanticFind.swift`).
   - In `MessageDetailView+Outline.swift`, display `readerSemanticFindCapsule(detail, showingHtmlBody: showingHtmlBody, effectiveHtml: effectiveHtml)` in `readerOutlineStrip` whenever `detail` has readable content.
   - In `MessageDetailView+SemanticFind.swift`, implement the capsule trigger (holding its own `@State` inside a dedicated wrapper view so `MessageDetailView.swift` stays lean!), popover + full studio sheet presentation, WebView jump trigger, and quote-reply handoff to Compose.

## Verification & Done Definition (Manual Static Audit Only in Fast-Dev Mode)
- Double-check all imports, `public`/`package` access levels, `Sendable` conformance, and SwiftUI `PlumePalette` / `PlumeTypography` / `PlumeMetrics` usage.
- Verify every created/edited file is ≤ 800 lines and EN/ZH key sets match 100%.
- Confirm zero real API keys, zero third-party packages, and full `--demo` usability.
