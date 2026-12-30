# 01: Keyboard-First Batch Selection (`x`, `⇧J`/`⇧K`, `Esc`), Smart Select Menu & Bulk Snooze/Mute Bar

**What to build:** Keyboard-first multi-select (`x` toggle, `⇧J`/`⇧K` range extend, `Esc` clear), a Smart Select popover menu in the message list header (*All*, *Unread*, *Starred*, *From This Sender*, *Invert*, *Clear*), and Bulk Snooze + Bulk Mute actions in the floating bulk action bar.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

**Spec:** `docs/specs/keyboard-batch-triage-and-smart-select.md`

## Owned Paths (Strictly Disjoint)
- `apple/Sources/PlumeModels/BatchSelectionModels.swift`
- `apple/Sources/PlumeModels/BatchTriageL10n.swift`
- `apple/Sources/PlumeApp/State/AppStore+BatchSelection.swift`
- `apple/Sources/PlumeApp/Views/BatchSelectionPopoverView.swift`
- `apple/Sources/PlumeApp/Views/MessageListView.swift`
- `apple/Tests/PlumeAppTests/BatchSelectionAndTriageTests.swift`

## Acceptance Criteria
- [ ] `BatchSelectionModels.swift` implements pure, deterministic `BatchSelectionReducer` (`x` toggle, `⇧J`/`⇧K` anchor-based range extend, `Esc` collapse, and `SmartSelectionPreset` matching for All / Unread / Starred / Same Sender / Invert / Clear) plus deterministic `BulkSnoozePreset` date math.
- [ ] `MessageListView` wires `x`, `⇧J`, `⇧K`, and `Esc` safely without intercepting text inputs, adds a Smart Select header button (`checklist`) opening `BatchSelectionPopoverView`, and adds Bulk Snooze (with preset popover) and Bulk Mute controls to `bulkActionBar`.
- [ ] `AppStore+BatchSelection.swift` implements `batchSnoozeMessages` and `batchMuteThreads` cleanly with localized feedback toasts and graceful error handling.
- [ ] `BatchTriageL10n` achieves 100% EN/ZH key and format-specifier parity; all transitions respect `accessibilityReduceMotion`; zero third-party Swift dependencies.
- [ ] All Swift unit tests pass (`swift test --package-path apple`); Smart Select menu and floating `bulkActionBar` pass Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`) in Light/Dark and EN/ZH (`--demo` mode).
