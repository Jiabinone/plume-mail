# Ask Inbox Sender Autocomplete, Interactive Scope Chips & Expense Ledger Pagination

## Problem & Motivation

Two high-value SwiftUI / PlumeModels polish items were deferred to `CLOSING_CLEANUP_QUEUE` during recent feature waves:

1. **Ask Inbox sender filter lacks local contact autocomplete, and answer-card provenance is static**:
   - In `AskInboxScopeBarView.swift`, typing a sender name or email requires manual typing without suggestions from the local `ContactAutocompleteStore`.
   - In `InboxBriefingSheet+AskInbox.swift`, the answer card renders `appliedScope?.provenanceBadgeText(...)` as a non-interactive text pill. Users who want to broaden a scoped answer (e.g., remove the VIP-only or sender filter and re-run) have to scroll up, toggle the filter bar, and click submit again.
2. **Receipt Expense Ledger truncates at 500 attachments**:
   - `ReceiptExpenseLedgerSheetView.loadAllAttachmentsForLedger()` currently performs a single `store.client.listAttachments(..., limit: 500, offset: 0)` call. Accounts with more than 500 indexed attachments silently miss older receipts/invoices in the expense ledger and export bundle.

## Goals

- Add local contact autocomplete suggestions (backed by `ContactAutocompleteStore` + in-memory message senders in `--demo` mode) to the Ask Inbox sender filter popover in `AskInboxScopeBarView.swift`.
- Upgrade the Ask Inbox answer card's static provenance badge in `InboxBriefingSheet+AskInbox.swift` into interactive removable scope chips (plus a "Clear all" chip when 2+ facets are active) that update `AskInboxScopeController.shared.scope` and immediately re-submit the current question.
- Replace the hardcoded `limit: 500` single-shot fetch in `ReceiptExpenseLedgerSheetView.swift` with a reusable, unit-tested paginated attachment loader (`ReceiptExpenseLedgerPagination.swift`) that pages through all attachments safely up to a high cap (`5,000`) with deduplication and cancellation support.
- Maintain strict EN/ZH localization parity, zero third-party Swift dependencies, and keep every touched file well below the 800-line redline (do **not** touch `InboxBriefingSheet.swift`).

## Design

### 1. Pure-Swift Scope Facet Model & L10n (`PlumeModels`)

- `apple/Sources/PlumeModels/AskInboxScopeModels.swift`:
  - Add `public enum AskInboxScopeFacet: String, CaseIterable, Sendable, Hashable, Identifiable` with cases `.timeWindow`, `.vipOnly`, `.hasAttachment`, `.sender`.
  - Add `public struct AskInboxScopeChipItem: Sendable, Equatable, Identifiable` (`facet: AskInboxScopeFacet`, `label: String`, `systemImage: String`).
  - Add `AskInboxScopeFilter.activeFacetChips(localeCode: String) -> [AskInboxScopeChipItem]` returning one chip per active non-default filter facet.
  - Add `AskInboxScopeFilter.removing(_ facet: AskInboxScopeFacet) -> AskInboxScopeFilter` returning a canonicalized copy with that facet reset to its default (`timeWindow = .allTime`, `vipOnly = false`, `hasAttachment = false`, or `sender = nil`).
- `apple/Sources/PlumeModels/AskInboxScopeL10n.swift`:
  - Add EN/ZH keys:
    - `ask_scope.sender.suggestions`: `"Suggested Contacts"` / `"本地联系人建议"`
    - `ask_scope.chip.remove_and_rerun_help`: `"Remove this filter and re-run the question"` / `"移除此筛选条件并重新提问"`
    - `ask_scope.chip.clear_all`: `"Clear all"` / `"清除筛选"`

### 2. Ask Inbox Sender Autocomplete & Interactive Answer Chips (`PlumeApp`)

