# Spec: Per-Sender Reading Preferences & End-to-End AI Streaming

## Problem Statement

With Plume Mail's high-frequency Translation and AI Assistant upgrades now live (SQLite translation cache, auto-translate foreign emails toggle, AI todo actions, draft-reply quick-intent popover, and single-key shortcuts), two remaining friction points directly affect daily reading velocity and perceived responsiveness:

1. **Repetitive per-sender adjustments**: Users routinely receive recurring newsletters, CI alerts, receipts, and colleague threads from the same senders. Even with a global auto-translate toggle and Dark Adaptive HTML rendering, a sender whose heavily styled newsletter looks best on **Light Paper** must be toggled manually every time a new issue arrives, and a foreign newsletter a user prefers to read in **Bilingual** mode (or skip translating altogether) forces repeated clicks on every message.
2. **Perceived AI latency (3–12s spinner wait)**: Calling cloud LLMs or local CLI agents (`agy` / `codex-acp`) for AI summaries or reply drafts currently blocks behind a static loading spinner until the entire response completes. Even when the model emits its first token within 400ms, the user sees nothing until the final token arrives—and cannot cancel a slow generation cleanly without waiting or leaving an orphaned background request.

## Solution

Deliver two cohesive, privacy-first upgrades that reuse Plume Mail's existing local SQLite engine, JSON-RPC / EventBus architecture, and Plume Atelier UI system:

1. **Per-Sender Reading Preferences (`SenderPreference`)**:
   - Store lightweight, normalized per-sender reading preferences in the local SQLite database: Light Paper preference (`force_light_paper`), translation auto-behavior override (`auto_translate`: inherit / always / never), preferred display mode (`translated` / `bilingual` / `original`), and preferred translation engine (`system` / `ai`).
   - Apply a deterministic precedence chain when opening any email: **in-session manual override > per-sender saved preference > global default**.
   - Keep the UI calm and transparent: toggling Light Paper in Dark Mode seamlessly remembers that sender's paper preference, the translation capsule's `🌐` menu offers one-click "Remember for this sender / Reset sender preference", and Settings lists all remembered senders with one-click reset.
2. **End-to-End AI Streaming (Summary & Draft Reply)**:
   - Stream incremental tokens end-to-end from upstream providers (**OpenAI Chat Completions SSE**, **OpenAI Responses API SSE**, and **Local CLI ACP `agent_message_chunk`**) through the Rust daemon's existing `DaemonEvent` bus (Unix socket `events.subscribe` and remote HTTP SSE `/events`) straight into the macOS Reading Pane and Compose window.
   - Start streams via non-blocking RPC calls (`ai.summarize_stream`, `ai.draft_reply_stream`) that return immediately with a `stream_id` (or instant cached result on SQLite `ai_cache` hit) and support explicit cancellation (`ai.cancel_stream`) on message switch, `Esc`, or clicking Stop.
   - Format streamed summaries cleanly so users read progressive TL;DR + bullet points from the first token—never raw JSON syntax—and persist the final structured `AiSummaryResult` into SQLite `ai_cache` on completion so re-opening the email remains 0ms instant.

## User Stories

