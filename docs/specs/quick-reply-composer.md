## Problem Statement

When reading an email in Plume Mail, users must open a separate floating Compose window even for a one-line acknowledgment or quick confirmation. This breaks reading flow and adds friction to high-volume inbox triage.

## Solution

Add a sleek, native **Inline Quick Reply Bar** docked at the bottom of `MessageDetailView` for non-draft messages. Users can type a short reply right beneath the message body, toggle between **Reply** and **Reply All**, insert saved reply templates (including `/shortcut` expansion with `{{sender_name}}`, `{{subject}}`, `{{date}}`, `{{my_name}}`), press `⌘⏎` to enqueue immediately into the existing undo-send outbox, or click **Expand** to hand off the in-progress draft seamlessly into the full Compose window.

## User Stories

1. As a user reading an incoming email, I want a compact quick reply bar pinned at the bottom of the reading pane, so that I can answer quickly without losing context.
2. As a user, I want the bar to show a slim collapsed prompt (`Reply to <Sender>`) until I click or focus it, so that maximum screen space stays devoted to reading.
3. As a user replying to a group thread with multiple recipients, I want a **Reply** / **Reply All** toggle inside the expanded bar that accurately computes recipients while excluding my own account address.
4. As a user typing a quick reply, I want to insert a saved template via the existing `ReplyTemplatesPopover` or type `/shortcut` + space/expand to substitute template variables (`{{sender_name}}`, `{{subject}}`, `{{date}}`, `{{my_name}}`).
5. As a user, I want pressing `⌘⏎` (or clicking Send) to enqueue the reply directly through the existing `send.enqueue` outbox pipeline with undo-send countdown toast, auto-clearing the draft only after enqueue succeeds.
6. As a user who starts a quick reply and realizes they need attachments, CC/BCC, or formatting, I want an **Expand** button that transfers the exact recipient list, subject, headers (`in_reply_to` / `references`), and typed body text into the full Compose window.
7. As a user viewing a draft or switching between messages, I want drafts to hide the quick reply bar and per-message unsent quick-reply text not to leak into a different email when switching selections.

## Implementation Decisions

- **Pure Helper (`QuickReplyHelper`)**: Pure Swift value logic in `PlumeModels` handling recipient calculation (`reply` vs `replyAll`, deduplicating case-insensitively and excluding self account email), `Re:` subject normalization (idempotent, handling `Re:`/`RE:`/`回复：`), `in_reply_to`/`references` chain construction, `/shortcut` inline expansion reusing `ReplyTemplateRenderer`, and send validation (non-empty trimmed body + valid recipient).
- **AppStore Integration**: Add `sendQuickReply(detail:replyAll:body:)` reusing `client.enqueueSend(...)` and existing undo-send toast/outbox refresh, plus `expandQuickReplyToCompose(detail:replyAll:body:)` reusing compose state preparation. Track per-message draft text in a lightweight dictionary or reset cleanly on selection change so text never leaks across messages.
- **UI Component (`QuickReplyBarView`)**: Native Plume Atelier glass bar docked at the bottom edge of `MessageDetailView` using `Theme.swift` palette, specular rim in dark mode, compact collapsed state, smooth spring expansion (honoring `reduceMotion`), Reply/Reply All segmented pill, Templates button reusing `ReplyTemplatesPopover`, Expand button, Send button (`⌘⏎`), and Escape-to-collapse when empty/unfocused.
- **Keyboard Guard**: Because `QuickReplyBarView` hosts an active `NSTextView`/`TextEditor`, existing `isEditingTextInput` guards in `PlumeApp.swift` and `MainSplitView.swift` automatically suppress single-key shortcuts (`j`/`k`/`t`/`s`/`h`) while typing inside the quick reply bar.

## Testing Decisions

- **Swift helper seam**: Unit tests in `LabelsAndQuickReplyTests` verifying Reply vs Reply All recipient computation & self-exclusion, deduplication, `Re:` normalization (no double `Re: Re:`), `references` chaining, `/shortcut` template resolution with variables, and empty-body/empty-recipient send validation.
- **Visual QA seam**: Zero-Hijack screenshot verification capturing the reading pane with Quick Reply Bar in both light and dark modes (collapsed and expanded).

## Out of Scope

- Inline rich-text formatting toolbar or file attachment dropzone inside the compact bottom bar (handled via the one-click Expand to Compose window).
- AI streaming rewrite controls directly inside the bottom bar (existing toolbar AI Draft Reply already populates Compose).

## Further Notes

- Reuses 100% of existing `send.enqueue`, Outbox undo-send, and `ReplyTemplatesPopover` infrastructure with zero Rust changes.
