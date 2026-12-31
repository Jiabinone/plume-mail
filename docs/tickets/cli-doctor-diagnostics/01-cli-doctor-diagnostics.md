# Ticket: `plume doctor` Full-Stack Diagnostics CLI

- **ID**: `cli-doctor-diagnostics-01`
- **Spec**: `docs/specs/cli-doctor-diagnostics.md`
- **Complexity**: `standard`
- **Touches UI**: `false`
- **UI QA Views**: `[]`

## Owned Paths
- `crates/plume-cli/src/doctor.rs`
- `crates/plume-cli/src/commands.rs`
- `crates/plume-cli/src/lib.rs`
- `crates/plume-cli/src/tests.rs`

## Implementation Checklist
1. **CLI Subcommand (`crates/plume-cli/src/commands.rs` & `lib.rs`)**:
   - Add `CliCommand::Doctor { #[arg(long)] strict: bool, #[arg(long)] data_dir: Option<PathBuf> }` to `commands.rs`.
   - Declare `mod doctor;` in `lib.rs` and dispatch `CliCommand::Doctor` to `doctor::run_doctor(&args, *strict, data_dir.as_deref()).await`.
2. **Diagnostics Engine (`crates/plume-cli/src/doctor.rs`)**:
   - Maintain `#![forbid(unsafe_code)]` and keep file well under 800 lines.
   - Define serializable `CheckStatus` (`Pass`, `Warn`, `Fail`), `DoctorCheck`, `DoctorSummary`, and `DoctorReport`.
   - Implement local filesystem & Unix permission checks (`env.data_dir`, `security.vault_permissions`) using metadata only — never open or print secret/token contents.
   - Implement live RPC checks reusing `send_rpc` with existing methods (`ping`, `status`, `accounts.list`, `sync.health`, `offline_queue.list`, `storage.stats`), plus `mcp.readiness`.
   - Implement clean human-readable output and deterministic `--json` output, with `--strict` exit code semantics (`0` pass, `1` fail, `2` warn-under-strict).
3. **Unit Tests (`crates/plume-cli/src/doctor.rs` & `crates/plume-cli/src/tests.rs`)**:
   - Test CLI argument parsing for `plume doctor`, `--strict`, `--json`, and `--data-dir`.
   - Test permission check evaluation on temp directories/files (`0700` vs `0755`, `0600` vs `0644`).
   - Test RPC payload evaluators (`sync.health` Healthy/Backoff/Error, `storage.stats` WAL bloat warning, `offline_queue.list` backlog warning) and exit code calculation.
   - Run `cargo clippy -p plume-cli --all-targets -- -D warnings && cargo test -p plume-cli` and `bash scripts/check-file-lines.sh`.
