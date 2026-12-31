# Ticket 01: First-Time Sender Screener (Full-Stack)

- **Ticket ID**: `sender-screener-01`
- **Spec**: `docs/specs/sender-screener.md`
- **Complexity**: `complex`
- **Needs UI QA**: `true`

## Owned Paths (Strictly Disjoint)
- `crates/plume-core/src/screener.rs`
- `crates/plume-core/src/lib.rs`
- `crates/plume-store/src/schema.rs`
- `crates/plume-store/src/ops/screener.rs`
- `crates/plume-store/src/ops/mod.rs`
- `crates/plume-store/src/lib.rs`
- `crates/plume-store/src/ops/tests/screener_tests.rs`
- `crates/plume-store/src/ops/tests/mod.rs`
- `crates/plume-protocol/src/params.rs`
- `crates/plume-protocol/src/results.rs`
- `crates/plume-protocol/src/lib.rs`
- `crates/plume-daemon/src/rpc/screener.rs`
- `crates/plume-daemon/src/rpc/mod.rs`
- `crates/plume-daemon/src/demo/fixtures.rs`
- `crates/plume-daemon/src/demo/messages_extra.rs`
- `crates/plume-daemon/src/tests/screener_tests.rs`
- `crates/plume-daemon/src/tests/mod.rs`
- `apple/Sources/PlumeModels/ScreenerModels.swift`
- `apple/Sources/PlumeModels/ScreenerL10n.swift`
- `apple/Sources/PlumeClient/PlumeClient+Screener.swift`
- `apple/Sources/PlumeApp/State/AppStore.swift`
- `apple/Sources/PlumeApp/State/AppStore+Screener.swift`
- `apple/Sources/PlumeApp/Views/ScreenerSheetView.swift`
- `apple/Sources/PlumeApp/Views/MessageListView.swift`
- `apple/Tests/PlumeModelsTests/ScreenerTests.swift`

## Implementation Checklist
1. **Rust Core (`plume-core`)**:
   - Create `screener.rs` with `ScreenerDecision`, `ScreenerCandidate`, `ScreenerDecisionRecord`, `ScreenerSummary`, `ScreenerDecisionResult`, and `normalize_screener_sender`. Export from `lib.rs`.
2. **SQLite Store (`plume-store`)**:
   - Add schema migration v11 creating `sender_screener_decisions` and its index.
   - Implement `ops/screener.rs` (`list_pending_screener_candidates`, `list_screener_decisions`, `screener_summary`, `apply_screener_decision`, `reset_screener_decision`) and wire through `Store` in `lib.rs`.
   - Add unit tests in `ops/tests/screener_tests.rs` covering pending filtering (excluding VIP, own account, already-decided), Primary/Feed/ScreenedOut side effects, and reset.
3. **Protocol & Daemon (`plume-protocol`, `plume-daemon`)**:
   - Add RPC params/results and dispatch `screener.list_pending`, `screener.list_decisions`, `screener.decide`, `screener.reset`.
   - Seed 3 realistic pending first-time senders + 2 historical decisions in `--demo` mode.
   - Add daemon RPC integration tests in `crates/plume-daemon/src/tests/screener_tests.rs`.
4. **Swift Models, Client, State & UI (`apple/`)**:
   - Add `ScreenerModels.swift`, `ScreenerL10n.swift` (100% EN/ZH key & placeholder parity), and `PlumeClient+Screener.swift`.
   - Add minimal stored screener properties to `AppStore.swift` and actions in `AppStore+Screener.swift` (load on startup/refresh, decide, reset, toast feedback).
   - Add compact Screener Banner Pill in `MessageListView.swift` (Unified Inbox, when `screenerPendingCount > 0`) and `ScreenerSheetView.swift` (Pending + Reviewed tabs, `Y`/`F`/`N` shortcuts, light/dark & Reduce Motion support).
   - Add `ScreenerTests.swift` validating Codable round-trips, decision transitions, and 100% EN/ZH L10n parity.

## Acceptance Criteria
- `cargo clippy --workspace --all-targets -- -D warnings` passes with 0 warnings.
- `cargo test -p plume-core -p plume-store -p plume-protocol -p plume-daemon` passes.
- `swift test --package-path apple --disable-xctest` passes.
- `bash scripts/check-file-lines.sh` passes (every file ≤ 800 lines prod / ≤ 1000 lines test).
- Zero-Hijack UI QA in `--demo` (light/dark × EN/ZH) confirms Screener banner in Unified Inbox and Screener Sheet render cleanly with `decision-gate` `ui-qa` PASS.
