# 01: Local EML/MBOX Archive Import (`plume import` CLI, `archive.import` RPC & macOS Privacy UI)

**What to build:** End-to-end local EML/MBOX archive import so users and AI agents can import `.eml` files or RFC 4155 `.mbox` archives into Plume's local SQLite + FTS5 store with dry-run preview, automatic HTML sanitization/security analysis, idempotent deduplication, `plume import` CLI support, and a native macOS import section in Settings → Privacy.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

**Spec:** `docs/specs/eml-mbox-local-import.md`

## Owned Paths (Strictly Disjoint)
- `crates/plume-core/src/archive_import.rs`
- `crates/plume-core/src/lib.rs`
- `crates/plume-protocol/src/lib.rs`
- `crates/plume-store/src/ops.rs`
- `crates/plume-store/src/lib.rs`
- `crates/plume-daemon/src/rpc.rs`
- `crates/plume-daemon/src/demo.rs`
- `crates/plume-cli/src/archive.rs`
- `crates/plume-cli/src/lib.rs`
- `skills/plume/SKILL.md`
- `apple/Sources/PlumeModels/ArchiveImportModels.swift`
- `apple/Sources/PlumeModels/ArchiveImportL10n.swift`
- `apple/Sources/PlumeClient/PlumeClient+ArchiveImport.swift`
- `apple/Sources/PlumeApp/State/AppStore+ArchiveImport.swift`
- `apple/Sources/PlumeApp/Views/ArchiveImportSectionView.swift`
- `apple/Sources/PlumeApp/Views/PrivacyPolicyDashboardView.swift`
- `apple/Tests/PlumeAppTests/ArchiveImportTests.swift`

## Acceptance Criteria
- [ ] `plume-core::archive_import` splits RFC 4155 `.mbox` archives (including `>From ` unescaping and CRLF/LF normalization), enforces strict byte-size and message-count limits, derives deterministic fallback `Message-ID` hashes, and compiles with `#![forbid(unsafe_code)]` and zero non-test `.unwrap()`/`.expect()`/`panic!`.
- [ ] `plume-store` imports parsed messages idempotently into `messages`, `message_bodies`, and `messages_fts` without modifying the SQLite schema version, using non-colliding local synthetic UIDs and skipping duplicates by `(account_id, message_id_header)`.
- [ ] `plume-daemon` exposes `archive.import` JSON-RPC supporting `.eml`, `.mbox`, `auto` format detection, `dry_run` preview, `ammonia` HTML sanitization, security/OTP/triage classification, `MessagesChanged` event emission on commit, and interactive `use_demo_sample` support in `--demo` mode.
- [ ] `plume-cli` adds `plume import <path> --account <id> [--folder Archive/Imported] [--format auto|eml|mbox] [--dry-run]` with `--json` output, symlink/size safety guards, and updated `skills/plume/SKILL.md`.
- [ ] macOS Settings → Privacy (`PrivacyPolicyDashboardView`) embeds `ArchiveImportSectionView` with native `.eml`/`.mbox` file picker, account/folder selection, dry-run preview, import execution, `--demo` sample import action, and 100% EN/ZH parity in `ArchiveImportL10n`.
- [ ] Zero third-party Swift dependencies; all new Rust and Swift unit tests pass (`cargo test --workspace`, `cargo clippy --workspace --all-targets -- -D warnings`, `swift test --package-path apple`); Settings → Privacy passes Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`) in Light/Dark and EN/ZH.