### Per-Sender Reading Preferences
1. As a Dark Mode reader, I want toggling "Light Paper" on a sender's HTML newsletter to be remembered for that sender, so that future newsletters from the same sender open on Light Paper automatically without blinding dark-mode inversions.
2. As a Dark Mode reader, I want toggling back to "Dark Adaptive" on a previously Light-Paper sender to update or clear that sender's paper preference immediately, so that I always remain in control.
3. As a bilingual reader, I want to save "Always translate" or "Never auto-translate" for a specific sender from the translation capsule menu, so that foreign newsletters I always translate open translated automatically while English code/dev alerts I read natively stay untouched even when global auto-translate is on.
4. As a reader studying foreign newsletters, I want to remember "Bilingual" display mode or "AI Model" engine for a specific sender, so that opening their next email restores my preferred reading mode and engine automatically.
5. As a user opening an email with a saved sender preference, I want per-sender auto-translation to hit the SQLite translation cache first and fall back to the saved (or default) engine, so that previously viewed messages still render in 0ms.
6. As a user who manually switches display mode or closes translation while reading an email, I want my manual action to take immediate priority for the current reading session without fighting the remembered sender preference.
7. As a privacy-conscious user, I want sender preferences matched strictly by normalized email address (`trim().lowercased()`) and stored locally in my daemon SQLite database, so that preferences sync seamlessly across local/remote Plume clients without leaking metadata externally.
8. As a user managing overrides, I want to view all senders with saved translation or paper preferences inside Settings and reset any sender in one click, so that no hidden rule ever becomes permanent or mysterious.
9. As a user switching rapidly between messages (`j`/`k`), I want per-sender preference lookup to complete asynchronously with message-ID guards and zero UI stutter, so that fast triage stays 0ms responsive.

### End-to-End AI Streaming
10. As a user clicking "Summarize" (or pressing `S` / `⇧⌘S`), I want the summary text to appear progressively word-by-word within the first second instead of waiting for the full response, so that AI analysis feels instantaneous.
11. As a user watching a streaming summary, I want to see clean human-readable TL;DR text and bullet points—never raw JSON braces, quotes, or markdown code fences—so that the reading experience maintains Plume Atelier editorial polish.
12. As a user clicking an AI Draft Reply preset or submitting a one-line custom instruction (or pressing `⌥⌘R`), I want the Compose window to open immediately and stream the generated reply directly into the body editor, so that I can start reading and editing without staring at a blocked toolbar.
13. As a user generating a streaming summary or draft reply, I want a subtle "Stop" control (and `Esc` key support) that cancels the in-flight upstream HTTP/ACP stream immediately, so that I don't waste tokens or wait for unwanted output.
14. As a user switching to another email mid-stream, I want the previous message's AI stream to cancel automatically and never leak stale chunks into the newly selected email, so that displayed AI output always matches the open message.
15. As a user re-opening an email whose summary finished streaming earlier, I want the cached structured summary to load in 0ms from SQLite `ai_cache` without re-streaming or re-spending tokens.
16. As a user using OpenAI Chat Completions, OpenAI Responses API, or Local CLI ACP (`agy` / `codex-acp`), I want streaming to work across all three backends and fall back gracefully to single-shot completion if an endpoint or headless CLI does not support SSE/ACP streaming.
17. As a user connecting to a remote self-hosted Plume daemon over HTTP + SSE, I want AI stream deltas to flow over the existing `/events` SSE channel with zero extra ports or WebSocket setup.
18. As a user encountering a network drop or API error mid-stream, I want any partial output handled cleanly alongside a clear error banner and Retry action, never leaving the UI stuck in an infinite loading state.
19. As a user with macOS Reduce Motion enabled, I want streaming text updates to appear cleanly without distracting pulsing or blinking cursor animations.
20. As a user in Demo Mode (`--demo`), I want AI streaming to simulate realistic incremental token delivery (respecting custom draft instructions) so that visual QA and demos exercise the exact same streaming state machine.

## Implementation Decisions

### 1. Per-Sender Preference Data Model & Storage
- **Storage**: Add a `sender_preferences` table in the local SQLite store keyed by normalized `sender_addr` (`trim().lowercased()`), storing nullable preference columns:
  - `auto_translate`: optional tri-state (`null` = inherit global, `1` = always, `0` = never)
  - `display_mode`: optional string (`"translated"` | `"bilingual"` | `"original"`)
  - `engine`: optional string (`"system"` | `"ai"`)
  - `force_light_paper`: optional boolean (`null` = inherit Dark Adaptive, `1` = Light Paper, `0` = explicit Dark Adaptive)
  - `updated_at_ts`: Unix timestamp
