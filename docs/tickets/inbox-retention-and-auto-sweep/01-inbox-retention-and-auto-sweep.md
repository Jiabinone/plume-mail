# Ticket `inbox-retention-and-auto-sweep-01`: Auto-Expiry & Inbox Retention Policies

## Goal
Deliver full-stack **Auto-Expiry & Inbox Retention Policies** across Rust Core, SQLite schema v12, JSON-RPC daemon + background scheduler, `--demo` fixtures, and macOS SwiftUI Rules Settings with dry-run preview and one-click sweep.

## Spec Reference
- `docs/specs/inbox-retention-and-auto-sweep.md`

## Strictly Owned Paths
- `crates/plume-core/src/retention.rs`
- `crates/plume-core/src/lib.rs`
- `crates/plume-store/src/schema.rs`
- `crates/plume-store/src/ops/retention.rs`
- `crates/plume-store/src/ops/mod.rs`
- `crates/plume-store/src/lib.rs`
- `crates/plume-store/src/ops/tests/retention_tests.rs`
- `crates/plume-store/src/ops/tests/mod.rs`
- `crates/plume-protocol/src/retention.rs`
- `crates/plume-protocol/src/lib.rs`
- `crates/plume-daemon/src/rpc/retention.rs`
- `crates/plume-daemon/src/rpc/mod.rs`
- `crates/plume-daemon/src/scheduler.rs`
- `crates/plume-daemon/src/demo/fixtures.rs`
- `crates/plume-daemon/src/demo/mod.rs`
- `crates/plume-daemon/src/tests/retention_tests.rs`
- `crates/plume-daemon/src/tests/mod.rs`
- `apple/Sources/PlumeModels/RetentionModels.swift`
- `apple/Sources/PlumeModels/RetentionL10n.swift`
- `apple/Sources/PlumeClient/PlumeClient+Retention.swift`
- `apple/Sources/PlumeApp/State/RetentionController.swift`
- `apple/Sources/PlumeApp/Views/RetentionPoliciesView.swift`
- `apple/Sources/PlumeApp/Views/SettingsView+Rules.swift`
- `apple/Tests/PlumeModelsTests/RetentionModelsTests.swift`

## Implementation Checklist
1. **Rust Core (`plume-core`)**:
   - Add `RetentionScope`, `RetentionAction`, `RetentionPolicy`, `RetentionPreview`, `RetentionRunResult`, domain/days validation helpers, and `default_retention_presets()`.
2. **SQLite Store (`plume-store`)**:
   - Add schema v12 `retention_policies` migration in `schema.rs`.
   - Implement `list_retention_policies`, `upsert_retention_policy`, `delete_retention_policy`, `preview_retention_policy`, `execute_retention_policy`, `execute_due_retention_policies` in `ops/retention.rs` and expose on `Store`.
   - Verify guardrails: never match Starred/Pinned/VIP when excluded, never match unread when `only_if_read = true`, never touch Sent/Drafts/Trash/Archive/Spam.
   - Add thorough unit tests in `ops/tests/retention_tests.rs`.
3. **Protocol, Daemon RPC, Scheduler & Demo**:
   - Add protocol structs in `plume-protocol/src/retention.rs`.
   - Add `retention.list`, `retention.upsert`, `retention.delete`, `retention.preview`, `retention.run` in `rpc/retention.rs` and wire in `rpc/mod.rs`.
   - Wire periodic sweep in `scheduler.rs` (skipped in `demo_mode`).
   - Seed 3 demo retention policies and ensure aged demo messages produce non-zero dry-run preview matches in `--demo`.
   - Add daemon RPC tests in `crates/plume-daemon/src/tests/retention_tests.rs`.
4. **Swift Models, Client & SwiftUI UI**:
   - Add `RetentionModels.swift`, `RetentionL10n.swift` (100% EN/ZH-Hans parity), `PlumeClient+Retention.swift`, `RetentionController.swift`, and `RetentionPoliciesView.swift`.
   - Embed `RetentionPoliciesView(store: store)` cleanly in `SettingsView+Rules.swift`.
   - Add Swift unit tests in `RetentionModelsTests.swift` (JSON decoding/encoding, preset validation, EN/ZH L10n key parity).

## Acceptance Criteria & Verification
- `cargo clippy --workspace --all-targets -- -D warnings` passes cleanly.
- `cargo test -p plume-core -p plume-store -p plume-protocol -p plume-daemon retention` passes.
- `swift test --package-path apple --disable-xctest` passes.
- `bash scripts/check-file-lines.sh` passes (all production files ≤ 800 lines, test files ≤ 1000 lines).
- Zero-Hijack UI QA (`--demo --open-settings rules` in EN/ZH × Light/Dark via `peekaboo` + `decision-gate ui-qa`) passes cleanly.
