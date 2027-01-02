# Ticket: ai-reader-subtext-and-cultural-intent-xray-studio-01

## Objective
Build the **Reader Cross-Language Subtext, Cultural Pragmatics & Hidden Intent X-Ray Studio** in `PlumeReaderKit`, `PlumeReaderUI`, and mount its trigger cleanly in `MessageDetailView+Toolbar.swift`.

## Fast Zero-Compile Mode Notice (STRICT)
- **DO NOT write unit tests**.
- **DO NOT run** `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Write clean, compiling Swift 6 production code, keep every file **≤ 800 lines**, maintain 100% EN/ZH localization parity, zero third-party dependencies, and rich `--demo` fixtures.

## Owned Paths (Do Not Edit Outside These Paths)
- `apple/Sources/PlumeReaderKit/SubtextIntentXrayModels.swift` (new)
- `apple/Sources/PlumeReaderKit/SubtextIntentXrayL10n.swift` (new)
- `apple/Sources/PlumeReaderKit/SubtextIntentXrayEngine.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/SubtextIntentXrayButtonView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/SubtextIntentXraySignalsSectionView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/SubtextIntentXrayStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Toolbar.swift`

## Implementation Tasks

### 1. Models & Session Cache (`PlumeReaderKit/SubtextIntentXrayModels.swift`)
- Define:
  - `SubtextToneCategory`: `calmConstructive`, `warmCollaborative`, `guardedCautious`, `firmEscalating`, `politeDecline`, `urgentBlunt`
  - `SubtextDirectnessStyle`: `highContextIndirect`, `balancedProfessional`, `lowContextDirect`
  - `SubtextSignalKind`: `softNo`, `hiddenUrgency`, `powerBoundary`, `politeHedge`, `sincerePraise`, `riskWarning`, `directNormal`
  - `SubtextSignalItem`: `id: UUID`, `quotedPhrase: String`, `literalMeaning: String`, `pragmaticSubtext: String`, `signalKind: SubtextSignalKind`
  - `SubtextMisreadingTrap`: `id: UUID`, `trapTitle: String`, `whyMisread: String`, `realityCheck: String`
  - `SubtextReplyBlueprint`: `id: UUID`, `strategyTitle: String`, `toneTag: String`, `targetLanguageCode: String`, `targetReplyBody: String`, `nativeBackTranslation: String`, `whyItWorks: String`
  - `SubtextIntentXrayReport`: `messageId: String`, `outputLocaleCode: String`, `detectedSourceLanguage: String`, `culturalNormLabel: String`, `tone: SubtextToneCategory`, `directness: SubtextDirectnessStyle`, `urgencyScore: Int` (`0...100`), `executiveVerdict: String`, `signals: [SubtextSignalItem]`, `hiddenAsks: [String]`, `misreadingTraps: [SubtextMisreadingTrap]`, `replyBlueprints: [SubtextReplyBlueprint]`, `isAiGenerated: Bool`, `generatedAt: Date`.
- Add `@MainActor public final class SubtextIntentXrayCache` (`static let shared`) caching up to 32 reports keyed by `"\(messageId)|\(outputLocaleCode)"`.

### 2. Localization (`PlumeReaderKit/SubtextIntentXrayL10n.swift`)
- Complete symmetric EN (`en`) and Simplified Chinese (`zh-Hans`) dictionary covering toolbar button tooltip/accessibility, studio title, all enum localized titles, section headings (`Between the Lines`, `Hidden Asks & Implicit Deadlines`, `Cross-Cultural Misreading Traps`, `Calibrated Cross-Language Replies`), urgency labels, copy/reply actions, and loading/error/demo status messages.

### 3. Engine (`PlumeReaderKit/SubtextIntentXrayEngine.swift`)
- `detectLocalCueCount(in detail: MessageDetail) -> Int`: fast zero-allocation heuristic scanning common cross-cultural pragmatic phrases (EN hedging/escalation, JA keigo softeners, DE direct markers, ZH diplomatic cues) to power the subtle indicator dot on the toolbar button.
- `buildPrompt(for detail: MessageDetail, outputLocaleCode: String, glossary: [TranslationGlossaryEntry]) -> (system: String, user: String)`:
  - Builds a crisp system + user prompt instructing the model to return ONLY a structured JSON object matching `SubtextIntentXrayReport` fields (`detected_source_language`, `cultural_norm_label`, `tone`, `directness`, `urgency_score`, `executive_verdict`, `signals`, `hidden_asks`, `misreading_traps`, `reply_blueprints`), with all analysis prose in `outputLocaleCode` and `target_reply_body` in the sender's language while honoring active glossary terms.
- `parseAiResponse(_ raw: String, messageId: String, outputLocaleCode: String) -> SubtextIntentXrayReport?`: strips markdown code fences, extracts first `{...}` JSON block, decodes robustly with safe defaults and clamped `urgencyScore` (`0...100`).
- `heuristicFallbackReport(for detail: MessageDetail, outputLocaleCode: String, isDemo: Bool) -> SubtextIntentXrayReport`:
  - Produces a genuinely insightful, message-grounded report referencing actual sender/subject/body sentences (and rich multi-cultural `--demo` fixtures for EN/JA/DE/ZH emails) when AI is not configured or returns non-JSON.

### 4. SwiftUI Views (`PlumeReaderUI` & `MessageDetailView+Toolbar.swift`)
- `SubtextIntentXrayButtonView.swift`:
  - Compact `PlumeIconButton` (`waveform.and.magnifyingglass` or `eye.trianglebadge.exclamationmark` / `sparkle.magnifyingglass`) with subtle active/cue dot when cached or pragmatic cues detected.
  - Opens `SubtextIntentXrayStudioSheetView` via `.sheet`, taking `store: AppStore`, `detail: MessageDetail`, `onOpenCompose: () -> Void`.
- `SubtextIntentXraySignalsSectionView.swift`:
  - Renders the "Between the Lines" signal cards cleanly: verbatim quoted phrase strip (monospace/serif italic), color-coded signal badge, side-by-side/stacked **Literal Surface** vs **Real Subtext** callout.
- `SubtextIntentXrayStudioSheetView.swift`:
  - On appear, restores cached report or auto-runs analysis (`store.client.aiCompleteText(system:user:scenario: "analysis")` when `store.settings.ai.enabled` and not blocked; otherwise uses `heuristicFallbackReport` in `--demo` or shows clear CTA/fallback).
  - Header: title, cultural norm & source language pills, AI vs Local Heuristic badge, **Re-Analyze** button, Close button.
  - Hero Verdict Card: Tone pill, Directness pill, Urgency score bar (`0–100`), and bold `executiveVerdict`.
  - `SubtextIntentXraySignalsSectionView`.
  - Balanced two-column row: **Hidden Asks & Implicit Deadlines** card + **Cross-Cultural Misreading Traps** card.
  - **Calibrated Cross-Language Replies** section: 3 strategy tabs/cards showing `targetReplyBody`, collapsible/inline `nativeBackTranslation`, `whyItWorks` tip, **Copy Reply**, and primary **"Open in Compose"** button (pre-populates reply draft in `store` and calls `onOpenCompose()`).
- `apple/Sources/PlumeApp/Views/MessageDetailView+Toolbar.swift`:
  - Mount `SubtextIntentXrayButtonView(store: store, detail: detail, onOpenCompose: { openWindow(id: "compose") })` cleanly inside `detailActionSharing(_ detail: MessageDetail)` right next to `BilingualPhrasebookButtonView` (file stays ~436 lines ≤ 800).

## Acceptance Criteria
1. All new and modified Swift files compile cleanly with explicit imports, zero third-party dependencies, and every file ≤ 800 lines.
2. Opening the Studio from the Reader toolbar runs live `ai.complete_text` (`scenario: "analysis"`) when AI is configured and degrades gracefully to rich local/demo analysis in `--demo` mode.
3. Clicking **"Open in Compose"** on any reply blueprint pre-fills a ready-to-send reply draft in the sender's language.
4. Full EN and ZH-Hans localization parity with crisp Atelier styling in light and dark modes.
