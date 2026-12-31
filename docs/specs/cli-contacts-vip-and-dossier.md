# CLI Contacts, VIP & Sender Dossier (`plume contacts`)

## Problem Statement

Plume Mail's daemon already exposes rich sender intelligence and preference RPCs (`sender_prefs.list`, `sender_prefs.get`, `sender_prefs.upsert`, `sender_prefs.delete`, `senders.set_vip`, `senders.profile`), and the macOS app renders a full Contacts Directory & Sender Dossier. However, developers, terminal power users, and automation scripts have **no `plume contacts` CLI command** to list VIP senders, inspect a sender's relationship dossier, promote/demote VIPs, or manage per-sender triage/translation overrides from the shell.

## Solution

Add a cohesive `plume contacts` subcommand to `plume-cli` backed directly by the existing daemon JSON-RPC endpoints, with full human-readable and `--json` parity:

1. **`plume contacts list [--vip] [--query <text>] [--limit <n>]`**:
   - Calls `sender_prefs.list`, filters optionally to VIP-only (`--vip`) and/or case-insensitive substring match (`--query`) on sender address/category/display mode/engine, sorts deterministically (VIPs first, then alphabetical by normalized address), and caps output to `--limit` (default 50, clamped 1..=500).
2. **`plume contacts dossier <email> [--limit <n>]`**:
   - Validates and normalizes `<email>`, calls `senders.profile` (`SenderProfileParams`), and renders a structured terminal dossier: display name, email, VIP status, total/unread message counts, recent messages list (capped by `--limit`, default 10, clamped 1..=100), and full JSON output under `--json`.
3. **`plume contacts vip <email> --on | --off`**:
   - Validates `<email>` and mutually exclusive `--on` / `--off` flags (exiting with `ExitCode::Usage` = 2 if neither or both are passed), then calls `senders.set_vip` and reports the updated VIP state.
4. **`plume contacts prefs <email> [--vip <bool>] [--category <primary|updates|newsletters|promotions>] [--auto-translate <bool>] [--display-mode <translated|bilingual|original>] [--engine <system|ai>] [--light-paper <bool>] [--clear]`**:
   - When `--clear` is set (mutually exclusive with mutation flags), calls `sender_prefs.delete`.
   - When one or more mutation flags are passed, fetches current preference via `sender_prefs.get` (if any), merges only the specified fields, and calls `sender_prefs.upsert`.
   - When no flags are passed, calls `sender_prefs.get` and displays the current preference for `<email>`.

## User Stories

1. As a developer or AI agent script, I want to run `plume contacts dossier alice@acme.com --json` to retrieve a sender's relationship history, VIP status, and recent emails in a single CLI call.
2. As a power user, I want to run `plume contacts list --vip` to audit all VIP senders from the terminal.
3. As a user automating inbox priorities, I want to promote or demote VIPs via `plume contacts vip ceo@company.com --on` and configure per-sender category or auto-translation overrides via `plume contacts prefs`.

## Implementation Decisions

- **Strict Redlines**: `#![forbid(unsafe_code)]`, zero `.unwrap()`/`panic!` in production paths, keep `crates/plume-cli/src/commands.rs` (currently 754 lines) strictly ≤ 800 lines by adding only a single `Contacts(ContactsCommandArgs)` variant and delegating all argument structs, RPC calls, and formatters to `crates/plume-cli/src/contacts_cmd.rs`.
- **Input Validation**:
  - Normalize email addresses (trim + lowercase) and require a non-empty address containing `@` with non-empty local and domain parts; return exit code 2 (`ExitCode::Usage`) with structured JSON error when `--json` is enabled.
  - Validate `--category` against `MailCategory` (`primary`, `updates`, `newsletters`, `promotions`).
- **Zero Overlap with MCP**:
  - Stay completely outside `crates/plume-cli/src/mcp/` (owned by an in-flight ticket).

## Testing Decisions

- **Unit & Integration Tests (`crates/plume-cli/src/contacts_cmd_tests.rs`)**:
  - Clap CLI argument parsing for all four subcommands (`list`, `dossier`, `vip`, `prefs`) and flag combinations.
  - Email validation and mutually exclusive flag error paths (`ExitCode::Usage`).
  - Human-readable and `--json` formatting tests.
  - Mock Unix-socket JSON-RPC server end-to-end tests exercising `sender_prefs.list`, `sender_prefs.get`, `sender_prefs.upsert`, `sender_prefs.delete`, `senders.set_vip`, and `senders.profile`.

## Out of Scope

- Creating new daemon RPC methods (all required RPCs already exist in `crates/plume-daemon/src/rpc/organization.rs`).
- MCP tool wiring (handled separately to avoid path conflicts).
