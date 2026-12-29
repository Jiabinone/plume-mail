# 03: Swift Subscription Models, RPC Client & Subscription Hub View

**What to build:** Add `SmartFolder.subscriptions`, subscription & AI digest models, `PlumeClient` RPC methods, `AppStore` actions, Sidebar Smart Tools entry + `--view subscriptions` launch routing, complete EN/ZH localization, and the native 2-pane `SubscriptionHubView` (sender cards with 30-day volume, read-rate/zombie badge, filter tabs, one-click Unsubscribe / Unsubscribe & Archive / Archive History actions, and on-demand AI Subscription Digest card).

**Blocked by:** 01 (RFC 2369/8058 Header Parsing, SSRF Guard & Subscription Store Aggregation), 02 (RFC 8058 Unsubscribe Execution RPCs & On-Demand AI Newsletter Digest)

**Status:** done

- [x] `PlumeModels` adds `SmartFolder.subscriptions`, `SubscriptionSenderSummary`, `SubscriptionUnsubscribeResult`, `SubscriptionArchiveSenderResult`, `AiSubscriptionDigestResult`, `MessageSummary` unsubscribe fields (`hasUnsubscribeAction`), `SenderPreference.unsubscribedAtTs`, and `SmartFolderCounts.subscriptions` with backwards-compatible defaults, plus `--view subscriptions` launch option parsing.
- [x] `PlumeClient` exposes `listSubscriptions()`, `unsubscribeSender(senderAddr:messageId:archiveExisting:)`, `archiveSubscriptionSender(senderAddr:)`, and `aiDigestSubscriptions(outputLanguage:)`.
- [x] `AppStore` manages subscription list, selected subscription sender, AI digest state/loading/error, and unsubscribe/archive/digest actions (opening browser or pre-filling Compose cleanly on `open_url` / `open_mailto` results).
- [x] `SidebarView`, `MainSplitView`, and new `SubscriptionHubView` deliver a polished Plume Atelier Subscription Hub under Smart Tools with volume, read-rate, zombie indicator, one-click unsubscribe, bulk archive, and collapsible AI Digest card.
- [x] EN/ZH `Localizable.strings` stay in 100% parity with zero orphaned keys; Swift unit and Unix-socket contract tests pass (`swift test --package-path apple`).
