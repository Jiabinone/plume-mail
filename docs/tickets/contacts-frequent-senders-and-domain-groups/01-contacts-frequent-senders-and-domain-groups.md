# Ticket: contacts-frequent-senders-and-domain-groups-01

## Goal
Upgrade the Contacts & VIP Directory sheet (`ContactsDirectorySheetView`) with two high-leverage workflows: **Discover Frequent Senders** (unregistered human correspondents auto-discovered from the mailbox with 1-click Save / Save & VIP) and **Domain Groups** (organization vs personal webmail grouping with 1-click Promote Domain to VIP).

## Owned Paths
- `apple/Sources/PlumeModels/ContactsDiscoveryEngine.swift` (new)
- `apple/Sources/PlumeModels/ContactsDiscoveryL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/ContactsDiscoverySectionView.swift` (new)
- `apple/Sources/PlumeApp/Views/ContactsDirectorySheetView.swift` (edit)
- `apple/Tests/PlumeModelsTests/ContactsDiscoveryEngineTests.swift` (new)
- `docs/specs/contacts-frequent-senders-and-domain-groups.md`
- `docs/tickets/contacts-frequent-senders-and-domain-groups/01-contacts-frequent-senders-and-domain-groups.md`

## Implementation Checklist
1. Implement `ContactsDiscoveryEngine.swift` and `ContactsDiscoveryL10n.swift` in `PlumeModels` (noreply/automated filtering, frequency+recency ranking, org vs personal webmail domain grouping, `--demo` fallback candidates, 100% EN/ZH parity).
2. Write `ContactsDiscoveryEngineTests.swift` testing automated sender filtering, already-saved exclusion, frequency ranking, org vs personal domain grouping order, and L10n parity.
3. Build `ContactsDiscoverySectionView.swift` for the Discover and Domains modes with 1-click Save, Save & VIP, and Promote Domain to VIP actions.
4. Wire the 3-way mode switcher (`Directory` | `Discover` | `Domains`) into `ContactsDirectorySheetView.swift` while keeping it cleanly below 600 lines.
5. Run `bash scripts/check-file-lines.sh`, `swift test --package-path apple --filter ContactsDiscoveryEngineTests`, and `swift build --package-path apple`.

## Acceptance Criteria
- Opening Contacts Directory in `--demo --open-settings accounts` displays the 3-way mode switcher (`Directory` | `Discover` | `Domains`).
- Discover filters out `noreply`/automated addresses and lets the user save or promote candidates to VIP in 1 click, updating counts immediately.
- Domains separates organization domains from personal webmail and allows batch-promoting an organization domain to VIP.
- All tests pass and all files stay ≤ 800 lines.
