# Ticket: Sent Mail Reply-Tracking Radar & One-Click Nudge Bar (`sent-reply-status-radar-01`)

## Objective
Add a pure-Swift **Sent Reply-Tracking Radar** bar (`SentReplyRadarBarView` + `SentReplyRadarEngine` + `SentReplyRadarL10n`) to `--view sent` in `MessageListView`, backed by realistic demo Sent fixtures in a new `messages_sent.rs` module.

## Owned Paths
- `crates/plume-daemon/src/demo/messages_sent.rs` (new: 3 realistic Sent messages + 1 paired reply for `--demo --view sent`)
- `crates/plume-daemon/src/demo/mod.rs` (register `mod messages_sent;` and include its messages in `seed_demo_data`)
- `apple/Sources/PlumeModels/SentReplyRadarEngine.swift` (new)
- `apple/Sources/PlumeModels/SentReplyRadarL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/SentReplyRadarBarView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageListView.swift` (wire `isSentView`, `sentFilter`, `sentSort`, and `sentReplyRadarBar`)
- `apple/Tests/PlumeModelsTests/SentReplyRadarEngineTests.swift` (new)
- `docs/specs/sent-reply-status-radar.md`
- `docs/tickets/sent-reply-status-radar/01-sent-reply-status-radar.md`

## Acceptance Criteria
1. **`SentReplyRadarEngine` (`PlumeModels`)**:
   - Pure Swift, zero external dependencies, `Sendable` types (`SentReplyStatus`, `SentReplyRadarFilter`, `SentReplyRadarSort`, `SentReplyRadarSummary`, `SentNudgeDraft`).
   - Classifies sent messages deterministically with injectable `now` and `overdueThresholdHours` (default 48).
   - Filters and sorts cleanly (`.oldestUnanswered` puts overdue awaiting items first, then recent awaiting, then tracking, then replied; `.newestSent` sorts by `dateTs` descending).
   - `buildNudgeDraft(for:localeCode:)` avoids duplicate `Re:` prefixes and produces natural EN / ZH-Hans follow-up copy.
2. **`SentReplyRadarL10n` (`PlumeModels`)**:
   - 100% EN and ZH-Hans key and format-placeholder parity.
3. **`SentReplyRadarBarView` & `MessageListView` (`PlumeApp`)**:
   - Horizontally scrollable pill strip (`ScrollView(.horizontal, showsIndicators: false)`) so pills never truncate at 300pt list column width in EN or ZH-Hans.
   - Displays status badge, **Track +3d** button (`store.setFollowUp`), and **Nudge** button (opens compose window prefilled for the selected sent message).
   - Respects Light/Dark palettes and `accessibilityReduceMotion`.
4. **Demo Data & Verification**:
   - `--demo --view sent` displays all 4 statuses (`awaitingOverdue`, `awaitingRecent`, `tracking`, `replied`).
   - `cargo check -p plume-daemon` succeeds and `swift test --package-path apple --disable-xctest --filter SentReplyRadarEngineTests` + `swift build --package-path apple` pass.
   - All files stay within AGENTS.md line-count limits (≤ 800 prod / ≤ 1,000 test).
