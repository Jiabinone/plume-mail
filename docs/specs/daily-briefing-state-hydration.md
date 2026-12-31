# Daily Briefing Backend Triage-State Hydration

## Context & Goal
`daily-briefing-action-deck-01` introduced the interactive Morning Catch-Up Action Deck in `InboxBriefingSheet`, tracking handled items (`handledOutcomes`) in sheet-local `@State`. While switching time windows within a single sheet session preserves in-session progress, reopening the briefing sheet or loading messages that were already read, starred, snoozed, or archived elsewhere resets every item to unhandled because `BriefingItem` does not carry backend message state flags.

This cleanup ticket closes `CLOSING_CLEANUP_QUEUE[33]` by adding backward-compatible message state metadata (`is_read`, `is_starred`, `is_snoozed`, `is_archived`) to `BriefingItem` across Rust (`plume-core`, `plume-ai`, `plume-daemon`) and Swift (`PlumeModels`), and automatically hydrating `handledOutcomes` in `InboxBriefingSheet` without overriding explicit in-session user actions.

## Technical Design

### 1. Rust Core & Daemon (`crates/plume-core`, `crates/plume-ai`, `crates/plume-daemon`)
- **`crates/plume-core/src/briefing.rs`**:
  - Extend `BriefingItem` with four backward-compatible boolean fields, each annotated with `#[serde(default)]` so cached JSON and older payloads deserialize seamlessly:
    - `pub is_read: bool`
    - `pub is_starred: bool`
    - `pub is_snoozed: bool`
    - `pub is_archived: bool`
  - Update `sanitize_briefing_result(mut raw: AiDailyBriefingResult, candidates: &[RagEmailCandidate]) -> AiDailyBriefingResult` so every verified `BriefingItem` has its state flags deterministically populated from the matching local `RagEmailCandidate`:
    - `item.is_read = cand.is_read;`
    - `item.is_starred = cand.is_starred;`
    - `item.is_snoozed = cand.snooze_until_ts.is_some();`
    - `item.is_archived` preserved from `item.is_archived` (default `false`; candidates retrieved from active inbox/follow-up windows are non-archived, while explicitly archived items remain supported).
- **`crates/plume-ai/src/briefing.rs`** & **`crates/plume-daemon/src/rpc/ai_briefing.rs`**:
  - Populate the new `BriefingItem` fields cleanly wherever `BriefingItem` literals are constructed (in demo synthesis `build_demo_daily_briefing` from each candidate's `is_read`, `is_starred`, `snooze_until_ts.is_some()`, and `is_archived: false`; in `plume-ai/src/briefing.rs` defaulting to `false` before `sanitize_briefing_result` grounds them from local candidates).
- **`crates/plume-protocol/src/tests.rs`** & **`crates/plume-core/src/briefing_tests.rs`**:
  - Update existing struct literals and add unit tests verifying:
    1. `sanitize_briefing_result` grounds `is_read`, `is_starred`, and `is_snoozed` from `RagEmailCandidate` regardless of raw AI output.
    2. Legacy JSON payloads omitting `is_read` / `is_starred` / `is_snoozed` / `is_archived` deserialize with all four fields defaulting to `false`.

### 2. Swift Models & Pure Hydration Engine (`apple/Sources/PlumeModels`)
- **`apple/Sources/PlumeModels/BriefingModels.swift`**:
  - Extend `BriefingItem` with:
    - `public var isRead: Bool` (default `false`, CodingKey `"is_read"`)
    - `public var isStarred: Bool` (default `false`, CodingKey `"is_starred"`)
    - `public var isSnoozed: Bool` (default `false`, CodingKey `"is_snoozed"`)
    - `public var isArchived: Bool` (default `false`, CodingKey `"is_archived"`)
  - Decode all four with `decodeIfPresent(Bool.self, forKey:) ?? false` for backward compatibility.
- **`apple/Sources/PlumeModels/DailyBriefingActionEngine.swift`**:
  - Add pure helper:
    ```swift
    public static func initialOutcome(for item: BriefingItem) -> DailyBriefingTriageAction?
    ```
    with deterministic precedence:
    1. `item.isArchived` → `.archive`
    2. `item.isSnoozed` → `.snoozeTomorrow`
    3. `item.isStarred` → `.star`
    4. `item.isRead` → `.markRead`
    5. otherwise → `nil`
  - Add pure merge helper:
    ```swift
    public static func hydratedOutcomes(
        for briefing: AiDailyBriefingResult,
        existing: [String: DailyBriefingTriageAction] = [:]
    ) -> [String: DailyBriefingTriageAction]
    ```
    - Starts from `existing` (preserving every in-session user triage decision).
    - For each item across `briefing.sections`, if `existing[trimmedId] == nil` and `initialOutcome(for: item)` is non-nil, populates `result[trimmedId] = outcome`.

### 3. SwiftUI Sheet Hydration (`apple/Sources/PlumeApp/Views/InboxBriefingSheet.swift`)
- Hydrate `handledOutcomes` whenever `store.dailyBriefing` loads or updates (on initial `.onAppear` and `.onChange(of: store.dailyBriefing)`):
  ```swift
  if let briefing = store.dailyBriefing {
      handledOutcomes = DailyBriefingActionEngine.hydratedOutcomes(
          for: briefing,
          existing: handledOutcomes
      )
  }
  ```
- Existing interactive actions (`Mark Read`, `Archive`, `Star`, `Snooze Tomorrow`, `Batch Section`) continue to update `handledOutcomes` immediately, and their explicit outcomes always take precedence over backend hydration during the session.
- No new localization keys are required because all four outcome pill labels (`marked_read`, `archived`, `starred`, `snoozed`) already exist in `DailyBriefingActionL10n`.

## Constraints & Guardrails
- Zero third-party Swift packages; `#![forbid(unsafe_code)]` preserved in Rust.
- Keep all modified production files ≤ 800 lines and test files ≤ 1,000 lines (`InboxBriefingSheet.swift` stays ~720 lines).
- Do NOT touch `InboxBriefingSheet+AskInbox.swift` (owned by an in-flight ticket).

## Verification Plan
- `cargo test -p plume-core briefing && cargo test -p plume-protocol && cargo check -p plume-ai -p plume-daemon`
- `swift test --package-path apple --disable-xctest --filter DailyBriefingActionEngineTests`
- `bash scripts/check-file-lines.sh`
