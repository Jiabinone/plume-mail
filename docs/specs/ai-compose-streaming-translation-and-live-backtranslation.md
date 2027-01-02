# Compose Live Streaming Translation, Reasoning Trace, Glossary Audit & Streaming Back-Translation

## Background & Problem
Currently, Compose's Cross-Language Verify Studio (`ComposeWindowView+Translation.swift` and `ComposeCrossLangVerifyCardView.swift`) invokes the blocking RPC `store.client.aiTranslateText(...)` for both forward draft translation and blind back-translation verification. As a result:
- Users stare at an opaque spinner for 4–8 seconds on long cross-language drafts with zero live tokens and no way to cancel mid-stream cleanly via `ai.cancel_stream`.
- Responses API reasoning traces (`complete_text_reasoning`) explaining cultural register / honorific choices (e.g., Japanese *Keigo*, German *Sie*, diplomatic English softening) are completely invisible.
- Active SQLite glossary terms are neither auto-injected nor audited against the translated output, and users cannot lock a confirmed source↔target phrase pair into the glossary directly from the preview card.
- `ComposeWindowView+Translation.swift` is currently 758 lines (near the 800-line redline).

## Goals
1. **Live Responses API Streaming Forward Translation**: Upgrade Compose AI translation to stream live via `AiCompleteStreamHub.shared` (`ai.complete_text_stream`, scenario `.translation`, `injectStoredGlossary: true`) with real-time token rendering of subject + body, TTFT/latency/chars-per-second/glossary-injected telemetry badges, and instant `ai.cancel_stream` Stop button.
2. **Collapsible Cultural & Register Reasoning Trace**: Surface `complete_text_reasoning` inside a collapsible disclosure in `ComposeCrossLangVerifyCardView` so writers can inspect why specific honorifics, polite softeners, or technical terms were chosen.
3. **Live SQLite Glossary Compliance Audit & Quick-Save**: Audit matched SQLite glossary entries against the translated draft, render color-coded compliance pills (**Locked OK** vs **Drifted**), offer one-click **Re-enforce Glossary** re-translation, and provide an inline **Save Pair to Glossary** popover/action calling `store.client.upsertTranslationGlossary(...)`.
4. **Live Streaming Blind Back-Translation & Fidelity Verdict**: Upgrade blind back-translation verification to stream live via `ai.complete_text_stream` (with its own collapsible reasoning trace & Stop button), computing a live **Fidelity & Fact-Guard Verdict** (`Exact`, `Minor Nuance`, `Risky Drift`) over numbers, currencies, dates, URLs, emails, and glossary terms.
5. **Deterministic `--demo` Chunked Streaming & File-Size Hygiene**: Provide realistic chunked demo streaming (reasoning + translation + glossary audit + back-translation) in `--demo` mode, keep `ComposeWindowView.swift` completely untouched (per-session `@Observable` controller keyed by `store.composeState.sessionId`), and move streaming orchestration into `ComposeWindowView+StreamingTranslation.swift` so `ComposeWindowView+Translation.swift` shrinks comfortably below 700 lines.

## Architecture & Module Boundaries
- **`PlumeComposeKit`** (pure Swift, depends only on `PlumeModels`):
  - `ComposeStreamingTranslationModels.swift`: `ComposeStreamingPhase` (`idle`, `streamingForward`, `streamingBackTranslation`), `ComposeGlossaryComplianceItem`, `ComposeBackTranslationVerdict` (`exact`, `minorNuance`, `riskyDrift`), `ComposeStreamingTelemetry`, `ComposeStreamingSessionSnapshot`.
  - `ComposeStreamingTranslationEngine.swift`:
    - Streaming forward translation prompt builder (system + user prompt enforcing cultural register, proper-noun preservation, optional `SUBJECT:` header line + clean body streaming so prose renders smoothly token-by-token).
    - Streaming blind back-translation prompt builder (strictly translating the target-language output back to the writer's source language without peeking at the original draft).
    - Incremental live parser splitting optional `SUBJECT:` line + live body cleanly during streaming.
    - Glossary compliance auditor matching enabled glossary items (`sourceTerm` / `targetTerm` / `doNotTranslate`) against original & translated text, producing compliance statuses + fidelity verdict.
    - Deterministic chunked `--demo` stream planner for both forward translation and blind back-translation (including cultural reasoning notes).
  - `ComposeStreamingTranslationL10n.swift`: symmetric EN + ZH-Hans localization strings (`compose.stream_tr.*`).
- **`PlumeComposeUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeComposeKit`):
  - `ComposeStreamingTranslationController.swift`: `@MainActor @Observable package final class ComposeStreamingTranslationController` (`package static let shared`) storing per-`UUID` (`composeState.sessionId`) live stream snapshots, managing `AiCompleteStreamHub.shared` live observation + `ai.cancel_stream` cancellation + demo chunked streaming + glossary loading (`listTranslationGlossary`) & quick-save (`upsertTranslationGlossary`).
  - `ComposeStreamingTranslationTelemetryBarView.swift`: reusable compact Atelier subviews for the live telemetry pills (`TTFT`, `elapsed`, `chars/s`, `Glossary N`, `Stop` button), collapsible Responses API reasoning trace disclosure, glossary compliance pill strip (with **Re-enforce Glossary** and **Save Term** quick-add), and back-translation fidelity verdict pill.
  - `ComposeCrossLangVerifyCardView.swift`: integrate `ComposeStreamingSessionSnapshot` (defaulting cleanly so existing call signatures stay ergonomic), showing live streamed forward/back-translation text, Stop button, telemetry + reasoning bar, glossary compliance strip, and Quick-Save-to-Glossary callback while staying well ≤ 760 lines.
- **`PlumeApp`**:
  - `ComposeWindowView+StreamingTranslation.swift`: new extension owning live streaming forward translation, live streaming back-translation, glossary re-enforcement, glossary quick-save, and session cleanup (observing `ComposeStreamingTranslationController.shared` without adding any `@State` fields to `ComposeWindowView.swift`).
  - `ComposeWindowView+Translation.swift`: delegate AI forward translation and back-translation to the new streaming extension and pass the live session snapshot + callbacks into `ComposeCrossLangVerifyCardView`, shrinking the file below 700 lines.

## Non-Goals & Redlines
- Do NOT touch `ComposeWindowView.swift` (785 lines), `AppStore+Events.swift`, or any Rust crate files.
- Keep Apple system offline Translation (`selectedEngine == .system`) intact and unaffected.
- Zero third-party Swift dependencies; keep every file ≤ 800 lines; 100% EN/ZH L10n symmetry; never hardcode real API keys.
