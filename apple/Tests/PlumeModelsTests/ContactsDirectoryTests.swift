import Foundation
import Testing
@testable import PlumeModels

@Test func contactsDirectoryMergesContactsWithVipSendersAndDeduplicates() {
    let contacts = [
        ContactSuggestion(
            email: "Zhiyao.Lin@Studio.Example.COM",
            displayName: "林知遥",
            interactionCount: 12,
            lastUsedTs: 1_767_000_500,
            isPinned: true,
            source: .pinned
        ),
        ContactSuggestion(
            email: "david@partner.dev",
            displayName: "David Wu",
            interactionCount: 4,
            lastUsedTs: 1_767_000_200,
            isPinned: false,
            source: .mailbox
        ),
    ]

    let merged = ContactsDirectoryBuilder.merge(
        contacts: contacts,
        vipEmails: ["zhiyao.lin@studio.example.com", "vip-only@board.example.com", "not-an-email"]
    )

    #expect(merged.count == 3)
    let byEmail = Dictionary(uniqueKeysWithValues: merged.map { ($0.email, $0) })

    #expect(byEmail["zhiyao.lin@studio.example.com"]?.isVip == true)
    #expect(byEmail["zhiyao.lin@studio.example.com"]?.isPinned == true)
    #expect(byEmail["zhiyao.lin@studio.example.com"]?.displayName == "林知遥")
    #expect(byEmail["zhiyao.lin@studio.example.com"]?.interactionCount == 12)

    #expect(byEmail["david@partner.dev"]?.isVip == false)
    #expect(byEmail["david@partner.dev"]?.isPinned == false)

    let vipOnly = byEmail["vip-only@board.example.com"]
    #expect(vipOnly?.isVip == true)
    #expect(vipOnly?.source == .vipOnly)
    #expect(vipOnly?.interactionCount == 0)
}

@Test func contactsDirectoryFiltersSearchesAndSortsDeterministically() {
    let records = [
        DirectoryContactRecord(
            email: "zoe@zeta.io",
            displayName: "Zoe Alpha",
            interactionCount: 20,
            lastUsedTs: 100,
            isVip: false,
            isPinned: true,
            source: .pinned
        ),
        DirectoryContactRecord(
            email: "amy@studio.example.com",
            displayName: "Amy Beta",
            interactionCount: 5,
            lastUsedTs: 500,
            isVip: true,
            isPinned: false,
            source: .sent
        ),
        DirectoryContactRecord(
            email: "bob@studio.example.com",
            displayName: "Bob Gamma",
            interactionCount: 10,
            lastUsedTs: 300,
            isVip: true,
            isPinned: true,
            source: .pinned
        ),
    ]

    let vipOnly = ContactsDirectoryBuilder.filterAndSort(
        records,
        filter: .vip,
        sort: .frequency,
        query: ""
    )
    #expect(vipOnly.map(\.email) == ["bob@studio.example.com", "amy@studio.example.com"])

    let pinnedRecent = ContactsDirectoryBuilder.filterAndSort(
        records,
        filter: .pinned,
        sort: .recent,
        query: ""
    )
    #expect(pinnedRecent.map(\.email) == ["bob@studio.example.com", "zoe@zeta.io"])

    let domainSearchByName = ContactsDirectoryBuilder.filterAndSort(
        records,
        filter: .all,
        sort: .name,
        query: "studio.example"
    )
    #expect(domainSearchByName.map(\.email) == ["amy@studio.example.com", "bob@studio.example.com"])
}

