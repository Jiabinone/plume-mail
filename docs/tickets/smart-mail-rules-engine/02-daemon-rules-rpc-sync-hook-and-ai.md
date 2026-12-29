# 02: Daemon Rules RPCs, Incoming Sync Hook & AI Natural-Language Rule Authoring

**What to build:** Expose `rules.list`, `rules.upsert`, `rules.delete`, `rules.preview`, `rules.run`, and `ai.parse_rule` in `plume-daemon` / `plume-ai` / `plume-protocol`, wire automatic rule execution onto newly synced Inbox messages (without re-triggering on already-seen messages) and demo incoming simulation, and seed demo rules for instant exploration.

**Blocked by:** 01: Core Mail Rules Engine & SQLite Store Execution

**Status:** done

- [x] `plume-protocol` defines typed RPC request/response structs for `rules.list`, `rules.upsert`, `rules.delete`, `rules.preview`, `rules.run`, and `ai.parse_rule`.
- [x] `plume-ai::AiClient::parse_mail_rule` translates natural-language Chinese/English rule requests into structured JSON `MailRule` drafts + brief explanation, strips fenced JSON cleanly, validates against `plume_core::validate_rule`, and rejects invalid/unsupported actions cleanly.
- [x] `plume-daemon` serves all `rules.*` and `ai.parse_rule` RPCs (including live read-only `preview` in `ai.parse_rule`, deterministic demo-mode `ai.parse_rule`, and best-effort remote flag/move propagation on `rules.run` + incoming rule matches).
- [x] `sync_folder` and `demo.simulate_incoming` run enabled rules on genuinely newly-arrived Inbox messages (never re-triggering on already-stored messages during re-sync), suppress desktop `NewMessage` notifications when a rule marks the message read or moves/archives it out of Inbox, and emit `MessageUpdated` + `CountsUpdated`.
- [x] `demo::seed_demo_data` seeds 2 realistic example rules so Settings → Rules is immediately demonstrable in `--demo` mode.
- [x] Full Rust workspace tests and `cargo clippy --workspace --all-targets -- -D warnings` pass cleanly.
