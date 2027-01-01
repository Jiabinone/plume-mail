import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

@Test func discoverUnregisteredSendersFiltersAutomatedAndExistingAndRanksByFrequency() {
    let now: Int64 = 1_767_100_000
    let messages: [MessageSummary] = [
        // Automated senders that must be excluded
        makeSummary(id: "m1", from: "noreply@github.com", name: "GitHub", dateTs: now - 10, isRead: false),
        makeSummary(id: "m2", from: "no-reply@accounts.google.com", name: "Google", dateTs: now - 20, isRead: true),
        makeSummary(id: "m3", from: "donotreply@bank.example", name: "Bank", dateTs: now - 30, isRead: true),
        makeSummary(id: "m4", from: "mailer-daemon@mx.example", name: "Mailer", dateTs: now - 40, isRead: true),
        makeSummary(id: "m5", from: "notifications+tag@linear.app", name: "Linear", dateTs: now - 50, isRead: false),
        makeSummary(id: "m6", from: "alerts@datadog.com", name: "Datadog", dateTs: now - 60, isRead: true),
        makeSummary(id: "m7", from: "newsletter@digest.io", name: "Digest", dateTs: now - 70, isRead: true),
        makeSummary(id: "m8", from: "billing@stripe.com", name: "Stripe", dateTs: now - 80, isRead: true),
        makeSummary(id: "m9", from: "support-bot@vendor.io", name: "Support Bot", dateTs: now - 90, isRead: true),
        makeSummary(id: "m10", from: "postmaster@mail.example", name: "Postmaster", dateTs: now - 100, isRead: true),
        makeSummary(id: "m11", from: "bounce@mail.example", name: "Bounce", dateTs: now - 110, isRead: true),

        // Already saved contact (case-insensitive) -> excluded
        makeSummary(id: "s1", from: "David@Partner.DEV", name: "David Wu", dateTs: now - 5, isRead: false),

        // Draft message -> excluded
        makeSummary(id: "d1", from: "me@studio.example.com", name: "Me", dateTs: now - 1, isRead: true, isDraft: true),

        // Unregistered real-human senders
        makeSummary(id: "h1", from: "maya@horizon.ai", name: "", dateTs: now - 400, isRead: false),
        makeSummary(id: "h2", from: "Maya@Horizon.AI", name: "Maya Patel", dateTs: now - 120, isRead: false),
        makeSummary(id: "h3", from: "maya@horizon.ai", name: "Maya Patel", dateTs: now - 300, isRead: true),

        makeSummary(id: "h4", from: "liam@horizon.ai", name: "Liam Okafor", dateTs: now - 50, isRead: true),
        makeSummary(id: "h5", from: "liam@horizon.ai", name: "Liam Okafor", dateTs: now - 250, isRead: false),

        makeSummary(id: "h6", from: "claire@studio.example.com", name: "Claire Dubois", dateTs: now - 10, isRead: true),
        makeSummary(id: "h7", from: "claire@studio.example.com", name: "Claire Dubois", dateTs: now - 200, isRead: true),
    ]

    #expect(ContactsDiscoveryEngine.isAutomatedAddress("noreply@github.com") == true)
    #expect(ContactsDiscoveryEngine.isAutomatedAddress("notifications+123@linear.app") == true)
    #expect(ContactsDiscoveryEngine.isAutomatedAddress("maya@horizon.ai") == false)

    let candidates = ContactsDiscoveryEngine.discoverUnregisteredSenders(
        from: messages,
        existingEmails: ["david@partner.dev"],
        vipEmails: ["liam@horizon.ai"],
        limit: 25
    )

    #expect(candidates.map(\.email) == [
        "maya@horizon.ai",
        "claire@studio.example.com",
        "liam@horizon.ai",
    ])

    let maya = candidates[0]
    #expect(maya.displayName == "Maya Patel")
    #expect(maya.domain == "horizon.ai")
    #expect(maya.messageCount == 3)
    #expect(maya.unreadCount == 2)
    #expect(maya.lastSeenTs == now - 120)
    #expect(maya.isVip == false)

    let claire = candidates[1]
    #expect(claire.messageCount == 2)
    #expect(claire.lastSeenTs == now - 10)
    #expect(claire.isVip == false)

    let liam = candidates[2]
    #expect(liam.messageCount == 2)
    #expect(liam.lastSeenTs == now - 50)
    #expect(liam.isVip == true)

    let limited = ContactsDiscoveryEngine.discoverUnregisteredSenders(
        from: messages,
        existingEmails: ["david@partner.dev"],
        vipEmails: [],
        limit: 2
    )
    #expect(limited.count == 2)
}

