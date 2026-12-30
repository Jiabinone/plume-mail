# Spec: Sender Dossier & History Popover

## Problem Statement
To inspect past conversations, attachment volume, VIP status, remote-image trust, or routing rules for a sender, users currently have to search manually or open Settings.

## Solution
Make the sender avatar and name in `MessageDetailView` interactive, opening an Atelier **Sender Dossier Popover** powered by a fast SQLite aggregation RPC (`senders.profile`).

### Data Model & Wire Contract
`SenderProfile` (`snake_case` JSON):
- `sender_addr: String` (normalized lowercase email)
- `sender_name: Option<String>` (most recent non-empty display name)
- `total_messages: u64` (visible non-trash, non-draft messages from this sender)
- `unread_messages: u64`
- `attachment_count: u64` (non-inline attachments across visible messages from this sender)
- `first_seen_ts: Option<i64>`
- `last_seen_ts: Option<i64>`
- `is_vip: bool`
- `is_trusted_remote: bool`
- `preference: Option<SenderPreference>`
- `recent_messages: Vec<MessageSummary>` (up to 5 most recent messages from this sender)

### RPC Endpoint
- `senders.profile` (`{ sender_addr: String, recent_limit?: usize }`) -> `SenderProfile`

### UI & Interactions
- Clicking the sender avatar or sender name in `MessageDetailView` opens `SenderDossierPopover`:
  - Header with avatar, name, copyable email, VIP badge, and 3 compact metrics (`总邮件`, `未读`, `附件`).
  - Consolidated 1-click switches: **VIP 切换**, **信任远程图片**, **默认分栏类别**, **筛选该发件人全部邮件** (`from:<addr>`), and **为此发件人创建规则**.
  - **最近往来邮件** (up to 5 items) with relative time and 1-click jump directly to that message!
