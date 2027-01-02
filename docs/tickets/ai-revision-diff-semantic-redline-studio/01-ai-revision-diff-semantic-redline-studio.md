# Ticket: AI Revision Diff Semantic Redline & Cross-Language Counter-Proposal Studio (`ai-revision-diff-semantic-redline-studio-01`)

## Objective
Implement the **AI Revision Diff Semantic Redline & Cross-Language Counter-Proposal Studio** per `docs/specs/ai-revision-diff-semantic-redline-studio.md`, upgrading `EmailRevisionDiffSheetView` with an AI semantic redline drawer (bilingual change translation, business/legal risk classification, click-to-jump hunk navigation) and a cross-language counter-proposal drafting sheet.

## Owned Paths (Exclusive — Do Not Touch Any Other Files)
- `apple/Sources/PlumeReaderKit/EmailRevisionAiModels.swift` (new)
- `apple/Sources/PlumeReaderKit/EmailRevisionAiEngine.swift` (new)
- `apple/Sources/PlumeReaderKit/EmailRevisionAiL10n.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/EmailRevisionAiRedlineDrawerView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/EmailRevisionAiCounterDraftSheetView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/EmailRevisionDiffSheetView+AiRedline.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/EmailRevisionDiffSheetView.swift` (minimal wiring, keep ≤ 630 lines)

## Implementation Checklist
1. **Models & L10n (`PlumeReaderKit`)**:
   - Create `EmailRevisionAiModels.swift` with `EmailRevisionChangeCategory`, `EmailRevisionRiskSeverity`, `EmailRevisionSemanticChange`, `EmailRevisionAiReport`, `EmailRevisionNegotiationStance`, `EmailRevisionCounterDraft`, and `EmailRevisionFactualToken` (`Sendable`, `Codable`).
   - Create `EmailRevisionAiL10n.swift` with 100% EN / ZH-Hans key symmetry.
2. **Engine (`PlumeReaderKit`)**:
   - Create `EmailRevisionAiEngine.swift` implementing:
     - `buildCompactDiffDigest(result:base:target:maxLines:)` serializing hunks with `#0`, `#1` indices within a safe prompt budget.
     - Language detection (`detectRevisionLanguage`), SQLite cache key/codec (`rev_diff_ai:<baseId>:<targetId>:<lang>:<glossaryFp>`).
     - Strict JSON prompt builders (`buildRedlinePrompt`, `buildCounterProposalPrompt`) incorporating active `TranslationGlossaryStore` entries.
     - Resilient JSON parsers (`parseRedlineResponse`, `parseCounterProposalResponse`) + automatic `resolveHunkIndex` matching against `EmailDiffResult`.
     - Deterministic numeric/currency/date preservation checker (`verifyFactualPreservation`) and Markdown redline memo exporter (`renderMarkdownRedlineMemo`).
     - Rich bilingual `--demo` fixtures (`demoRedlineReport`, `demoCounterProposal`) matching `EmailRevisionDiffEngine.buildDemoPair`, plus heuristic fallback (`heuristicFallbackReport`) when AI is disabled.
3. **UI Components (`PlumeReaderUI`)**:
   - Create `EmailRevisionAiRedlineDrawerView.swift`: Executive delta banner, severity filter pills, substantive change cards with bilingual original/translated excerpts, impact note, "Jump to Hunk" action, Copy Markdown Memo, and "Draft Counter-Proposal" CTA.
   - Create `EmailRevisionAiCounterDraftSheetView.swift`: Clause checkboxes (pre-selecting Critical/Watch items), negotiation stance & reply language controls, optional custom instruction, live `ai.draft_reply` generation (or `--demo` fixture), editable Subject/Body, Mother-Tongue Back-Translation card, factual check chips, Copy, and **"Open in Compose"** handoff (`openWindow(id: "compose")`).
   - Create `EmailRevisionDiffSheetView+AiRedline.swift`: Toolbar "AI Redline Brief" toggle button, target language picker, SQLite cache lookup/write (`store.client.getTranslationCache`/`setTranslationCache`), live `store.client.aiDraftReply` invocation, and hunk jump coordination with `activeHunkCursor` / `ScrollViewProxy`.
4. **Minimal Wiring**:
   - Add AI redline state, toolbar trigger, collapsible drawer slot, and counter-proposal `.sheet` presentation in `EmailRevisionDiffSheetView.swift` (clear/reload cached report cleanly when `baseMessageId`, `targetMessageId`, or `isViewingDemoPair` changes).

## Strict Fast-Dev Constraints (Zero-Compile Mode)
- **DO NOT** write unit test files or modify any test targets.
- **DO NOT** run `swift build`, `swift test`, `cargo check`, `cargo test`, or `scripts/check-file-lines.sh` in this non-verification round.
- Carefully self-verify Swift 6 concurrency (`Sendable`, `@MainActor`), imports (`PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeReaderKit`, `SwiftUI`), access levels (`public` in Kit, internal/`package` in UI), EN/ZH L10n symmetry, and every file ≤ 800 lines before committing.
- Never write any real API key or hardcoded secret anywhere.
