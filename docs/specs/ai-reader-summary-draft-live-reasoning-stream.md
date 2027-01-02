# Spec: Reader AI Summary & Draft Reply Live Responses API Reasoning Trace & Bilingual Stream

## 1. Background & Problem
Plume Mail already supports `AiClient::complete_with_reasoning_stream` in `crates/plume-ai/src/streaming_reasoning.rs` (streaming both output text deltas and OpenAI Responses API `response.reasoning_summary_text.delta` / Chat Completions `reasoning_content` deltas), and `Ask My Inbox` (`ai.ask_inbox_stream`) already exposes collapsible live thinking traces via `DaemonEvent::AiStreamDelta`.

However, the two most frequently triggered everyday AI flows in the email reader — **AI Summarize (`ai.summarize_stream`)** and **AI Draft Reply (`ai.draft_reply_stream`)** in `crates/plume-daemon/src/rpc/ai_stream.rs` — still call `complete_stream`, silently discarding all reasoning deltas. Furthermore, once an email summary (`AiSummaryResult`) streams into `MessageDetailView+AI.swift`, cross-language users have no one-click way to render a parallel bilingual summary (e.g., EN ↔ ZH/JA/DE/FR/KO/ES) or copy a bilingual executive brief without overwriting their global AI output language.

## 2. Goals
1. **End-to-End Live Reasoning Streaming (Rust)**:
   - Add `crates/plume-ai/src/streaming_tasks_reasoning.rs` (`#![forbid(unsafe_code)]`) exposing `AiClient::summarize_stream_with_reasoning` and `AiClient::draft_reply_stream_with_reasoning`, backed by `complete_with_reasoning_stream`.
   - Upgrade `crates/plume-daemon/src/rpc/ai_stream.rs` (`handle_ai_summarize_stream` and `handle_ai_draft_reply_stream`) to emit `DaemonEvent::AiStreamDelta` with `kind: "summarize_reasoning"` and `kind: "draft_reply_reasoning"` in real time alongside existing `"summarize"` and `"draft_reply"` deltas.
   - In `--demo` mode (when live AI is disabled), stream realistic bilingual reasoning chunks before/during answer chunks so offline/demo UI inspection exercises the exact same event pipeline.
2. **Observable Reasoning Hub (Swift `PlumeAppCore`)**:
   - Create `ReaderAiStreamReasoningHub.swift` (`@Observable @MainActor`) mirroring `AskInboxStreamHub.swift`: tracks live reasoning text, active streaming state, start/completion timestamps, and associated `streamId`/`messageId` for both summary and draft-reply streams without adding fields to `AppStore.swift`.
   - Route `"summarize_reasoning"` and `"draft_reply_reasoning"` in `AppStore+Events.swift`, and start/reset/complete/cancel hub state cleanly in `AppStore+AIAndTranslation.swift` and `AppStore+Events.swift`.
3. **Collapsible Reasoning Trace & Instant Bilingual Summary Bar (`PlumeReaderKit` + `PlumeReaderUI` + `MessageDetailView+AI.swift`)**:
   - `ReaderAiReasoningTraceView`: compact, Atelier-styled collapsible disclosure panel embedded in `MessageDetailView+AI.swift`'s `aiResultCard`, showing a subtle live thinking pulse while streaming, elapsed duration, reasoning character/step count, expandable monospaced/clean prose reasoning trace, and one-click Copy Trace button.
   - `ReaderAiSummaryBilingualBarView` + `ReaderAiSummaryBilingualEngine`: compact action strip inside `aiResultCard` allowing 1-click parallel translation of `AiSummaryResult` (`tldr` + `bulletPoints`) into EN / ZH / JA / DE / FR / KO / ES via `client.aiCompleteText` (with Glossary terms preserved and rich deterministic `--demo` fallback), displaying a crisp bilingual comparison card and a 1-click "Copy Bilingual Summary" action.

## 3. Non-Goals & Constraints
- Do NOT modify `ComposeWindowView+EditorAndActions.swift` or `AppStore.swift`.
- Keep every modified and new file strictly ≤ 800 lines; keep `MessageDetailView+AI.swift` ≤ 790 lines by keeping all reasoning/bilingual UI inside `PlumeReaderUI`.
- Rust must remain `#![forbid(unsafe_code)]`; Swift must use zero third-party packages.
- Full EN & ZH localization parity in `ReaderAiReasoningL10n.swift`.

## 4. Architecture & Data Flow
1. **Rust `plume-ai`**:
   - `crates/plume-ai/src/streaming_tasks_reasoning.rs`:
     - `pub async fn summarize_stream_with_reasoning<FA, FR>(&self, subject: &str, body: &str, output_language: Option<&str>, mut on_delta: FA, mut on_reasoning: FR) -> Result<(AiSummaryResult, String)>`
     - `pub async fn draft_reply_stream_with_reasoning<FA, FR>(&self, subject: &str, from: &str, body: &str, instruction: Option<&str>, output_language: Option<&str>, mut on_delta: FA, mut on_reasoning: FR) -> Result<(String, String, String)>`
   - Reuse the exact prompt construction from `tasks.rs` (`summarize_stream` / `draft_reply_stream`) and call `self.complete_with_reasoning_stream(&system, &prompt, &mut on_delta, &mut on_reasoning).await`.
2. **Rust `plume-daemon`**:
   - `handle_ai_summarize_stream`: calls `client.summarize_stream_with_reasoning(...)`, emitting `DaemonEvent::AiStreamDelta { kind: "summarize", .. }` and `DaemonEvent::AiStreamDelta { kind: "summarize_reasoning", .. }`. Demo path emits 3–4 short reasoning chunks with `kind: "summarize_reasoning"` before streaming the demo summary.
   - `handle_ai_draft_reply_stream`: calls `client.draft_reply_stream_with_reasoning(...)`, emitting `kind: "draft_reply"` and `kind: "draft_reply_reasoning"`. Demo path likewise emits realistic reasoning chunks.
3. **Swift State & UI**:
   - `ReaderAiStreamReasoningHub.shared`: keyed by `messageId` (plus active `streamId` guard so stale/cancelled streams never overwrite newer ones), storing `summaryReasoningText`, `isSummaryReasoningStreaming`, `summaryStartedAt`, `summaryElapsedMs`, and `draftReasoningText`, `isDraftReasoningStreaming`, `draftElapsedMs`.
   - `ReaderAiSummaryBilingualEngine`: translates `AiSummaryResult` into the selected secondary language via `client.aiCompleteText` (`responseFormat: "json"`, schema `{"tldr": "...", "bullet_points": ["..."]}`), respecting active `TranslationGlossaryStore` entries and falling back deterministically in `--demo` / offline mode.
   - `MessageDetailView+AI.swift`: embeds `ReaderAiReasoningTraceView(messageId: detail.summary.id, localeCode: store.effectiveLocaleCode)` right below the header of `aiResultCard`, and embeds `ReaderAiSummaryBilingualBarView(store: store, detail: detail, summary: summary)` inside `aiSummarySection(summary)`.
