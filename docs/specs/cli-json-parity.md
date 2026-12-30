# CLI `--json` Full Capability Parity & Agent Skill Upgrade

## Problem Statement

Plume Mail's Rust daemon (`plume-daemon`) already persists and exposes rich productivity, AI RAG, security, and organization capabilities over JSON-RPC — including Daily Briefing & Ask Inbox (FTS5 RAG), Custom Color Labels, Smart Mail Rules, Saved Searches, Cross-Account Attachments Hub, Subscription Management, Reply Templates, Sender Dossier & VIP status, Thread Listing, Batch Operations, and Pin/Mute flags. However, `plume-cli` only exposes a legacy subset of basic commands (`list`, `read`, `search`, `send`, `flag`, `snooze`, `otp`, `tempmail`), leaving AI Agents and terminal power users unable to automate most of Plume Mail's modern capabilities via `plume --json`.

## Solution

Bring `plume-cli` (`crates/plume-cli`) to full `--json` parity with the daemon's existing RPC surface and update the built-in Agent Skill (`skills/plume/SKILL.md`) to document every new command and safety guardrail:

- **Local FTS5 RAG**: `plume briefing [--account <id>]` and `plume ask <question> [--account <id>] [--limit <n>]`
- **Labels**: `plume labels list|create|delete|set`
- **Smart Mail Rules**: `plume rules list|preview|run|delete`
- **Saved Views**: `plume saved-views list|delete`
- **Attachments Hub**: `plume attachments [--account <id>] [--category <cat>] [--limit <n>]`
- **Subscriptions**: `plume subscriptions list|unsubscribe|archive`
- **Reply Templates**: `plume templates list|create|delete`
- **Sender Dossier & VIP**: `plume sender <email> [--vip true|false]`
- **Thread & Batch Ops**: `plume thread <thread_id>`, `plume batch flag|move|delete`, plus `plume flag --pin <bool> --mute <bool>`

All new subcommands support both `--json` (machine-readable JSON directly from daemon responses) and clean human-readable terminal output, preserve Plume's zero-credential-exposure boundary, and work out-of-the-box in `--demo` mode.

## User Stories

1. As an AI Agent user, I want to run `plume --json briefing` and `plume --json ask "invoices from last month"`, so that my agent can query my local FTS5 inbox with verifiable message ID citations.
2. As a power user automating inbox triage, I want to manage custom labels (`plume --json labels ...`) and apply them to messages from scripts or agents, so that my CLI workflows match the macOS UI.
3. As a user managing automation rules, I want to list, preview, and run smart mail rules via `plume --json rules preview <id>` and `plume --json rules run <id>`, so that I can verify impact before applying bulk changes.
4. As an AI Agent organizing receipts, I want `plume --json attachments --category pdf` to list indexed attachments across all accounts, so that I can locate invoices and download them with `plume download`.
5. As a user cleaning up newsletters, I want `plume --json subscriptions list` and `plume --json subscriptions unsubscribe <sender>`, so that I can audit and unsubscribe from the terminal.
6. As an AI Agent triaging threads, I want `plume --json thread <thread_id>`, `plume --json sender <email> --vip true`, `plume --json flag <id> --pin true --mute false`, and `plume --json batch flag|move|delete`, so that I can perform multi-message operations in a single RPC call.
7. As an Agent Skill consumer, I want `skills/plume/SKILL.md` updated with concise examples and safety rules for all new commands, so that AI agents use them accurately without guessing flags.

## Implementation Decisions

- **CLI Surface (`crates/plume-cli/src/lib.rs`)**:
  - Extend `CliCommand` with structured clap subcommands: `Briefing`, `Ask`, `Labels`, `Rules`, `SavedViews`, `Attachments`, `Subscriptions`, `Templates`, `Sender`, `Thread`, and `Batch`.
  - Extend existing `Flag` command with `--pin <bool>` and `--mute <bool>` options.
  - Route each subcommand directly to the corresponding existing daemon JSON-RPC method (`ai.daily_briefing`, `ai.ask_inbox`, `labels.*`, `messages.set_labels`, `rules.*`, `saved_searches.*`, `attachments.list`, `subscriptions.*`, `templates.*`, `senders.profile`, `senders.set_vip`, `messages.thread`, `messages.batch_*`), preserving `#![forbid(unsafe_code)]` and zero credential access.
  - In `--json` mode, print the raw JSON-RPC result payload cleanly; in human mode, render concise aligned summaries.
- **Agent Skill (`skills/plume/SKILL.md`)**:
  - Document all new subcommands, their `--json` usage, and non-destructive preview-first guidance (e.g., `rules preview` before `rules run`, explicit confirmation before `subscriptions unsubscribe` or `batch delete`).

## Testing Decisions

- **CLI Integration & Parsing Tests (`crates/plume-cli/tests/cli_commands.rs`)**:
  - Verify clap argument parsing for every new subcommand and flag combination (valid and invalid invocations).
  - Spin up a lightweight local mock Unix socket JSON-RPC server in tests to verify that each new CLI subcommand sends the exact expected RPC method name and JSON parameter payload, and emits valid JSON under `--json`.
- **Live `--demo` Smoke Test**: Verify `cargo build --workspace` and run `plume --json` commands against a temporary `--demo` daemon to confirm end-to-end compatibility with real daemon RPC handlers.

## Out of Scope

- Adding new RPC methods to `plume-daemon` (this ticket strictly exposes already-persisted daemon RPCs in `plume-cli`).
- Interactive TUI mode or shell completions generator.

## Further Notes

- Keep `skills/plume/SKILL.md` concise and agent-oriented (no bloated prose).
