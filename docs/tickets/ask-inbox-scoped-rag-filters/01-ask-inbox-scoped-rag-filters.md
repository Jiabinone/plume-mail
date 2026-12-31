# Ticket: ask-inbox-scoped-rag-filters-01

## Goal
Connect the macOS SwiftUI "Ask My Inbox" experience to Plume's Rust SQLite FTS5 scoped RAG engine (`window_hours`, `sender`, `vip_only`, `has_attachment`) with an Atelier scope filter bar, answer provenance badge, and recent question history.

## Owned Paths (Exclusive)
- `apple/Sources/PlumeModels/AskInboxScopeModels.swift` (new)
- `apple/Sources/PlumeModels/AskInboxScopeL10n.swift` (new)
- `apple/Sources/PlumeClient/PlumeClient+AI.swift` (edit)
- `apple/Sources/PlumeApp/State/AskInboxScopeController.swift` (new)
- `apple/Sources/PlumeApp/State/AppStore+AIAndTranslation.swift` (edit)
- `apple/Sources/PlumeApp/Views/AskInboxScopeBarView.swift` (new)
- `apple/Sources/PlumeApp/Views/InboxBriefingSheet+AskInbox.swift` (edit)
- `apple/Tests/PlumeModelsTests/AskInboxScopeTests.swift` (new)
- `docs/specs/ask-inbox-scoped-rag-filters.md`
- `docs/tickets/ask-inbox-scoped-rag-filters/01-ask-inbox-scoped-rag-filters.md`

## Implementation Checklist
1. **Models & L10n (`PlumeModels`)**:
   - Implement `AskInboxTimeWindow`, `AskInboxScopeFilter`, `AskInboxHistoryEntry`, and `AskInboxHistoryStore` (max 8 entries, dedup by normalized question + scope, `--demo` in-memory isolation).
   - Implement `AskInboxScopeL10n` with 100% EN / ZH-Hans key and placeholder parity.
2. **Client (`PlumeClient+AI.swift`)**:
   - Extend `aiAskInbox` with defaulted optional `windowHours: Int? = nil`, `sender: String? = nil`, `vipOnly: Bool? = nil`, `hasAttachment: Bool? = nil` and serialize `window_hours`, `sender`, `vip_only`, `has_attachment` in `ai.ask_inbox`.
3. **Controller & Store Wiring (`PlumeApp/State`)**:
   - Add `AskInboxScopeController` (`@Observable @MainActor`, `shared`) holding `scope`, `lastAppliedScope`, `recentQuestions`, `applyHistoryEntry(_:)`, `resetScope()`, `clearHistory()`.
   - Update `AppStore.submitAskInbox(question:)` in `AppStore+AIAndTranslation.swift` to pass active scope parameters to `client.aiAskInbox`, capture `lastAppliedScope`, and record successful questions to `AskInboxScopeController.shared`.
4. **SwiftUI Views (`AskInboxScopeBarView.swift`, `InboxBriefingSheet+AskInbox.swift`)**:
   - Build `AskInboxScopeBarView` with time-window pills (`All`/`24h`/`7d`/`30d`), `VIP` toggle pill, `Attachments` toggle pill, compact `From:` sender popover/chip, and `Reset` pill when filtered.
   - Mount `AskInboxScopeBarView` inside `InboxBriefingSheet+AskInbox.swift`, render an active-scope badge on `askAnswerCard` when `lastAppliedScope` is non-default, and show a compact clickable Recent Questions strip when history is non-empty.
   - Ensure zero third-party dependencies, Light/Dark palette tokens, EN/ZH parity, and `accessibilityReduceMotion` compliance.
5. **Unit Tests (`AskInboxScopeTests.swift`)**:
   - Cover time-window values, filter normalization, summary labels, history dedup/cap/demo-isolation, and 100% EN/ZH parity.

## Acceptance & Verification
- `bash scripts/check-file-lines.sh` passes (every modified/new file strictly ≤ 800 lines).
- `swift test --package-path apple --disable-xctest --filter AskInboxScopeTests` passes.
- `swift build --package-path apple` succeeds cleanly with zero warnings/errors.
