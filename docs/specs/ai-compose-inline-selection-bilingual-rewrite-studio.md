# Compose Inline Selection & Span-Level AI Bilingual Rewrite Studio

## 1. Problem & Product Goal
In Plume Mail's Reader, users can highlight any phrase or sentence for instant translation and streaming contextual Q&A. In the **Compose** window, however, users currently have to polish, verify, or translate the *entire* email body — even when 90% of their draft is already final and they only want to translate a single rough native-language sentence, soften one overly blunt paragraph, or fix an awkward phrasing without disturbing the rest of the message.

This feature introduces the **Compose Inline Selection & Span-Level AI Bilingual Rewrite Studio**: it automatically captures the active editor text selection (via `NSTextView.selectedRange()` when focused) or offers clickable draft paragraph/sentence spans with exact UTF-16 ranges, streams targeted span-level rewrites via `ai.complete_text_stream` (with collapsible Responses API reasoning trace, SQLite glossary locking, blind back-translation, and word-level diff), and performs a **surgical in-place range replacement** with one-click Undo preservation.

## 2. Core User Flows & Capabilities

### 2.1 Live Editor Selection Capture & Paragraph Span Picker
- When launched from the Compose Polish menu (`ComposeWindowView+Polish.swift`), inspects `NSApp.keyWindow?.firstResponder as? NSTextView` to capture the exact non-empty selected substring and its `NSRange` inside `store.composeState.body`.
- If nothing is highlighted (or when the user wants to switch targets inside the studio), automatically segments the draft into selectable paragraph spans (`ComposeDraftSpan` with exact `utf16Location` / `utf16Length`, `¶N` index, preview, and detected script/language badge) so every draft—including `--demo`—is immediately actionable.
- Also captures 1 paragraph of preceding/following surrounding context (read-only) so the AI rewrite matches the email's existing register, pronoun continuity, and tense seamlessly.

### 2.2 Five Targeted Span-Level Streaming AI Operations (`ai.complete_text_stream`)
Powered by `AiCompleteStreamHub.shared` (`ai.complete_text_stream` with live Responses API reasoning trace, SQLite glossary auto-injection, and instant `ai.cancel_stream` cancellation):
1. **Translate Span (`translate`)**: Convert a native-language rough sentence/paragraph inside a foreign draft into idiomatic target-language prose matching recipient language.
2. **Native Polish (`nativePolish`)**: Eliminate L1 interference (e.g., Chinglish / Japanese-English calques) and elevate naturalness while keeping exact numbers, dates, and names intact.
3. **Diplomatic Soften (`soften`)**: Transform a blunt/urgent sentence into culturally polite, relationship-safe phrasing.
4. **Executive Tighten (`tighten`)**: Cut fluff and sharpen a rambling paragraph by ~30–40% without losing key commitments.
5. **Expand Notes (`expand`)**: Turn shorthand bullets or fragments in mother tongue into a polished target-language paragraph ready to drop into the draft.

### 2.3 Word-Level Diff, Blind Back-Translation & Glossary Guard
- Displays an editorial side-by-side / inline word-level diff (`ComposeSelectionDiffToken`: unchanged / removed / added) between the original span and the streamed candidate.
- Includes a **Blind Back-Translation / 盲回译核验** panel (translated back into the user's UI mother tongue) plus an automated **Fact & Glossary Guard** badge checking whether numbers, currency amounts, dates, and locked `TranslationGlossaryStore.shared` terms remained intact.
- Collapsible **Model Reasoning / 模型思考过程** disclosure box driven by Responses API reasoning deltas.

### 2.4 Surgical In-Place Replacement & Undo Snapshot
- Clicking **Replace Span in Draft / 原地替换选区** replaces *only* the exact `NSRange` inside `store.composeState.body` (verified against the original substring to prevent accidental corruption if the draft changed) and stores the prior body in a per-session undo snapshot so users can click **Undo Last Replace / 撤销上次替换** at any time.

## 3. Architecture & File Breakdown
- `PlumeComposeKit/ComposeSelectionRewriteModels.swift`: `ComposeSelectionRewriteAction`, `ComposeDraftSpan`, `ComposeSelectionDiffToken`, `ComposeSelectionGuardIssue`, `ComposeSelectionRewriteResult`.
- `PlumeComposeKit/ComposeSelectionRewriteEngine.swift`:
  - Paragraph span extractor with verified UTF-16 `NSRange` offsets;
  - Surgical range replacement helper with safety match fallback;
  - Surrounding-context-aware `ai.complete_text_stream` prompt builder (instructs prose + `<<<BACK_TRANSLATION>>>` or structured JSON output with active glossary terms);
  - Resilient parser + LCS/token word-level diff builder + number/date/glossary preservation checker;
  - Rich `--demo` bilingual draft & span rewrite scenarios (native Chinese note inside English reply, blunt Japanese escalation sentence, etc.).
- `PlumeComposeKit/ComposeSelectionRewriteL10n.swift`: full EN/ZH symmetric localization strings.
- `PlumeComposeUI/Views/ComposeSelectionRewriteDiffView.swift`: live streaming output card, collapsible Responses API reasoning trace, word-level diff view, blind back-translation card, fact/glossary guard pills, and cancel button.
- `PlumeComposeUI/Views/ComposeSelectionRewriteStudioSheetView.swift`: 880×620 Plume Atelier studio with span picker rail, 5 action pills, target language selector, custom micro-instruction input, live streaming preview, and surgical Replace / Undo / Load Demo Draft controls.
- `PlumeApp/Views/ComposeWindowView+SelectionRewrite.swift`: lightweight per-session `@MainActor @Observable` presentation bridge (mirroring `ComposeRagGroundingPresentationBridge`), live `NSTextView` selection capture, sheet host modifier, and safe surgical replacement + undo wiring.
- `PlumeApp/Views/ComposeWindowView+Polish.swift`: add compact ~14 lines adding the **Selection & Span Bilingual Rewrite / 局部选区流式双语改写** menu button in `polishMenu` and attaching `.composeSelectionRewriteSheetHost(...)` (keeps `ComposeWindowView+Polish.swift` ~695 lines, well under 800, and leaves `ComposeWindowView+Toolbar.swift` and `ComposeWindowView.swift` untouched).

## 4. Guardrails
- Strictly do NOT touch `ComposeWindowView+Toolbar.swift` (occupied by queued ticket) or `ComposeWindowView.swift` (785 lines).
- Zero third-party Swift dependencies; all files ≤ 800 lines; full EN/ZH parity and rich `--demo` support.
