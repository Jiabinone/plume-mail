# Ticket 01: Compose Clarity & Reading Coach (`compose-clarity-and-reading-coach-01`)

## Objective
Add a 100% local, zero-latency Compose Clarity & Reading Coach pill and interactive popover to the Compose window so users get instant bilingual reading-time estimates, mobile subject-line fit checks, unresolved placeholder warnings, dense paragraph alerts, and one-click safe paragraph splitting.

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeModels/ComposeClarityEngine.swift` (new)
- `apple/Sources/PlumeModels/ComposeClarityL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeClarityPopoverView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeMarkdownToolbarView.swift` (modify)
- `apple/Sources/PlumeApp/Views/ComposeWindowView.swift` (modify — keep ≤ 800 lines)
- `apple/Tests/PlumeModelsTests/ComposeClarityEngineTests.swift` (new)
- `docs/specs/compose-clarity-and-reading-coach.md`
- `docs/tickets/compose-clarity-and-reading-coach/01-compose-clarity-and-reading-coach.md`

## Implementation Checklist
1. **Engine & Localization (`PlumeModels`)**:
   - Create `ComposeClarityEngine.swift`:
     - Types: `ComposeClarityGrade` (`.empty`, `.crisp`, `.attention`, `.blocker`), `ComposeSubjectFit` (`.empty`, `.concise`, `.moderate`, `.tooLong`), `ComposeClarityFindingKind` (`.unresolvedPlaceholder`, `.denseParagraph`, `.longSubject`, `.excessiveEmphasis`), `ComposeClarityFinding`, `ComposeClarityReport`.
     - `analyze(subject: String, body: String) -> ComposeClarityReport`:
       - Exclude trailing signature via `ComposeSignatureHelper.splitBodyAndSignature(body).editableBody` and quoted lines starting with `>`.
       - Compute accurate bilingual `wordCount`, `cjkCharCount`, `paragraphCount`, `estimatedReadSeconds` (`ceil((words / 220.0 + cjk / 380.0) * 60.0)`), `subjectFit`, `mobileSubjectPreview`, and `findings`.
     - `breakDenseParagraphs(in body: String) -> String`:
       - Preserve trailing signature block, markdown fenced code blocks, and list items; split dense prose paragraphs (>85 words or >180 CJK chars) at clean sentence endings into readable chunks.
   - Create `ComposeClarityL10n.swift`:
     - Complete `"en"` and `"zh-Hans"` dictionary with `string(_:localeCode:)` and `format(_:localeCode:_:)`.
2. **SwiftUI Pill & Popover (`PlumeApp`)**:
   - Create `ComposeClarityPopoverView.swift`:
     - `ComposeClarityPillButton`: compact capsule showing grade dot/icon + reading time / status text, presenting `ComposeClarityPopoverView` on click.
     - `ComposeClarityPopoverView`: 320pt popover with reading metrics strip, mobile subject preview bar (`charCount / 45`), findings cards, and one-click **"Break Long Paragraphs"** button + instant **"Undo"** support.
   - Wire into `ComposeMarkdownToolbarView.swift`:
     - Accept optional `clarityReport: ComposeClarityReport? = nil`, `onAutoBreakParagraphs: (() -> Void)? = nil`, `canUndoAutoBreak: Bool = false`, `onUndoAutoBreak: (() -> Void)? = nil` and render `ComposeClarityPillButton` cleanly on the trailing side (works in both Plain and Markdown modes).
   - Wire into `ComposeWindowView.swift`:
     - Compute `ComposeClarityEngine.analyze(subject: store.composeState.subject, body: store.composeState.body)` and pass `onAutoBreakParagraphs` + single-step undo snapshot state into `ComposeMarkdownToolbarView`.
3. **Tests (`PlumeModelsTests`)**:
   - Create `ComposeClarityEngineTests.swift`:
     - Test empty draft, crisp EN draft, crisp ZH draft, mixed EN/ZH reading time, signature & quote exclusion, placeholder detection (`[TODO]`, `{{client}}`, `待补充`), dense paragraph detection & `breakDenseParagraphs` signature preservation, subject mobile fit tiers, and EN/ZH localization parity.
   - Run `swift test --package-path apple --disable-xctest --filter ComposeClarityEngineTests` and `bash scripts/check-file-lines.sh`.

## Acceptance Criteria
- Compose window displays the Clarity & Reading Coach pill in both Plain and Markdown modes without clipping or crowding the footer toolbar.
- Clicking the pill opens the popover with accurate metrics, subject preview, findings, and working one-click paragraph split + Undo.
- All unit tests pass and all files comply with `AGENTS.md` line limits.