- `apple/Sources/PlumeApp/Views/AskInboxScopeBarView.swift`:
  - Compute up to 5 local sender suggestions in `senderPopoverContent` by querying `ContactAutocompleteStore(storageURL: ContactAutocompleteStore.defaultStorageURL(isDemoMode: store.isDemoMode))` (merging unique `(name, email)` pairs from `store.messages` as fallback when the store has few/no entries, ensuring `--demo` always shows rich suggestions).
  - Filter suggestions case-insensitively by `senderDraft` (matching display name or email address); when `senderDraft` is empty, show top recent/VIP senders.
  - Render a compact suggestion list below the text field inside `senderPopoverContent`; clicking any row sets `senderDraft` to the contact's email (or display name if email empty), applies the scope via `applySenderDraft()`, and closes the popover.
- `apple/Sources/PlumeApp/Views/InboxBriefingSheet+AskInbox.swift`:
  - In `askAnswerCard(_ result:appliedScope:)`:
    - When `let scope = appliedScope`, compute `let chips = scope.activeFacetChips(localeCode: store.effectiveLocaleCode)`.
    - If `!chips.isEmpty`, render interactive capsule chip buttons in `BriefingFlowLayout(spacing: 6, lineSpacing: 6)` showing each facet icon + label + compact `xmark` icon.
    - Clicking a chip updates `AskInboxScopeController.shared.scope = scope.removing(chip.facet)` and immediately re-triggers the current/last Ask Inbox question (`askQuery` if non-empty, else `AskInboxScopeController.shared.lastSubmittedQuestion` / `history.first?.question`).
    - When `chips.count >= 2`, render a trailing subtle "Clear all" / "清除筛选" button that resets `AskInboxScopeController.shared.resetScope()` and re-runs the question.
    - Disable chip buttons while `store.isAskingInbox || !store.isConnected`.

### 3. Paginated Attachment Loader for Expense Ledger (`PlumeModels` + `PlumeApp`)

- New file `apple/Sources/PlumeModels/ReceiptExpenseLedgerPagination.swift`:
  - Define `public enum ReceiptExpenseLedgerPagination` with:
    - `public static let defaultPageSize = 200`
    - `public static let defaultMaxItems = 5_000`
    - `public static func loadAllPages(pageSize: Int = defaultPageSize, maxItems: Int = defaultMaxItems, fetchPage: @Sendable (_ limit: Int, _ offset: Int) async throws -> [IndexedAttachmentItem]) async throws -> [IndexedAttachmentItem]`
  - Loops `offset = 0, pageSize, 2 * pageSize, ...`:
    - Checks `try Task.checkCancellation()` before each page.
    - Requests `min(pageSize, maxItems - collected.count)`.
    - Deduplicates items by `item.id` while preserving server order.
    - Stops when `page.isEmpty`, `page.count < requestedLimit`, or `collected.count >= maxItems`.
- `apple/Sources/PlumeApp/Views/ReceiptExpenseLedgerSheetView.swift`:
  - Replace the single `listAttachments(..., limit: 500, offset: 0)` call in `loadAllAttachmentsForLedger()` with `ReceiptExpenseLedgerPagination.loadAllPages` calling `store.client.listAttachments(category: .all, accountId: store.attachmentAccountFilter, query: "", limit: limit, offset: offset)`.

## Verification & Acceptance Criteria

- `swift build --package-path apple` compiles cleanly with zero warnings or errors.
- `swift test --package-path apple --disable-xctest --filter AskInboxScopeAndLedgerPaginationTests` passes, verifying:
  - `AskInboxScopeFilter.activeFacetChips(localeCode:)` and `.removing(_:)` for all four facets.
  - EN/ZH localization parity for all new `AskInboxScopeL10n` keys.
  - `ReceiptExpenseLedgerPagination.loadAllPages` across multi-page fetches (> 500 items), exact-page-boundary termination, deduplication across overlapping pages, and `maxItems` cap enforcement.
- `bash scripts/check-file-lines.sh` passes with every touched file ≤ 800 lines.
- Visual QA check (Zero-Hijack Peekaboo + `decision-gate`) on `--demo --view unified_inbox` and `--demo --view attachments` (Light/Dark × EN/ZH-Hans).
