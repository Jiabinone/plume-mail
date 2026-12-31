# Ticket 01: Follow-Up Radar Strip, Urgency Filtering & One-Click Polite Nudge

- **ID**: `followup-radar-and-nudge-01`
- **Spec**: `docs/specs/followup-radar-and-nudge.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Goal

Turn `--view follow_up` into a high-leverage Follow-Up Radar with Overdue / Due Today / Upcoming urgency filtering, urgency-first sorting, one-click EN/ZH polite nudge draft generation, and instant `+2d` / `+1w` extend & dismiss actions.

## Owned Paths (Strictly Scoped)

- `apple/Sources/PlumeModels/FollowUpRadarEngine.swift` (new)
- `apple/Sources/PlumeModels/FollowUpRadarL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/FollowUpRadarBarView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageListView.swift` (edit — keep ≤ 600 lines)
- `apple/Sources/PlumeApp/Views/MessageListView+Actions.swift` (edit — keep ≤ 600 lines)
- `apple/Tests/PlumeModelsTests/FollowUpRadarEngineTests.swift` (new)
- `crates/plume-daemon/src/demo/messages_extra.rs` (edit — replace 2 `None` with `Some(...)`, zero line growth)
- `docs/specs/followup-radar-and-nudge.md`
- `docs/tickets/followup-radar-and-nudge/01-followup-radar-and-nudge.md`

## Implementation Checklist

1. **Pure Engine (`FollowUpRadarEngine.swift`)**:
   - Implement `FollowUpUrgency`, `FollowUpRadarFilter`, `FollowUpRadarSort`, `FollowUpNudgeTone`, `FollowUpRadarSummary`, and `FollowUpNudgeDraft`.
   - Implement `classify`, `summarize`, `filterAndSort`, `relativeUrgencyLabel`, `buildNudgeDraft` (EN/ZH × 3 tones with `Re:` normalization), and `extendedFollowUpTimestamp`.
2. **Localization (`FollowUpRadarL10n.swift`)**:
   - Self-contained EN/ZH string table with 100% key and format-placeholder parity.
3. **Radar Bar & List Integration (`FollowUpRadarBarView.swift`, `MessageListView.swift`, `MessageListView+Actions.swift`)**:
   - Build `FollowUpRadarBarView` showing Overdue (red/amber tint), Due Today (accent tint), Upcoming, and All filter pills with live counts, sort toggle, and selected-message quick actions (Nudge menu, `+2d`, `+1w`, Done).
   - Wire `FollowUpRadarBarView` and urgency filtering/sorting into `MessageListView.swift` exclusively when `store.selection == .smart(.followUp)`.
   - Wire Nudge (opens Compose window pre-filled with the generated polite nudge reply) and `+2d` / `+1w` extend into both the radar bar and `MessageListView+Actions.swift` context menu.
4. **Demo Data (`crates/plume-daemon/src/demo/messages_extra.rs`)**:
   - Populate 1 overdue (`Some(now - 2 * 86_400)`) and 1 due-today (`Some(now + 3 * 3600)`) `follow_up_at_ts` on existing demo messages so `--view follow_up` showcases all 3 urgency buckets immediately.
5. **Tests (`FollowUpRadarEngineTests.swift`)**:
   - Test urgency boundaries, summary counts, urgency-first vs. newest sorting, EN/ZH relative labels, all 3 nudge tones, `Re:` deduplication, extension timestamps, and L10n parity.

## Verification

- `swift test --package-path apple --disable-xctest --filter FollowUpRadarEngineTests`
- `cargo test -p plume-daemon demo`
- `bash scripts/check-file-lines.sh`
- `bash scripts/build-macos-app.sh --fast --install`
- Zero-Hijack Peekaboo visual QA on `--view follow_up` in `--demo` across Light/Dark × EN/ZH + `decision-gate` (`ui-qa`).
