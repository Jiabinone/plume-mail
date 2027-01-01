# Ticket 01: Microsoft Graph OOO `Auto-Submitted` Header Fallback

- **ID**: `graph-ooo-header-fallback-01`
- **Spec**: `docs/specs/graph-ooo-header-fallback.md`
- **Cleanup target**: `[9]` from `CLOSING_CLEANUP_QUEUE`
- **Complexity**: `standard`
- **Touches UI**: `false`

## Owned Paths
- `crates/plume-graph/src/lib.rs`
- `crates/plume-graph/src/ooo_headers.rs`

## Tasks
1. Create `crates/plume-graph/src/ooo_headers.rs`:
   - Implement `build_auto_submitted_headers(auto_val: &str, include_auto_submitted: bool) -> serde_json::Value`.
   - Implement `should_retry_without_auto_submitted(status: reqwest::StatusCode, body: &str) -> bool` matching only HTTP 400 responses rejecting `Auto-Submitted` / `internetMessageHeaders` / `ErrorInvalidInternetMessageHeader`.
   - Implement `truncate_error_snippet(body: &str, max_chars: usize) -> String`.
   - Add `#[cfg(test)] mod tests` with unit tests and mock-TCP HTTP server tests covering:
     - 400 non-`X-` rejection → retries once with only `X-Auto-Response-Suppress: All` and succeeds.
     - Unrelated 400 (invalid recipient) → no retry (single request), returns error.
     - 403/500 mentioning headers → no retry (single request), returns error.
     - Retry also returns 400 → stops after 2 requests and returns retry failure.
     - `truncate_error_snippet` handles Unicode char boundaries cleanly.
2. Update `crates/plume-graph/src/lib.rs`:
   - Declare `mod ooo_headers;` (keep `lib.rs` comfortably under 800 lines).
   - Extract the `auto_submitted` header block inside `send_message` to call `ooo_headers::build_auto_submitted_headers(auto_val, true)`.
   - On non-success response, read error body text; if `auto_val` was set and `ooo_headers::should_retry_without_auto_submitted(status, &body)` is true, emit a concise `tracing::warn!` (without PII/body content), replace `internetMessageHeaders` with `build_auto_submitted_headers(auto_val, false)`, and retry `sendMail` exactly once.
   - Preserve `"graph sendMail status {status}"` in returned `CoreError::Protocol` messages (with optional truncated snippet).

## Verification
- `bash scripts/check-file-lines.sh`
- `cargo clippy -p plume-graph --all-targets -- -D warnings`
- `cargo test -p plume-graph`
