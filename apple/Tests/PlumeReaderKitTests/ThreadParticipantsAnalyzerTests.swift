import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

@Suite("Thread Participants Analyzer & L10n")
struct ThreadParticipantsAnalyzerTests {
    private func makeSummary(
        id: String,
        from: EmailAddress,
        to: [EmailAddress] = [],
        isVip: Bool = false,
        isDraft: Bool = false
    ) -> MessageSummary {
        MessageSummary(
            id: id,
            accountId: "work",
            folderPath: "INBOX",
            uid: 1,
            threadId: "thread-1",
            subject: "Q1 Architecture Review",
            from: from,
            to: to,
            dateTs: 1_767_000_000,
            snippet: "Snippet",
            isRead: true,
            isStarred: false,
            isDraft: isDraft,
            hasAttachments: false,
            needsReply: false,
            isVip: isVip
        )
    }

    @Test("Deduplicates case-insensitively across From, To, Cc, and threadMessages without double-counting detail")
    func deduplicatesAndAggregatesRolesAndMessageCount() {
        let msg1 = makeSummary(
            id: "m1",
            from: EmailAddress(name: nil, address: "Alice@Acme.com"),
            to: [EmailAddress(name: "Bob Chen", address: "bob@acme.com")]
        )
        let msg2 = makeSummary(
            id: "m2",
            from: EmailAddress(name: "Bob Chen", address: "BOB@ACME.COM"),
            to: [EmailAddress(name: "Alice Wang", address: "alice@acme.com")]
        )
        let detail = MessageDetail(
            summary: msg2,
            cc: [
                EmailAddress(name: "Carol External", address: "carol@partner.io"),
                EmailAddress(name: nil, address: "bob@acme.com"),
            ],
            textBody: "Hello team"
        )

        let summary = ThreadParticipantsAnalyzer.analyze(
            detail: detail,
            threadMessages: [msg1, msg2],
            accountEmail: "jiabin@acme.com",
            vipAddresses: []
        )

        #expect(summary.totalCount == 3)
        #expect(summary.shouldDisplay == true)

        let byId = Dictionary(uniqueKeysWithValues: summary.participants.map { ($0.normalizedAddress, $0) })

        let alice = byId["alice@acme.com"]
        #expect(alice != nil)
        #expect(alice?.displayName == "Alice Wang")
        #expect(alice?.roles == [.from, .to])
        #expect(alice?.messageCount == 2)

        let bob = byId["bob@acme.com"]
        #expect(bob != nil)
        #expect(bob?.displayName == "Bob Chen")
        #expect(bob?.roles == [.from, .to, .cc])
        #expect(bob?.messageCount == 2)

        let carol = byId["carol@partner.io"]
        #expect(carol != nil)
        #expect(carol?.roles == [.cc])
        #expect(carol?.messageCount == 1)
    }

    @Test("Single-participant message suppresses strip display")
    func singleParticipantSuppressesDisplay() {
        let msg = makeSummary(
            id: "m1",
            from: EmailAddress(name: "Jiabin", address: "jiabin@acme.com"),
            to: [EmailAddress(name: "Jiabin", address: "JIABIN@acme.com")]
        )
        let detail = MessageDetail(summary: msg, cc: [], textBody: "Note to self")

        let summary = ThreadParticipantsAnalyzer.analyze(
            detail: detail,
            threadMessages: [],
            accountEmail: "jiabin@acme.com",
            vipAddresses: []
        )

        #expect(summary.totalCount == 1)
        #expect(summary.shouldDisplay == false)
    }

    @Test("Corporate account flags external domains while treating subdomains of same org root as internal")
    func corporateClassificationAndSubdomains() {
        let detail = MessageDetail(
            summary: makeSummary(
                id: "m1",
                from: EmailAddress(name: "Zhiyao", address: "zhiyao@eng.acme.com"),
                to: [
                    EmailAddress(name: "Jiabin", address: "jiabin@acme.com"),
                    EmailAddress(name: "Sales Ops", address: "ops@sales.ACME.com"),
                ]
            ),
            cc: [
                EmailAddress(name: "Alex External", address: "alex@gmail.com"),
                EmailAddress(name: "David Partner", address: "david@partner.dev"),
            ],
            textBody: "Review"
        )

        let summary = ThreadParticipantsAnalyzer.analyze(
            detail: detail,
            threadMessages: [],
            accountEmail: "Jiabin@ACME.com",
            vipAddresses: ["ops@sales.acme.com"]
        )

        #expect(summary.isCorporateAccount == true)
        #expect(summary.accountDomain == "acme.com")
        #expect(summary.totalCount == 5)
        #expect(summary.externalCount == 2)
        #expect(summary.hasExternalParticipants == true)

        let byId = Dictionary(uniqueKeysWithValues: summary.participants.map { ($0.normalizedAddress, $0) })
        #expect(byId["jiabin@acme.com"]?.isSelf == true)
        #expect(byId["jiabin@acme.com"]?.isExternal == false)
        #expect(byId["zhiyao@eng.acme.com"]?.isExternal == false)
        #expect(byId["ops@sales.acme.com"]?.isExternal == false)
        #expect(byId["ops@sales.acme.com"]?.isVip == true)
        #expect(byId["alex@gmail.com"]?.isExternal == true)
        #expect(byId["david@partner.dev"]?.isExternal == true)

        // Multi-part TLD check: foo.co.uk vs bar.co.uk must NOT collapse to co.uk
        let ukDetail = MessageDetail(
            summary: makeSummary(
                id: "uk1",
                from: EmailAddress(name: "UK Vendor", address: "vendor@bar.co.uk"),
                to: [
                    EmailAddress(name: "UK Sub", address: "sub@mail.foo.co.uk"),
                    EmailAddress(name: "Me", address: "me@foo.co.uk"),
                ]
            ),
            cc: [],
            textBody: "UK check"
        )
        let ukSummary = ThreadParticipantsAnalyzer.analyze(
            detail: ukDetail,
            threadMessages: [],
            accountEmail: "me@foo.co.uk",
            vipAddresses: []
        )
        let ukById = Dictionary(uniqueKeysWithValues: ukSummary.participants.map { ($0.normalizedAddress, $0) })
        #expect(ukById["sub@mail.foo.co.uk"]?.isExternal == false)
        #expect(ukById["vendor@bar.co.uk"]?.isExternal == true)
    }

