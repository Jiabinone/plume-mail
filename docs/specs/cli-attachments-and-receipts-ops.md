# CLI Attachments & Receipts Operations (`plume attachments`)

## Problem Statement

Plume Mail already provides a rich Rust daemon RPC surface (`attachments.list`, `attachments.download`, `messages.read`), a macOS Attachments & Receipts Hub with an Expense Ledger, and MCP 3.3 receipt tools. However, the `plume` CLI currently only exposes a low-level `plume download <message_id> --part <part>` command that requires already knowing exact internal `message_id` and `part_id` identifiers. Power users, accountants, and shell automation pipelines cannot search or list attachments across accounts, batch-download all attachments from a message safely, or generate receipt/invoice expense reports (Text / Markdown / CSV / JSON) from the command line.

## Solution

Add a first-class `plume attachments` subcommand group in `crates/plume-cli` with `#![forbid(unsafe_code)]`, zero new external dependencies, and full `--json` + human-readable output parity:

1. **`plume attachments list`**:
   - Queries the daemon `attachments.list` RPC with optional `--account <ID>`, `--category <all|pdf_invoice|images|documents|archives|other>` (also accepting friendly aliases `pdf`, `receipt`, `image`, `doc`, `archive`), `--query <TEXT>`, `--limit <1..=200>` (default `50`), and `--offset <N>` (default `0`).
   - Applies optional client-side filters `--from <SUBSTRING>` (case-insensitive sender name/address match) and `--min-size-kb <N>` for rapid terminal triage.
   - Outputs either structured JSON (`--json`) or a clean aligned table showing `MESSAGE_ID`, `PART`, `SIZE`, `CATEGORY`, `FILENAME`, `FROM`, and `DATE`.

2. **`plume attachments download`**:
   - Supports downloading either a single attachment (`plume attachments download <message_id> --part <part_id>`) or every attachment of a message (`plume attachments download <message_id> --all`) by fetching metadata via `messages.read` and downloading each part via `attachments.download`.
   - Enforces strict path-traversal sanitization on attachment filenames (stripping directory separators, `..`, NUL/control chars, and fallback naming `attachment-<part>`), collision-safe deduplication (`file (2).pdf`) unless `--force` is passed, and optional `--out <DIR>` (default `.`).
   - Returns structured JSON with `saved_files` (path, filename, part_id, size_bytes, content_type) when `--json` is set.

3. **`plume attachments receipts`**:
   - Scans invoice/receipt candidates via `attachments.list` (defaulting to `pdf_invoice` + receipt-like filenames/subjects across pages up to `--limit`, default `200`, clamped `1..=500`), filtered by optional `--account <ID>` and `--days <1..=365>` (default `30`).
   - Deterministically extracts merchant label, ISO date (`YYYY-MM-DD`), currency (`USD`/`CNY`/`EUR`/`GBP`/`JPY`), and numeric amount (handling both `1,234.56` and European comma decimals when unambiguous) from filename + subject + sender metadata, and computes per-currency totals.
   - Supports `--format <text|markdown|csv>` (default `text`), `--output <FILE>` (writes UTF-8 with BOM for CSV and applies RFC 4180 quoting + spreadsheet formula-injection neutralization for leading `=`, `+`, `-`, `@`, `\t`, `\r`), and `--json` for machine pipelines.

## User Stories

1. As a terminal power user, I want to run `plume attachments list --category pdf --query invoice` so I can immediately find attachment `message_id` and `part_id` without opening the GUI.
2. As a developer automating expense collection, I want to run `plume attachments download <message_id> --all --out ./receipts` so every attachment on a message is safely saved with sanitized, non-colliding filenames.
3. As a founder preparing monthly reimbursements, I want to run `plume attachments receipts --days 30 --format csv --output expenses.csv` so I get a formula-safe, multi-currency expense ledger straight from my local Plume daemon.
4. As an automation/agent script author, I want `--json` parity across all `plume attachments` subcommands with deterministic exit codes (`0` success, `2` invalid usage, `5` not found, `6` daemon unreachable).

## Architecture & Constraints

- **No Daemon Schema Changes**: Reuses existing JSON-RPC methods `attachments.list`, `attachments.download`, and `messages.read`.
- **File Size Compliance**: Keep `crates/plume-cli/src/commands.rs` (currently 758 lines) ≤ 770 lines by placing all Clap subcommand structs and handlers in a dedicated `crates/plume-cli/src/attachments_cmd.rs` (≤ 650 lines) and tests in `crates/plume-cli/src/attachments_cmd_tests.rs` (≤ 700 lines).
- **Safety Invariants**: `#![forbid(unsafe_code)]`, zero `.unwrap()` / `.expect()` / `panic!` in production code paths, strict filename sanitization against path traversal, and CSV formula-injection neutralization.

## Acceptance Criteria

- `plume attachments list`, `plume attachments download`, and `plume attachments receipts` parse cleanly via Clap and execute end-to-end against daemon JSON-RPC.
- Friendly category aliases (`pdf`, `receipt`, `image`, `doc`, `archive`) normalize to daemon `AttachmentCategory` values without error; invalid categories return exit code `2`.
- `download --all` rejects unsafe filenames (`../../etc/passwd`, `a/b.pdf`, empty names) by sanitizing to safe basenames and deduplicating collisions unless `--force` is specified.
- `receipts` extracts multi-currency amounts accurately, summarizes totals per currency, neutralizes CSV formula prefixes (`=`, `+`, `-`, `@`), and supports `--output` and `--json`.
- `bash scripts/check-file-lines.sh`, `cargo clippy -p plume-cli --all-targets -- -D warnings`, and `cargo test -p plume-cli` all pass with zero warnings.
