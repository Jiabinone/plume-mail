# 04: Reading Pane Triage Controls, Settings Overrides & Final Visual QA

**What to build:** Add the calm, non-destructive triage rescue banner and toolbar triage menu ("Move to Focused", "Mark as Promotion", "Move to Newsletters", "Move to Updates", "AI Re-classify" with rationale toast) in `MessageDetailView`, display remembered sender routing categories in `SettingsView` with one-click reset, build and install `/Applications/Plume Mail.app`, and complete full release test suites + Zero-Hijack `decision-gate` visual verification + independent read-only code review.

**Blocked by:** 03 (Swift Models, RPC Client & Split Inbox Filter UI)

**Status:** done

- [x] `MessageDetailView` renders a non-destructive triage banner on `promotions` / `newsletters` emails offering one-click "Not an Ad · Always Focus" (`category = .primary`, `applyToSender = true`) and a toolbar triage menu with category reassignment (remembering sender) plus on-demand "AI Re-classify" surfacing the concise AI reason toast.
- [x] `SettingsView` displays saved `defaultCategory` badges inside the Remembered Senders list and allows one-click reset.
- [x] Full release verification gates pass: `cargo test --workspace`, `cargo clippy --workspace --all-targets -- -D warnings`, `swift test --package-path apple`, and `bash scripts/build-macos-app.sh --install`.
- [x] Zero-Hijack background screenshots of Unified Inbox (`Focused` and `Promotions & Newsletters` tabs) and Reading Pane triage banner pass `decision-gate --preset ui-qa` (`PASS`, `visual_craft >= 3.2/4`), and an independent read-only review subagent audits the full diff with zero unresolved blockers.
