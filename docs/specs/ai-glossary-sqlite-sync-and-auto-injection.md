# Spec: SQLite Translation Glossary Persistence, Daemon Auto-Injection & Bidirectional Sync Studio

## Problem & Motivation
Plume Mail's Translation Glossary (`TranslationGlossaryStore`) currently lives exclusively inside macOS `UserDefaults` on the Swift side. As a result:
1. The Rust daemon (`plume-daemon`), CLI (`plume-cli`), MCP Server, and `ai.translate_text` RPC cannot automatically enforce the user's saved domain terminology unless every caller manually serializes and passes `glossary` on every call.
2. There is no durable SQLite single-source-of-truth for translation glossary rules inside `PLUME_HOME/plume.db`, no daemon-side term-matching preview, and no portable CSV/TSV import-export workflow inside `TranslationGlossarySheetView`.

## Goals
1. **Rust SQLite Schema & Store Ops (`plume-store`)**:
   - Add `translation_glossary` table (idempotent `CREATE TABLE IF NOT EXISTS` + `schema_version = 16`) in `crates/plume-store/src/schema.rs`:
     - `id TEXT PRIMARY KEY`
     - `source_term TEXT NOT NULL`
     - `source_norm TEXT NOT NULL UNIQUE` (lowercased trimmed key for deterministic deduplication)
     - `target_term TEXT NOT NULL DEFAULT ''`
     - `preserve_original INTEGER NOT NULL DEFAULT 0`
     - `note TEXT NOT NULL DEFAULT ''`
     - `domain TEXT NOT NULL DEFAULT 'general'`
     - `is_enabled INTEGER NOT NULL DEFAULT 1`
     - `created_at_ts INTEGER NOT NULL`
     - `updated_at_ts INTEGER NOT NULL`
   - Implement clean rusqlite operations in `crates/plume-store/src/ops/translation_glossary.rs` and async wrappers in `crates/plume-store/src/store_translation_glossary.rs`:
     - `list_translation_glossary(query, domain, enabled_only)`
     - `upsert_translation_glossary_batch(entries, now_ts)` (case-insensitive upsert on `source_norm`)
     - `replace_translation_glossary(entries, now_ts)` (atomic transactional sync snapshot)
     - `delete_translation_glossary(ids)`
     - `match_translation_glossary_for_text(text, max_items)` (case-insensitive substring/word-boundary matcher returning matched enabled entries for prompt injection & preview).
2. **Protocol & Daemon RPC + Automatic Injection (`plume-protocol` + `plume-daemon`)**:
   - Define typed RPC structs in `crates/plume-protocol/src/translation_glossary.rs` and re-export from `crates/plume-protocol/src/lib.rs`:
     - `TranslationGlossaryRecord`, `TranslationGlossaryListParams/Result`, `TranslationGlossaryUpsertParams/Result`, `TranslationGlossarySyncParams/Result`, `TranslationGlossaryDeleteParams/Result`, `TranslationGlossaryMatchPreviewParams/Result`.
   - Implement `crates/plume-daemon/src/rpc/ai_glossary.rs` and register in `crates/plume-daemon/src/rpc/mod.rs`:
     - `ai.glossary_list` (with demo-mode overlay when SQLite table is empty & `demo_mode` is true)
     - `ai.glossary_upsert`
     - `ai.glossary_delete`
     - `ai.glossary_sync_replace`
     - `ai.glossary_match_preview` (returns which stored glossary rules match a sample text + effective injection count)
   - **Daemon Auto-Injection in `crates/plume-daemon/src/rpc/ai_polish_translate.rs`**:
     - In `handle_ai_translate_text`, automatically load enabled SQLite glossary entries matching the request's `subject + body` (or top active entries up to 40) and merge them with caller-supplied `p.glossary` (caller-supplied entries override stored ones by `source_norm`), so every `ai.translate_text` call across Swift, CLI, and MCP automatically respects the persisted SQLite glossary!
3. **Swift Client, Bidirectional Sync Engine & Atelier Sync Bar (`PlumeClient` + `PlumeReaderKit` + `PlumeReaderUI`)**:
   - `apple/Sources/PlumeClient/PlumeClient+TranslationGlossary.swift`: typed RPC methods for `ai.glossary_list`, `ai.glossary_upsert`, `ai.glossary_delete`, `ai.glossary_sync_replace`, `ai.glossary_match_preview`.
   - `apple/Sources/PlumeReaderKit/TranslationGlossarySync{Models,L10n,Engine}.swift`:
     - Pure deterministic bidirectional merge algorithm (`mergeLocalAndDaemon(local:daemon:)` deduplicating by normalized source term, preserving enabled flags and richer notes).
     - Portable CSV / TSV parser & exporter (RFC 4180 quoting: `source,target,preserve_original,note,enabled`) so users can share corporate terminology sheets from Excel/Numbers/Notion.
     - Complete EN + ZH-Hans symmetric localization catalog.
   - `apple/Sources/PlumeReaderUI/Views/TranslationGlossarySyncBarView.swift` + minimal hook in `TranslationGlossarySheetView.swift`:
     - Compact Atelier status bar showing **SQLite Daemon Sync Status** (synced count, auto-injection active badge, last synced indicator), one-click **Sync Now (Merge)**, **Push to Daemon**, **Import CSV/TSV**, **Export CSV**, and a **Live Match Probe** popover calling `ai.glossary_match_preview` against the active email (or custom sample) to prove which rules the Rust daemon will auto-inject.

## Non-Goals
- Do NOT touch `crates/plume-ai/src/translation.rs`, `crates/plume-daemon/src/rpc/ai_translate_stream.rs`, `MessageDetailView*.swift`, `SettingsView+AI.swift`, or `AppStore+Events.swift` (all owned by in-flight tickets).
- Strictly `#![forbid(unsafe_code)]` in all Rust modules; zero third-party Swift dependencies.

## Line-Limit Discipline
- `crates/plume-store/src/lib.rs` (currently 772 lines): add ≤ 6 lines (`mod store_translation_glossary;` and re-export of stored structs from `ops`).
- `crates/plume-store/src/schema.rs` (currently 679 lines): add ≤ 26 lines.
- `crates/plume-daemon/src/rpc/ai_polish_translate.rs` (currently 644 lines): add ≤ 25 lines calling a helper in `ai_glossary.rs`.
- `apple/Sources/PlumeReaderUI/Views/TranslationGlossarySheetView.swift` (currently 691 lines): add ≤ 18 lines embedding `TranslationGlossarySyncBarView`.
