import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

private func makeMessage(
    id: String,
    fromName: String? = "Lin Zhiyao",
    fromAddr: String,
    to: [EmailAddress] = [EmailAddress(name: "Jiabin Feng", address: "jiabin@studio.example.com")],
    dateTs: Int64,
    isRead: Bool = true,
    hasAttachments: Bool = false
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "work",
        folderPath: "INBOX",
        uid: 1,
        threadId: "thread-\(id)",
        subject: "Subject \(id)",
        from: EmailAddress(name: fromName, address: fromAddr),
        to: to,
        dateTs: dateTs,
        snippet: "Snippet",
        isRead: isRead,
        isStarred: false,
        isDraft: false,
        hasAttachments: hasAttachments,
        needsReply: false
    )
}

@Test func senderRelationshipL10nEnAndZhParity() {
    let enKeys = Set(SenderRelationshipL10n.enTable.keys)
    let zhKeys = Set(SenderRelationshipL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let enVal = SenderRelationshipL10n.string(key, localeCode: "en")
        let zhVal = SenderRelationshipL10n.string(key, localeCode: "zh-Hans")
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(enVal != key)
        #expect(zhVal != key)
    }
}

@Test func cadenceTierBoundaries() {
    let now: Int64 = 1_770_000_000
    let day: Int64 = 86_400

    #expect(SenderRelationshipEngine.cadenceTier(totalMessages: 0, firstSeenTs: nil, lastSeenTs: nil, nowTs: now) == .firstContact)
    #expect(SenderRelationshipEngine.cadenceTier(totalMessages: 1, firstSeenTs: now - day, lastSeenTs: now - day, nowTs: now) == .firstContact)

    // 2 messages: active if within 30 days, occasional if older or missing timestamp
    #expect(SenderRelationshipEngine.cadenceTier(totalMessages: 2, firstSeenTs: now - 40 * day, lastSeenTs: now - 10 * day, nowTs: now) == .active)
    #expect(SenderRelationshipEngine.cadenceTier(totalMessages: 2, firstSeenTs: now - 90 * day, lastSeenTs: now - 45 * day, nowTs: now) == .occasional)
    #expect(SenderRelationshipEngine.cadenceTier(totalMessages: 2, firstSeenTs: nil, lastSeenTs: nil, nowTs: now) == .occasional)

    // 3-4 messages: active even if older than 30 days
    #expect(SenderRelationshipEngine.cadenceTier(totalMessages: 4, firstSeenTs: now - 120 * day, lastSeenTs: now - 60 * day, nowTs: now) == .active)

    // 5-9 messages: frequent if within 14 days, otherwise active
    #expect(SenderRelationshipEngine.cadenceTier(totalMessages: 5, firstSeenTs: now - 30 * day, lastSeenTs: now - 7 * day, nowTs: now) == .frequent)
    #expect(SenderRelationshipEngine.cadenceTier(totalMessages: 6, firstSeenTs: now - 60 * day, lastSeenTs: now - 20 * day, nowTs: now) == .active)

    // >= 10 messages: always frequent
    #expect(SenderRelationshipEngine.cadenceTier(totalMessages: 10, firstSeenTs: now - 200 * day, lastSeenTs: now - 90 * day, nowTs: now) == .frequent)
}

