# Ticket 01: Daily Briefing Backend Triage-State Hydration

- **Ticket ID**: `daily-briefing-state-hydration-01`
- **Spec**: `docs/specs/daily-briefing-state-hydration.md`
- **Type**: Cleanup / Hardening (`CLOSING_CLEANUP_QUEUE[33]`)
- **Complexity**: `standard`
- **Touches UI**: `true` (`--view unified_inbox`)

## Owned Paths
- `crates/plume-core/src/briefing.rs`
- `crates/plume-core/src/briefing_tests.rs`
- `crates/plume-ai/src/briefing.rs`
- `crates/plume-daemon/src/rpc/ai_briefing.rs`
- `crates/plume-protocol/src/tests.rs`
- `apple/Sources/PlumeModels/BriefingModels.swift`
- `apple/Sources/PlumeModels/DailyBriefingActionEngine.swift`
- `apple/Sources/PlumeApp/Views/InboxBriefingSheet.swift`
- `apple/Tests/PlumeModelsTests/DailyBriefingActionEngineTests.swift`
- `docs/specs/daily-briefing-state-hydration.md`
- `docs/tickets/daily-briefing-state-hydration/01-daily-briefing-state-hydration.md`

## Implementation Checklist
1. **Rust Core (`crates/plume-core/src/briefing.rs`)**:
   - Add `#[serde(default)]` fields `is_read`, `is_starred`, `is_snoozed`, `is_archived` (all `bool`) to `BriefingItem`.
   - In `sanitize_briefing_result`, populate `is_read = cand.is_read`, `is_starred = cand.is_starred`, and `is_snoozed = cand.snooze_until_ts.is_some()` from the verified `RagEmailCandidate`.
2. **Rust Call Sites (`crates/plume-ai/src/briefing.rs`, `crates/plume-daemon/src/rpc/ai_briefing.rs`, `crates/plume-protocol/src/tests.rs`)**:
   - Update all `BriefingItem { ... }` struct literals to set the four new boolean fields cleanly (grounding from candidate flags in `build_demo_daily_briefing`).
3. **Rust Tests (`crates/plume-core/src/briefing_tests.rs`)**:
   - Update existing `BriefingItem` test literals.
   - Add unit tests verifying `sanitize_briefing_result` grounds `is_read`/`is_starred`/`is_snoozed` from candidates and that legacy JSON without those keys decodes to `false`.
4. **Swift Models & Engine (`BriefingModels.swift`, `DailyBriefingActionEngine.swift`)**:
   - Add `isRead`, `isStarred`, `isSnoozed`, `isArchived` (default `false`) to `BriefingItem` with snake_case `CodingKeys` and `decodeIfPresent ?? false`.
   - Implement `DailyBriefingActionEngine.initialOutcome(for:)` (`isArchived > isSnoozed > isStarred > isRead`) and `DailyBriefingActionEngine.hydratedOutcomes(for:existing:)`, ensuring explicit `existing` outcomes are never overwritten.
5. **SwiftUI View (`InboxBriefingSheet.swift`)**:
   - Hydrate `handledOutcomes` from `store.dailyBriefing` on `.onAppear` and `.onChange(of: store.dailyBriefing)` via `DailyBriefingActionEngine.hydratedOutcomes(for:existing:)`.
6. **Swift Tests (`DailyBriefingActionEngineTests.swift`)**:
   - Add unit tests covering:
     - `BriefingItem` decoding with snake_case state flags and backward-compatible omission.
     - `initialOutcome(for:)` precedence (`archived > snoozed > starred > read > nil`).
     - `hydratedOutcomes(for:existing:)` populating backend outcomes while preserving explicit in-session `existing` overrides and skipping blank IDs.

## Acceptance Criteria
- Reopening the Daily Briefing sheet or switching windows automatically shows `.markRead` / `.star` / `.snoozeTomorrow` / `.archive` handled pills and accurate catch-up progress for items already triaged in the backend.
- In-session user triage actions remain preserved and take precedence over backend hydration.
- All targeted Rust & Swift unit tests compile and pass; `bash scripts/check-file-lines.sh` passes with zero redline violations.
