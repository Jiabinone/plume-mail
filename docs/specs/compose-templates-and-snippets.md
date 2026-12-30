# Compose Window Reply Templates & `/shortcut` Snippets Integration

## Problem Statement

Plume Mail already supports saved Reply Templates (`reply_templates`) and `/shortcut` inline expansion, but only inside the compact inline `QuickReplyBarView`. When a user opens the full Compose window (`⌘N`, Reply, Reply All, Forward, or expanding a quick reply), there is no way to browse saved templates, insert a canned response, or type `/shortcut` to expand a snippet with dynamic variables. Heavy email users who write full emails or Markdown emails are forced to manually copy-paste repeated text.

## Solution

Bring the complete **Reply Templates & `/shortcut` Snippets** workflow into the full `ComposeWindowView` across both Plain Text and Markdown compose modes. Users can click a dedicated **Templates** button in the compose footer toolbar to open the existing `ReplyTemplatesPopover` (insert, search, create, edit, delete templates), or type a `/shortcut` token at the end of their compose body to see a subtle inline slash-command hint bar (`ComposeSlashHintBarView`) and expand it with `Tab` / `↩` (or click) — automatically substituting dynamic context variables (`{{sender_name}}`, `{{subject}}`, `{{date}}`, `{{my_name}}`) from the compose fields and recording template usage via the existing daemon RPC.

## User Stories

1. As a heavy email user composing a new email or full reply, I want a **Templates** button in the Compose window toolbar, so that I can browse, search, manage, and insert my saved templates without leaving the compose window.
2. As a keyboard-first writer, I want typing a trailing `/shortcut` (such as `/thanks` or `/followup`) in the compose body to show a non-intrusive inline hint bar showing the matched template title and preview, so that I can expand it with one keypress or click.
3. As a user pressing `Tab` or clicking "Expand" on the `/shortcut` hint bar, I want the trailing `/shortcut` token to be cleanly replaced with the rendered template text, so that I don't have to delete the slash command manually.
4. As a user pressing `Esc` or clicking dismiss on the `/shortcut` hint bar, I want to dismiss the suggestion for that token without altering my typed text, so that literal slash paths (like `/api/v1`) never hijack my typing.
5. As a user inserting a template in Compose, I want `{{sender_name}}` to resolve intelligently from the first recipient in the `To:` field (display name or email local-part, falling back gracefully when empty), `{{subject}}` from the current subject line, `{{date}}` from today's localized date, and `{{my_name}}` from the active sending account, so that templates feel personalized automatically.
6. As a user composing in Markdown mode, I want template insertion and `/shortcut` expansion to work identically in the Markdown editor and immediately update the live HTML preview, so that Markdown and Plain Text modes have complete parity.
7. As a user whose compose window is at its compact default width (660pt), I want the bottom toolbar to remain single-row without label wrapping, clipping, or horizontal overflow in both English and Simplified Chinese.
8. As a user with Reduce Motion enabled, I want the inline `/shortcut` hint bar appearance/dismissal to respect `accessibilityReduceMotion`, so that motion remains calm and accessible.
9. As a user testing Plume in `--demo` mode, I want pre-seeded demo templates to be immediately available in the Compose window's Templates popover and via `/shortcut` typing, so that the feature is verifiable out of the box.

## Implementation Decisions

- **Pure Deterministic Helper (`PlumeModels/ComposeTemplateHelper.swift`)**:
  - Reuse existing `ReplyTemplate` and `ReplyTemplateRenderer` without duplicating template storage or RPC logic.
  - Extract the primary recipient's friendly name from RFC 5322 `To:` input (e.g., `"Alice Chen <alice@example.com>"` -> `"Alice Chen"`, `"bob.smith@example.com"` -> `"bob.smith"`, multiple recipients -> first recipient, empty -> graceful empty string) with full Unicode/CJK & quoted-name support.
  - Build `ReplyTemplateRenderer.Context` from Compose state (`toText`, `subject`, active account display name / email, current date via pooled formatter).
  - Provide pure insertion helper `insertTemplateText(into:template:context:)` that appends cleanly with appropriate paragraph/newline separation when the body is non-empty, plus trailing `/shortcut` match & expansion wrapper that respects a dismissed-token guard so dismissing a hint never re-triggers until the token changes.
- **Self-Contained Localization (`PlumeModels/ComposeTemplateL10n.swift`)**:
  - Provide 100% EN/ZH key & placeholder parity for Compose template button label, tooltip, accessibility label, slash hint bar prompt, expand action, dismiss action, and inserted feedback — self-contained so it does not touch `Localizable.strings`.
- **Inline Slash Hint Bar (`PlumeApp/Views/ComposeSlashHintBarView.swift`)**:
  - Compact, high-contrast Atelier floating pill/bar docked cleanly above the compose footer toolbar whenever a trailing `/shortcut` matches a saved template (and hasn't been dismissed).
  - Displays matched `/shortcut` badge, template title, single-line rendered preview, **Expand (`Tab`)** action button, and **Dismiss (`Esc`)** button.
  - Respects `accessibilityReduceMotion` and Light/Dark palettes.
- **Compose Window Integration (`PlumeApp/Views/ComposeWindowView.swift`)**:
  - Add a compact **Templates** icon/label button (`doc.text` / `text.insert`) in the compose footer toolbar presenting the existing `ReplyTemplatesPopover(store: store, onInsert: ..., onDismiss: ...)`.
  - Ensure the 660pt-wide compose footer toolbar remains clean, single-row (`lineLimit(1)`, `fixedSize(horizontal: true, vertical: false)`), and non-clipping in both EN and ZH.
  - Wire `ComposeSlashHintBarView` above the footer when `pendingComposeSlashMatch` is active; handle `onInsert` by updating `bodyText`, recording usage via `store.recordReplyTemplateUse(id:)`, and showing subtle confirmation.
  - Cancel any transient feedback timer cleanly on disappear.

## Testing Decisions

- **Swift Unit Tests (`ComposeTemplateTests.swift`)**:
  - Test recipient name extraction across RFC 5322 formats: display name + angle bracket, quoted name with comma/escaped quotes, bare email, multiple comma-separated recipients, CJK names, whitespace/empty input.
  - Test `insertTemplateText` on empty body, body ending with newline, body without trailing newline, and variable substitution (`{{sender_name}}`, `{{subject}}`, `{{date}}`, `{{my_name}}`).
  - Test trailing `/shortcut` detection, expansion, and dismissed-token suppression (dismissing `/api` keeps it dismissed until token changes).
  - Test `ComposeTemplateL10n` 100% EN/ZH key and format-placeholder parity.
- **Visual UI QA**:
  - Zero-Hijack Peekaboo capture of `ComposeWindowView` in `--demo` mode across Light/Dark × EN/ZH verifying the single-row footer toolbar (no clipping/wrapping at 660pt) and Templates popover / slash hint bar, scored with `decision-gate` (`ui-qa`).

## Out of Scope

- Changing the SQLite `reply_templates` schema or adding new daemon RPCs (existing `templates.*` RPCs and `ReplyTemplatesPopover` already cover full CRUD and usage tracking).
- Modifying `QuickReplyBarView.swift`, `AppStore.swift`, or `Localizable.strings`.
