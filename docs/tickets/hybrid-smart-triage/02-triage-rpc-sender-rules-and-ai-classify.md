# 02: Triage RPCs, Remembered Sender Routing & On-Demand AI Classification

**What to build:** Expose daemon RPCs and AI client support so users can reclassify any message (optionally remembering the sender's routing category for all current and future messages from that sender) or trigger on-demand AI semantic re-classification returning a structured category and concise one-line rationale, with full Demo Mode support and `MessageUpdated` + `counts_updated` real-time event emission.

**Blocked by:** 01 (Core Triage Classifier, SQLite Schema & Inbox Category Filtering)

**Status:** done

- [x] `plume-protocol` defines parameter/result structs for `messages.set_category` (`message_id`, `category`, `apply_to_sender`), `ai.classify_message` (`message_id`, optional `output_language`), and extends `messages.list` (`category_filter`) and `sender_prefs.upsert` (`default_category`).
- [x] `plume-ai` implements `AiClient::classify_message` returning structured `{ category, reason }` with safe JSON fence stripping and invalid-category fallback, verified against a local mock HTTP server.
- [x] `plume-daemon` handles `messages.set_category` (updating message with `category_source = "manual"`, optionally saving `sender_preferences.default_category` and retroactively updating non-manual messages from that sender, emitting `MessageUpdated` and `counts_updated`) and `ai.classify_message` (persisting `category_source = "ai"`, emitting events, supporting Demo Mode bilingual fallback, and returning a clear error when AI is disabled in non-demo mode).
- [x] `plume-daemon` and `plume-ai` integration tests verify all new RPCs, sender preference persistence, event emission, and error paths; `cargo test --workspace` and `cargo clippy --workspace --all-targets -- -D warnings` pass.
