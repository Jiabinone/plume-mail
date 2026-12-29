# 03: macOS Attachments & Receipts Hub UI with QuickLook & Jump to Source

**What to build:** macOS users can open **Attachments / 附件中心** from the Sidebar Smart Tools or Command Palette, search and filter attachments across accounts by category (`All`, `PDF & Receipts`, `Images`, `Documents`, `Archives`) and account, preview files natively via macOS QuickLook (`QLPreviewPanel`), save a copy, reveal in Finder, or jump directly to the source email.

**Blocked by:** 01 (Core Attachment Classifier, SQLite Attachment Index & Backfill)

**Status:** done

- [x] `PlumeModels` adds `AttachmentHubModels.swift` (`AttachmentCategory`, `IndexedAttachmentItem`, SF Symbol / category display helpers), adds `SmartFolder.attachments`, legacy-safe `SmartFolderCounts.attachments`, and `--view attachments` (`receipts`/`attachment`) launch flag support.
- [x] `PlumeClient` adds `listAttachments(category:accountId:query:limit:offset:)` calling `"attachments.list"`, verified with a real non-starving `AF_UNIX` socket contract test.
- [x] `AppStore` manages attachment hub state (`attachments`, filters, search, loading, on-demand temp cache download, native `QuickLookUI` `QLPreviewPanel` controller, Save Copy, Reveal in Finder, and `openMessageById` jump).
- [x] `AttachmentsHubView.swift` (`AttachmentsHubListView` + `AttachmentsHubDetailView`), `SidebarView.swift`, `MainSplitView.swift`, and `CommandPaletteView.swift` deliver a refined 2-pane Plume Atelier hub matching `SubscriptionHubView` craft in dark and light modes, with `.focusEffectDisabled()`, `reduceMotion` compliance, and full EN/ZH localization parity + zero orphaned keys.
- [x] `swift test --package-path apple && swift build --package-path apple` passes completely.
