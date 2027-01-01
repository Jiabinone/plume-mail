# Compose Draft Snapshot History & Word-Level Diff Studio

## Problem Statement

Plume Mail already supports single-slot crash recovery (`compose-contacts-and-draft-recovery`), but power users writing high-stakes emails (offers, investor updates, incident postmortems, legal replies) have **no multi-version snapshot history**. When a user rewrites a paragraph, accepts an aggressive edit, or pastes over text, there is no way to browse earlier checkpoints, inspect exactly what changed, or restore a prior revision.

## Solution

Add a zero-dependency, Time-Machine-style **Draft Version History & Diff** popover directly inside the Compose window toolbar:

1. **Snapshot Models & Word-Level Diff Engine (`DraftVersionHistoryModels.swift`)**:
   - `DraftSnapshotSource`: `manual`, `auto`, `beforeRestore`.
   - `DraftSnapshot`: `id`, `draftKey`, `createdAtTs`, `subject`, `body`, `source`, `label`, `wordCount`.
   - `DraftDiffSegment`: `.unchanged(String)`, `.added(String)`, `.removed(String)`.
   - `DraftDiffStats`: `addedWords`, `removedWords`, `hasChanges`.
   - `DraftDiffEngine.diff(old:new:maxTokens:)`: token-preserving (words + whitespace/punctuation, CJK character-friendly!) bounded LCS diff returning ordered segments and word delta counts. Falls back gracefully to prefix/suffix diff when token count exceeds `maxTokens` (default `320`) so UI stays 60fps even on huge emails.
   - `DraftVersionHistoryHelpers.wordCount(for:)` supporting mixed CJK + Latin text.
2. **Bounded Ring-Buffer Store (`DraftVersionHistoryStore.swift`)**:
   - `@Observable @MainActor` store backed by injectable `UserDefaults` (isolated in-memory when `--demo` is active).
   - Stores up to **25 snapshots per draft key** (and trims oldest draft keys when total exceeds 40), automatically skipping consecutive duplicate `(subject, body)` pairs.
   - Provides `snapshots(for:)`, `saveSnapshot(...)`, `deleteSnapshot(id:draftKey:)`, `clearSnapshots(for:)`, `seedDemoSnapshotsIfNeeded(...)`.
   - Automatic safety checkpoint: before restoring an older snapshot, automatically saves the current unsaved text as a `.beforeRestore` snapshot so restore itself is always reversible!
3. **Bilingual Localization (`DraftVersionHistoryL10n.swift`)**:
   - Complete EN / ZH-Hans dictionary with 100% key and format-placeholder parity verified by unit tests.
4. **Atelier Popover UI (`ComposeDraftHistoryPopoverView.swift` & `ComposeWindowView+Toolbar.swift`)**:
   - Mount a compact `ComposeDraftHistoryButton` inside `ComposeWindowView+Toolbar.swift` (keeping `ComposeWindowView+Toolbar.swift` ≤ 490 lines, zero edits to `ComposeWindowView+Header.swift` or `ComposeWindowView.swift`).
   - Popover (`540×400`) features:
     - Left timeline rail: chronological snapshots with relative time, source pill (`Manual` / `Auto` / `Pre-restore`), optional custom label, and word count delta badge (`+14 / -6`).
     - Right diff inspector: toggle between **Inline Diff** (green added / red strikethrough removed segments comparing selected snapshot → current draft) and **Snapshot Body** preview, showing subject changes if any.
     - Top/Bottom actions: optional label field + **Save Checkpoint** button, **Restore This Version** button (automatically captures a `.beforeRestore` safety copy first), delete icon, and a demo sample loader when running in `--demo` mode.
   - Lightweight auto-checkpointing inside `ComposeDraftHistoryButton`: periodically records an `.auto` snapshot when content changes meaningfully (≥ 15 chars delta and ≥ 45s since last snapshot, never duplicating identical states).

## Constraints

- Zero third-party Swift dependencies.
- Keep all modified/created files well within line-count redlines (production ≤ 800 lines, tests ≤ 1,000 lines).
- Zero edits to `ComposeWindowView+Header.swift` or `ComposeWindowView.swift` (stays strictly orthogonal to `compose-plus-alias-shield`).
- Full Atelier visual parity, Light/Dark contrast, EN/ZH parity, and `accessibilityReduceMotion` compliance.
