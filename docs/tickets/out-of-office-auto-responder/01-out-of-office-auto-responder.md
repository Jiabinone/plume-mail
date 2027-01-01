# Ticket 01: Per-Account Out-of-Office (Vacation Auto-Responder) Engine & Studio

## Goal
Implement the **Per-Account Out-of-Office (Vacation Auto-Responder) Engine & Studio** end-to-end across Rust (`plume-core`, `plume-store`, `plume-daemon`) and Swift (`PlumeModels`, `PlumeClient`, `PlumeApp`, `PlumeModelsTests`), following `docs/specs/out-of-office-auto-responder.md`.

## Owned Files (Strict Scope)
- Create `crates/plume-core/src/ooo.rs`
- Modify `crates/plume-core/src/lib.rs` (export `pub mod ooo;` and key types)
- Modify `crates/plume-store/src/schema.rs` (idempotent table creation for `account_out_of_office` and `ooo_reply_log`)
- Create `crates/plume-store/src/ops/ooo.rs`
- Modify `crates/plume-store/src/ops/mod.rs` (export `pub mod ooo;`)
- Create `crates/plume-store/src/store_ooo.rs`
- Modify `crates/plume-store/src/lib.rs` (wire `mod store_ooo;` and `StoreOp` variants for OOO CRUD + reply log)
- Create `crates/plume-daemon/src/rpc/ooo.rs`
- Modify `crates/plume-daemon/src/rpc/mod.rs` (register `mod ooo;` and route `accounts.list_ooo`, `accounts.get_ooo`, `accounts.set_ooo`, `accounts.preview_ooo`)
- Create `apple/Sources/PlumeModels/OutOfOfficeModels.swift`
- Create `apple/Sources/PlumeModels/OutOfOfficeL10n.swift`
- Create `apple/Sources/PlumeClient/PlumeClient+OutOfOffice.swift`
- Create `apple/Sources/PlumeApp/Views/OutOfOfficeStudioSheetView.swift`
- Modify `apple/Sources/PlumeApp/Views/SettingsView+Accounts.swift` (add `OutOfOfficeSettingsCard` + `@State private var showOutOfOfficeStudio = false` below `SignatureStudioSettingsCard`)
- Create `apple/Tests/PlumeModelsTests/OutOfOfficeTests.swift`

## Implementation Checklist
1. **Rust Core (`crates/plume-core/src/ooo.rs`)**:
   - Define `OutOfOfficeConfig`, `OutOfOfficeSkipReason` (`disabled`, `outside_schedule`, `self_sender`, `automated_or_list`, `excluded_domain`, `cooldown_active`, `not_known_sender`), `OutOfOfficeDecision`, `OutOfOfficePreviewItem`, `OutOfOfficePreviewReport`.
   - Implement `OutOfOfficeConfig::validate_and_normalize()` (clamp `reply_once_per_sender_days` to `1..=30`, normalize lowercase `excluded_domains`, reject `end_ts < start_ts`).
   - Implement `evaluate_ooo_eligibility(...)` enforcing RFC 3834 loop-prevention (`is_automated`, `list_unsubscribe`, `noreply`/`no-reply`/`mailer-daemon`/`postmaster`/`bounce`/`notifications` local-parts, self-sender, excluded domains, schedule window, and cooldown).
   - Add thorough Rust unit tests inside `crates/plume-core/src/ooo.rs` (`#[cfg(test)] mod tests`).
2. **SQLite Store (`crates/plume-store/`)**:
   - Add `account_out_of_office` and `ooo_reply_log` tables idempotently in `schema.rs` (using `CREATE TABLE IF NOT EXISTS` so existing DBs upgrade cleanly).
   - Implement ops in `ops/ooo.rs` and async store facade in `store_ooo.rs` + unit tests for round-trip persistence and cooldown log lookup.
3. **Daemon RPC (`crates/plume-daemon/src/rpc/ooo.rs` & `mod.rs`)**:
   - Implement `accounts.list_ooo`, `accounts.get_ooo`, `accounts.set_ooo`, and `accounts.preview_ooo` (evaluating recent inbox messages for the target account against either saved or draft `config`, working in both live and `--demo` modes).
   - Add unit tests in `crates/plume-daemon/src/rpc/ooo.rs` verifying RPC set/get/preview and invalid-range rejection.
4. **Swift Models, L10n & Client (`OutOfOfficeModels.swift`, `OutOfOfficeL10n.swift`, `PlumeClient+OutOfOffice.swift`)**:
   - Define Codable `OutOfOfficeConfig`, `OutOfOfficeSkipReason`, `OutOfOfficePreviewItem`, `OutOfOfficePreviewReport`, and 3 bilingual presets (`annualLeave`, `businessTravel`, `nationalHoliday`).
   - Complete `OutOfOfficeL10n` (`enTable` / `zhHansTable` with 100% parity).
   - Add `listOutOfOffice()`, `getOutOfOffice(accountId:)`, `setOutOfOffice(_:)`, and `previewOutOfOffice(accountId:config:limit:)` in `PlumeClient+OutOfOffice.swift`.
5. **Settings UI (`OutOfOfficeStudioSheetView.swift` & `SettingsView+Accounts.swift`)**:
   - Export `OutOfOfficeSettingsCard(store:showSheet:)` matching `SignatureStudioSettingsCard` style, wired into `SettingsView+Accounts.swift`.
   - Build `OutOfOfficeStudioSheetView` (760×600 Atelier sheet) with per-account switcher, Enable toggle, Schedule Start/End date pickers, 3 bilingual template preset pills, Subject Prefix & Body editor, RFC 3834 safety guardrails (cooldown stepper, known-senders toggle, excluded domains), Save button with toast feedback, and **Dry-Run Preview** list displaying Eligible vs Skipped badges with localized reasons.
   - Respect `plumePalette` Light/Dark tokens and `accessibilityReduceMotion`.
6. **Swift Unit Tests (`OutOfOfficeTests.swift`)**:
   - Test JSON Codable round-trips for `OutOfOfficeConfig` and `OutOfOfficePreviewReport`, preset generation in EN & ZH, schedule status badge helper (`active` / `scheduled` / `expired` / `off`), and 100% `OutOfOfficeL10n` EN/ZH key & format-specifier parity.

## Verification
- `cargo test -p plume-core ooo && cargo test -p plume-store ooo && cargo test -p plume-daemon ooo`
- `cargo clippy --workspace --all-targets -- -D warnings`
- `swift test --package-path apple --filter OutOfOfficeTests --disable-xctest`
- `bash scripts/check-file-lines.sh`
- `bash scripts/build-macos-app.sh --fast --install` + Zero-Hijack Peekaboo UI QA in Light/Dark & EN/ZH (`--demo --open-settings accounts`), scored with `decision-gate`.
