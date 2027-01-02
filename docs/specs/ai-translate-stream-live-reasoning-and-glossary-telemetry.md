# Spec: Streaming Translation Live Responses API Reasoning Trace & Glossary Fidelity Telemetry

## 1. Background & Problem
Plume Mail already streams live OpenAI Responses API (`/responses`) reasoning traces (`summarize_reasoning`, `draft_reply_reasoning`, `ask_inbox_reasoning`) for AI summaries, draft replies, and Ask My Inbox. However, the flagship cross-language reading path (`ai.translate_stream`) still calls `AiClient::complete_stream` in `crates/plume-ai/src/translation.rs`, silently discarding reasoning deltas (`response.reasoning_summary_text.delta` / `reasoning_content`) from reasoning-capable models.

In addition, when a user translates technical, legal, or financial emails with a Terminology Glossary (`TranslationGlossaryStore`), the Reader gives no real-time verification of:
- Which glossary rules actually matched the source email;
- Whether `preserve_original` terms survived verbatim and mapped terms used the locked target;
- Time-to-first-token (TTFT) and elapsed streaming duration.

## 2. Goals
1. **Rust `plume-ai` Streaming Reasoning Support**:
   - Extend `crates/plume-ai/src/translation.rs` with `TranslationReasoningStreamOutput` (`translated_subject`, `translated_body`, `reasoning_trace`) and `AiClient::translate_stream_with_reasoning(...)` built on `self.complete_with_reasoning_stream(...)`.
   - Keep `AiClient::translate_stream(...)` backwards-compatible by delegating to `translate_stream_with_reasoning`.
   - Preserve `#![forbid(unsafe_code)]` and zero breaking protocol changes.
2. **Daemon `ai.translate_stream` Live Reasoning Events**:
   - Update `crates/plume-daemon/src/rpc/ai_translate_stream.rs` so live API streaming emits `DaemonEvent::AiStreamDelta { stream_id, message_id, kind: "translate_reasoning", delta }` alongside `"translate"` text deltas.
   - In `--demo` mode, emit realistic bilingual reasoning steps (tone register selection, glossary lock checks, segment boundary preservation) before streaming the translated segments so `--demo` previews the full UX end to end.
3. **AppCore Observable Translation Reasoning & Timing Hub**:
   - Add `TranslationStreamReasoningHub` (`@Observable @MainActor`) in `apple/Sources/PlumeAppCore/State/TranslationStreamReasoningHub.swift` tracking per-message live reasoning text, active thinking flag, stream start timestamp, TTFT (`ttftMs`), total elapsed (`elapsedMs`), and chunk counter — without bloating `AppStore` stored properties.
   - Wire `kind == "translate_reasoning"` in `AppStore+Events.swift` and lifecycle hooks (`beginStream`, `markFirstTextDelta`, `finishStream`, `cancelStream`) in `AppStore+TranslationStream.swift`.
4. **ReaderKit Deterministic Glossary Fidelity Auditor**:
   - Add `TranslationStreamFidelityModels.swift`, `TranslationStreamFidelityEngine.swift`, and `TranslationStreamFidelityL10n.swift` in `PlumeReaderKit`.
   - Deterministically audit every enabled glossary rule whose `source` appears in the original email (subject + plain/HTML segments) against the translated output: classify each matched rule as `.verified` (expected target or verbatim `preserve_original` present) or `.drifted` (missing from translated output), and produce a structured `TranslationGlossaryFidelityAudit`.
5. **ReaderUI Collapsible Reasoning & Glossary Telemetry Bar**:
   - Add `TranslationStreamReasoningBarView.swift` in `PlumeReaderUI`: compact Atelier disclosure card mounted beneath the translation error/header stack in `MessageDetailView` via `MessageDetailView+Translation.swift`.
   - Shows:
     - Live thinking pulse + elapsed counter while reasoning streams (`Reasoning… · 0.8s`), transitioning to `Thought for 1.2s · TTFT 420ms` once text streams/completes;
     - Expandable collapsible Responses API reasoning trace viewer (monospaced/clean prose, copy trace button, smooth reduceMotion-aware reveal);
     - Glossary Fidelity badge (`Glossary 3/3 Verified` in success tint, or `Glossary 2/3 · 1 Drift` in warning tint) with expandable term-by-term verification chips (`source → expected`) and a 1-click **"Force Glossary Re-Translate"** action when drift is detected.
   - Auto-hides cleanly when neither a reasoning trace nor any matched glossary terms exist for the current message, avoiding clutter on trivial translations.

## 3. Non-Goals
- Do not change `AiTranslateResult` JSON schema in a breaking way (keep `AiStreamCompleted` payload backwards-compatible).
- Do not touch `MessageDetailView+Toolbar.swift`, `PlumeCompose*`, `PlumeTriage*`, or `PlumePrivacy*`.
- Do not add third-party Swift dependencies.

## 4. File Size & Architecture Constraints
- Every new and edited `.rs` / `.swift` file must remain strictly ≤ 800 lines.
- `MessageDetailView.swift` (currently 751 lines) may only receive a minimal 4–6 line mount call to `translationReasoningTelemetryBanner(detail)` implemented in `MessageDetailView+Translation.swift`.
- Use Swift 6 `package` visibility for cross-target symbols inside `PlumeAppCore`, `PlumeReaderKit`, and `PlumeReaderUI`; never use `@_exported import`.
- Keep EN and ZH localization keys 100% symmetric in `TranslationStreamFidelityL10n.swift`.
