# Spec: Quick Reply Templates & Variable Snippets

## Problem Statement
Users repeatedly type common acknowledgements, scheduling responses, and follow-up sign-offs across Chinese and English emails.

## Solution
Provide SQLite-backed reusable reply templates (`reply_templates`) with deterministic variable substitution and one-click insertion + `/shortcut` expansion inside Compose.

### Data Model & Wire Contract
`ReplyTemplate` (`snake_case` JSON):
- `id: String` (UUID, generated server-side if blank on upsert)
- `title: String` (trimmed, non-empty, <= 80 chars)
- `shortcut: String` (optional lowercase token without leading slash, e.g. `"ack"`, `"meet"`, `"thx"`)
- `body: String` (non-empty template body supporting placeholders)
- `usage_count: u64` (incremented on insert)
- `created_at_ts: i64`
- `updated_at_ts: i64`

### Supported Deterministic Placeholders
- `{{sender_name}}` — recipient display name (or email local part fallback)
- `{{sender_email}}` — recipient email address
- `{{subject}}` — current compose subject (stripped of leading `Re:` / `Fwd:`)
- `{{date}}` — today's localized date (`YYYY-MM-DD`)
- `{{my_name}}` — active sending account display name

### RPC Endpoints
- `templates.list` -> `[ReplyTemplate]` (ordered by `usage_count DESC, updated_at_ts DESC`)
- `templates.upsert` (`{ template: ReplyTemplate }`) -> `ReplyTemplate`
- `templates.delete` (`{ id: String }`) -> `{ deleted: bool }`
- `templates.record_use` (`{ id: String }`) -> `ReplyTemplate`

### Demo Seed
Pre-seed three bilingual templates in Demo Mode when `reply_templates` is empty:
1. `"收到并确认"` (`shortcut: "ack"`) — `"{{sender_name}} 你好，\n\n邮件已收到，我这边确认没有问题，按计划推进即可。\n\n谢谢！"`
2. `"预约沟通时间"` (`shortcut: "meet"`) — `"{{sender_name}} 你好，\n\n关于「{{subject}}」，我这边明天下午 2:00–5:00 都方便，看你哪段合适？"`
3. `"Thanks & Follow-up"` (`shortcut: "thx"`) — `"Hi {{sender_name}},\n\nThanks for the update! I'll review this shortly and get back to you by end of day.\n\nBest,\n{{my_name}}"`

### UI & Interactions
- **Compose Window**: Compact Templates toolbar button (`text.insert` / `doc.text`) opens an Atelier `ReplyTemplatesPopover` with instant search, 1-click insert (expanding placeholders automatically and recording usage), inline create/edit/delete form, and `/shortcut` quick expansion button when a line ends with `/ack` etc.