@Test func consumerDomainsExcludedAndCorporateColleaguesDiscoveredSortedAndCapped() {
    let now: Int64 = 1_770_000_000

    for consumer in ["alex@gmail.com", "user@qq.com", "me@icloud.com", "hi@163.com", "dev@outlook.com", "invalid-email"] {
        #expect(SenderRelationshipEngine.extractOrganizationDomain(from: consumer) == nil)
        let insights = SenderRelationshipEngine.analyze(
            senderAddr: consumer,
            profile: SenderProfile(senderAddr: consumer, totalMessages: 4, unreadMessages: 1, attachmentCount: 1),
            knownContacts: [
                ContactSuggestion(email: "other@gmail.com", displayName: "Other", interactionCount: 10),
                ContactSuggestion(email: "someone@qq.com", displayName: "QQ", interactionCount: 5),
            ],
            loadedMessages: [],
            nowTs: now
        )
        #expect(insights.organizationDomain == nil)
        #expect(insights.colleagues.isEmpty)
    }

    let sender = "zhiyao.lin@studio.example.com"
    let profile = SenderProfile(
        senderAddr: sender,
        senderName: "Lin Zhiyao",
        totalMessages: 12,
        unreadMessages: 3,
        attachmentCount: 6,
        firstSeenTs: now - 86_400 * 30,
        lastSeenTs: now - 3_600
    )
    let contacts = [
        ContactSuggestion(email: "Zhiyao.Lin@Studio.Example.COM", displayName: "Lin Zhiyao", interactionCount: 24),
        ContactSuggestion(email: "noreply@studio.example.com", displayName: "No Reply", interactionCount: 50),
        ContactSuggestion(email: "alpha@studio.example.com", displayName: "Alpha", interactionCount: 4),
        ContactSuggestion(email: "beta@studio.example.com", displayName: "Beta", interactionCount: 4),
        ContactSuggestion(email: "gamma@studio.example.com", displayName: "Gamma", interactionCount: 9),
        ContactSuggestion(email: "delta@studio.example.com", displayName: "Delta", interactionCount: 2),
        ContactSuggestion(email: "epsilon@studio.example.com", displayName: "Epsilon", interactionCount: 6),
        ContactSuggestion(email: "external@partner.dev", displayName: "External", interactionCount: 99),
    ]
    let messages = [
        makeMessage(
            id: "m1",
            fromName: "Zhiyao",
            fromAddr: sender,
            to: [EmailAddress(name: "Jiabin Feng", address: "jiabin@studio.example.com")],
            dateTs: now - 3_600
        ),
        makeMessage(
            id: "m2",
            fromName: "Zhiyao",
            fromAddr: sender,
            to: [EmailAddress(name: "Jiabin Feng", address: "jiabin@studio.example.com")],
            dateTs: now - 7_200
        ),
    ]

    let insights = SenderRelationshipEngine.analyze(
        senderAddr: sender,
        profile: profile,
        knownContacts: contacts,
        loadedMessages: messages,
        nowTs: now
    )

    #expect(insights.cadence == .frequent)
    #expect(insights.organizationDomain == "studio.example.com")
    #expect(insights.unreadRatioPercent == 25)
    #expect(insights.attachmentRatioPercent == 50)
    // Capped at 5, excludes self & noreply & external; sorted desc by count then name asc
    #expect(insights.colleagues.count == 5)
    #expect(insights.colleagues.map(\.email) == [
        "gamma@studio.example.com",   // 9
        "epsilon@studio.example.com", // 6
        "alpha@studio.example.com",   // 4 (Alpha < Beta)
        "beta@studio.example.com",    // 4
        "delta@studio.example.com",   // 2 (or jiabin@studio.example.com tie at 2: Delta < Jiabin Feng)
    ])
    #expect(!insights.colleagues.contains(where: { $0.email == sender }))
    #expect(!insights.colleagues.contains(where: { $0.email == "noreply@studio.example.com" }))
}

@Test func analyzeFallsBackToLoadedMessagesWhenProfileIsNil() {
    let now: Int64 = 1_770_000_000
    let messages = [
        makeMessage(id: "1", fromAddr: "maya@acme.dev", dateTs: now - 10_000, isRead: false, hasAttachments: true),
        makeMessage(id: "2", fromAddr: "MAYA@ACME.DEV", dateTs: now - 1_000, isRead: true, hasAttachments: false),
        makeMessage(id: "3", fromAddr: "other@acme.dev", dateTs: now - 500, isRead: false, hasAttachments: false),
    ]

    let insights = SenderRelationshipEngine.analyze(
        senderAddr: "maya@acme.dev",
        profile: nil,
        knownContacts: [],
        loadedMessages: messages,
        nowTs: now
    )

    #expect(insights.cadence == .active)
    #expect(insights.unreadRatioPercent == 50)
    #expect(insights.attachmentRatioPercent == 50)
    #expect(insights.firstSeenTs == now - 10_000)
    #expect(insights.lastSeenTs == now - 1_000)
    #expect(insights.colleagues.map(\.email) == ["other@acme.dev", "jiabin@studio.example.com"].filter { $0.hasSuffix("@acme.dev") })
}

