# 03: Swift Models, RPC Client & Split Inbox Filter UI

**What to build:** Wire `MailCategory`, `InboxTriageFilter` (`focused`, `all`, `noise`), `setMessageCategory`, and `aiClassifyMessage` into `PlumeModels`, `PlumeClient`, and `AppStore`, add complete EN/ZH localization with zero orphaned keys, and upgrade `MessageListView` in Unified Inbox with compact Split Inbox filter pills (`聚焦` / `全部` / `推广与订阅` with live count), subtle row category micro-badges, and a non-destructive bulk "Archive All" action on the Promotions & Newsletters tab.

**Blocked by:** 01 (Core Triage Classifier, SQLite Schema & Inbox Category Filtering), 02 (Triage RPCs, Remembered Sender Routing & On-Demand AI Classification)

**Status:** done

- [x] `PlumeModels` defines `MailCategory` and `InboxTriageFilter` with localized titles, extends `MessageSummary`, `SenderPreference`, and `SmartFolderCounts` with backwards-compatible decoding defaults, and adds `AiClassifyResult`.
- [x] `PlumeClient` exposes `setMessageCategory(messageId:category:applyToSender:)` and `aiClassifyMessage(messageId:outputLanguage:)`, and passes `category_filter` on `listMessages`.
- [x] `AppStore` manages `inboxTriageFilter` (default `.focused` in Unified Inbox), exposes `setMessageCategory`, `runAiClassify`, and `archiveAllInboxNoise`, and refreshes counts/list cleanly.
- [x] `MessageListView` renders compact Split Inbox filter pills only when Unified Inbox is selected, shows subtle category micro-badges on non-primary rows, and offers one-click non-destructive Archive All on the `Promotions & Newsletters` tab.
- [x] EN and ZH `Localizable.strings` stay in 100% key and format-specifier parity with zero orphaned keys; Swift unit and Unix-socket contract tests pass (`swift test --package-path apple`).
