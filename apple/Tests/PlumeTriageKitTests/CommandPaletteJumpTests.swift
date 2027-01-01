import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

// MARK: - Prefix Scope Parsing

@Test func commandPaletteParsedQueryParsesPrefixesWhitespaceAndUnicode() {
    #expect(
        CommandPaletteParsedQuery.parse("")
            == CommandPaletteParsedQuery(scope: .all, term: "")
    )
    #expect(
        CommandPaletteParsedQuery.parse("   \n\t ")
            == CommandPaletteParsedQuery(scope: .all, term: "")
    )
    #expect(
        CommandPaletteParsedQuery.parse("  >  compose  ")
            == CommandPaletteParsedQuery(scope: .commands, term: "compose")
    )
    #expect(
        CommandPaletteParsedQuery.parse(">")
            == CommandPaletteParsedQuery(scope: .commands, term: "")
    )
    #expect(
        CommandPaletteParsedQuery.parse("  #重要项目  ")
            == CommandPaletteParsedQuery(scope: .labelsAndViews, term: "重要项目")
    )
    #expect(
        CommandPaletteParsedQuery.parse("#")
            == CommandPaletteParsedQuery(scope: .labelsAndViews, term: "")
    )
    #expect(
        CommandPaletteParsedQuery.parse("@张伟 报销")
            == CommandPaletteParsedQuery(scope: .messages, term: "张伟 报销")
    )
    #expect(
        CommandPaletteParsedQuery.parse("  @  ")
            == CommandPaletteParsedQuery(scope: .messages, term: "")
    )
    // Mid-string '@' (such as an email address) must stay in .all scope.
    #expect(
        CommandPaletteParsedQuery.parse("alex@example.com")
            == CommandPaletteParsedQuery(scope: .all, term: "alex@example.com")
    )
    #expect(
        CommandPaletteParsedQuery.parse("发票 invoice")
            == CommandPaletteParsedQuery(scope: .all, term: "发票 invoice")
    )
}

@Test func commandPaletteParsedQueryReplacesScopePrefixWhilePreservingTerm() {
    #expect(CommandPaletteParsedQuery.applyingScope(.commands, to: "invoice") == ">invoice")
    #expect(CommandPaletteParsedQuery.applyingScope(.labelsAndViews, to: ">invoice") == "#invoice")
    #expect(CommandPaletteParsedQuery.applyingScope(.messages, to: "  # 重要项目 ") == "@重要项目")
    #expect(CommandPaletteParsedQuery.applyingScope(.all, to: "@alex") == "alex")
    #expect(CommandPaletteParsedQuery.applyingScope(.commands, to: "") == ">")
    #expect(CommandPaletteParsedQuery.applyingScope(.all, to: ">") == "")
}

// MARK: - MRU Ring & Demo Isolation

@Test func commandPaletteMruStoreDeduplicatesCapsAtFiveAndGatesDemoPersistence() {
    let store = CommandPaletteMruStore()
    #expect(store.maxCount == 5)

    var ring: [String] = []
    for id in ["compose", "sync", "settings", "daily-briefing", "ask-inbox", "toggle-appearance"] {
        ring = store.record(id, existing: ring)
    }
    #expect(ring == ["toggle-appearance", "ask-inbox", "daily-briefing", "settings", "sync"])

    // Re-executing an existing command promotes it to front without duplicating
    ring = store.record("settings", existing: ring)
    #expect(ring == ["settings", "toggle-appearance", "ask-inbox", "daily-briefing", "sync"])

    // Empty/whitespace IDs are ignored
    #expect(store.record("   \n ", existing: ring) == ring)

    // UserDefaults persistence is gated off in --demo mode
    let suiteName = "plume.test.palette.mru.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    store.save(ring, to: defaults, isDemoMode: true)
    #expect(store.load(from: defaults, isDemoMode: true).isEmpty)
    #expect(store.load(from: defaults, isDemoMode: false).isEmpty)

    // Normal mode persists and loads cleanly
    store.save(ring, to: defaults, isDemoMode: false)
    #expect(store.load(from: defaults, isDemoMode: false) == ring)
    #expect(store.load(from: defaults, isDemoMode: true).isEmpty)
}

// MARK: - Local Message Matching & Remote Deduplication

private func makePaletteTestMessage(
    id: String,
    subject: String,
    senderName: String?,
    senderAddress: String,
    snippet: String = "",
    dateTs: Int64 = 1_700_000_000
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "acct-1",
        folderPath: "INBOX",
        uid: 1,
        threadId: "thread-\(id)",
        subject: subject,
        from: EmailAddress(name: senderName, address: senderAddress),
        to: [],
        dateTs: dateTs,
        snippet: snippet,
        isRead: false,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false
    )
}

