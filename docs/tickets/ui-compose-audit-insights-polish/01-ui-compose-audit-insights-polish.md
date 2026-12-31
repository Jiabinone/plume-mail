# Ticket 01: UI Cleanup & Polish (Compose Templates, Security Audit Jump, Insights Grid)

## Scope & Owned Paths
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift`
- `apple/Sources/PlumeApp/Views/ReplyTemplatesPopover.swift`
- `apple/Sources/PlumeApp/Views/SecurityAuditCardView.swift`
- `apple/Sources/PlumeApp/Views/PrivacyPolicyDashboardView.swift`
- `apple/Sources/PlumeApp/Views/InboxInsightsDigestCardView.swift`
- `apple/Sources/PlumeModels/SecurityAuditL10n.swift`
- `apple/Tests/PlumeModelsTests/SecurityAuditNavigationL10nTests.swift` (new)
- `docs/specs/ui-compose-audit-insights-polish.md`
- `docs/tickets/ui-compose-audit-insights-polish/01-ui-compose-audit-insights-polish.md`

> Strict boundary: do NOT add third-party Swift dependencies; do NOT touch `FocusMode*`, `DailyBriefing*`, or `InboxBriefingSheet.swift`.

## Tasks
1. **Remove unused `slashExpansionBar` (`ComposeWindowView+Toolbar.swift`)**:
   - Delete the unreferenced `func slashExpansionBar(token: String, template: ReplyTemplate) -> some View` helper.
   - Verify no callers remain across `apple/Sources/`.
2. **Demo template parity (`ReplyTemplatesPopover.swift`)**:
   - Derive `availableTemplates` via `ComposeSnippetEngine.effectiveTemplates(userTemplates: store.replyTemplates, isDemoMode: store.isDemoMode)`.
   - Use `availableTemplates` for `filteredTemplates` and empty-state rendering.
   - Restrict Edit/Delete row buttons to templates whose `id` exists in `store.replyTemplates` so built-in demo templates are read-only and safe to insert.
3. **Audit finding jump-to-message (`SecurityAuditCardView.swift`, `PrivacyPolicyDashboardView.swift`, `SecurityAuditL10n.swift`)**:
   - Add EN/ZH keys `security.audit.action.open_message` and `security.audit.action.open_message_help` to `SecurityAuditL10n.swift`.
   - Add `var onOpenMessage: ((String) -> Void)? = nil` to `SecurityAuditCardView` and display an "Open" / "查看邮件" button (`arrow.up.right.square`) on every finding with a non-empty `messageId` (and allow clicking the finding's subject/body summary to open it).
   - Wire `PrivacyPolicyDashboardView` to invoke `store.openMessageInInbox(id: messageId)` and order the main mailbox `NSWindow` forward when available.
4. **Responsive 2-column grid for Noisy Senders (`InboxInsightsDigestCardView.swift`)**:
   - Replace the single-row `HStack` in `noisySendersStrip` with a `LazyVGrid` using 1 flexible column when `candidates.count <= 1` and 2 flexible columns (`spacing: 8`) otherwise, giving each `noisySenderChip` `.frame(maxWidth: .infinity, alignment: .leading)`.
5. **Tests & Verification**:
   - Create `apple/Tests/PlumeModelsTests/SecurityAuditNavigationL10nTests.swift` verifying:
     - EN and ZH translations exist and are non-empty for `security.audit.action.open_message` and `security.audit.action.open_message_help`, plus full `SecurityAuditL10n` EN/ZH key-set parity.
     - `ComposeSnippetEngine.effectiveTemplates(userTemplates: [], isDemoMode: true)` returns non-empty demo templates while `isDemoMode: false` returns empty.
   - Run `swift build --package-path apple`, `swift test --package-path apple --disable-xctest --filter SecurityAuditNavigationL10nTests`, and `bash scripts/check-file-lines.sh`.

## Acceptance Criteria
- Clean Swift build and targeted Swift tests passing with zero warnings.
- All modified files remain well below the 800-line redline.
- In `--demo --open-settings privacy`, audit findings show a clean Open button in EN/ZH that jumps to the message in the main mailbox window.
- In `--demo` Compose, ReplyTemplatesPopover lists built-in demo templates matching `/` slash completion.
- In Inbox Insights, noisy sender chips render cleanly in a 2-column grid with no cramped text truncation.