@Test func demoFallbackCandidatesExcludesExistingAndReflectsVipStatus() {
    let now: Int64 = 1_767_200_000
    let allDemo = ContactsDiscoveryEngine.demoFallbackCandidates(
        existingEmails: [],
        vipEmails: ["liam.okafor@horizon.ai"],
        now: now
    )
    #expect(allDemo.count >= 5)
    #expect(allDemo.first(where: { $0.email == "liam.okafor@horizon.ai" })?.isVip == true)
    #expect(allDemo.first(where: { $0.email == "maya.patel@horizon.ai" })?.isVip == false)

    let filtered = ContactsDiscoveryEngine.demoFallbackCandidates(
        existingEmails: ["MAYA.PATEL@HORIZON.AI"],
        vipEmails: [],
        now: now
    )
    #expect(!filtered.contains(where: { $0.email == "maya.patel@horizon.ai" }))
    #expect(filtered.count == allDemo.count - 1)

    let liveMsg = makeSummary(
        id: "live-1",
        from: "maya.patel@horizon.ai",
        name: "Maya Live",
        dateTs: now - 5,
        isRead: false
    )
    let mergedDemo = ContactsDiscoveryEngine.discoverCandidates(
        from: [liveMsg],
        existingEmails: [],
        vipEmails: [],
        isDemoMode: true,
        limit: 10,
        now: now
    )
    #expect(mergedDemo.contains(where: { $0.email == "maya.patel@horizon.ai" && $0.displayName == "Maya Live" && $0.messageCount == 1 }))
    #expect(mergedDemo.contains(where: { $0.email == "liam.okafor@horizon.ai" }))

    let nonDemo = ContactsDiscoveryEngine.discoverCandidates(
        from: [liveMsg],
        existingEmails: [],
        vipEmails: [],
        isDemoMode: false,
        limit: 10,
        now: now
    )
    #expect(nonDemo.map(\.email) == ["maya.patel@horizon.ai"])
}

@Test func groupByDomainPlacesOrgDomainsFirstBySizeThenNameAndPersonalBucketLast() {
    let entries: [ContactDirectoryEntry] = [
        // Personal webmail bucket (3 members across gmail/qq/icloud) -> should come LAST despite count=3
        DirectoryContactRecord(email: "alex@gmail.com", displayName: "Alex", interactionCount: 10, lastUsedTs: 500, isVip: true),
        DirectoryContactRecord(email: "lin@qq.com", displayName: "Lin", interactionCount: 5, lastUsedTs: 300, isVip: false),
        DirectoryContactRecord(email: "sam@icloud.com", displayName: "Sam", interactionCount: 2, lastUsedTs: 200, isVip: false),
        DirectoryContactRecord(email: "kai@proton.me", displayName: "Kai", interactionCount: 1, lastUsedTs: 100, isVip: false),

        // studio.example.com: 2 members (tie on count=2, alphabetically after partner.dev)
        DirectoryContactRecord(email: "zhiyao@studio.example.com", displayName: "Zhiyao", interactionCount: 20, lastUsedTs: 900, isVip: true),
        DirectoryContactRecord(email: "claire@studio.example.com", displayName: "Claire", interactionCount: 6, lastUsedTs: 400, isVip: false),

        // horizon.ai: 3 members (largest org domain -> first)
        DirectoryContactRecord(email: "maya@horizon.ai", displayName: "Maya", interactionCount: 14, lastUsedTs: 800, isVip: true),
        DirectoryContactRecord(email: "liam@horizon.ai", displayName: "Liam", interactionCount: 9, lastUsedTs: 700, isVip: true),
        DirectoryContactRecord(email: "noah@horizon.ai", displayName: "Noah", interactionCount: 3, lastUsedTs: 600, isVip: false),

        // partner.dev: 2 members (tie on count=2, alphabetically before studio.example.com)
        DirectoryContactRecord(email: "david@partner.dev", displayName: "David", interactionCount: 11, lastUsedTs: 850, isVip: false),
        DirectoryContactRecord(email: "sophia@partner.dev", displayName: "Sophia", interactionCount: 7, lastUsedTs: 750, isVip: false),
    ]

    let groups = ContactsDiscoveryEngine.groupByDomain(entries: entries)
    #expect(groups.map(\.id) == [
        "horizon.ai",
        "partner.dev",
        "studio.example.com",
        "__personal__",
    ])

    let horizon = groups[0]
    #expect(horizon.isPersonalWebmail == false)
    #expect(horizon.domain == "horizon.ai")
    #expect(horizon.members.count == 3)
    #expect(horizon.vipCount == 2)
    #expect(horizon.totalUses == 26)
    #expect(horizon.members.map(\.email) == ["maya@horizon.ai", "liam@horizon.ai", "noah@horizon.ai"])

    let personal = groups[3]
    #expect(personal.isPersonalWebmail == true)
    #expect(personal.id == "__personal__")
    #expect(personal.members.count == 4)
    #expect(personal.vipCount == 1)
    #expect(personal.totalUses == 18)
}

