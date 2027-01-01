# Ticket: meetings-agenda-responsive-controls-and-cards-01

## Objective
Fix horizontal crowding, label truncation, and badge/button collisions in `MeetingsAgendaHubView` (`760 × 580`) across English and Chinese locales by refactoring the filter controls and meeting cards into responsive, non-truncating subviews and extracting pure presentation logic.

## Owned Paths
- `apple/Sources/PlumeProductivityKit/MeetingsAgendaL10n.swift`
- `apple/Sources/PlumeProductivityKit/MeetingsAgendaLayoutModel.swift`
- `apple/Sources/PlumeProductivityUI/Views/MeetingsAgendaHubView.swift`
- `apple/Sources/PlumeProductivityUI/Views/MeetingsAgendaControlsBarView.swift`
- `apple/Sources/PlumeProductivityUI/Views/MeetingsAgendaCardView.swift`
- `apple/Tests/PlumeProductivityKitTests/MeetingsAgendaLayoutTests.swift`

## Implementation Checklist
1. **Add Pure Presentation Helper** (`PlumeProductivityKit/MeetingsAgendaLayoutModel.swift`):
   - Implement `MeetingsAgendaCardPresentation` to build ordered badge descriptors (with compact multi-conflict label + full-titles tooltip), metadata items, and primary/secondary action availability cleanly testable without SwiftUI rendering.
2. **Symmetric Localization** (`PlumeProductivityKit/MeetingsAgendaL10n.swift`):
   - Add EN/ZH symmetric `"meetings.badge.conflict_count"` (`"%lld conflicts"` / `"%lld 个时间冲突"`), keeping all existing keys intact.
3. **Extract Responsive Controls Bar** (`PlumeProductivityUI/Views/MeetingsAgendaControlsBarView.swift`):
   - Split search bar + active `Conflicts Only` clear chip + `Show Hidden` toggle onto Row 1, and all 5 bucket tabs (`All`, `Awaiting RSVP`, `Today`, `Upcoming`, `Past`) onto Row 2 using `.lineLimit(1)` + `.fixedSize(horizontal: true, vertical: false)` inside `PlumeFlowLayout` so neither English nor Chinese labels ever truncate or starve the search box.
4. **Extract Wrapping Meeting Card** (`PlumeProductivityUI/Views/MeetingsAgendaCardView.swift`):
   - Use `PlumeFlowLayout` for header badges (all pills `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`) with top-right account label.
   - Use `PlumeFlowLayout` for organizer/location/meeting ID/passcode metadata so long locations never collide with credentials.
   - Use `ViewThatFits(in: .horizontal)` for the action bar (single row when comfortable, two-tier primary/secondary when tight), protecting every button with `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`.
5. **Refactor `MeetingsAgendaHubView.swift`**:
   - Delegate to `MeetingsAgendaControlsBarView` and `MeetingsAgendaCardView`, adjust frame cleanly to `780 × 590` with generous scroll bottom inset, reducing `MeetingsAgendaHubView.swift` from 723 lines to ≤ 450 lines.
6. **Unit Tests** (`apple/Tests/PlumeProductivityKitTests/MeetingsAgendaLayoutTests.swift`):
   - Cover single vs multi-conflict badge & tooltip formatting, cancelled vs active action sets, credentials copy label variants, and EN/ZH localization key parity.

## Verification
- `bash scripts/check-file-lines.sh`
- `bash scripts/test-all.sh --swift-only --filter PlumeProductivityKitTests`
- `bash scripts/build-macos-app.sh --fast --install`
- Zero-Hijack UI QA via `--demo --lang zh-Hans --view unified_inbox` and `--demo --lang en --view unified_inbox` (background peekaboo click on sidebar Meetings entry) + `decision-gate` (`ui-qa`).