@Test func senderNotesStorePersistsNormalizesDeletesAndIsolatesDemo() throws {
    let tmpRoot = FileManager.default.temporaryDirectory
        .appendingPathComponent("plume-sender-notes-test-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tmpRoot) }

    let prodURL = SenderNotesStore.defaultStorageURL(environment: [:], isDemoMode: false, commandLineArguments: [])
    let demoURL = SenderNotesStore.defaultStorageURL(environment: [:], isDemoMode: true, commandLineArguments: [], pid: 4242)
    #expect(prodURL != demoURL)
    #expect(demoURL.path.contains("plume-demo-4242"))

    let customHomeURL = SenderNotesStore.defaultStorageURL(
        environment: ["PLUME_HOME": tmpRoot.path],
        isDemoMode: false,
        commandLineArguments: []
    )
    #expect(customHomeURL == tmpRoot.appendingPathComponent("sender-notes.json"))

    let store = SenderNotesStore(storageURL: customHomeURL)
    #expect(store.note(for: "zhiyao.lin@studio.example.com").isEmpty)
    #expect(store.seedDemoNotesIfEmpty(isDemoMode: false) == false)

    let saved = store.saveNote("  Prefers bullet summaries.  ", for: "Lin Zhiyao <Zhiyao.Lin@Studio.Example.COM>", now: 1_770_000_100)
    #expect(saved == true)
    #expect(store.note(for: "zhiyao.lin@studio.example.com") == "Prefers bullet summaries.")
    #expect(store.note(for: "mailto:ZHIYAO.LIN@studio.example.com") == "Prefers bullet summaries.")
    #expect(store.updatedAtTs(for: "zhiyao.lin@studio.example.com") == 1_770_000_100)

    // Reload from disk verifies atomic persistence
    let reloaded = SenderNotesStore(storageURL: customHomeURL)
    #expect(reloaded.note(for: "zhiyao.lin@studio.example.com") == "Prefers bullet summaries.")

    // Whitespace-only note deletes the entry
    #expect(reloaded.saveNote("   \n  ", for: "zhiyao.lin@studio.example.com") == true)
    #expect(reloaded.note(for: "zhiyao.lin@studio.example.com").isEmpty)

    let afterDelete = SenderNotesStore(storageURL: customHomeURL)
    #expect(afterDelete.note(for: "zhiyao.lin@studio.example.com").isEmpty)
    #expect(afterDelete.saveNote("invalid", for: "not-an-email") == false)

    // Demo seeding only seeds once when empty and uses separate URL
    let demoStore = SenderNotesStore(storageURL: demoURL)
    defer { try? FileManager.default.removeItem(at: demoURL.deletingLastPathComponent()) }
    #expect(demoStore.seedDemoNotesIfEmpty(isDemoMode: true, localeCode: "zh-Hans") == true)
    #expect(!demoStore.note(for: "zhiyao.lin@studio.example.com").isEmpty)
    #expect(demoStore.seedDemoNotesIfEmpty(isDemoMode: true, localeCode: "en") == false)
    #expect(afterDelete.note(for: "zhiyao.lin@studio.example.com").isEmpty)
}

@Test func formatMarkdownBriefBilingualOutput() {
    let profile = SenderProfile(
        senderAddr: "zhiyao.lin@studio.example.com",
        senderName: "Lin Zhiyao",
        totalMessages: 24,
        unreadMessages: 6,
        attachmentCount: 12,
        isVip: true
    )
    let insights = SenderRelationshipInsights(
        cadence: .frequent,
        organizationDomain: "studio.example.com",
        colleagues: [
            SenderColleagueSummary(displayName: "Jiabin Feng", email: "jiabin@studio.example.com", messageCount: 10),
        ],
        unreadRatioPercent: 25,
        attachmentRatioPercent: 50,
        firstSeenTs: nil,
        lastSeenTs: nil
    )

    let enBrief = SenderRelationshipEngine.formatMarkdownBrief(
        displayName: "Lin Zhiyao",
        senderAddr: "zhiyao.lin@studio.example.com",
        isVip: true,
        profile: profile,
        insights: insights,
        privateNote: "Prefers concise bullets.",
        localeCode: "en"
    )
    #expect(enBrief.contains("## Sender Brief: Lin Zhiyao"))
    #expect(enBrief.contains("Frequent"))
    #expect(enBrief.contains("@studio.example.com"))
    #expect(enBrief.contains("Jiabin Feng <jiabin@studio.example.com>"))
    #expect(enBrief.contains("Prefers concise bullets."))

    let zhBrief = SenderRelationshipEngine.formatMarkdownBrief(
        displayName: "林知遥",
        senderAddr: "zhiyao.lin@studio.example.com",
        isVip: false,
        profile: profile,
        insights: insights,
        privateNote: "",
        localeCode: "zh-Hans"
    )
    #expect(zhBrief.contains("## 发件人速览: 林知遥"))
    #expect(zhBrief.contains("高频往来"))
    #expect(!zhBrief.contains("私密备注"))
}

@Test func senderProfileDecodesColleaguesWithAndWithoutField() throws {
    let withColleaguesJson = """
    {
      "sender_addr": "lin@acme.dev",
      "total_messages": 5,
      "unread_messages": 1,
      "attachment_count": 2,
      "is_vip": true,
      "is_trusted_remote": false,
      "colleagues": [
        { "email": "alice@acme.dev", "display_name": "Alice Chen", "message_count": 14 },
        { "email": "bob@acme.dev", "message_count": 3 }
      ]
    }
    """.data(using: .utf8)!
    let decoded = try JSONDecoder().decode(SenderProfile.self, from: withColleaguesJson)
    #expect(decoded.colleagues == [
        SenderProfileColleague(email: "alice@acme.dev", displayName: "Alice Chen", messageCount: 14),
        SenderProfileColleague(email: "bob@acme.dev", displayName: nil, messageCount: 3),
    ])

    let withoutColleaguesJson = """
    {
      "sender_addr": "lin@acme.dev"
    }
    """.data(using: .utf8)!
    let legacy = try JSONDecoder().decode(SenderProfile.self, from: withoutColleaguesJson)
    #expect(legacy.colleagues.isEmpty)
}

