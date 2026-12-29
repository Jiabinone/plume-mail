# 03: End-to-End AI Streaming Engine — Provider SSE/ACP, Daemon EventBus & Cancellation

**What to build:** Deliver incremental AI token streaming from upstream LLM providers (OpenAI Chat Completions SSE, OpenAI Responses API SSE with JSON fallback, Local CLI ACP live `agent_message_chunk`, and headless CLI fallback) through the Rust daemon's existing `DaemonEvent` bus with non-blocking streaming RPCs, immediate SQLite `ai_cache` fast-path hits, cache write-back on completion, explicit stream cancellation, and realistic Demo Mode streaming.

**Blocked by:** None (can start immediately)

**Status:** done

- [x] `plume-ai` supports streaming completion across OpenAI Chat Completions (`stream: true` SSE), OpenAI Responses API (`response.output_text.delta` SSE with non-SSE JSON fallback), Local CLI ACP (`agent_message_chunk` live callback), and headless CLI fallback, verified via local mock HTTP SSE servers and mock ACP stdio tests.
- [x] Streaming summaries use plain editorial line framing (Line 1 TL;DR + `- ` bullet lines) paired with a deterministic incremental parser that produces a canonical `AiSummaryResult` (never exposing raw JSON brackets) and persists it to SQLite `ai_cache` upon completion.
- [x] `plume-protocol` adds backward-compatible snake_case `DaemonEvent` variants (`ai_stream_delta`, `ai_stream_completed`, `ai_stream_error`) with round-trip serialization tests.
- [x] Daemon RPC exposes `ai.summarize_stream`, `ai.draft_reply_stream`, and `ai.cancel_stream` backed by an active-stream cancellation registry; cache hits return immediately without re-streaming, `ai.cancel_stream` aborts in-flight tasks promptly and emits `ai_stream_error { canceled: true }`, and Demo Mode simulates realistic chunked streaming (reflecting custom draft instructions).
- [x] Full Rust (`cargo test --workspace && cargo clippy --workspace --all-targets -- -D warnings`) passes cleanly.
