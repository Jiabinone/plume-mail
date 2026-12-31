# Sender Dossier 2.0: Relationship Intelligence, Domain Colleagues & Private Sender Notes

## 1. Problem & Product Goal
When triaging or replying to an email, power users click the sender header to open `SenderDossierPopover`. Today it only shows 3 raw counters (total, unread, attachments) and 5 recent messages. It misses the highest-value relationship context that makes Superhuman / Clay feel indispensable:
1. **Relationship Cadence & Health**: How active is this relationship (Frequent / Active / Occasional / First Contact), what is the unread ratio, and how recently did we exchange mail?
2. **Same-Organization Colleagues (`@domain` Footprint)**: Who else at `@company.com` have I emailed, and how do I filter all threads from that organization in one click?
3. **Private Local CRM Note**: A persistent, 100% local private note per sender (e.g. role, communication preference, meeting context) plus 1-click **Copy Sender Brief (Markdown)** for external docs.

## 2. Architecture & Design (100% Local, Zero 3rd-Party Deps)

### 2.1 Pure-Swift Relationship Engine (`apple/Sources/PlumeModels/SenderRelationshipEngine.swift`)
- `SenderCadenceTier`: `.frequent`, `.active`, `.occasional`, `.firstContact`.
- `SenderColleagueSummary`: `id` (normalized email), `displayName`, `email`, `messageCount`.
- `SenderRelationshipInsights`:
  - `cadence: SenderCadenceTier`
  - `organizationDomain: String?` (`nil` for consumer/freemail domains such as `gmail.com`, `googlemail.com`, `icloud.com`, `me.com`, `outlook.com`, `hotmail.com`, `live.com`, `yahoo.com`, `proton.me`, `protonmail.com`, `qq.com`, `163.com`, `126.com`, `foxmail.com`, `sina.com`)
  - `colleagues: [SenderColleagueSummary]` (sorted by frequency desc, then name asc, capped at 5, excluding the sender themselves)
  - `unreadRatioPercent: Int`
  - `attachmentRatioPercent: Int`
  - `firstSeenTs: Int64?`
  - `lastSeenTs: Int64?`
- `SenderRelationshipEngine.analyze(senderAddr:profile:knownContacts:loadedMessages:nowTs:)`:
  - Pure, deterministic computation with zero network or disk I/O.
  - Combines `ContactAutocompleteStore` contacts and loaded `MessageSummary` senders to discover colleagues on the same non-public `organizationDomain`.
- `SenderRelationshipEngine.formatMarkdownBrief(displayName:senderAddr:isVip:profile:insights:privateNote:localeCode:) -> String`:
  - Produces a clean Markdown summary block suitable for pasting into notes/CRM/issues.

### 2.2 Local Private Sender Notes Store (`apple/Sources/PlumeModels/SenderNotesStore.swift`)
- Lightweight, atomic JSON persistence (`sender-notes.json` under Application Support, with an isolated demo file when `isDemoMode == true` so `--demo` never mutates real user data).
- API: `note(for email: String) -> String`, `saveNote(_ text: String, for email: String)` (empty/whitespace deletes the entry), `seedDemoNotesIfEmpty(isDemoMode: Bool)` with realistic EN/ZH-friendly sample notes for demo senders.

### 2.3 Localization (`apple/Sources/PlumeModels/SenderRelationshipL10n.swift`)
- Dedicated EN & ZH-Hans dictionary covering cadence badges, organization domain header, colleague chips, filter-domain button, private note placeholder/save state, and Copy Brief feedback.

### 2.4 SwiftUI Integration (`SenderDossierIntelSectionView.swift` + `SenderDossierPopover.swift`)
- Create `SenderDossierIntelSectionView` (clean sibling view keeping `SenderDossierPopover.swift` well under 500 lines):
  1. **Cadence & Org Strip**: Compact cadence badge + unread/attachment indicator + `Copy Brief` button.
  2. **Organization Colleagues (`@domain`)**: Shown when `organizationDomain != nil`. Displays a header with `@domain` and a 1-click **Filter @domain** button (`from:@domain`), plus horizontal wrap/scroll chips of discovered colleagues (clicking a colleague filters `from:<colleague_email>`).
  3. **Private Note Editor**: Collapsible or inline compact note box (2–3 lines max) with auto-save on blur / explicit Save button and subtle "Saved locally" status indicator.
- Mount `SenderDossierIntelSectionView` cleanly inside `SenderDossierPopover.swift` between `actionGrid` and `recentMessagesSection`.

## 3. Non-Goals & Constraints
- Zero new Rust RPCs required (reuses existing `SenderProfile`, `ContactAutocompleteStore`, and `store.messages`).
- Never leaks private notes to any remote mail server or outbox.
- Strictly zero third-party Swift packages; all files ≤ 800 lines.
