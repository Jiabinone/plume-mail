# UI Cleanup & Polish: Compose Templates Parity, Security Audit Message Jump & Insights Grid

## Problem & Motivation

Four focused SwiftUI cleanup and UX-polish items were deferred during recent feature deliveries to keep individual ticket `owned_paths` isolated:

1. **Unused dead code in `ComposeWindowView+Toolbar.swift`**: `slashExpansionBar(token:template:)` is no longer called after `ComposeSlashSnippetBarView` replaced it, leaving ~45 lines of unreachable view code.
2. **Demo template parity in `ReplyTemplatesPopover.swift`**: `/` slash completion in `ComposeWindowView` uses `ComposeSnippetEngine.effectiveTemplates(userTemplates:isDemoMode:)`, whereas `ReplyTemplatesPopover` reads `store.replyTemplates` directly—showing an empty template list in `--demo` mode unless the user manually adds one.
3. **Click-to-open message from Security Audit findings**: In Settings → Privacy (`SecurityAuditCardView`), each finding displays a sender, subject, and detail, but users cannot jump directly to the flagged message in the main mailbox window.
4. **Noisy senders horizontal crowding in `InboxInsightsDigestCardView`**: Rendering noisy-sender chips in a single horizontal `HStack` inside the 760pt sheet squeezes long sender names and breaks down when 4+ chips or narrower sheet widths are shown.

## Goals

- Remove the dead `slashExpansionBar(token:template:)` helper from `ComposeWindowView+Toolbar.swift`.
- Update `ReplyTemplatesPopover.swift` to source its display list from `ComposeSnippetEngine.effectiveTemplates(userTemplates: store.replyTemplates, isDemoMode: store.isDemoMode)` while preserving user-template edit/delete guards for built-in demo templates.
- Add direct "Open Message" navigation to `SecurityAuditCardView` rows (wired in `PrivacyPolicyDashboardView` via `store.openMessageInInbox(id:)`), with full EN/ZH localization parity in `SecurityAuditL10n.swift`.
- Upgrade `InboxInsightsDigestCardView.noisySendersStrip` from a cramped single-row `HStack` to a responsive 2-column `LazyVGrid` (falling back to 1 column when there is only 1 candidate) so sender names and action pills breathe comfortably.

## Design

### 1. `ComposeWindowView+Toolbar.swift`
- Delete `func slashExpansionBar(token: String, template: ReplyTemplate) -> some View`.
- Verify zero remaining references in `apple/Sources/`.

### 2. `ReplyTemplatesPopover.swift`
- Compute `private var availableTemplates: [ReplyTemplate]` via `ComposeSnippetEngine.effectiveTemplates(userTemplates: store.replyTemplates, isDemoMode: store.isDemoMode)`.
- Use `availableTemplates` in `filteredTemplates` and empty-state checks so `--demo` users can browse, search, and insert built-in demo snippets from the popover.
- Only show Edit/Delete controls on templates that exist in `store.replyTemplates` (preventing broken mutations on ephemeral built-in demo templates).

### 3. `SecurityAuditCardView.swift`, `PrivacyPolicyDashboardView.swift`, `SecurityAuditL10n.swift`
- Add `var onOpenMessage: ((String) -> Void)? = nil` to `SecurityAuditCardView`.
- In `findingRow(_ finding: SecurityAuditFinding)`:
  - When `onOpenMessage` is provided and `!finding.messageId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty`:
    - Render a compact, accessible "Open" / "查看邮件" action button (`arrow.up.right.square`) beside the domain remediation actions with `.help(s("security.audit.action.open_message_help"))`.
    - Also allow clicking the finding's subject text (or content area with `.contentShape(Rectangle())`) to trigger `onOpenMessage(finding.messageId)`.
- In `PrivacyPolicyDashboardView.swift`:
  - Pass `onOpenMessage: { messageId in store.openMessageInInbox(id: messageId); bringMainMailboxWindowForward() }`.
  - `bringMainMailboxWindowForward()` (under `#if canImport(AppKit)`) orders front the non-settings main `NSWindow` if present without stealing focus awkwardly during headless tests.
- In `SecurityAuditL10n.swift`:
  - Add EN/ZH keys:
    - `security.audit.action.open_message`: `"Open"` / `"查看邮件"`
    - `security.audit.action.open_message_help`: `"Open this message in the main mailbox window"` / `"在主窗口中打开此邮件"`

### 4. `InboxInsightsDigestCardView.swift`
- In `noisySendersStrip(_ candidates: [NoisySenderCandidate])`:
  - Use `let columns = candidates.count <= 1 ? [GridItem(.flexible())] : [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]`.
  - Render `LazyVGrid(columns: columns, alignment: .leading, spacing: 8)` with each `noisySenderChip(candidate)` using `.frame(maxWidth: .infinity, alignment: .leading)`.

## Verification & Acceptance Criteria

- `swift build --package-path apple` compiles cleanly with zero warnings or errors.
- `swift test --package-path apple --disable-xctest --filter SecurityAuditNavigationL10nTests` passes, verifying EN/ZH parity for the new keys and `ComposeSnippetEngine.effectiveTemplates` demo behavior.
- `bash scripts/check-file-lines.sh` passes with all modified files well within 800 lines.
- Visual QA check (Zero-Hijack Peekaboo + `decision-gate`) on `--demo --open-settings privacy` and `--demo --view unified_inbox` (Light/Dark × EN/ZH-Hans).
