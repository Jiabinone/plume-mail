# Ticket 01: Ask Inbox Sender Autocomplete, Interactive Scope Chips & Expense Ledger Pagination

- **ID**: `ask-inbox-sender-autocomplete-and-ledger-pagination-01`
- **Spec**: `docs/specs/ask-inbox-sender-autocomplete-and-ledger-pagination.md`
- **Complexity**: `standard`
- **Cleanup Targets**: `CLOSING_CLEANUP_QUEUE` items `[5]`, `[12]`
- **Touches UI**: `true` (`--view unified_inbox`, `--view attachments`)
- **Owned Paths**:
  - `apple/Sources/PlumeApp/Views/AskInboxScopeBarView.swift`
  - `apple/Sources/PlumeApp/Views/InboxBriefingSheet+AskInbox.swift`
  - `apple/Sources/PlumeApp/Views/ReceiptExpenseLedgerSheetView.swift`
  - `apple/Sources/PlumeModels/AskInboxScopeL10n.swift`
  - `apple/Sources/PlumeModels/AskInboxScopeModels.swift`
  - `apple/Sources/PlumeModels/ReceiptExpenseLedgerPagination.swift`
  - `apple/Tests/PlumeModelsTests/AskInboxScopeAndLedgerPaginationTests.swift`
  - `docs/specs/ask-inbox-sender-autocomplete-and-ledger-pagination.md`
  - `docs/tickets/ask-inbox-sender-autocomplete-and-ledger-pagination/01-ask-inbox-sender-autocomplete-and-ledger-pagination.md`

## Implementation Checklist

1. **Scope Facet Chips & L10n (`PlumeModels`)**:
   - In `apple/Sources/PlumeModels/AskInboxScopeModels.swift`, add `AskInboxScopeFacet`, `AskInboxScopeChipItem`, `AskInboxScopeFilter.activeFacetChips(localeCode:)`, and `AskInboxScopeFilter.removing(_:)`.
   - In `apple/Sources/PlumeModels/AskInboxScopeL10n.swift`, add EN/ZH entries for `ask_scope.sender.suggestions`, `ask_scope.chip.remove_and_rerun_help`, and `ask_scope.chip.clear_all`.
2. **Sender Popover Contact Autocomplete & Interactive Answer Chips (`PlumeApp`)**:
   - In `apple/Sources/PlumeApp/Views/AskInboxScopeBarView.swift`, add a compact local contact suggestion list inside `senderPopoverContent` backed by `ContactAutocompleteStore` (plus `store.messages` fallback so `--demo` shows realistic suggestions immediately). Clicking a suggestion applies the sender filter and dismisses the popover.
   - In `apple/Sources/PlumeApp/Views/InboxBriefingSheet+AskInbox.swift`, replace the static provenance pill in `askAnswerCard(_:appliedScope:)` with interactive removable scope chips (plus a "Clear all" chip when 2+ facets are active) that update `AskInboxScopeController.shared.scope` and re-run the question.
   - Do **not** modify `apple/Sources/PlumeApp/Views/InboxBriefingSheet.swift`.
3. **Expense Ledger Paginated Attachment Loader**:
   - Create `apple/Sources/PlumeModels/ReceiptExpenseLedgerPagination.swift` implementing `ReceiptExpenseLedgerPagination.loadAllPages(pageSize:maxItems:fetchPage:)` with deduplication, cancellation check, and `maxItems` safety cap (`5_000`).
   - Update `ReceiptExpenseLedgerSheetView.loadAllAttachmentsForLedger()` to use `ReceiptExpenseLedgerPagination.loadAllPages` instead of the single `limit: 500` call.
4. **Unit Tests**:
   - Create `apple/Tests/PlumeModelsTests/AskInboxScopeAndLedgerPaginationTests.swift` covering facet chips, `.removing(_:)`, EN/ZH key parity, and multi-page (> 500 items) pagination + deduplication + `maxItems` cap.

## Verification

- `swift build --package-path apple`
- `swift test --package-path apple --disable-xctest --filter AskInboxScopeAndLedgerPaginationTests`
- `bash scripts/check-file-lines.sh`
