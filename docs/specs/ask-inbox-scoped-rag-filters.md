# Spec: Ask My Inbox 2.0 — Scoped Local RAG Filters & Recent Question History

## Problem Statement

Plume Mail's Rust engine (`plume-protocol`, `plume-store`, `plume-daemon`) now supports SQLite FTS5-level scoped RAG filtering in `ai.ask_inbox` (`window_hours`, `sender`, `vip_only`, `has_attachment`), so questions can target exact time windows, VIP senders, specific people, or emails with attachments. However, the native macOS SwiftUI client (`PlumeClient+AI.swift` and `InboxBriefingSheet+AskInbox.swift`) still sends only `{ question, account_id, locale }`. As a result, macOS users cannot narrow "Ask My Inbox" queries in the UI, cannot see which scope produced an answer, and must retype recurring questions from scratch.

## Solution

Expose full scoped local RAG controls and recent question history in the native macOS "Ask My Inbox" tab with zero third-party Swift dependencies and 100% backward compatibility:

1. **Pure Swift Scope & History Models (`apple/Sources/PlumeModels/AskInboxScopeModels.swift`, `AskInboxScopeL10n.swift`)**:
   - `AskInboxTimeWindow`: `.all` (`nil`), `.last24h` (`24`), `.last7d` (`168`), `.last30d` (`720`).
   - `AskInboxScopeFilter`: `timeWindow: AskInboxTimeWindow`, `vipOnly: Bool`, `hasAttachment: Bool`, `sender: String` (trimmed/normalized helper `normalizedSender: String?`, `isDefault: Bool`, `activeFilterCount: Int`, deterministic compact summary tokens for answer cards).
   - `AskInboxHistoryEntry`: `id`, `question`, `scope: AskInboxScopeFilter`, `askedAt: Date`; pure deduplicating ring-buffer helper (`AskInboxHistoryStore`, max 8 entries, case-insensitive question + scope dedup, newest first, persisted via `UserDefaults` with automatic in-memory isolation when `--demo` is active).
   - `AskInboxScopeL10n`: 100% EN / ZH-Hans key and format-placeholder parity (self-contained, no edits to `Localizable.strings`).
2. **Swift Client RPC Parity (`apple/Sources/PlumeClient/PlumeClient+AI.swift`)**:
   - Extend `aiAskInbox(...)` with defaulted optional parameters `windowHours: Int? = nil`, `sender: String? = nil`, `vipOnly: Bool? = nil`, `hasAttachment: Bool? = nil` and encode them as `window_hours`, `sender`, `vip_only`, `has_attachment` in `ai.ask_inbox`. Existing call sites continue compiling unchanged.
3. **Isolated State Controller (`apple/Sources/PlumeApp/State/AskInboxScopeController.swift` & `AppStore+AIAndTranslation.swift`)**:
   - `@Observable @MainActor final class AskInboxScopeController` (`shared` singleton, zero edits to `AppStore.swift`) owning `scope: AskInboxScopeFilter`, `lastAppliedScope: AskInboxScopeFilter?`, and `recentQuestions: [AskInboxHistoryEntry]`.
   - `AppStore+AIAndTranslation.swift`: `submitAskInbox(question:)` reads `AskInboxScopeController.shared.scope`, forwards `windowHours`, `sender`, `vipOnly`, `hasAttachment` to `client.aiAskInbox`, snapshots `lastAppliedScope`, and records successful queries into `recentQuestions`.
4. **Native Atelier UI (`apple/Sources/PlumeApp/Views/AskInboxScopeBarView.swift` & `InboxBriefingSheet+AskInbox.swift`)**:
   - Compact Plume Atelier scope bar directly below the Ask input bar:
     - Segmented/pill time-window selector (`All` / `24h` / `7d` / `30d`).
     - Toggleable filter chips: `VIP` and `Attachments`.
     - Compact inline `From:` sender filter popover/pill (with clear button).
     - `Reset` button shown only when `!scope.isDefault`.
   - When an answer is displayed, show a subtle scope provenance badge (`Scope: Last 7d · VIP · Attachments`) above or in the answer header when a non-default scope was applied.
   - When idle (empty state or below starter prompts), show a compact **Recent Questions** strip allowing 1-click re-run with the saved scope (and a `Clear` action).
   - Full Light/Dark palette compliance, EN/ZH localization, and `accessibilityReduceMotion` respect.

## User Stories

1. As a user asking "What invoices arrived this week?", I want to toggle `7d` + `Attachments` in one click so the Rust SQLite FTS5 engine only recalls recent attachment-bearing emails.
2. As a user checking updates from a specific colleague or VIPs, I want to toggle `VIP` or type a sender in `From:` and immediately see the active scope reflected on the generated answer card.
3. As a repeat user, I want my recent Ask Inbox questions (with their scope) saved locally so I can re-run them in one click without retyping, while `--demo` runs never pollute my real `UserDefaults`.

## Testing Decisions

- **Swift Unit Tests (`apple/Tests/PlumeModelsTests/AskInboxScopeTests.swift`)**:
  - Verify `AskInboxTimeWindow.windowHours` mappings (`nil`, `24`, `168`, `720`).
  - Verify `AskInboxScopeFilter` sender trimming, `isDefault`, `activeFilterCount`, and summary chip labels in EN and ZH-Hans.
  - Verify `AskInboxHistoryStore` deduplication, max-8 cap, ordering, and `--demo` in-memory isolation.
  - Verify 100% EN / ZH-Hans key & format-placeholder parity in `AskInboxScopeL10n`.
- **Compilation & Line-Limit Gate**: `swift test --package-path apple --filter AskInboxScopeTests`, `swift build --package-path apple`, and `bash scripts/check-file-lines.sh`.

## Out of Scope

- Modifying Rust daemon/store code (daemon-side `ai.ask_inbox` filtering is already shipped in `rag-time-window-and-daemon-ops-01`).
- Modifying `AppStore.swift` or `Localizable.strings`.