@Test func contactsDiscoveryL10nEnAndZhHansParity() {
    let enKeys = Set(ContactsDiscoveryL10n.enTable.keys)
    let zhKeys = Set(ContactsDiscoveryL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(ContactsDiscoveryL10n.allKeys == enKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let en = ContactsDiscoveryL10n.string(key, localeCode: "en")
        let zh = ContactsDiscoveryL10n.string(key, localeCode: "zh-Hans")
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(en != key)
        #expect(zh != key)
        #expect(discoveryFormatPlaceholders(en) == discoveryFormatPlaceholders(zh))
    }

    #expect(ContactsDiscoveryL10n.string("contacts.mode.directory", localeCode: "en") == "Directory")
    #expect(ContactsDiscoveryL10n.string("contacts.mode.discover", localeCode: "en") == "Discover")
    #expect(ContactsDiscoveryL10n.string("contacts.mode.domains", localeCode: "en") == "Domains")
    #expect(ContactsDiscoveryL10n.string("contacts.domains.personal_bucket", localeCode: "en") == "Personal Email")
    #expect(ContactsDiscoveryL10n.string("contacts.domains.personal_bucket", localeCode: "zh-Hans") == "个人邮箱")
    #expect(ContactsDiscoveryL10n.format("contacts.discover.messages_many", localeCode: "en", Int64(5)).contains("5"))
    #expect(ContactsDiscoveryL10n.format("contacts.domains.vip_ratio", localeCode: "zh-Hans", Int64(2), Int64(3)).contains("2 / 3"))
}

private func discoveryFormatPlaceholders(_ text: String) -> [String] {
    let pattern = #"%(\d+\$)?(lld|@)"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
    let range = NSRange(text.startIndex..<text.endIndex, in: text)
    return regex.matches(in: text, range: range).compactMap { match in
        Range(match.range, in: text).map { String(text[$0]) }
    }.sorted()
}

private func makeSummary(
    id: String,
    from: String,
    name: String,
    dateTs: Int64,
    isRead: Bool,
    isDraft: Bool = false
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "acc1",
        folderPath: "INBOX",
        uid: 1,
        threadId: "t-\(id)",
        subject: "Subject \(id)",
        from: EmailAddress(name: name.isEmpty ? nil : name, address: from),
        to: [EmailAddress(name: "User", address: "user@studio.example.com")],
        dateTs: dateTs,
        snippet: "Snippet",
        isRead: isRead,
        isStarred: false,
        isDraft: isDraft,
        hasAttachments: false,
        needsReply: false
    )
}
