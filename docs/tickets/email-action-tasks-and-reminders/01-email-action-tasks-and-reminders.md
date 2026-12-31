# Ticket: email-action-tasks-and-reminders-01

- **Spec**: `docs/specs/email-action-tasks-and-reminders.md`
- **Complexity**: `standard`
- **Touches UI**: `true`
- **UI QA Views**: `--view unified_inbox --lang en --appearance light`, `--view unified_inbox --lang zh-Hans --appearance dark`

## Owned Paths (Strictly Isolated)
- `apple/Sources/PlumeModels/EmailActionTaskModels.swift` (new)
- `apple/Sources/PlumeModels/EmailActionTaskL10n.swift` (new)
- `apple/Sources/PlumeApp/Services/AppleRemindersBridge.swift` (new)
- `apple/Sources/PlumeApp/Views/EmailActionTasksCardView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+ActionTasks.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift` (minimal hook ≤ 15 lines)
- `apple/Tests/PlumeModelsTests/EmailActionTaskTests.swift` (new)

## Implementation Steps
1. **Models & Deterministic Extractor (`EmailActionTaskModels.swift`, `EmailActionTaskL10n.swift`)**
   - Implement `EmailActionTask`, `EmailActionTaskExtractor` (EN/ZH action verbs, bullet/numbered list detection, quote/signature stripping, automated/OTP/promotion/draft suppression, due-date hint extraction, Markdown checklist formatter), and thread-safe `EmailActionTaskStore` with `PLUME_HOME` and `--demo` isolation.
   - Implement `EmailActionTaskL10n` with 100% EN / ZH-Hans key parity.
2. **Unit Tests First (`EmailActionTaskTests.swift`)**
   - Add thorough unit tests covering extraction precision, suppression rules, persistence CRUD, Markdown export, and EN/ZH localization parity.
3. **Native EventKit Bridge (`AppleRemindersBridge.swift`)**
   - Implement `AppleRemindersBridge` using Apple `EventKit` (`EKEventStore`, `EKReminder`) attaching `plume://message/<id>` deep link URL and optional due date.
   - Guarantee `--demo` mode never triggers macOS TCC permission prompts (returns `.demoSimulated(count:)` cleanly).
4. **SwiftUI Card & Reader Integration (`EmailActionTasksCardView.swift`, `MessageDetailView+ActionTasks.swift`, `MessageDetailView.swift`)**
   - Build compact Atelier collapsible `EmailActionTasksCardView` with checkbox toggle, due-hint badge, inline add-task field, copy Markdown button, and "Send to Reminders" button with inline status toast/feedback.
   - Wire `actionTasksCardSection(detail)` cleanly into `MessageDetailView.swift` keeping it well under 800 lines.
5. **Verification**
   - Run `bash scripts/check-file-lines.sh`.
   - Run `swift test --package-path apple --disable-xctest`.
   - Run `bash scripts/build-macos-app.sh --fast --install` and Zero-Hijack UI QA (`--demo --view unified_inbox` in EN Light and ZH-Hans Dark) scored by `decision-gate ui-qa`.
