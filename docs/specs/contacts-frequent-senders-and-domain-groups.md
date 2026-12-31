# Contacts 2.0: Frequent Senders Discovery & Domain VIP Groups (`contacts-frequent-senders-and-domain-groups`)

## 1. Problem & Product Value
Heavy email users rarely maintain a manual address book — their real working network lives inside their mailbox. `ContactsDirectorySheetView` currently only displays manually saved or imported contacts. Users cannot quickly discover frequent real-human correspondents who aren't saved/VIP yet, nor promote an entire organization's teammates (e.g. `@acme.com`) to VIP in one click.

## 2. Core Design
### 2.1 Pure-Swift Discovery & Domain Grouping Engine (`apple/Sources/PlumeModels/ContactsDiscoveryEngine.swift`)
- `ContactsSheetMode: String, CaseIterable, Identifiable, Sendable`:
  - `.directory` (existing full list), `.discover` (unregistered frequent senders), `.domains` (organization domain groups).
- `FrequentSenderCandidate: Identifiable, Equatable, Sendable`:
  - `id` (normalized email), `email: String`, `displayName: String`, `domain: String`, `messageCount: Int`, `unreadCount: Int`, `lastSeenTs: Int64`, `isVip: Bool`.
- `ContactDomainGroup: Identifiable, Equatable, Sendable`:
  - `id` (domain or `"__personal__"`), `domain: String`, `isPersonalWebmail: Bool`, `members: [ContactDirectoryEntry]`, `vipCount: Int`, `totalUses: Int`.
- `ContactsDiscoveryEngine`:
  - `static let automatedLocalParts`: filters out automated/bulk addresses (`noreply`, `no-reply`, `donotreply`, `mailer-daemon`, `notifications`, `alerts`, `newsletter`, `billing`, `support-bot`, `postmaster`, `bounce`).
  - `static let personalWebmailDomains`: separates consumer free webmail (`gmail.com`, `googlemail.com`, `icloud.com`, `me.com`, `outlook.com`, `hotmail.com`, `live.com`, `yahoo.com`, `qq.com`, `foxmail.com`, `163.com`, `126.com`, `sina.com`, `proton.me`, `protonmail.com`) into a dedicated Personal group so organization domains surface first.
  - `static func isAutomatedAddress(_ email: String) -> Bool`
  - `static func discoverUnregisteredSenders(from messages: [MessageSummary], existingEmails: Set<String>, vipEmails: Set<String>, limit: Int = 25) -> [FrequentSenderCandidate]`
  - `static func groupByDomain(entries: [ContactDirectoryEntry]) -> [ContactDomainGroup]` (org domains first sorted by member count desc, then domain asc; personal webmail group last).
  - `static func demoFallbackCandidates(existingEmails: Set<String>, vipEmails: Set<String>) -> [FrequentSenderCandidate]` so `--demo` mode always displays rich discoverable candidates even if the user hasn't scrolled all folders yet.

### 2.2 Localization (`apple/Sources/PlumeModels/ContactsDiscoveryL10n.swift`)
- 100% EN / ZH-Hans parity dictionary covering the 3 mode tabs (`Directory` / `Discover` / `Domains`), candidate stats (`%lld messages`), 1-click actions (`Save`, `Save & VIP`, `Promote All to VIP`, `All VIP`), personal webmail bucket title (`Personal Email` / `个人邮箱`), and empty states.

### 2.3 SwiftUI Views (`ContactsDiscoverySectionView.swift` & `ContactsDirectorySheetView.swift`)
- In `ContactsDirectorySheetView.swift`: add a compact 3-way segmented mode bar (`Directory` | `Discover` | `Domains`) with live badge count on `Discover` when unregistered frequent senders exist.
- `ContactsDiscoverySectionView.swift`:
  - **Discover view**: lists `FrequentSenderCandidate` cards with monogram avatar, domain badge, message count & recency, and 1-click **Save** (adds to `contactStore`) and **Save & VIP** (adds to `contactStore` + calls `store.setSenderVip(address:isVip:true)`).
  - **Domains view**: lists `ContactDomainGroup` cards with domain header, `X / Y VIP` pill, **Promote All to VIP** button (batch-promotes all non-VIP members of an organization domain via `store.setSenderVip`), and expandable/compact member rows with individual VIP toggle & quick compose button.

## 3. Non-Goals & Redlines
- Zero third-party Swift packages; no new Rust RPC required (uses loaded mailbox summaries + demo fallback + existing `ContactAutocompleteStore` & `store.setSenderVip`).
- All files ≤ 800 lines; `ContactsDirectorySheetView.swift` stays well below 600 lines.

## 4. Verification
- `swift test --package-path apple --filter ContactsDiscoveryEngineTests`
- `swift build --package-path apple`
- `bash scripts/check-file-lines.sh`
- Visual check target: `--demo --open-settings accounts` (opening Contacts Directory sheet, Light/Dark × EN/ZH-Hans).