@Test func vCardRoundtripHandlesMultiEmailPropertiesFoldedLinesAndInvalidRows() {
    let sourceRecords = [
        DirectoryContactRecord(
            email: "zhiyao.lin@studio.example.com",
            displayName: "林知遥, Lead",
            interactionCount: 9,
            lastUsedTs: 1_767_000_500,
            isVip: true,
            isPinned: true,
            source: .pinned
        ),
        DirectoryContactRecord(
            email: "alex@acme.dev",
            displayName: "",
            interactionCount: 2,
            lastUsedTs: 1_767_000_100,
            isVip: false,
            isPinned: false,
            source: .mailbox
        ),
    ]

    let exported = ContactsPortabilityCodec.exportVCard(sourceRecords)
    let roundtrip = ContactsPortabilityCodec.parseVCard(exported)

    #expect(roundtrip.skippedCount == 0)
    #expect(roundtrip.valid.count == 2)
    #expect(roundtrip.valid[0].email == "zhiyao.lin@studio.example.com")
    #expect(roundtrip.valid[0].displayName == "林知遥, Lead")
    #expect(roundtrip.valid[0].isVip == true)
    #expect(roundtrip.valid[0].isPinned == true)
    #expect(roundtrip.valid[1].email == "alex@acme.dev")
    #expect(roundtrip.valid[1].displayName == "")

    // Folded lines, vCard 4.0 mailto:, grouped item1.EMAIL, multi-EMAIL, and invalid card
    let incomingVCard = """
    BEGIN:VCARD\r
    VERSION:4.0\r
    FN:Jane\r
      Doe\r
    item1.EMAIL;TYPE=WORK;PREF=1:mailto:Jane.Doe@Partner.IO\r
    EMAIL;TYPE=HOME:jane.personal@example.org\r
    CATEGORIES:VIP\r
    END:VCARD\r
    BEGIN:VCARD\r
    VERSION:3.0\r
    FN:Broken Contact\r
    EMAIL:not-an-email\r
    END:VCARD\r
    BEGIN:VCARD\r
    VERSION:3.0\r
    FN:Duplicate Jane\r
    EMAIL:jane.doe@partner.io\r
    END:VCARD\r
    """

    let parsed = ContactsPortabilityCodec.parseVCard(incomingVCard)
    #expect(parsed.skippedCount == 1)
    #expect(parsed.valid.count == 2)
    #expect(parsed.valid[0].email == "jane.doe@partner.io")
    #expect(parsed.valid[0].displayName == "Jane Doe")
    #expect(parsed.valid[0].isVip == true)
    #expect(parsed.valid[1].email == "jane.personal@example.org")
    #expect(parsed.valid[1].displayName == "Jane Doe")
}

@Test func csvRoundtripNeutralizesFormulaInjectionAndSkipsMalformedEmails() {
    let records = [
        DirectoryContactRecord(
            email: "ceo@acme.dev",
            displayName: "=CMD(\"calc\")",
            interactionCount: 5,
            lastUsedTs: 1_767_000_000,
            isVip: true,
            isPinned: false,
            source: .sent
        ),
        DirectoryContactRecord(
            email: "ops@acme.dev",
            displayName: "Ops, \"Team\"",
            interactionCount: 3,
            lastUsedTs: 1_767_000_000,
            isVip: false,
            isPinned: true,
            source: .pinned
        ),
        DirectoryContactRecord(
            email: "plus@acme.dev",
            displayName: "+1-800-TEST",
            interactionCount: 1,
            lastUsedTs: 1_767_000_000,
            isVip: false,
            isPinned: false,
            source: .mailbox
        ),
    ]

    let csv = ContactsPortabilityCodec.exportCSV(records)
    let lines = csv.split(separator: "\n", omittingEmptySubsequences: false)
    #expect(lines.first == "name,email,vip,pinned")
    // Formula prefixes must be neutralized with leading single quote
    #expect(csv.contains("\"'=CMD(\"\"calc\"\")\""))
    #expect(csv.contains("'+1-800-TEST"))
    #expect(csv.contains("\"Ops, \"\"Team\"\"\""))

    let incomingCSV = """
    \u{FEFF}Display Name,E-mail Address,VIP,Pinned
    "Lin, Zhiyao",Zhiyao.Lin@Studio.Example.COM,true,1
    Bad Row,not-a-valid-email,false,false
    "Another, User",user@example.com,yes,no
    Duplicate User,zhiyao.lin@studio.example.com,false,false
    """

    let parsed = ContactsPortabilityCodec.parseCSV(incomingCSV)
    #expect(parsed.skippedCount == 1)
    #expect(parsed.valid.count == 2)
    #expect(parsed.valid[0].email == "zhiyao.lin@studio.example.com")
    #expect(parsed.valid[0].displayName == "Lin, Zhiyao")
    #expect(parsed.valid[0].isVip == true)
    #expect(parsed.valid[0].isPinned == true)
    #expect(parsed.valid[1].email == "user@example.com")
    #expect(parsed.valid[1].isVip == true)
    #expect(parsed.valid[1].isPinned == false)
}

