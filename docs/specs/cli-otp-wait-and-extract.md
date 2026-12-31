# Spec: CLI OTP 2.0 — Fast Extraction, Filtering, Clipboard Copy & Live Wait (`cli-otp-wait-and-extract`)

## 1. Problem & Product Value
Currently `plume otp` accepts zero flags and only dumps the raw `otp.list` RPC response. For developers, QA scripts, and AI agents automating 2FA login flows from the terminal, the real workflow requires:
- Grabbing only the latest valid code (`plume otp --latest --raw`) to pipe directly into scripts (`CODE=$(plume otp --latest --raw)`).
- Filtering by service/sender (`--service github`) and rejecting stale codes (`--max-age 900`).
- Optionally copying the selected code directly to the system clipboard (`--copy`).
- Waiting in real time for a newly arriving verification code (`plume otp --wait --timeout 60 --service github`) via the daemon event stream without polling loops, exiting with standard timeout code `124` if none arrives in time.

## 2. CLI Interface & Behavior (`crates/plume-cli/src/otp_cmd.rs`)

### 2.1 Clap Arguments (`OtpCommandArgs`)
Replace `CliCommand::Otp` with `CliCommand::Otp(OtpCommandArgs)`:
- `--service <QUERY>`: Case-insensitive substring filter matching `service`, `sender_addr`, or `subject`.
- `--max-age <SECS>`: Maximum age in seconds relative to `now` (e.g. `900` for 15 minutes). Records older than `max_age` are excluded.
- `--latest`: Select only the single newest matching OTP record.
- `--raw`: Output only the bare verification code (e.g. `482910`) with no table chrome. Implies `--latest` if multiple records match; exits with `ExitCode::NotFound` (4) if no code matches.
- `--copy`: Copy the latest matching code to the local clipboard (macOS `pbcopy`, Linux `wl-copy`/`xclip` fallback, abstracted behind a testable trait/closure).
- `--wait`: If no currently stored record matches the filters (or when combined with `--fresh-only`), subscribe to daemon `otp_detected` events until a matching code arrives.
- `--fresh-only`: Only wait for a new `otp_detected` event (skip pre-existing stored codes; requires or implies `--wait`).
- `--timeout <SECS>`: Maximum seconds to wait in `--wait` mode (default `60`, clamped/validated `1..=3600`). Exits with `ExitCode::Timeout` (`124`) on timeout.
- `--limit <N>`: Maximum records to show in list mode (default `10`, `1..=50`).

### 2.2 Output Formats
- **Default human table**: Shows service, code, age (e.g. `2m ago`), sender, and message ID; prints a clean empty message when none match.
- **`--raw`**: Prints exact code followed by newline (`482910\n`).
- **`--json`**:
  - In list mode: `{ "count": N, "otps": [...], "copied": bool }` (or single-item envelope `{ "otp": {...}, "copied": bool }` when `--latest` or `--wait` resolves a single item).
  - On not-found or timeout: structured JSON error with `error` and `exit_code`.

### 2.3 Live Event Wait (`--wait`)
- Reuses existing `watch` / `rpc_client` daemon event streaming infrastructure (or Unix socket / HTTP SSE stream) listening for `otp_detected` events.
- Filters incoming `otp_detected` payloads with the same `matches_service` predicate used for stored `otp.list` records.
- Respects `--timeout` via `tokio::time::timeout`, returning exit code `124` on expiry.

### 2.4 File-Size Discipline
- `crates/plume-cli/src/commands.rs` is currently 753 lines; keep edits strictly minimal (`CliCommand::Otp(OtpCommandArgs)` + `unreachable!()` arm, net <= 10 lines, total < 770 lines).
- Put all structs, filtering, formatting, clipboard abstraction, and wait logic in new `crates/plume-cli/src/otp_cmd.rs` (<= 550 lines) and tests in `crates/plume-cli/src/otp_cmd_tests.rs` (<= 500 lines).
- Do NOT touch `crates/plume-cli/src/mcp/*` (owned by in-flight ticket).

## 3. Non-Goals & Guardrails
- `#![forbid(unsafe_code)]` strictly preserved.
- No new external Cargo crates.
- Clipboard integration must never execute shell strings (`sh -c`); invoke `pbcopy` directly via `std::process::Command` with piped stdin.

## 4. Verification Plan
- Unit tests in `crates/plume-cli/src/otp_cmd_tests.rs`:
  1. Clap parsing for `plume otp`, `--latest --raw`, `--service github --max-age 600 --copy`, `--wait --timeout 30 --fresh-only`.
  2. Filtering by service/sender/subject (case-insensitive) and `--max-age` boundary checks.
  3. Sorting newest-first and `--latest` / `--raw` selection + empty `NotFound` exit code.
  4. `otp_detected` event JSON parsing & service matching.
  5. Human table, `--raw`, and `--json` output formatting determinism.
  6. Injectable clipboard writer test (success & failure error propagation).
- Verification commands: `bash scripts/check-file-lines.sh`, `cargo test -p plume-cli`, and `cargo clippy -p plume-cli --all-targets -- -D warnings`.
