# Ticket: Compose AI Polish Diff, Fact-Guard & Multi-Variant Bilingual Studio

## Goal
Enhance Compose's AI Polish workflow (`ComposeWindowView+Polish.swift`) with an inline **Word-Level Diff + Fact-Guard Strip** and a **Multi-Variant & Bilingual Polish Studio** (`ai-compose-polish-diff-and-bilingual-variants-studio-01`) so users can visually verify every edit, catch any dropped numbers/dates, compare 3 tone variants side-by-side (including cross-language polish with native back-gloss), and selectively apply Subject/Body with 1-click Undo.

## Owned Paths (Strictly Stay Within These Files)
- `apple/Sources/PlumeComposeKit/ComposePolishAiModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposePolishAiEngine.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposePolishAiL10n.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposePolishAiDiffStripView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposePolishAiStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+PolishAiStudio.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Polish.swift` (modify — currently 550 lines, keep ≤ 650 lines)

## Implementation Plan
1. **Models & L10n (`PlumeComposeKit`)**:
   - Create `ComposePolishAiModels.swift`:
     - `ComposePolishDiffSegment`: `.unchanged(String)`, `.added(String)`, `.removed(String)`.
     - `ComposePolishFactItem` & `ComposePolishFactCheckReport`: tracks extracted critical tokens (`number`, `currency`, `date`, `percentage`, `email`, `url`), which were preserved vs. missing/altered, and `isClean: Bool`.
     - `ComposePolishConstraint`: `.under120Words`, `.preserveBullets`, `.addClearCta`, `.softenPushback`, `.preserveExactNumbers`.
     - `ComposePolishTargetMode`: `.keepOriginal` or `.translateTo(TranslationTargetLanguage)`.
     - `ComposePolishVariantKind`: `.executiveConcise`, `.warmDiplomatic`, `.firmAndClear`.
     - `ComposePolishVariant`: `id`, `kind`, `title`, `subject`, `body`, `rationale`, `nativeBackGloss` (for cross-language polish), `wordDeltaPercent: Int`, `factReport: ComposePolishFactCheckReport`.
     - `ComposePolishStudioResult`: `variants: [ComposePolishVariant]`, `targetMode`, `isDemoFallback`, `generatedAt`, `elapsedMs`.
   - Create `ComposePolishAiL10n.swift` with complete EN and ZH-Hans localization strings.
2. **Diff, Fact-Guard & AI Engine (`PlumeComposeKit`)**:
   - Create `ComposePolishAiEngine.swift`:
     - `computeDiff(original: String, polished: String) -> [ComposePolishDiffSegment]`: clean whitespace/word + CJK character tokenizer with bounded LCS diff (falling back to paragraph/line diff for very long texts so UI never stalls).
     - `auditFacts(original: String, polished: String) -> ComposePolishFactCheckReport`: extracts currencies, percentages, dates, multi-digit numbers, emails, and URLs from `original` and verifies preservation in `polished`.
     - `wordDeltaPercent(original: String, polished: String) -> Int`: CJK + word-aware length delta.
     - `buildStudioPrompt(subject:body:targetMode:constraints:customInstruction:includeSubject:uiLocale:glossary:) -> (system: String, user: String)`: requests strict JSON containing 3 distinct variants (`executive_concise`, `warm_diplomatic`, `firm_and_clear`) with polished subject, body, concise rationale in `uiLocale`, and `native_back_gloss` when `targetMode` translates into another language.
     - `parseStudioResponse(rawText:originalSubject:originalBody:targetMode:) -> ComposePolishStudioResult?`: resilient JSON parser (handles markdown fences) that attaches deterministic `auditFacts` & `wordDeltaPercent` to each variant.
     - `makeDemoStudioResult(subject:body:targetMode:constraints:uiLocale:) -> ComposePolishStudioResult`: produces 3 realistic, clearly differentiated variants (preserving real numbers/dates from the user's draft, and providing genuine bilingual + back-gloss previews when a target language is chosen) for `--demo` mode.
3. **Atelier UI Components (`PlumeComposeUI`)**:
   - Create `ComposePolishAiDiffStripView.swift`:
     - Renders a compact header pill bar with `Clean` / `Diff` mode switcher, Fact-Guard badge (clicking expands missing-fact tokens if any), and word-delta chip.
     - Renders either clean selectable text or AttributedString word-level inline diff (soft green tint for additions, soft red strikethrough for deletions).
   - Create `ComposePolishAiStudioSheetView.swift`:
     - Atelier modal sheet (`minWidth: 680, minHeight: 540`) with:
       - Top bar: title, Target Language menu (`Keep Original` + `TranslationTargetLanguage.allCases`), Include Subject toggle, Generate / Regenerate button.
       - Constraint chip bar (`PlumeFlowLayout`) + compact custom instruction `TextField`.
       - Variant selector tabs / side-by-side cards for the 3 generated styles (`Executive Concise`, `Warm Diplomatic`, `Firm & Clear`), displaying tone rationale, Fact-Guard pill, `ComposePolishAiDiffStripView` (`Clean` / `Diff` toggle), optional Bilingual Back-Gloss card (when cross-language), and selective action footer: **Apply Subject + Body**, **Body Only**, **Subject Only**, **Copy**.
4. **Compose Window Integration (`PlumeApp`)**:
   - Create `ComposeWindowView+PolishAiStudio.swift`:
     - `@MainActor @Observable final class ComposePolishAiStudioCoordinator` holding sheet presentation state, options, loading/error state, and latest `ComposePolishStudioResult`.
     - `ComposePolishAiStudioSheetHostModifier` presenting `ComposePolishAiStudioSheetView` cleanly without modifying `ComposeWindowView.swift`.
     - `runPolishStudioGeneration()` calling `store.client.aiCompleteText(system:prompt:scenario: "compose", outputLanguage: ..., responseFormat: "json", glossary: glossaryParams)` when AI is enabled (honoring `isPolishCloudBlockedByPrivacy`), with graceful `--demo` fallback via `ComposePolishAiEngine.makeDemoStudioResult(...)`.
     - Selective apply helpers (`applyPolishStudioVariant(_:scope:)`) that record `undoSnapshot = ComposeUndoSnapshot(...)` before mutating `store.composeState.subject` / `store.composeState.body`.
   - Update `ComposeWindowView+Polish.swift`:
     - Add a "Compare Styles & Diff Studio…" menu item in `polishMenu(...)` and attach `.composePolishAiStudioSheetHost(...)` directly on `polishMenu(...)`.
     - Inside `polishPreviewPanel`, upgrade the preview body container with `ComposePolishAiDiffStripView` (Clean/Diff toggle + Fact-Guard badge comparing `store.composeState.body` vs `store.polishPreviewBody`) and add a compact "Compare 3 Styles" button to jump straight into the studio.

## Strict Guardrails (Fast Zero-Compile Mode)
- **DO NOT** write unit tests and **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this turn.
- Keep every file **≤ 800 lines** (`ComposeWindowView+Polish.swift` must stay well under 800 lines), strictly Swift 6 compliant, explicit imports only, zero third-party packages.
- Do NOT touch `ComposeWindowView.swift`, `ComposeAttachmentBudgetBarView.swift`, `AppStore+AIAndTranslation.swift`, or `AppStore+Events.swift`.
- Never embed any real API key anywhere. Ensure 100% EN/ZH localization parity and smooth `--demo` functionality.
