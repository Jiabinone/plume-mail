# Compose Clarity & Reading Coach (`compose-clarity-and-reading-coach`)

## Problem & Product Motivation
Emails frequently go unanswered because of dense walls of text, overly long subject lines that clip on mobile notifications, or accidental leftover placeholders (`[TODO]`, `TBD`, `{{name}}`). While Plume Mail offers AI Polish (requiring an LLM round-trip) and Preflight Guard (running only at send time), heavy writers benefit from a **100% local, zero-latency, real-time writing coach** right inside the Compose editor.

## Goals
1. **Pure-Swift Deterministic Analysis Engine** (`ComposeClarityEngine` in `PlumeModels`):
   - Strips any trailing RFC 3676 signature block (`ComposeSignatureHelper.splitBodyAndSignature`) and quoted reply lines (`> ...`) before scoring so only the user's new writing is analyzed.
   - **Bilingual Reading Time & Counts**:
     - Accurately counts CJK characters (380 CPM reading speed) and Latin/numeric words (220 WPM reading speed) together to compute `estimatedReadSeconds`, `wordCount`, `cjkCharCount`, and `paragraphCount`.
   - **Subject Line Mobile Fit**:
     - Classifies subject length into `.empty`, `.concise` (1–45 chars, ideal for mobile), `.moderate` (46–68 chars), `.tooLong` (>68 chars), plus produces a 45-char mobile preview truncation string.
   - **Real-Time Clarity Checks** (`ComposeClarityFinding` with `.info` / `.warning` severity):
     - **Unresolved Placeholders**: detects `[TODO]`, `TODO:`, `TBD`, `XXX`, `{{...}}`, `待补充`, `待确认` (high-signal warning before send!).
     - **Dense Wall-of-Text Paragraph**: flags any paragraph exceeding 85 words or 180 CJK characters without a blank-line break.
     - **Long Subject**: flags subjects > 68 chars that will truncate in mobile/list views.
     - **Excessive Emphasis**: flags ≥ 3 consecutive exclamation marks (`!!!`) or long ALL-CAPS shouting runs (≥ 4 consecutive uppercase words).
   - **Overall Clarity Grade**: `.empty`, `.crisp` (green), `.attention` (amber — e.g. dense paragraph or long subject), `.blocker` (red/orange — unresolved placeholder detected).
   - **Safe Local Auto-Format Helper**:
     - `breakDenseParagraphs(in editableBody: String) -> String`: deterministically splits overly long paragraphs at clean sentence boundaries (`.`/`!`/`?`/`。`/`！`/`？`) into readable 2–3 sentence paragraphs while preserving signatures, code blocks, and bullet lists untouched.
2. **Full EN / ZH-Hans Localization** (`ComposeClarityL10n` in `PlumeModels`):
   - Complete bilingual strings for the live pill label (e.g. `~25s · Crisp`, `约 25 秒 · 清晰`), popover metrics, mobile subject preview, each finding title/hint, and the one-click "Break Long Paragraphs" action + undo feedback.
3. **Native SwiftUI Pill & Popover** (`ComposeClarityPopoverView` + wiring in `ComposeMarkdownToolbarView.swift` & `ComposeWindowView.swift`):
   - Render a compact, non-intrusive live pill on the trailing edge of `ComposeMarkdownToolbarView` (visible in both Plain and Markdown modes, never crowding the bottom footer toolbar).
   - Clicking the pill opens `ComposeClarityPopoverView` (320pt width, Plume Atelier card styling):
     - Top summary header: Clarity grade badge + estimated reading time + word/CJK count + paragraph count.
     - Mobile Subject Preview bar with length indicator (`32 / 45`).
     - Actionable findings list (or crisp "Looks great — easy to scan" state when clean).
     - One-click **"Break Long Paragraphs"** button when a dense paragraph finding exists, updating `store.composeState.body` safely while preserving the signature block and offering an instant **"Undo"** pill.

## Technical Redlines
- Zero third-party Swift dependencies; pure SwiftUI + `PlumeModels`.
- Keep `ComposeWindowView.swift` ≤ 800 lines (currently 583 lines; additions ≤ 30 lines) and `ComposeMarkdownToolbarView.swift` ≤ 800 lines (currently 232 lines; additions ≤ 45 lines).
- Do NOT touch `ComposeWindowView+Toolbar.swift`, `ComposeWindowView+Header.swift`, or any `MessageDetailView` / `CommandPaletteView` files.

## Verification Plan
- `swift test --package-path apple --disable-xctest --filter ComposeClarityEngineTests` (mixed EN/ZH reading time, signature/quote exclusion, placeholder detection, dense paragraph detection & safe auto-break, subject mobile fit, EN/ZH localization parity).
- Zero-Hijack Peekaboo UI QA on `--demo --open-compose` across Light/Dark × EN/ZH-Hans.
