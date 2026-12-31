# Drafts Readiness & Stale Triage Bar (`drafts-readiness-and-triage-bar`)

## Problem & Product Motivation
Heavy email users routinely accumulate 10–30 unfinished drafts across accounts. While Plume Mail already provides dedicated triage bars for Follow-Up (`FollowUpRadarBarView`) and Snoozed (`SnoozedQueueBarView`), the Drafts view (`--view drafts`) currently renders a flat list with no readiness signal and no fast way to separate ready-to-send drafts from incomplete or stale (>7 days) clutter.

## Goals
1. **Deterministic Draft Readiness Classification** (`DraftsTriageEngine` in `PlumeModels`):
   - Evaluate each draft `MessageSummary` against `now: Date` (default stale threshold: `7` days / `604_800` seconds):
     - `.stale`: draft age `>= staleThresholdSeconds` (highest cleanup priority).
     - `.needsAttention`: missing/placeholder subject (`""`, `"(No Subject)"`, `"（无主题）"`) OR empty snippet/body.
     - `.ready`: non-stale draft with meaningful subject and non-empty snippet/body.
   - Support `DraftsTriageFilter`: `.all`, `.ready`, `.needsAttention`, `.stale`.
   - Support `DraftsTriageSort`: `.newestEdited` (default, descending `dateTs`), `.oldestFirst` (ascending `dateTs`), `.readyFirst` (ready → needsAttention → stale, tie-broken by newest `dateTs`).
   - Provide `DraftsTriageSummary` with total count, per-bucket counts, `staleDraftIds: [String]`, and `preferredInitialSelection` helper.
2. **Full EN / ZH-Hans Localization** (`DraftsTriageL10n` in `PlumeModels`):
   - Dedicated bilingual dictionary with exact key parity between `"en"` and `"zh-Hans"` for filter pills, sort labels, readiness badges, stale cleanup button/confirmation, and filtered empty state.
3. **Native SwiftUI Triage Bar** (`DraftsTriageBarView` + minimal integration in `MessageListView.swift`):
   - Displayed automatically at the top of the message list when `store.selection == .smart(.drafts)` and `!store.messages.isEmpty`, matching `SnoozedQueueBarView` / `FollowUpRadarBarView` Plume Atelier styling.
   - Horizontally scrollable filter pills (`All`, `Ready`, `Needs Info`, `Stale`) with live counts so narrow middle columns never clip or truncate.
   - Compact sort menu (`Recently Edited`, `Oldest First`, `Ready First`).
   - One-click **Clean Stale (N)** action pill (shown when `summary.staleCount > 0`) that moves all stale drafts to Trash via `store.moveMessages(ids:to:)` (or deletes via existing store trash/delete action) with an in-flight spinner and undo toast support.
   - Filtered empty state in `MessageListView` when a filter pill matches 0 drafts, with a one-click "Show All Drafts" button.
4. **Rich `--demo` Fixtures** (`crates/plume-daemon/src/demo/drafts.rs` + `demo/mod.rs`):
   - Keep `messages_extra.rs` untouched (already 676 lines) and place 3 additional realistic demo drafts in a new sibling module `crates/plume-daemon/src/demo/drafts.rs` wired into `demo/mod.rs`:
     - Ready-to-send draft (recent, clear subject & body) alongside existing `work:Drafts:205`.
     - Incomplete draft (`"(No Subject)"` or empty snippet) to exercise `.needsAttention`.
     - Two stale drafts (aged 10 days and 19 days) to exercise `.stale` and the **Clean Stale** bulk action immediately in `--demo --view drafts`.

## Non-Goals & Technical Redlines
- Zero third-party Swift packages; pure SwiftUI + `PlumeModels`.
- Rust `#![forbid(unsafe_code)]`.
- Keep `MessageListView.swift` ≤ 800 lines (currently 609 lines; keep additions ≤ 45 lines).
- All new Swift and Rust files strictly ≤ 450 lines.

## Verification Plan
- `swift test --package-path apple --filter DraftsTriageEngineTests` (readiness classification, stale threshold boundaries, filter/sort determinism, EN/ZH localization parity).
- `cargo test -p plume-daemon demo` (verify demo seed includes all draft states cleanly).
- Zero-Hijack Peekaboo UI QA on `--demo --view drafts` across Light/Dark × EN/ZH-Hans.
