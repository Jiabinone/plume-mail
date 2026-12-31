---
name: plume
description: Operate the Plume mail daemon via CLI (--json) or remote HTTP JSON-RPC/SSE to read, search, extract OTPs, snooze, draft, and safely send emails without ever accessing credentials.
---

# Plume Agent Skill

## Security Guardrails
1. **Never read credential files** (`~/.plume/master.key`, `~/.plume/vault.json`, `~/.plume/api.token`, OAuth token JSONs). Credentials stay isolated inside `plume daemon`.
2. **Always ask user confirmation before `send` or `delete`.**
3. **Always pass `--idempotency-key`** when calling `plume send` so retries never duplicate email delivery.

## Common Commands (Local Unix Socket or Remote `--url`)

```bash
# Health & unread counts
plume --json status

# List unified inbox or smart folders (unified_inbox, needs_reply, follow_up, snoozed, verification_codes, starred, drafts, sent)
plume --json list --smart unified_inbox --limit 20
plume --json list --smart needs_reply

# Read full email (remote images blocked by default)
plume --json read <message_id>

# Fast local FTS5 trigram search (supports Chinese substrings) or remote server search
plume --json search "验证码" --limit 10
plume --json search "from:github" --account gmail --remote

# List recently extracted verification codes (OTPs)
plume --json otp

# Send with idempotency key & 5s undo window (or --send-at-ts for scheduled send)
plume --json send --account work --idempotency-key "req-2026-001" \
  --to bob@example.com --subject "Hello" --body "Hi Bob!" --undo-secs 5

# Cancel within undo window or scheduled send
plume --json cancel-send <outbox_id>

# Snooze / Follow-up / Temp Mail / AI
plume --json snooze <message_id> --until-ts 1766900000
plume --json tempmail create --note "Trial signup" --ttl-secs 3600
plume --json ai summarize <message_id>

# Stream real-time events (NDJSON)
plume watch
```

## Archive Export, Inspection & Vault-Safe Backup/Restore

All archival and backup commands support `--json` and uphold Plume's **Zero Credential Exposure** invariant (never reading or exporting `master.key`, `vault.json`, `api.token`, passwords, or OAuth tokens):

```bash
# Batch-export messages to portable RFC 4155 MBOX
plume --json export --format mbox --smart unified_inbox --output ./inbox.mbox
plume --json export --format mbox --account work --folder INBOX --output ./work-inbox.mbox

# Batch-export filtered messages to individual RFC 5322 .eml files + manifest.json
plume --json export --format eml --query "has:attachment invoice" --output-dir ./invoices

# Inspect and validate a local .mbox file, .eml file, or .eml directory (runs offline, no daemon required)
plume --json archive inspect ./inbox.mbox
plume --json archive inspect ./invoices

# Snapshot non-credential productivity config (rules, saved views, labels, templates, sender prefs, trusted senders)
plume --json backup --output ./plume-config.json

# Preview restore (verifies schema_version and SHA-256 integrity without making changes)
plume --json restore --input ./plume-config.json --dry-run

# Idempotently apply backup configuration via daemon JSON-RPC
plume --json restore --input ./plume-config.json
```

## Native MCP Server (`plume mcp`)

Plume includes a built-in **Model Context Protocol (MCP)** JSON-RPC 2.0 stdio server so Claude Desktop, Cursor, Antigravity, Windsurf, and Zed can connect directly without shell wrappers or credential exposure.

### Permission Tiers
- **Tier 0 — Read-Only (Default)**: `plume mcp` exposes read-only tools (`plume_status`, `plume_list_accounts`, `plume_list_folders`, `plume_list_messages`, `plume_read_message`, `plume_search_messages`, `plume_list_otps`) and resources (`plume://status`, `plume://inbox/recent`, `plume://otps/recent`). Remote images stay blocked and message bodies are safely truncated (`--max-body-chars`, default `8000`).
- **Tier 1 — Triage (`--allow-triage`)**: Opt-in flag enabling `plume_flag_message`, `plume_move_message`, `plume_snooze_message`, and `plume_followup_message`.
- **Tier 2 — Send (`--allow-send`)**: Opt-in flag enabling `plume_send_message`, which strictly requires a non-empty `idempotency_key`, non-empty `to`, and enforces a minimum `undo_secs >= 5` safety window.

```bash
# Start read-only MCP stdio server (local Unix socket or remote --url)
plume mcp

# Enable opt-in triage and send guardrails
plume mcp --allow-triage --allow-send

# Print ready-to-paste mcpServers JSON for Claude Desktop, Cursor, or Generic MCP clients
plume mcp --print-config claude
plume mcp --allow-triage --print-config cursor
plume --url https://mail.example.com --token-file ~/.plume/api.token mcp --print-config generic
```

## Remote HTTP Mode (`curl`)

```bash
curl -fsS -X POST "$PLUME_URL/rpc" \
  -H "Authorization: Bearer $PLUME_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"id":"1","method":"otp.list","params":{}}'
```