@Test func commandPaletteMessageMatcherRanksLocallyAndMergesRemoteWithoutDuplicates() {
    let m1 = makePaletteTestMessage(
        id: "m1",
        subject: "Invoice Q4 2026",
        senderName: "Billing Desk",
        senderAddress: "billing@acme.io",
        snippet: "Please review attached invoice.",
        dateTs: 100
    )
    let m2 = makePaletteTestMessage(
        id: "m2",
        subject: "Weekly Sync",
        senderName: "Alex Chen",
        senderAddress: "alex.chen@gmail.com",
        snippet: "Updated invoice numbers inside.",
        dateTs: 300
    )
    let m3 = makePaletteTestMessage(
        id: "m3",
        subject: "项目周报与发票报销",
        senderName: "张伟",
        senderAddress: "wei.zhang@studio.example.com",
        snippet: "附件为本月发票明细",
        dateTs: 200
    )
    let m4 = makePaletteTestMessage(
        id: "m4",
        subject: "Re: Invoice Q4",
        senderName: "Alex Chen",
        senderAddress: "alex.chen@gmail.com",
        snippet: "Approved.",
        dateTs: 250
    )
    let localPool = [m2, m1, m3, m4]

    // Short queries (< 2 chars) yield no local message matches
    #expect(CommandPaletteMessageMatcher.matchLocal(localPool, term: "").isEmpty)
    #expect(CommandPaletteMessageMatcher.matchLocal(localPool, term: "i").isEmpty)
    #expect(CommandPaletteMessageMatcher.matchLocal(localPool, term: " 发 ").isEmpty)

    // Subject prefix ("Invoice Q4 2026") outranks subject substring ("Re: Invoice Q4") outranks snippet-only ("Weekly Sync")
    let invoiceHits = CommandPaletteMessageMatcher.matchLocal(localPool, term: "invoice", limit: 8)
    #expect(invoiceHits.map(\.id) == ["m1", "m4", "m2"])

    // Multi-token across sender + subject
    let multiHits = CommandPaletteMessageMatcher.matchLocal(localPool, term: "alex invoice", limit: 8)
    #expect(multiHits.map(\.id) == ["m4", "m2"])

    // Chinese query match
    let zhHits = CommandPaletteMessageMatcher.matchLocal(localPool, term: "张伟", limit: 8)
    #expect(zhHits.map(\.id) == ["m3"])

    // Remote FTS5 merge deduplicates by message.id, keeps local ordering first, and enforces limit
    let remoteM1Dup = makePaletteTestMessage(
        id: "m1",
        subject: "Invoice Q4 2026 (Remote)",
        senderName: "Billing Desk",
        senderAddress: "billing@acme.io",
        dateTs: 100
    )
    let remoteM5 = makePaletteTestMessage(
        id: "m5",
        subject: "Old Invoice Archive",
        senderName: "Stripe",
        senderAddress: "receipts@stripe.com",
        dateTs: 50
    )
    let remoteM6 = makePaletteTestMessage(
        id: "m6",
        subject: "Invoice Receipt",
        senderName: "AWS",
        senderAddress: "billing@aws.amazon.com",
        dateTs: 40
    )

    let merged = CommandPaletteMessageMatcher.merge(
        local: [m1, m4],
        remote: [remoteM1Dup, remoteM5, remoteM6, m4],
        limit: 3
    )
    #expect(merged.map(\.id) == ["m1", "m4", "m5"])
    #expect(CommandPaletteMessageMatcher.merge(local: [m1], remote: [remoteM5], limit: 0).isEmpty)
}

// MARK: - Localization Parity

@Test func commandPaletteJumpL10nHasExactEnAndZhKeyParity() {
    let enKeys = Set(CommandPaletteJumpL10n.enTable.keys)
    let zhKeys = Set(CommandPaletteJumpL10n.zhHansTable.keys)
    #expect(!enKeys.isEmpty)
    #expect(enKeys == zhKeys)

    let requiredKeys = [
        "palette.section.recent",
        "palette.section.labels_views",
        "palette.section.messages",
        "palette.scope.all",
        "palette.scope.commands",
        "palette.scope.labels",
        "palette.scope.messages",
        "palette.live.searching",
        "palette.live.hint",
    ]

    for key in requiredKeys {
        #expect(enKeys.contains(key))
    }

    for key in enKeys {
        let en = CommandPaletteJumpL10n.enTable[key]!
        let zh = CommandPaletteJumpL10n.zhHansTable[key]!
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(CommandPaletteJumpL10n.string(key, localeCode: "en") == en)
        #expect(CommandPaletteJumpL10n.string(key, localeCode: "zh-Hans") == zh)
    }
}
