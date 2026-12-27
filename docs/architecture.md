# Plume Architecture

```text
┌─────────────────────────────┐      ┌──────────────────────────────┐
│  macOS SwiftUI Plume.app    │      │  plume CLI / AI Agents       │
│  (Zero external deps)       │      │  (--json, watch, SKILL.md)   │
└──────────────┬──────────────┘      └──────────────┬───────────────┘
               │ Unix Socket (0600) OR HTTP+SSE     │
               └──────────────────┬─────────────────┘
                                  ▼
┌─────────────────────────── plume-daemon ──────────────────────────┐
│  JSON-RPC 2.0 Dispatcher & Broadcast EventBus                     │
│  Scheduler (1s Outbox/Undo/Scheduled · 15s Snooze/FollowUp/GC)    │
│  AES-256-GCM Credential Vault (isolated from CLI & Agents)        │
│                                                                   │
│  plume-store (Dedicated SQLite OS Thread: WAL + FTS5 trigram)     │
│  plume-imap | plume-smtp | plume-gmail | plume-graph | plume-jmap │
│  plume-oauth (PKCE S256) | plume-ai (OpenAI-compatible)           │
└───────────────────────────────────────────────────────────────────┘
```

## Key Design Invariants
1. **Zero Credential Exposure**: Passwords, App Passwords, and OAuth2 tokens live exclusively in the daemon's AES-256-GCM vault or `0600` files. CLI and AI agents never read credential files.
2. **Two-Phase Idempotent Outbox**: Every send requires an `idempotency_key` and transitions `UndoWindow / Scheduled -> Queued -> Sending -> Sent -> ArchivedInSent`. Archiving into `\Sent` never triggers duplicate SMTP delivery.
3. **Dual-Layer Privacy Protection**: HTML emails are sanitized server-side with `ammonia` (rewriting remote `http(s)` image `src` and CSS `url(...)`) and additionally isolated inside `WKWebView` with `WKContentRuleList` blocking all external `http(s)` subresources and JavaScript disabled.
4. **Cross-Folder Body Cache**: Bodies are cached in SQLite keyed by `(account_id, message_id_header)` for 1–2ms opening across folders.
