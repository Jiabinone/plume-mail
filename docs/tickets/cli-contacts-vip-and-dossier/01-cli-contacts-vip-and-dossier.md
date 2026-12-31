# Ticket 01: CLI Contacts, VIP & Sender Dossier (`plume contacts`)

- **ID**: `cli-contacts-vip-and-dossier-01`
- **Spec**: `docs/specs/cli-contacts-vip-and-dossier.md`
- **Complexity**: `standard`
- **Touches UI**: `false`
- **UI QA Views**: `[]`

## Objective

Add `plume contacts` (`list`, `dossier`, `vip`, `prefs`) to `crates/plume-cli`, backed by the daemon's existing `sender_prefs.*` and `senders.*` JSON-RPC methods, with strict input validation, human + `--json` output parity, and comprehensive unit + Unix-socket RPC tests.

## Owned Paths (Strict)

- `crates/plume-cli/src/contacts_cmd.rs` (new)
- `crates/plume-cli/src/contacts_cmd_tests.rs` (new)
- `crates/plume-cli/src/commands.rs` (modify — add `Contacts(ContactsCommandArgs)` variant only; keep strictly ≤ 800 lines)
- `crates/plume-cli/src/lib.rs` (modify — register `mod contacts_cmd;` and dispatch `CliCommand::Contacts`)
- `docs/specs/cli-contacts-vip-and-dossier.md`
- `docs/tickets/cli-contacts-vip-and-dossier/01-cli-contacts-vip-and-dossier.md`

## Implementation Checklist

1. **CLI Arguments & Dispatch (`contacts_cmd.rs`, `commands.rs`, `lib.rs`)**:
   - Define `ContactsCommandArgs` and `ContactsAction` (`List`, `Dossier`, `Vip`, `Prefs`) in `crates/plume-cli/src/contacts_cmd.rs`.
   - Wire `Contacts(ContactsCommandArgs)` in `CliCommand` (`commands.rs`) and dispatch in `lib.rs`.
   - Inspect exact parameter/response structs in `crates/plume-protocol/src/` and `crates/plume-daemon/src/rpc/organization.rs` so RPC payloads match 100% (`sender_prefs.list`, `sender_prefs.get`, `sender_prefs.upsert`, `sender_prefs.delete`, `senders.set_vip`, `senders.profile`).
2. **Subcommand Implementations (`contacts_cmd.rs`)**:
   - `list`: fetch `sender_prefs.list`, filter by `--vip` and `--query` (case-insensitive), sort VIP-first then alphabetical, apply `--limit` (default 50, clamped 1..=500), render clean table or JSON envelope.
   - `dossier`: validate `<email>`, fetch `senders.profile`, render sender header, VIP badge, message counts, and recent messages (respecting `--limit`, default 10, clamped 1..=100), or raw JSON under `--json`.
   - `vip`: validate `<email>` and mutually exclusive `--on` / `--off` flags, invoke `senders.set_vip`, render confirmation or JSON.
   - `prefs`: validate `<email>`; support read-only inspection (no flags), `--clear` (`sender_prefs.delete`), or partial merge update (`sender_prefs.get` + `sender_prefs.upsert`) for `--vip`, `--category`, `--auto-translate`, `--display-mode`, `--engine`, `--light-paper`.
3. **Tests (`contacts_cmd_tests.rs`)**:
   - Test Clap parsing, email validation, conflicting flag errors (`ExitCode::Usage`), deterministic sorting/filtering, human + JSON formatting, and Unix-socket mock daemon RPC round-trips for all 4 subcommands.

## Acceptance Criteria

- `cargo clippy -p plume-cli --all-targets -- -D warnings` passes with zero warnings.
- `cargo test -p plume-cli contacts_cmd` passes 100%.
- `bash scripts/check-file-lines.sh` passes (including `commands.rs` ≤ 800 lines).
- Zero `unsafe` code and zero production `.unwrap()`/`panic!`.