    @Test("Freemail accounts stay neutral without noisy external alerts")
    func freemailNeutralityAndMissingAccountFallback() {
        let detail = MessageDetail(
            summary: makeSummary(
                id: "m1",
                from: EmailAddress(name: "Alex", address: "alex@gmail.com"),
                to: [EmailAddress(name: "Jiabin", address: "jiabin@qq.com")]
            ),
            cc: [EmailAddress(name: "David", address: "david@partner.dev")],
            textBody: "Dinner?"
        )

        for account in ["jiabin@gmail.com", "jiabin@qq.com", "jiabin@icloud.com", "", nil] {
            let summary = ThreadParticipantsAnalyzer.analyze(
                detail: detail,
                threadMessages: [],
                accountEmail: account,
                vipAddresses: []
            )
            #expect(summary.isCorporateAccount == false)
            #expect(summary.hasExternalParticipants == false)
            #expect(summary.externalCount == 0)
            #expect(summary.participants.allSatisfy { !$0.isExternal })
        }
    }

    @Test("Deterministic ordering and copyAllString helper")
    func deterministicSortAndCopyAll() {
        let msg1 = makeSummary(
            id: "m1",
            from: EmailAddress(name: "Bob Internal", address: "bob@acme.com"),
            to: [EmailAddress(name: "Jiabin", address: "jiabin@acme.com")]
        )
        let msg2 = makeSummary(
            id: "m2",
            from: EmailAddress(name: "Jiabin", address: "jiabin@acme.com"),
            to: [EmailAddress(name: "Bob Internal", address: "bob@acme.com")]
        )
        let detail = MessageDetail(
            summary: msg2,
            cc: [
                EmailAddress(name: "Zoe External", address: "zoe@vendor.io"),
                EmailAddress(name: "Amy External VIP", address: "amy@client.io"),
                EmailAddress(name: "Carol VIP", address: "carol@acme.com"),
            ],
            textBody: "Sync"
        )

        let summary = ThreadParticipantsAnalyzer.analyze(
            detail: detail,
            threadMessages: [msg1, msg2],
            accountEmail: "jiabin@acme.com",
            vipAddresses: ["AMY@client.io", "carol@acme.com"]
        )

        // Expected order:
        // 1. External + VIP: amy@client.io
        // 2. External: zoe@vendor.io
        // 3. Internal + VIP: carol@acme.com
        // 4. Internal (count=2): Bob Internal, Jiabin (alphabetical)
        #expect(summary.participants.map(\.normalizedAddress) == [
            "amy@client.io",
            "zoe@vendor.io",
            "carol@acme.com",
            "bob@acme.com",
            "jiabin@acme.com",
        ])

        #expect(summary.copyAllString(excludingSelf: false) == "amy@client.io, zoe@vendor.io, carol@acme.com, bob@acme.com, jiabin@acme.com")
        #expect(summary.copyAllString(excludingSelf: true) == "amy@client.io, zoe@vendor.io, carol@acme.com, bob@acme.com")
    }

    @Test("EN and ZH-Hans localization tables have 100% key and placeholder parity")
    func localizationParity() {
        let enKeys = Set(ThreadParticipantsL10n.enTable.keys)
        let zhKeys = Set(ThreadParticipantsL10n.zhHansTable.keys)
        #expect(!enKeys.isEmpty)
        #expect(enKeys == zhKeys)

        for key in enKeys {
            let enVal = ThreadParticipantsL10n.enTable[key] ?? ""
            let zhVal = ThreadParticipantsL10n.zhHansTable[key] ?? ""
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(placeholders(in: enVal) == placeholders(in: zhVal))
        }

        #expect(ThreadParticipantsL10n.stripCountLabel(count: 4, localeCode: "en") == "4 participants")
        #expect(ThreadParticipantsL10n.stripCountLabel(count: 4, localeCode: "zh-Hans") == "4 位参与者")
        #expect(ThreadParticipantsL10n.externalBadgeLabel(count: 2, localeCode: "en") == "2 external")
        #expect(ThreadParticipantsL10n.externalBadgeLabel(count: 2, localeCode: "zh-Hans") == "2 位外部")
    }

    private func placeholders(in template: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: "%(?:lld|@|d|s)") else { return [] }
        let range = NSRange(template.startIndex..<template.endIndex, in: template)
        return regex.matches(in: template, range: range).compactMap {
            Range($0.range, in: template).map { String(template[$0]) }
        }
    }
}
