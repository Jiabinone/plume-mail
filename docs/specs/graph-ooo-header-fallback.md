# Microsoft Graph OOO `Auto-Submitted` Header Fallback Hardening

## Problem
In `crates/plume-graph/src/lib.rs`, `GraphBackend::send_message` attaches both `Auto-Submitted: <val>` and `X-Auto-Response-Suppress: All` inside `internetMessageHeaders` when `req.auto_submitted` is set. Some Microsoft Graph / Exchange Online tenant policies reject non-`X-` header names in `internetMessageHeaders` with HTTP `400 Bad Request`. Currently, `send_message` fails immediately without inspecting the error body or falling back to `X-Auto-Response-Suppress: All`.

Note also that `crates/plume-graph/src/lib.rs` is already 760 lines (ceiling 800). Putting the header builder, HTTP 400 rejection matcher, and new tests into a new sibling module `crates/plume-graph/src/ooo_headers.rs` keeps `lib.rs` safely below the line-size redline.

## Goals
1. Create `crates/plume-graph/src/ooo_headers.rs` with small, pure, `#![forbid(unsafe_code)]`-clean helpers:
   - `pub(crate) fn build_auto_submitted_headers(auto_val: &str, include_auto_submitted: bool) -> serde_json::Value`:
     - When `include_auto_submitted == true`: returns `[{"name": "Auto-Submitted", "value": auto_val}, {"name": "X-Auto-Response-Suppress", "value": "All"}]`.
     - When `include_auto_submitted == false`: returns `[{"name": "X-Auto-Response-Suppress", "value": "All"}]`.
   - `pub(crate) fn should_retry_without_auto_submitted(status: reqwest::StatusCode, body: &str) -> bool`:
     - Returns `true` **only** when `status == reqwest::StatusCode::BAD_REQUEST` AND the lowercased response body indicates rejection of `internetMessageHeaders` / `Auto-Submitted` (specifically: contains `"auto-submitted"`, or contains `"errorinvalidinternetmessageheader"`, or contains `"internetmessageheaders"` together with any of `"x-"`, `"invalid"`, `"not allowed"`, `"unsupported"`, or `"header"`).
     - Returns `false` for all other HTTP statuses (401/403/404/429/5xx) and for unrelated 400 errors (invalid recipient, message too large, malformed JSON, etc.).
   - `pub(crate) fn truncate_error_snippet(body: &str, max_chars: usize) -> String`:
     - Collapses whitespace/newlines and truncates safely on char boundaries (e.g. max 240 chars) for error context without dumping large payloads.
2. Update `GraphBackend::send_message` in `crates/plume-graph/src/lib.rs`:
   - Send the initial `sendMail` request identically to today (including both `Auto-Submitted` and `X-Auto-Response-Suppress: All` when sanitized `auto_submitted` is present).
   - On non-success response, read the body text (`resp.text().await.unwrap_or_default()`).
   - If a sanitized `auto_val` was attached and `ooo_headers::should_retry_without_auto_submitted(status, &body)` returns `true`:
     - Log a `tracing::warn!` noting fallback retry without `Auto-Submitted` (no recipient addresses, subject, or body content logged).
     - Replace `message["internetMessageHeaders"]` with `build_auto_submitted_headers(auto_val, false)` and retry **exactly once**.
     - If the retry returns success, return `Ok(Vec::new())`; otherwise return `Err(CoreError::Protocol(format!("graph sendMail status {retry_status}: {snippet}")))`.
   - On non-retriable failures, return `Err(CoreError::Protocol(...))` preserving the `"graph sendMail status {status}"` substring.
3. Add comprehensive unit and mock-HTTP tests inside `crates/plume-graph/src/ooo_headers.rs` (`#[cfg(test)] mod tests`) covering:
   - Header builder with and without `Auto-Submitted`.
   - `should_retry_without_auto_submitted` positive and negative cases (including 401/403/429/500 and unrelated 400s).
   - Mock HTTP server where first `sendMail` returns `400` rejecting non-`X-` `Auto-Submitted` header and second request succeeds — verifying request #1 has both headers and request #2 has only `X-Auto-Response-Suppress: All`.
   - Mock HTTP server where `sendMail` returns `400` for an unrelated error (e.g., invalid recipient) — verifying only 1 request is sent and error is returned immediately.
   - Mock HTTP server where retry also fails — verifying at most 2 requests are sent and error surfaces the retry status.

## Non-Goals
- Do not change the default first-attempt headers (RFC 3834 `Auto-Submitted: auto-replied` stays enabled by default).
- Do not introduce retries for non-400 errors or general Graph API throttling (handled by outbox retry).
- Do not alter non-OOO `sendMail` calls when `req.auto_submitted` is `None`.

## Acceptance Criteria
- Existing `plume-graph` tests pass unchanged.
- New unit and mock-server tests in `crates/plume-graph/src/ooo_headers.rs` pass.
- `crates/plume-graph/src/lib.rs` stays well below 800 lines.
- `cargo clippy -p plume-graph --all-targets -- -D warnings && cargo test -p plume-graph` passes cleanly.