- **Auto-pruning**: Upserting a `SenderPreference` where all optional fields are `null` deletes the row so the table stays clean and Settings never displays empty entries.
- **RPC Contract**: Add four JSON-RPC methods to the daemon protocol:
  - `sender_prefs.get` (`{ sender_addr }`) → `SenderPreference | null`
  - `sender_prefs.list` (`{}`) → `[SenderPreference]`
  - `sender_prefs.upsert` (`{ preference }`) → `SenderPreference | null` (returns `null` when pruned)
  - `sender_prefs.delete` (`{ sender_addr }`) → `{ deleted: bool }`
- **Pure Resolution Engine**: Place a pure, side-effect-free `SenderPreferenceResolver` in the shared Swift models package to resolve effective reading behavior `(shouldAutoTranslate, targetLanguage, engine, displayMode, forceLightPaper)` from `(senderPref, globalSettings, detectedSourceLanguage, nativeTarget)`. This keeps all precedence logic deterministically testable without UI or database mocks.

### 2. End-to-End AI Streaming Architecture
- **Reuse Existing Event Bus (No Second Transport)**:
  - Keep non-streaming `ai.summarize` and `ai.draft_reply` intact for backward compatibility.
  - Add three JSON-RPC methods:
    - `ai.summarize_stream` (`{ message_id, output_language?, stream_id? }`) → `{ stream_id, cached?: AiSummaryResult }`
    - `ai.draft_reply_stream` (`{ message_id, instruction?, output_language?, stream_id? }`) → `{ stream_id, subject }`
    - `ai.cancel_stream` (`{ stream_id }`) → `{ canceled: bool }`
  - Extend `DaemonEvent` (snake_case `type` tag, backward-compatible with older clients) with three variants:
    ```
    ai_stream_delta     { stream_id, message_id, kind: "summarize" | "draft_reply", delta }
    ai_stream_completed { stream_id, message_id, kind: "summarize" | "draft_reply", result }
    ai_stream_error     { stream_id, message_id, kind: "summarize" | "draft_reply", error, canceled }
    ```
- **Daemon Stream Registry & Cancellation**:
  - Maintain an in-memory `active_ai_streams: Mutex<HashMap<String, CancellationHandle>>` map on `DaemonState`.
  - Dropping or canceling the handle aborts the spawned streaming task (closing the upstream HTTP stream or killing the sandboxed CLI child via `kill_on_drop(true)`), removes the registry entry, and emits `ai_stream_error { canceled: true }`.
- **Provider Streaming Pipeline (`plume-ai`)**:
  - Add a streaming completion method accepting an async delta callback (`FnMut(String)` / `mpsc::UnboundedSender<String>`):
    - **Chat Completions**: sends `"stream": true`, parses SSE `data:` lines for `choices[0].delta.content`, stops on `[DONE]`.
    - **Responses API**: sends `"stream": true`, parses SSE `response.output_text.delta` events for `delta`, falls back cleanly to non-streaming if the proxy rejects streaming or returns `application/json`.
    - **Local CLI ACP**: forwards `agent_message_chunk` text deltas directly as they arrive over JSON-RPC stdio instead of buffering silently until `prompt` completes.
    - **Headless CLI**: falls back to emitting the completed output once ready.
- **Human-Readable Summary Stream Framing**:
  - For streaming summaries, instruct the model to output plain editorial lines (first line: concise TL;DR; subsequent lines starting with `- `: bullet points; no JSON wrapper, no markdown fences).
  - Both Rust and Swift share an identical lightweight incremental parser (`parseStreamingSummary`) that splits progressive text into `(tldr, bulletPoints)` in real time and produces a canonical `AiSummaryResult` persisted to `ai_cache` upon completion.
