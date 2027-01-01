import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

@Test func contactGroupHandleNormalizationAndDerivation() {
    #expect(ContactGroupRecord.normalizeHandle("@Product Team") == "product-team")
    #expect(ContactGroupRecord.normalizeHandle("  @@Engineering__Core!! ") == "engineering__core")
    #expect(ContactGroupRecord.normalizeHandle("---qa_team---") == "qa_team")
    #expect(ContactGroupRecord.normalizeHandle("@@@") == "")
    #expect(ContactGroupRecord.isValidHandle("product-team") == true)
    #expect(ContactGroupRecord.isValidHandle("@product-team") == true)
    #expect(ContactGroupRecord.isValidHandle("eng_1") == true)
    #expect(ContactGroupRecord.isValidHandle("bad handle!") == false)
    #expect(ContactGroupRecord.isValidHandle("") == false)
    #expect(ContactGroupRecord.isValidHandle("___") == false)

    #expect(ContactGroupRecord.deriveHandle(from: "Product Launch") == "product-launch")
    let zhDerived = ContactGroupRecord.deriveHandle(from: "工程团队")
    #expect(!zhDerived.isEmpty)
    #expect(ContactGroupRecord.isValidHandle(zhDerived) == true)
}

@Test func contactGroupExpanderDeduplicatesCaseInsensitivelyAndPreservesOrder() {
    let group = ContactGroupRecord(
        name: "Product",
        handle: "product",
        color: .blue,
        defaultRole: .to,
        members: [
            "Lin Zhiyao <zhiyao.lin@studio.example.com>",
            "maya.patel@horizon.ai",
            "David Wu <david@partner.dev>",
            "alex.chen@gmail.com",
        ],
        updatedAtTs: 1_767_100_000
    )

    let result = ContactGroupExpander.expand(
        group: group,
        existingTokens: ["ZHIYAO.LIN@STUDIO.EXAMPLE.COM", "\"Wu, David\" <David@Partner.DEV>"],
        existingOtherFieldEmails: ["Alex.Chen@Gmail.com"]
    )

    #expect(result.totalMemberCount == 4)
    #expect(result.skippedDuplicateCount == 3)
    #expect(result.addedRecipients == ["maya.patel@horizon.ai"])

    let emptyExisting = ContactGroupExpander.expand(group: group, existingTokens: [])
    #expect(emptyExisting.addedRecipients.count == 4)
    #expect(emptyExisting.skippedDuplicateCount == 0)
    #expect(emptyExisting.addedRecipients.first == "Lin Zhiyao <zhiyao.lin@studio.example.com>")
}

@Test func contactGroupsStoreCrudValidationAndPersistenceRoundtrip() throws {
    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("plume-groups-test-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }
    let fileURL = tempDir.appendingPathComponent("contact-groups.json")

    let store = ContactGroupsStore(storageURL: fileURL)
    #expect(store.allGroups().isEmpty)

    // Validation failures
    #expect(throws: ContactGroupValidationError.emptyName) {
        try store.saveDraft(
            name: "   ",
            handle: "valid",
            color: .blue,
            defaultRole: .to,
            members: ["a@example.com"]
        )
    }

    #expect(throws: ContactGroupValidationError.invalidHandle) {
        try store.saveDraft(
            name: "Team",
            handle: "invalid space!",
            color: .blue,
            defaultRole: .to,
            members: ["a@example.com"]
        )
    }

    #expect(throws: ContactGroupValidationError.invalidMemberEmail("not-an-email")) {
        try store.saveDraft(
            name: "Team",
            handle: "team",
            color: .blue,
            defaultRole: .to,
            members: ["not-an-email"]
        )
    }

    #expect(throws: ContactGroupValidationError.duplicateMemberEmail("a@example.com")) {
        try store.saveDraft(
            name: "Team",
            handle: "team",
            color: .blue,
            defaultRole: .to,
            members: ["Alice <a@example.com>", "A@EXAMPLE.COM"]
        )
    }

    let created = try store.saveDraft(
        name: "Design Ops",
        handle: "design-ops",
        color: .indigo,
        defaultRole: .cc,
        members: ["Lin Zhiyao <zhiyao.lin@studio.example.com>", "maya@horizon.ai"],
        updatedAtTs: 1_767_100_100
    )

    // Duplicate handle rejection (case-insensitive)
    #expect(throws: ContactGroupValidationError.duplicateHandle("design-ops")) {
        try store.saveDraft(
            name: "Other",
            handle: "DESIGN-OPS",
            color: .rose,
            defaultRole: .to,
            members: ["b@example.com"]
        )
    }

    // Editing same group ID with same handle succeeds
    let updated = try store.saveDraft(
        id: created.id,
        name: "Design & Brand",
        handle: "design-ops",
        color: .rose,
        defaultRole: .bcc,
        members: ["Lin Zhiyao <zhiyao.lin@studio.example.com>"],
        updatedAtTs: 1_767_100_200
    )
    #expect(updated.defaultRole == .bcc)
    #expect(updated.color == .rose)

    // Persistence round-trip
    let reloaded = ContactGroupsStore(storageURL: fileURL)
    let fetched = reloaded.group(id: created.id)
    #expect(fetched == updated)
    #expect(reloaded.group(handle: "@DESIGN-OPS")?.id == created.id)

    // Delete & persist
    #expect(reloaded.delete(id: created.id) == true)
    #expect(reloaded.delete(id: created.id) == false)

    let afterDelete = ContactGroupsStore(storageURL: fileURL)
    #expect(afterDelete.allGroups().isEmpty)
}

