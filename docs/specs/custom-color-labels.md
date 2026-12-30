## Problem Statement

Plume Mail has fixed triage categories (`primary`, `updates`, `newsletters`, `promotions`) and a single star flag, but users have no way to organize emails across projects, clients, or workflows using their own color-coded labels and filter them via sidebar views or `label:` search queries.

## Solution

Add a full-stack **Custom Color Labels** system backed by SQLite schema v7 (`labels` and `message_labels` tables), RPC endpoints (`labels.list`, `labels.upsert`, `labels.delete`, `messages.set_labels`, `messages.batch_set_labels`), Search 2.0 `label:<name>` operator parity in both Rust and Swift, a collapsible **Labels** section in the sidebar, colored label pills/dots on message rows and the reading pane header, and a searchable label picker popover with inline creation/editing.

## User Stories

1. As a user, I want to create, rename, recolor (from a curated Atelier palette), and delete custom labels, so that I can classify emails around my own projects and workflows.
2. As a user, I want to attach or remove multiple labels on a single message from the detail toolbar popover or right-click context menu, so that one email can belong to multiple topics simultaneously.
3. As a user selecting multiple emails, I want to bulk-assign labels from the floating bulk action bar, so that I can triage threads efficiently.
4. As a user, I want to click a label in the sidebar **Labels** section to immediately view every message carrying that label (with accurate message count).
5. As a user typing in the search bar, I want `label:<name>` (including quoted multi-word names like `label:"Q4 Launch"`) to parse into a structured chip and filter matching messages, combining seamlessly with `from:`, `is:unread`, `has:attachment`, and free text.
6. As a user launching demo mode, I want realistic pre-seeded Chinese/English labels applied across existing demo emails so sidebar, list badges, and detail tags are immediately visible.
7. As a user deleting a label, I want its associations removed cleanly via `ON DELETE CASCADE` without affecting the underlying emails.

## Implementation Decisions

- **Rust Domain (`plume-core::labels`)**: `MailLabel` struct (`id`, `name`, `color`, `position`, `message_count`, `created_at_ts`, `updated_at_ts`), preset color palette (`indigo`, `blue`, `teal`, `green`, `amber`, `orange`, `pink`, `purple`, `red`, `slate`), strict normalization (trim name, reject empty/overlong > 48 chars, fallback invalid color to `indigo`). Add `#[serde(default)] pub labels: Vec<MailLabel>` to `MessageSummary`.
- **Search 2.0 Parity**: Extend `StructuredSearchQuery` in both `plume-core::search` and Swift `SearchQueryModels` with `labels: Vec<String>` (`label:` operator, case-insensitive matching, quoted multi-word support, canonical serialization via `to_query_string`).
- **SQLite Schema v7 & Store (`plume-store`)**:
  - `labels` table (`id PRIMARY KEY`, `name TEXT NOT NULL UNIQUE COLLATE NOCASE`, `color TEXT NOT NULL DEFAULT 'indigo'`, `position INTEGER NOT NULL DEFAULT 0`, `created_at_ts INTEGER NOT NULL`, `updated_at_ts INTEGER NOT NULL`).
  - `message_labels` join table (`message_id`, `label_id`, `created_at_ts`, `PRIMARY KEY (message_id, label_id)`, foreign keys with `ON DELETE CASCADE` to `messages(id)` and `labels(id)`), plus index on `(label_id, message_id)`.
  - Bump `schema_version` to `7` idempotently.
  - Operations: `list_labels` (with `COUNT(ml.message_id)`), `upsert_label`, `delete_label`, `set_message_labels`, `batch_set_message_labels` (add/remove modes), plus batch hydration of `labels` onto `MessageSummary` returned by `list_messages`, `get_message_summary`, `get_message_detail`, `get_thread`, and `search_messages`, plus `label_id` filtering on `ListMessagesQuery` and `label:` filtering on `search_messages`.
- **Protocol & Daemon RPC (`plume-protocol`, `plume-daemon`)**:
  - Methods: `labels.list`, `labels.upsert`, `labels.delete`, `messages.set_labels`, `messages.batch_set_labels`.
  - Extend `MessagesListParams` with `#[serde(default)] pub label_id: Option<String>`.
  - Extend `messages.search` (including remote-search filter check) to enforce `label:` predicates.
  - Seed 4 demo labels in `demo.rs` tagged onto existing demo messages (idempotent when `labels` table is empty).
- **Swift UI**:
  - `LabelModels.swift`: `MailLabel` (`Codable`, snake_case, defensive defaults, color helpers).
  - `LabelPickerPopover.swift`: searchable popover with color dots, toggle checkmarks, inline create form, edit/delete actions.
  - `SidebarView.swift`: collapsible **Labels** section with color dot, name, message count, and click-to-filter via `SidebarSelection.label(String)`.
  - `MessageListView.swift`: compact color dots/pills on rows (max 2 + `+N` overflow), bulk label button, and context menu submenu.
  - `MessageDetailView.swift`: toolbar label button opening `LabelPickerPopover` and crisp label pills beneath subject metadata.

## Testing Decisions

- **Rust core seam**: `plume-core::labels` normalization/validation tests and `plume-core::search` `label:` parsing, quoted multi-word values, round-trip serialization, and normalization tests.
- **Rust store seam**: `plume-store` tests covering schema v7 migration idempotency, label CRUD, duplicate-name case-insensitive rejection, `set_message_labels`, `batch_set_message_labels` add/remove, hydration on list/detail/search, `label_id` filtering, `label:` search filtering, and `ON DELETE CASCADE` cleanup.
- **Daemon RPC seam**: `plume-daemon` tests covering `labels.*` CRUD, `messages.set_labels`, `messages.batch_set_labels`, `messages.list` with `label_id`, and `messages.search` with `label:`.
- **Swift seam**: `LabelsAndQuickReplyTests` covering `MailLabel` JSON decoding/defaults and `SearchQueryModels` `label:` operator parsing/chip generation parity.

## Out of Scope

- Syncing custom local labels back to IMAP keywords or Gmail labels API (reserved for a future protocol sync phase).
- Automatic mail-rule actions applying custom labels (existing rules engine continues unchanged).

## Further Notes

- Foreign-key cascades ensure deleting a label or message leaves zero orphaned join rows.