- **macOS Client State Machine (`AppStore` + Views)**:
  - Track `activeSummaryStreamId` / `activeDraftStreamId`, `streamingSummary` (`AiSummaryResult?`), and `isStreamingDraft` cleanly.
  - Ignore any event whose `stream_id` or `message_id` does not match the active request (zero cross-message contamination).
  - For `draft_reply_stream`: open the Compose window immediately with `to`, `subject`, and `inReplyTo` prefilled, show a compact subtle streaming status pill with a Stop button in the Compose footer, and append incoming deltas smoothly into the draft body; if the user begins typing manually, stop overwriting or pause streaming cleanly.

## Testing Decisions

Tests will live strictly at **public seams**, verifying observable behavior rather than private helpers or mocked internals:

1. **Store & Daemon RPC Seam (`plume-store` / `plume-daemon`)**:
   - Test `sender_prefs.upsert` / `get` / `list` / `delete` through `rpc::dispatch_rpc`: case-insensitive email normalization, partial updates preserving untouched fields, and auto-pruning when all fields clear to `null`.
   - Test `ai.summarize_stream`, `ai.draft_reply_stream`, and `ai.cancel_stream` through `rpc::dispatch_rpc` + `events_tx.subscribe()` against a local mock HTTP SSE server:
     - Verify ordered `ai_stream_delta` events followed by `ai_stream_completed`, plus SQLite `ai_cache` hit returning `cached` immediately on the second summarize call.
     - Verify `ai.cancel_stream` aborts a slow/stalled mock stream promptly and emits `ai_stream_error { canceled: true }`.
2. **Upstream Provider SSE & ACP Seam (`plume-ai`)**:
   - Test OpenAI Chat Completions SSE streaming, Responses API SSE streaming, non-SSE JSON fallback, and ACP `agent_message_chunk` delta forwarding using local `TcpListener` mock servers and mock ACP stdio scripts (matching existing prior art in `plume-ai` unit tests).
   - Test incremental summary line parser (`TL;DR` + `- bullet` lines, empty lines, single-line fallback) into `AiSummaryResult`.
3. **Protocol & Swift Models Seam (`plume-protocol` / `PlumeModels` / `PlumeClient`)**:
   - Test `DaemonEvent` round-trip serialization/decoding for all 3 `ai_stream_*` variants in both Rust and Swift.
   - Test `SenderPreferenceResolver` precedence matrix (per-sender override vs global auto-translate vs Dark Adaptive vs Light Paper) as pure unit tests in `PlumeAppTests`.
   - Test `PlumeAPIClient` Unix-socket wire contracts for `sender_prefs.*` and `ai.*_stream` / `ai.cancel_stream` + live event stream delivery via `subscribeEvents()`.
   - Enforce EN/ZH localization parity and zero orphaned keys via existing `PlumeAppTests` guards.
4. **Visual & Interaction Gate (Zero-Hijack macOS UI Verification)**:
   - Capture background screenshots of streaming summary state, streaming draft Compose state, per-sender preference menu, and Settings sender-preferences list via `peekaboo`, gating every surface through `decision-gate --preset ui-qa` (`PASS`, `exit_code: 0`).

## Out of Scope

- Domain-wide wildcard rules (e.g. `*@github.com`)—sender preferences are keyed strictly by exact normalized email address for predictability; domain rules can be layered later without schema migration if needed.
- Streaming for HTML layout-preserving translation (`[SEG N]` chunks) or `ai.extract_todos`—translation already caches aggressively in SQLite and chunks HTML segments, while todo extraction returns compact JSON arrays where streaming adds visual churn without value.
- Cloud syncing of sender preferences outside the user's own Plume daemon SQLite database.
- Multi-turn conversational AI chat inside the reading pane.

## Further Notes

- Both tracks are architecturally independent at the storage/provider layer and converge cleanly in the Reading Pane & Settings UI, allowing tracer-bullet vertical slices to land green one by one without long-lived unverified branches.
- The `ai.summarize_stream` plain-text framing eliminates the classic "flashing raw JSON tokens" anti-pattern while remaining 100% compatible with existing `AiSummaryResult` cache entries already stored in `ai_cache`.
