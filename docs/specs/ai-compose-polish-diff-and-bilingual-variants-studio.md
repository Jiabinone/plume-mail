# Compose AI Polish Diff, Fact-Guard & Multi-Variant Bilingual Studio

## Problem & Motivation
In Plume Mail's Compose window, `ComposeWindowView+Polish.swift` currently streams a single polished text block into `polishPreviewPanel` with only Replace / Copy / Retry buttons. Users face three real friction points before trusting an AI rewrite of an important business email:
1. **No visual diff**: Users cannot quickly see which words or sentences the AI added, removed, or softened compared to their original draft.
2. **Silent fact drift**: AI rewrites occasionally alter or drop critical dates, currency figures, percentages, email addresses, or URLs without warning.
3. **Single-tone & single-language limitation**: Users often want to compare 2–3 distinct registers side-by-side (e.g., Executive Concise vs. Warm Diplomatic vs. Firm & Clear) — or polish directly into the recipient's target language with a native-language back-gloss verification — and selectively apply Subject Only, Body Only, or Both while preserving 1-click Undo.

## Product Goals
1. **Inline Diff Toggle & Fact-Guard Bar inside `polishPreviewPanel`**:
   - Right inside the existing `polishPreviewPanel`, add a sleek `Clean` / `Diff` toggle backed by a deterministic word/CJK-token LCS diff (`ComposePolishAiEngine.computeDiff`) that highlights insertions and deletions cleanly in Atelier semantic tints.
   - Display a real-time **Fact-Guard Pill** (`All N facts preserved` in green vs. amber warning listing any altered/dropped numbers, currencies, dates, emails, or URLs) plus word/character delta stats (`-28% words`).
   - Add a **"Compare Styles & Bilingual Studio"** button in both `polishPreviewPanel` and `polishMenu(...)`.
2. **Multi-Variant & Cross-Language Polish Studio Sheet (`ComposePolishAiStudioSheetView`)**:
   - Opened via a self-contained `ComposePolishAiStudioCoordinator` attached directly on `polishMenu(...)` (requiring zero changes to `ComposeWindowView.swift` or `ComposeWindowView+Toolbar.swift`).
   - Allows configuring:
     - **Target Output Language**: `Keep Original` or any `TranslationTargetLanguage` (`EN`, `ZH`, `JA`, `KO`, `DE`, `FR`, `ES`, `PT`, etc.);
     - **Constraint Chips**: `Under 120 words`, `Keep bullet structure`, `Add clear CTA`, `Soften pushback`, `Preserve exact numbers` + optional custom instruction field;
     - **Include Subject** toggle.
   - Generates **3 tailored polish variants in one structured AI pass** (`Executive Concise`, `Warm Diplomatic`, `Firm & Clear`) via `store.client.aiCompleteText(system:prompt:scenario: "compose", outputLanguage:responseFormat: "json", glossary:)` (honoring `TranslationGlossaryStore` locked terms, local-only privacy guard, and rich deterministic `--demo` multi-variant generation).
   - Displays all 3 variants cleanly with:
     - Variant title, tone rationale, word delta, and per-variant **Fact-Guard status**;
     - Toggleable **Inline Word Diff** against the current draft;
     - **Bilingual Back-Gloss** strip whenever polishing into a different target language so the user verifies exact nuance in their native tongue before sending;
     - Selective apply controls: **Apply Subject + Body**, **Body Only**, **Subject Only**, or **Copy** — all recording `ComposeUndoSnapshot` so existing 1-click Undo restores the pre-polish draft effortlessly.

## Architecture & File Plan
- `apple/Sources/PlumeComposeKit/ComposePolishAiModels.swift`: Pure value types (`ComposePolishDiffSegment`, `ComposePolishFactCheckReport`, `ComposePolishConstraint`, `ComposePolishTargetMode`, `ComposePolishVariant`, `ComposePolishStudioResult`).
- `apple/Sources/PlumeComposeKit/ComposePolishAiEngine.swift`: Word/CJK-aware LCS diff engine, deterministic Fact-Guard auditor (dates, currencies, percentages, numbers, emails, URLs), structured prompt builder + resilient JSON parser for 3 variants, and rich `--demo` multi-variant + bilingual generator.
- `apple/Sources/PlumeComposeKit/ComposePolishAiL10n.swift`: Complete EN & ZH-Hans localization strings.
- `apple/Sources/PlumeComposeUI/Views/ComposePolishAiDiffStripView.swift`: Reusable Atelier inline Diff & Fact-Guard card component used inside both `polishPreviewPanel` and `ComposePolishAiStudioSheetView`.
- `apple/Sources/PlumeComposeUI/Views/ComposePolishAiStudioSheetView.swift`: Full Atelier studio sheet for configuring target language/constraints, running 3-variant AI comparison, inspecting diffs + Fact-Guard + bilingual back-gloss, and selectively applying results.
- `apple/Sources/PlumeApp/Views/ComposeWindowView+PolishAiStudio.swift`: `ComposePolishAiStudioCoordinator`, sheet host modifier, AI invocation (`store.client.aiCompleteText`), `--demo` fallback, and selective apply with `ComposeUndoSnapshot` preservation.
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Polish.swift`: Surgical integration adding the studio menu item, inline `ComposePolishAiDiffStripView` in `polishPreviewPanel`, and attaching `.composePolishAiStudioSheetHost(...)` on `polishMenu(...)`.

## Constraints & Hygiene
- Zero third-party Swift packages; explicit imports (`import PlumeComposeKit`, `import PlumeComposeUI`, etc.); zero `@_exported import`.
- Do NOT touch `ComposeWindowView.swift`, `ComposeAttachmentBudgetBarView.swift`, `AppStore+AIAndTranslation.swift`, or `AppStore+Events.swift`.
- Every file strictly ≤ 800 lines (`ComposeWindowView+Polish.swift` stays ~610 lines).
- Full EN + ZH-Hans localization parity and smooth `--demo` functionality.
