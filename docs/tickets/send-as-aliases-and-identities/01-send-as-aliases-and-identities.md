# 01: Send-As Aliases, Per-Alias Identities & Reply-To Routing

**What to build:** End-to-end per-account Send-As Aliases across Rust (`plume-core`, `plume-protocol`, `plume-store` schema v11, `plume-smtp`, `plume-daemon` RPC + `--demo`) and native macOS SwiftUI (Settings → Accounts alias manager + Compose `From` identity picker with smart reply-alias auto-selection and per-alias signature switching), with 100% EN/ZH localization parity.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

## Owned Paths (Strict Boundary)
Only create or modify files within these paths:
- `crates/plume-core/src/aliases.rs`
- `crates/plume-core/src/types.rs`
- `crates/plume-core/src/lib.rs`
- `crates/plume-protocol/src/lib.rs`
- `crates/plume-store/src/schema.rs`
- `crates/plume-store/src/ops.rs`
- `crates/plume-store/src/lib.rs`
- `crates/plume-smtp/src/lib.rs`
- `crates/plume-daemon/src/rpc.rs`
- `crates/plume-daemon/src/scheduler.rs`
- `crates/plume-daemon/src/demo.rs`
- `apple/Sources/PlumeModels/SendAsAliasModels.swift`
- `apple/Sources/PlumeModels/SendAsAliasL10n.swift`
- `apple/Sources/PlumeClient/PlumeClient+SendAsAlias.swift`
- `apple/Sources/PlumeApp/Views/SendAsAliasesSectionView.swift`
- `apple/Sources/PlumeApp/Views/SettingsView.swift`
- `apple/Sources/PlumeApp/Views/ComposeWindowView.swift`
- `apple/Tests/PlumeModelsTests/SendAsAliasTests.swift`

## Acceptance Criteria

- [ ] **Rust Core Domain & Validation (`plume-core`)**: `SendAsAlias` and `SendAsAliasInput` are implemented under `#![forbid(unsafe_code)]`; normalization and validation reject invalid emails, CRLF/control-character header injection, and oversized fields; `SendRequest` and `OutboxItem` support optional `from_email`, `from_name`, and `reply_to` with backward-compatible `#[serde(default)]`.
- [ ] **SQLite Schema v11 & Store Ops (`plume-store`)**: Idempotent schema v11 migration creates `send_as_aliases` with `UNIQUE(account_id, email_lower)` and adds `from_alias_email`, `from_display_name`, `reply_to` to `outbox`; `list_send_as_aliases`, `upsert_send_as_alias`, `delete_send_as_alias`, and `set_default_send_as_alias` enforce single-default-per-account atomically and are covered by unit tests.
- [ ] **Daemon RPC, SMTP Delivery & Demo Mode (`plume-protocol`, `plume-smtp`, `plume-daemon`)**: `alias.list`, `alias.upsert`, `alias.delete`, and `alias.set_default` RPCs are wired; `send.enqueue` validates that any requested `from_email` matches the account primary email or a registered alias for that account; `plume-smtp` emits the custom `From:` and `Reply-To:` headers while authenticating with the owning account credentials; `--demo` seeds realistic aliases for the demo work account.
- [ ] **Settings → Accounts Alias Manager (`SendAsAliasesSectionView`, `SettingsView`)**: Accounts settings displays a clean Send-As Aliases section per account with inline Add/Edit form (alias email, display name, optional Reply-To, optional signature), validation messages, Set Default toggle, and Delete action backed by daemon RPCs.
- [ ] **Compose Identity Picker & Smart Reply Matching (`ComposeWindowView`, `SendAsAliasModels`)**: Compose `From` picker displays primary account + all configured Send-As aliases; replying to an email addressed to a configured alias auto-selects that alias; switching identity updates per-alias signature cleanly without clobbering drafted body text; sending (both Plain and Markdown HTML) forwards `from_email`, `from_name`, and `reply_to` via `PlumeClient+SendAsAlias.swift` while keeping the 660px Compose layout overflow-free.
- [ ] **EN/ZH Parity & Quality Gates**: `SendAsAliasL10n` has 100% EN/ZH key & placeholder parity tested in `SendAsAliasTests.swift`; `cargo test --workspace`, `cargo clippy --workspace --all-targets -- -D warnings`, `swift test --package-path apple`, and Zero-Hijack UI QA (`decision-gate` `ui-qa`) pass across Light/Dark & EN/ZH.
