# 01: Per-Sender Reading Preferences — Store, RPC & Resolution Engine

**What to build:** Persist and resolve normalized per-sender reading preferences (auto-translate override, preferred translation display mode, preferred translation engine, and Light Paper vs. Dark Adaptive preference) end-to-end across local SQLite storage, daemon JSON-RPC, Swift client transport, and a pure precedence resolution engine.

**Blocked by:** None (can start immediately)

**Status:** done

- [x] SQLite `sender_preferences` table stores nullable per-sender preferences keyed by normalized email address (`trim().lowercased()`), and automatically prunes rows when all preference fields are cleared to `null`.
- [x] Daemon JSON-RPC exposes `sender_prefs.get`, `sender_prefs.list`, `sender_prefs.upsert`, and `sender_prefs.delete`, verified through `rpc::dispatch_rpc` tests covering case-insensitive normalization, partial merge/update, and empty-row pruning.
- [x] Swift models and `PlumeAPIClient` expose typed `SenderPreference` and all four `sender_prefs.*` RPC calls, verified through a real local Unix-socket client contract test.
- [x] Pure `SenderPreferenceResolver` deterministically resolves effective reading behavior (`shouldAutoTranslate`, `targetLanguage`, `engine`, `displayMode`, `forceLightPaper`) with strict precedence (in-session manual override > per-sender preference > global defaults), verified by unit tests across the full precedence matrix.
- [x] Full Rust (`cargo test --workspace && cargo clippy --workspace --all-targets -- -D warnings`) and Swift (`swift test --package-path apple`) suites pass cleanly.
