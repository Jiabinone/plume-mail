# Rust Responses API Streaming Completion Engine (`ai.complete_text_stream`) & Live Bilingual Reasoning Workbench

## Problem
While Plume Mail streams summaries, draft replies, translations, and Ask-Inbox queries over OpenAI Responses API (`/responses`), the generic completion endpoint `ai.complete_text` is still strictly blocking/non-streaming. As a result:
1. Users cannot observe live Responses API token streaming, collapsible thinking/reasoning traces, or live TTFT/throughput for custom bilingual prompts, glossary-locked translations, or structured prompt experiments.
2. Swift UI surfaces lack a shared, reusable `@MainActor @Observable` generic streaming hub for `ai.complete_text_stream` with instant cancellation via `ai.cancel_stream` and automatic SQLite Translation Glossary injection.

## Goals
1. **Rust Generic Streaming Engine (`ai.complete_text_stream`)**:
   - Add `AiCompleteTextStreamParams` & `AiCompleteTextStreamResult` in `crates/plume-protocol/src/ai_complete_stream.rs`.
   - Add `AiClient::complete_text_stream_with_reasoning(...)` in `crates/plume-ai/src/complete_stream.rs` leveraging the existing `AiClient::complete_with_reasoning_stream(...)` (Responses API `/responses` SSE with reasoning deltas, Chat Completions fallback, CLI fallback, scenario routing, fallback cascade key, and telemetry).
   - Add `ai.complete_text_stream` JSON-RPC handler in `crates/plume-daemon/src/rpc/ai_complete_stream.rs` that:
     - Optionally merges stored SQLite Translation Glossary terms via `super::ai_glossary::merge_stored_glossary_for_text` (`inject_stored_glossary: true` by default) and reports `glossary_injected_count` immediately in the RPC response;
     - Registers an abortable `ActiveAiStream` in `state.active_ai_streams` (reusing `ai.cancel_stream` cleanly);
     - Emits existing `DaemonEvent::AiStreamDelta` (`kind: "complete_text"` and `kind: "complete_text_reasoning"`), `DaemonEvent::AiStreamCompleted` (`kind: "complete_text"`, with final text in `draft_result.body`), and `DaemonEvent::AiStreamError`;
     - Provides realistic chunked `--demo` streaming (both reasoning trace deltas and bilingual answer deltas) when AI is unconfigured in demo mode.
2. **Reusable Swift Streaming Client & Hub**:
   - `apple/Sources/PlumeModels/AiCompleteStreamModels.swift`: Codable `AiCompleteTextStreamParams` / `AiCompleteTextStreamResult` and workbench preset/metrics models.
   - `apple/Sources/PlumeClient/PlumeClient+AiCompleteStream.swift`: `aiCompleteTextStream(...)` RPC method.
   - `apple/Sources/PlumeAppCore/State/AiCompleteStreamHub.swift` + lightweight event routing in `AppStore+Events.swift`: `@MainActor @Observable` singleton `AiCompleteStreamHub.shared` tracking live `streamedText`, `reasoningText`, `isStreaming`, `isReasoningActive`, `ttftMs`, `elapsedMs`, `charsPerSecond`, `glossaryInjectedCount`, `errorMessage`, and `cancel(using:)` support.
3. **Interactive Live Bilingual Streaming Workbench (Settings -> AI)**:
   - `AiStreamingWorkbenchSettingsCardView`: Compact card in `Settings -> AI` (`SettingsView+AI.swift`, adding 1 line so file stays ≤ 774 lines) showing active protocol/model badge and opening `AiStreamingWorkbenchSheetView`.
   - `AiStreamingWorkbenchSheetView`: Full real-time streaming studio featuring:
     - Curated bilingual presets (Glossary-Locked Bilingual Translation, Cross-Cultural Executive Rewrite, Contract/Clause Plain-Language Decoder, Structured JSON Fact Extractor, Freeform Responses Reasoning Probe);
     - Scenario router picker (`Translation`, `Compose`, `Analysis`, `Triage`, `General`), Output Language selector (`AiOutputLanguage`), and `Inject SQLite Glossary` toggle;
     - Prompt & optional System Instruction editors + Run / Stop (`ai.cancel_stream`) buttons;
     - Live telemetry HUD strip (`TTFT ms`, `Elapsed s`, `Chars/s`, `Glossary Terms Injected`, `Live / Demo`);
     - Collapsible **Responses API Thinking / Reasoning Trace** disclosure panel streaming live while thinking;
     - Live streaming output viewer with Copy and **Send to Compose** handoff!

## Architecture & Module Boundaries
- **Rust (`#![forbid(unsafe_code)]`, all files ≤ 800 lines)**:
  - `crates/plume-protocol/src/ai_complete_stream.rs` + export in `crates/plume-protocol/src/lib.rs`
  - `crates/plume-ai/src/complete_stream.rs` + module wire in `crates/plume-ai/src/lib.rs`
  - `crates/plume-daemon/src/rpc/ai_complete_stream.rs` + dispatch arm `"ai.complete_text_stream"` in `crates/plume-daemon/src/rpc/mod.rs`
- **Swift (zero third-party deps, all files ≤ 800 lines)**:
  - `apple/Sources/PlumeModels/AiCompleteStreamModels.swift`
  - `apple/Sources/PlumeClient/PlumeClient+AiCompleteStream.swift`
  - `apple/Sources/PlumeAppCore/State/AiCompleteStreamHub.swift` + `AppStore+Events.swift`
  - `apple/Sources/PlumeProductivityKit/AiStreamingWorkbenchL10n.swift` & `AiStreamingWorkbenchEngine.swift`
  - `apple/Sources/PlumeProductivityUI/Views/AiStreamingWorkbenchSettingsCardView.swift` & `AiStreamingWorkbenchSheetView.swift`
  - `apple/Sources/PlumeApp/Views/SettingsView+AI.swift`

## Non-Goals & Constraints
- Do NOT alter existing `DaemonEvent` wire schema in `events.rs` — reuse `AiStreamDelta`, `AiStreamCompleted`, and `AiStreamError` with `kind: "complete_text"` / `"complete_text_reasoning"`.
- Never embed real API keys in code, comments, presets, or docs.
- Keep `SettingsView+AI.swift` strictly ≤ 800 lines (add only 1–2 lines to mount `AiStreamingWorkbenchSettingsCardView(store: store)`).
