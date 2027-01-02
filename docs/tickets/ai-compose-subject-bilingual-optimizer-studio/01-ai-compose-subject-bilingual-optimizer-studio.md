# Ticket: Compose Subject Line AI Bilingual Optimizer & Cross-Cultural A/B Studio

## Objective
Implement the Compose Subject Line AI Bilingual Optimizer & Cross-Cultural A/B Studio as specified in `docs/specs/ai-compose-subject-bilingual-optimizer-studio.md`.

## Strict Execution Mode (Fast Zero-Compile Dev Round)
- **DO NOT write unit tests** in this round.
- **DO NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`** in this round (batch compilation & QA happen on the dedicated QA round).
- Focus 100% on writing clean, Swift 6 (`Sendable` + `package` access) compilable production code, keeping every file strictly `<= 800` lines, maintaining complete EN/ZH localization parity, and providing high-craft `--demo` support.

## Owned Paths (Do NOT touch files outside this list)
- `apple/Sources/PlumeComposeKit/ComposeSubjectAiModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeSubjectAiL10n.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeSubjectAiEngine.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeSubjectAiButtonView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeSubjectAiStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Header.swift` (edit — add compact trigger in Subject header row, keep total file <= 780 lines)

## Implementation Steps
1. **`PlumeComposeKit/ComposeSubjectAiModels.swift`**:
   - Define `Sendable`, `Equatable`, `Identifiable` structs/enums (`ComposeSubjectStrategy`, `ComposeSubjectLengthBand`, `ComposeSubjectFactCheck`, `ComposeSubjectCandidate`, `ComposeSubjectAiReport`, `ComposeSubjectQuickHint`).
2. **`PlumeComposeKit/ComposeSubjectAiL10n.swift`**:
   - Add complete EN and `zh-Hans` strings for trigger pill, sheet header, strategy titles, length bands, spam warnings, fact-lock labels, quick hints, empty/error states, and buttons.
3. **`PlumeComposeKit/ComposeSubjectAiEngine.swift`**:
   - Implement `auditSubject(_:body:localeCode:)` for character count, mobile truncation classification (`<= 52`, `53...70`, `> 70`), ALL-CAPS / repeated-punctuation / spam-word detection, and body fact extraction (numbers, currencies, ISO/calendar dates, `#ID`/`INV-`/`PO-` tokens).
   - Implement `buildSystemPrompt` & `buildUserPrompt` incorporating active `TranslationGlossaryParam` rules, target language, optional bilingual dual-line format, recipient hints, and custom user hint.
   - Implement resilient JSON parsing (`parseAiResponse`) that strips markdown code fences, normalizes missing fields, and runs local fact-lock + glossary-hit checks on every candidate.
   - Implement `buildDemoReport(...)` producing 4 realistic contextual candidates (Executive, Action & Deadline, Warm Collaborative, Bilingual Dual-Line) adapted to the current body/subject or a crisp cross-border demo sample when body is empty in `--demo` mode.
4. **`PlumeComposeUI/Views/ComposeSubjectAiButtonView.swift`**:
   - Create a lightweight `package struct ComposeSubjectAiButtonView: View` with compact Atelier pill styling (`sparkles` icon + short label), optional inline Undo button when `previousSubject` was replaced, and `.sheet(isPresented: $showStudio)` presenting `ComposeSubjectAiStudioSheetView`.
5. **`PlumeComposeUI/Views/ComposeSubjectAiStudioSheetView.swift`**:
   - Build a clean, refined macOS sheet (760x560) with:
     - Top bar: Target language picker (`TranslationTargetLanguage`), Bilingual Dual-Line toggle, and Regenerate button.
     - Current Subject Audit bar: current length badge, clarity/spam indicators, and Restore Previous Subject button when available.
     - Refinement Hint bar: text field + 4 quick hint chips (`Highlight Deadline`, `Softer Culture`, `Ultra-Short`, `Executive CC`).
     - Scrollable 4-variant A/B cards: strategy badge, copyable generated subject, native-language back-translation block, cultural note, mobile-length pill, fact-lock badge, glossary-hit pills, Copy button, and **Apply Subject** button.
   - Wire real AI calls via `store.client.aiCompleteText(system:prompt:scenario: "compose_polish", outputLanguage: ..., responseFormat: "json", glossary: glossaryParams)` with graceful error handling and `--demo` fallback when `!store.settings.ai.enabled && isDemoMode`.
6. **`PlumeApp/Views/ComposeWindowView+Header.swift`**:
   - In `headerRow(label: store.l("compose.subject"))`, wrap the subject `ZStack` and `ComposeSubjectAiButtonView` in an `HStack(spacing: PlumeMetrics.space2)` (~12 lines added; verify total lines remain well below 800).

## Done Criteria
- Subject row displays a crisp, non-crowding AI Subject trigger in both light and dark modes (EN & ZH).
- Clicking opens the Studio, generates 4 bilingual/cross-cultural variants via real `ai.complete_text` (or deterministic `--demo` candidates), displays back-translations, mobile length, spam risk, and fact-lock parity, and applies/restores the subject cleanly.
- Zero changes outside `owned_paths`, zero real API keys, zero third-party packages.
