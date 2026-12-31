# Ticket 01: CLI Attachments & Receipts Operations (`plume attachments`)

## Scope
Implement `plume attachments` (`list`, `download`, `receipts`) in `crates/plume-cli` reusing existing daemon JSON-RPC methods (`attachments.list`, `attachments.download`, `messages.read`).

## Owned Paths
- `crates/plume-cli/src/attachments_cmd.rs` (new, ≤ 650 lines)
- `crates/plume-cli/src/attachments_cmd_tests.rs` (new, ≤ 700 lines)
- `crates/plume-cli/src/commands.rs` (minimal Clap variant + import, ≤ 775 lines)
- `crates/plume-cli/src/lib.rs` (minimal module declaration + dispatch arm)
- `docs/specs/cli-attachments-and-receipts-ops.md`
- `docs/tickets/cli-attachments-and-receipts-ops/01-cli-attachments-and-receipts-ops.md`

## Implementation Checklist
1. **Clap Command Model (`attachments_cmd.rs` + minimal wiring in `commands.rs` & `lib.rs`)**:
   - Define `AttachmentsCommandArgs` and `AttachmentsAction`:
     - `List { account, category, query, from, min_size_kb, limit, offset }`
     - `Download { message_id, part, all, out, force }` (validate that exactly one of `--part` or `--all` is provided; otherwise exit code `2`)
     - `Receipts { account, days, limit, format: ReceiptReportFormat, output }`
   - Add `Attachments(AttachmentsCommandArgs)` variant to `CliCommand` in `commands.rs` and dispatch to `attachments_cmd::run_attachments(&args, cmd).await` in `lib.rs`.
2. **List & Client-Side Filtering**:
   - Normalize category aliases (`pdf` / `receipt` -> `pdf_invoice`, `image` -> `images`, `doc` -> `documents`, `archive` -> `archives`, `all` -> `None`, `other` -> `other`; unknown -> exit `2`).
   - Send `attachments.list` RPC (`AttachmentsListParams`), apply optional `--from` and `--min-size-kb` filtering, and render either `--json` or aligned terminal table.
3. **Safe Single & Batch Download**:
   - Single part (`--part`): invoke `attachments.download`, base64-decode, sanitize filename, resolve non-colliding output path (unless `--force`), and write atomically.
   - All parts (`--all`): invoke `messages.read` to inspect `attachments`, iterate each part via `attachments.download`, and save all parts into `--out` (creating `--out` if needed).
   - Provide pure helper `sanitize_attachment_filename(raw: &str, fallback_part: &str) -> String` and `resolve_non_colliding_path(dir: &Path, filename: &str, force: bool) -> PathBuf`.
4. **Receipts Expense Ledger & Formatters**:
   - Fetch attachment rows via `attachments.list` (paginating up to clamped `limit`, filtering by `days` lookback from current UTC timestamp).
   - Extract structured `ReceiptEntry` (merchant, date_iso, currency, amount, filename, message_id, part_id, sender) using deterministic pure Rust parsing.
   - Format `text` (table + per-currency totals), `markdown` (GFM table + summary), `csv` (UTF-8 BOM + RFC 4180 quoting + leading `=+-@\t\r` neutralization), or `--json`.
   - When `--output <path>` is given, write report to disk and print a concise confirmation (or JSON metadata when `--json` is set).
5. **Unit Tests (`attachments_cmd_tests.rs`)**:
   - Clap parsing tests for `list`, `download --part`, `download --all`, `receipts --format csv --output`.
   - Category alias normalization & invalid category error tests.
   - Filename path-traversal sanitization (`../../etc/passwd`, `dir\\evil.pdf`, NUL bytes, empty) and collision deduplication (`invoice.pdf` -> `invoice (2).pdf`) tests.
   - Receipt amount/currency extraction (`$142.50`, `¥1,280.00`, `EUR 89,90`, `JPY 12000`) and per-currency aggregation tests.
   - CSV formula-injection neutralization (`=SUM(A1)`, `+cmd`, `-1`, `@HYPERLINK`) and Markdown formatter snapshot tests.

## Verification
- `bash scripts/check-file-lines.sh`
- `cargo clippy -p plume-cli --all-targets -- -D warnings`
- `cargo test -p plume-cli`