@Test func contactAutocompleteStoreCrudImportAndDemoSeedingIsolation() throws {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("plume-contacts-crud-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let prodURL = dir.appendingPathComponent("prod.json")
    let prodStore = ContactAutocompleteStore(storageURL: prodURL)

    // Non-demo mode must NEVER seed demo contacts
    #expect(prodStore.seedDemoContactsIfEmpty(isDemoMode: false) == false)
    #expect(prodStore.allContacts().isEmpty)

    // Manual upsert (add + update displayName + pin)
    let added = prodStore.upsertManualContact(
        email: "  Alex.Chen@Gmail.com ",
        displayName: "Alex",
        isPinned: false,
        now: 1_767_000_100
    )
    #expect(added?.email == "alex.chen@gmail.com")
    #expect(added?.displayName == "Alex")
    #expect(added?.isPinned == false)

    let updated = prodStore.upsertManualContact(
        email: "alex.chen@gmail.com",
        displayName: "Alex Chen",
        isPinned: true,
        now: 1_767_000_200
    )
    #expect(updated?.displayName == "Alex Chen")
    #expect(updated?.isPinned == true)
    #expect(prodStore.upsertManualContact(email: "bad-email", displayName: "Bad") == nil)

    // Unpin & remove
    prodStore.setPinned(email: "alex.chen@gmail.com", isPinned: false)
    #expect(prodStore.suggestion(for: "alex.chen@gmail.com")?.isPinned == false)
    #expect(prodStore.removeContact(email: "alex.chen@gmail.com") == true)
    #expect(prodStore.removeContact(email: "alex.chen@gmail.com") == false)
    #expect(prodStore.allContacts().isEmpty)

    // Batch import with reload persistence check
    let importResult = prodStore.importContacts([
        ImportedContact(email: "maya@acme.dev", displayName: "Maya", isVip: true, isPinned: true),
        ImportedContact(email: "invalid", displayName: "Invalid", isVip: false, isPinned: false),
    ], now: 1_767_000_300)
    #expect(importResult == ContactsImportResult(addedCount: 1, updatedCount: 0, skippedCount: 1))

    let reloaded = ContactAutocompleteStore(storageURL: prodURL)
    #expect(reloaded.allContacts().count == 1)
    #expect(reloaded.suggestion(for: "maya@acme.dev")?.isPinned == true)

    // Demo mode seeds only when empty
    let demoStore = ContactAutocompleteStore(storageURL: dir.appendingPathComponent("demo.json"))
    #expect(demoStore.seedDemoContactsIfEmpty(isDemoMode: true) == true)
    let seededCount = demoStore.allContacts().count
    #expect(seededCount >= 5)
    #expect(demoStore.seedDemoContactsIfEmpty(isDemoMode: true) == false)
    #expect(demoStore.allContacts().count == seededCount)
}

@Test func contactsDirectoryL10nEnAndZhHansParity() {
    let enKeys = Set(ContactsDirectoryL10n.enTable.keys)
    let zhKeys = Set(ContactsDirectoryL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(ContactsDirectoryL10n.allKeys == enKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let en = ContactsDirectoryL10n.string(key, localeCode: "en")
        let zh = ContactsDirectoryL10n.string(key, localeCode: "zh-Hans")
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(en != key)
        #expect(zh != key)
        #expect(formatPlaceholders(en) == formatPlaceholders(zh))
    }
}

private func formatPlaceholders(_ text: String) -> [String] {
    let pattern = #"%(\d+\$)?(lld|@)"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
    let range = NSRange(text.startIndex..<text.endIndex, in: text)
    return regex.matches(in: text, range: range).compactMap { match in
        Range(match.range, in: text).map { String(text[$0]) }
    }.sorted()
}