@Test func contactGroupsStoreSearchHandlesAtPrefixAndRanking() throws {
    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("plume-groups-search-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }
    let store = ContactGroupsStore(storageURL: tempDir.appendingPathComponent("groups.json"))

    _ = try store.saveDraft(
        name: "Core Product",
        handle: "core-prod",
        color: .blue,
        defaultRole: .to,
        members: ["alice@example.com"],
        updatedAtTs: 300
    )
    _ = try store.saveDraft(
        name: "Product Launch",
        handle: "product",
        color: .emerald,
        defaultRole: .to,
        members: ["bob@example.com"],
        updatedAtTs: 200
    )
    _ = try store.saveDraft(
        name: "ProdOps Team",
        handle: "prod-ops",
        color: .amber,
        defaultRole: .bcc,
        members: ["carol@example.com"],
        updatedAtTs: 100
    )
    _ = try store.saveDraft(
        name: "Engineering",
        handle: "engineering",
        color: .slate,
        defaultRole: .to,
        members: ["prod-lead@example.com"],
        updatedAtTs: 400
    )

    // Bare "@" returns all groups sorted by recency
    let allAt = store.search(query: "@", limit: 6)
    #expect(allAt.count == 4)

    // "@prod" ranks handle-prefix ("product", "prod-ops") above handle-substring ("core-prod") and member match ("engineering")
    let atProd = store.search(query: "@prod", limit: 6)
    #expect(atProd.map(\.handle) == ["product", "prod-ops", "core-prod", "engineering"])

    // Exact handle ranks first
    let exactProd = store.search(query: "product", limit: 6)
    #expect(exactProd.first?.handle == "product")
}

@Test func contactGroupsDemoIsolationAndSeed() throws {
    let realURL = ContactGroupsStore.defaultStorageURL(
        environment: [:],
        isDemoMode: false,
        commandLineArguments: [],
        pid: 4242
    )
    let demoURL = ContactGroupsStore.defaultStorageURL(
        environment: [:],
        isDemoMode: true,
        commandLineArguments: [],
        pid: 4242
    )
    #expect(realURL != demoURL)
    #expect(demoURL.lastPathComponent == "contact-groups-demo.json")
    #expect(realURL.lastPathComponent == "contact-groups.json")

    let plumeHomeReal = ContactGroupsStore.defaultStorageURL(
        environment: ["PLUME_HOME": "/tmp/plume-test-home"],
        isDemoMode: false,
        commandLineArguments: [],
        pid: 4242
    )
    let plumeHomeDemo = ContactGroupsStore.defaultStorageURL(
        environment: ["PLUME_HOME": "/tmp/plume-test-home"],
        isDemoMode: true,
        commandLineArguments: [],
        pid: 4242
    )
    #expect(plumeHomeReal != plumeHomeDemo)

    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("plume-groups-demo-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }
    let store = ContactGroupsStore(storageURL: tempDir.appendingPathComponent("demo-groups.json"))

    #expect(store.seedDemoGroupsIfEmpty(isDemoMode: false) == false)
    #expect(store.seedDemoGroupsIfEmpty(isDemoMode: true, now: 1_767_200_000) == true)
    #expect(store.seedDemoGroupsIfEmpty(isDemoMode: true, now: 1_767_200_100) == false)

    let seeded = store.allGroups()
    #expect(seeded.count == 3)
    #expect(Set(seeded.map(\.handle)) == ["product", "engineering", "investors"])
    #expect(seeded.first(where: { $0.handle == "investors" })?.defaultRole == .bcc)
}

@Test func contactGroupsL10nEnAndZhHansParity() {
    let enKeys = Set(ContactGroupsL10n.enTable.keys)
    let zhKeys = Set(ContactGroupsL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(ContactGroupsL10n.allKeys == enKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let en = ContactGroupsL10n.string(key, localeCode: "en")
        let zh = ContactGroupsL10n.string(key, localeCode: "zh-Hans")
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(en != key)
        #expect(zh != key)
        #expect(groupFormatPlaceholders(en) == groupFormatPlaceholders(zh))
    }

    #expect(ContactsDiscoveryL10n.string("contacts.mode.groups", localeCode: "en") == "Groups")
    #expect(ContactsDiscoveryL10n.string("contacts.mode.groups", localeCode: "zh-Hans") == "快捷群组")
    #expect(ContactGroupsL10n.format("groups.member_count_many", localeCode: "en", Int64(4)).contains("4"))
    #expect(ContactGroupsL10n.format("groups.feedback.copied", localeCode: "zh-Hans", Int64(3), "product").contains("3"))
}

private func groupFormatPlaceholders(_ text: String) -> [String] {
    let pattern = #"%(\d+\$)?(lld|@)"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
    let range = NSRange(text.startIndex..<text.endIndex, in: text)
    return regex.matches(in: text, range: range).compactMap { match in
        Range(match.range, in: text).map { String(text[$0]) }
    }.sorted()
}