@Test func analyzeMergesProfileColleaguesWithInMemorySourcesUsingMaxCountAndRicherName() {
    let now: Int64 = 1_770_000_000
    let profile = SenderProfile(
        senderAddr: "lin@acme.dev",
        senderName: "Lin",
        totalMessages: 8,
        unreadMessages: 2,
        attachmentCount: 1,
        firstSeenTs: now - 86_400 * 60,
        lastSeenTs: now - 3_600,
        colleagues: [
            // Historical colleague only present in profile.colleagues
            SenderProfileColleague(email: "archive.maya@acme.dev", displayName: "Maya Lin", messageCount: 11),
            // Shared colleague: profile has higher historical count (9) than loadedMessages (1),
            // while knownContacts has a richer display name ("Alice Chen (Staff)") and lower count (4)
            SenderProfileColleague(email: "alice@acme.dev", displayName: "Alice", messageCount: 9),
            // Should be filtered out by unified eligibility rules
            SenderProfileColleague(email: "noreply@acme.dev", displayName: "No Reply", messageCount: 50),
            SenderProfileColleague(email: "lin@acme.dev", displayName: "Lin", messageCount: 99),
            SenderProfileColleague(email: "external@partner.io", displayName: "External", messageCount: 25),
        ]
    )

    let knownContacts = [
        ContactSuggestion(email: "alice@acme.dev", displayName: "Alice Chen (Staff)", interactionCount: 4),
    ]
    let loadedMessages = [
        makeMessage(id: "m1", fromName: "alice", fromAddr: "alice@acme.dev", dateTs: now - 10_000),
    ]

    let insights = SenderRelationshipEngine.analyze(
        senderAddr: "lin@acme.dev",
        profile: profile,
        knownContacts: knownContacts,
        loadedMessages: loadedMessages,
        nowTs: now
    )

    #expect(insights.organizationDomain == "acme.dev")
    #expect(insights.colleagues == [
        SenderColleagueSummary(displayName: "Maya Lin", email: "archive.maya@acme.dev", messageCount: 11),
        SenderColleagueSummary(displayName: "Alice Chen (Staff)", email: "alice@acme.dev", messageCount: 9),
    ])
}
