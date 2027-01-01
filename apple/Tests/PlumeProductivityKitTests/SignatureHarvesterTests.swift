import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

private func makeHarvestMessage(
    id: String,
    fromName: String? = "Alice Chen",
    fromAddr: String = "alice@acmelabs.io",
    subject: String = "Partnership Intro",
    dateTs: Int64 = 1_770_000_000
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "work",
        folderPath: "INBOX",
        uid: 1,
        threadId: "thread-\(id)",
        subject: subject,
        from: EmailAddress(name: fromName, address: fromAddr),
        to: [EmailAddress(name: "Jiabin", address: "jiabin@plume.local")],
        dateTs: dateTs,
        snippet: "Snippet",
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false
    )
}

@Test func l10nEnAndZhHansKeyParity() {
    let enKeys = Set(SignatureHarvesterL10n.enTable.keys)
    let zhKeys = Set(SignatureHarvesterL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let enVal = SignatureHarvesterL10n.string(key, localeCode: "en")
        let zhVal = SignatureHarvesterL10n.string(key, localeCode: "zh-Hans")
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(enVal != key)
        #expect(zhVal != key)
    }
}

@Test func parseEnglishSignatureWithDelimiterAndLinks() {
    let body = """
    Hi Jiabin,

    Great catching up today. Please find our proposal attached.
    Order #20260115-88412 is scheduled for 2026-01-15.

    Best regards,
    Alice Chen
    VP of Engineering | Acme Labs, Inc.
    M: +1 (415) 555-0192
    Tel: +1 415 555 0192
    WeChat: alice_chen99
    San Francisco, CA
    https://www.linkedin.com/in/alicechen
    https://github.com/alicechen
    https://acmelabs.io
    https://click.sendgrid.net/wf/unsubscribe?upn=abc
    """

    let card = SignatureHarvesterEngine.parseFromMessage(
        senderAddr: "Alice@AcmeLabs.io",
        senderName: "Alice Chen",
        textBody: body,
        messageId: "msg-en-1",
        subject: "Q1 Engineering Roadmap",
        dateTs: 1_770_000_100
    )

    #expect(card != nil)
    #expect(card?.email == "alice@acmelabs.io")
    #expect(card?.displayName == "Alice Chen")
    #expect(card?.jobTitle == "VP of Engineering")
    #expect(card?.company == "Acme Labs, Inc.")
    #expect(card?.phones.count == 1)
    #expect(card?.phones.first?.contains("415") == true)
    #expect(card?.wechatId == "alice_chen99")
    #expect(card?.location == "San Francisco, CA")
    #expect(card?.socialLinks.contains(where: { $0.platform == .linkedin }) == true)
    #expect(card?.socialLinks.contains(where: { $0.platform == .github }) == true)
    #expect(card?.socialLinks.contains(where: { $0.platform == .website && $0.urlString == "https://acmelabs.io" }) == true)
    #expect(card?.socialLinks.contains(where: { $0.urlString.contains("sendgrid") || $0.urlString.contains("unsubscribe") }) == false)
    #expect((card?.confidence ?? 0) >= 0.75)
}

@Test func parseChineseSignatureWithBilingualPatterns() {
    let body = """
    冯老师您好，

    附件是本周尽调纪要，请查收。

    顺祝商祺！
    --
    林知遥 (Zhiyao Lin)
    合伙人 @ 红杉中国
    手机：+86 138 0013 8000
    电话: 138-0013-8000
    微信：linzhiyao_vc
    地址：上海市静安区南京西路1266号
    https://x.com/zhiyaolin
    """

    let card = SignatureHarvesterEngine.parseFromMessage(
        senderAddr: "zhiyao.lin@studio.example.com",
        senderName: "Lin Zhiyao",
        textBody: body,
        messageId: "msg-zh-1",
        subject: "基金项目更新",
        dateTs: 1_770_000_200
    )

    #expect(card != nil)
    #expect(card?.jobTitle == "合伙人")
    #expect(card?.company == "红杉中国")
    #expect(card?.phones.count == 1)
    #expect(card?.phones.first?.contains("+86") == true)
    #expect(card?.wechatId == "linzhiyao_vc")
    #expect(card?.location?.contains("上海") == true)
    #expect(card?.socialLinks.contains(where: { $0.platform == .twitterX }) == true)
}

@Test func stripQuotedRepliesAndRejectBodyFalsePositives() {
    let quotedBody = """
    Sounds good, let's proceed tomorrow.

    Thanks,
    David Wu

    On Mon, Jan 1, 2027 at 10:00 AM Bob <bob@other.org> wrote:
    > Bob Smith
    > CEO | OtherCorp Ltd.
    > Mobile: +86 139 1111 2222
    > WeChat: bob_othercorp
    """

    let quotedCard = SignatureHarvesterEngine.parseFromMessage(
        senderAddr: "david@partner.dev",
        senderName: "David Wu",
        textBody: quotedBody,
        messageId: "msg-q-1",
        subject: "Re: Contract",
        dateTs: 1_770_000_300
    )
    #expect(quotedCard == nil)

    let chineseQuotedBody = """
    收到，明天上午十点会议室见。

    -----Original Message-----
    发件人: 王总 <wang@vendor.cn>
    在 2027年1月1日 09:00，王总写道：
    产品总监 / 远景科技有限公司
    手机: +86 137 2222 3333
    """
    let zhQuotedCard = SignatureHarvesterEngine.parseFromMessage(
        senderAddr: "li@client.cn",
        senderName: "Li",
        textBody: chineseQuotedBody,
        messageId: "msg-q-2",
        subject: "Re: 会议确认",
        dateTs: 1_770_000_301
    )
    #expect(zhQuotedCard == nil)

    let bodyWithOrderAndHotline = """
    您好，您的订单编号 2026123199887766 已发货，预计 2027-01-03 送达。
    如有疑问请联系客服热线 400-800-1234，验证码 8492，勿回复本邮件。
    """
    let falsePositiveCard = SignatureHarvesterEngine.parseFromMessage(
        senderAddr: "support@shop.example.com",
        senderName: "Shop Support",
        textBody: bodyWithOrderAndHotline,
        messageId: "msg-fp-1",
        subject: "您的订单已发货",
        dateTs: 1_770_000_302
    )
    #expect(falsePositiveCard == nil)
}

@Test func fallbackWithoutDelimiterRequiresAtLeastTwoSignals() {
    let singleSignalBody = """
    Please send the updated deck before Friday so we can review it ahead of the board sync.

    M: +1 415 555 0101
    """
    let oneSignal = SignatureHarvesterEngine.parseFromMessage(
        senderAddr: "one@acme.io",
        senderName: "One Signal",
        textBody: singleSignalBody,
        messageId: "m-1sig",
        subject: "Deck",
        dateTs: 1_770_000_400
    )
    #expect(oneSignal == nil)

    let twoSignalsBody = """
    Please send the updated deck before Friday so we can review it.

    Maya Patel
    CTO, Linear AI
    M: +1 650 555 0144
    London
    """
    let twoSignals = SignatureHarvesterEngine.parseFromMessage(
        senderAddr: "maya@linearai.dev",
        senderName: "Maya Patel",
        textBody: twoSignalsBody,
        messageId: "m-2sig",
        subject: "Deck",
        dateTs: 1_770_000_401
    )
    #expect(twoSignals != nil)
    #expect(twoSignals?.jobTitle == "CTO")
    #expect(twoSignals?.company == "Linear AI")
    #expect(twoSignals?.phones.count == 1)
    #expect(twoSignals?.location == "London")
}

@Test func crossMessageHarvestMergesFieldsAndTracksStates() {
    let m1 = makeHarvestMessage(
        id: "m1",
        fromName: "Elena Vance",
        fromAddr: "elena@apexventures.vc",
        subject: "Series A Term Sheet",
        dateTs: 1_770_001_000
    )
    let m2 = makeHarvestMessage(
        id: "m2",
        fromName: "Elena",
        fromAddr: "ELENA@apexventures.vc",
        subject: "Intro Call",
        dateTs: 1_770_000_500
    )
    let m3 = makeHarvestMessage(
        id: "m3",
        fromName: "Dismissed Sender",
        fromAddr: "skip@example.org",
        subject: "Follow up",
        dateTs: 1_770_000_800
    )
    let m4 = makeHarvestMessage(
        id: "m4",
        fromName: "No Reply Bot",
        fromAddr: "noreply@github.com",
        subject: "Alert",
        dateTs: 1_770_000_900
    )

    let bodies: [String: String] = [
        "m1": "See attached.\n\nBest,\nElena Vance\nManaging Partner | Apex Ventures\nM: +1 415 888 9900",
        "m2": "Happy to chat.\n\nBest,\nElena Vance\nWeChat: elena_apex\nhttps://linkedin.com/in/elenavance\nSingapore",
        "m3": "Hello.\n\nRegards,\nSkip\nFounder, Example Org\nTel: +86 136 0000 1111",
        "m4": "Automated notice.\n\n--\nGitHub\nhttps://github.com/notifications"
    ]

    let existing = [
        ContactSuggestion(email: "elena@apexventures.vc", displayName: "Elena Vance", interactionCount: 3)
    ]

    let cards = SignatureHarvesterEngine.harvest(
        from: [m2, m1, m3, m4],
        bodiesByMessageId: bodies,
        existingContacts: existing,
        dismissedEmails: ["skip@example.org"],
        mergedEmails: []
    )

    #expect(cards.count == 2)
    let elena = cards.first(where: { $0.email == "elena@apexventures.vc" })
    #expect(elena != nil)
    #expect(elena?.jobTitle == "Managing Partner")
    #expect(elena?.company == "Apex Ventures")
    #expect(elena?.phones.count == 1)
    #expect(elena?.wechatId == "elena_apex")
    #expect(elena?.location == "Singapore")
    #expect(elena?.socialLinks.contains(where: { $0.platform == .linkedin }) == true)
    #expect(elena?.isExistingContact == true)
    #expect(elena?.isEnrichable == true)
    #expect(elena?.sourceMessageId == "m1")

    let skipped = cards.first(where: { $0.email == "skip@example.org" })
    #expect(skipped?.isDismissed == true)

    let summary = SignatureHarvesterSummary.summarize(cards)
    #expect(summary.totalCards == 1)
    #expect(summary.enrichableCount == 1)
    #expect(summary.newContactCount == 0)
}

@Test func exportVCardEscapesSpecialCharactersAndIncludesFields() {
    let card = HarvestedContactCard(
        email: "claire@studio,one.io",
        displayName: "Claire; O'Connor, Esq.",
        jobTitle: "General Counsel; Partner",
        company: "Studio\\Labs, LLC",
        phones: ["+1 (212) 555-0188"],
        wechatId: "claire_legal",
        location: "New York, NY; USA",
        socialLinks: [
            HarvestedSocialLink(platform: .linkedin, urlString: "https://linkedin.com/in/claire", label: "LinkedIn"),
            HarvestedSocialLink(platform: .website, urlString: "https://studiolabs.io", label: "Website")
        ],
        sourceMessageId: "m-vc",
        sourceSubject: "Legal Review",
        extractedAtTs: 1_770_000_000,
        confidence: 0.92
    )

    let vcf = SignatureHarvesterEngine.exportVCard([card])
    #expect(vcf.contains("BEGIN:VCARD\r\n"))
    #expect(vcf.contains("VERSION:3.0\r\n"))
    #expect(vcf.contains("FN:Claire\\; O'Connor\\, Esq.\r\n"))
    #expect(vcf.contains("ORG:Studio\\\\Labs\\, LLC\r\n"))
    #expect(vcf.contains("TITLE:General Counsel\\; Partner\r\n"))
    #expect(vcf.contains("TEL;TYPE=CELL:+1 (212) 555-0188\r\n"))
    #expect(vcf.contains("EMAIL;TYPE=INTERNET:claire@studio,one.io\r\n"))
    #expect(vcf.contains("URL:https://studiolabs.io\r\n"))
    #expect(vcf.contains("ADR;TYPE=WORK:;;New York\\, NY\\; USA;;;;\r\n"))
    #expect(vcf.contains("NOTE:WeChat: claire_legal\\nLinkedIn: https://linkedin.com/in/claire"))
    #expect(vcf.hasSuffix("END:VCARD\r\n"))
}

@Test func exportCSVGuardsAgainstSpreadsheetFormulaInjection() {
    let cards = [
        HarvestedContactCard(
            email: "attacker@evil.com",
            displayName: "=CMD|'/C calc'!A0",
            jobTitle: "+SUM(1,2)",
            company: "-1+1, \"Evil\" Corp",
            phones: ["+86 138 0013 8000"],
            wechatId: "@wechat_alias",
            location: "Beijing",
            socialLinks: [HarvestedSocialLink(platform: .github, urlString: "https://github.com/evil", label: "GitHub")],
            sourceMessageId: "m-csv",
            sourceSubject: "@IMPORTANT",
            extractedAtTs: 1_770_000_000,
            confidence: 0.8
        )
    ]

    let csv = SignatureHarvesterEngine.exportCSV(cards)
    let lines = csv.split(separator: "\n", omittingEmptySubsequences: true)
    #expect(lines.count == 2)
    #expect(lines[0] == "name,email,title,company,phones,wechat,location,social_links,source_subject")
    let row = String(lines[1])
    #expect(row.contains("'=CMD"))
    #expect(row.contains("'+SUM(1,2)"))
    #expect(row.contains("\"'-1+1, \"\"Evil\"\" Corp\""))
    #expect(row.contains("'+86 138 0013 8000"))
    #expect(row.contains("'@wechat_alias"))
    #expect(row.contains("'@IMPORTANT"))
}

@Test func storePersistsUserDefaultsAndIsolatesDemoMode() {
    let suiteName = "plume.tests.harvester.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let card = HarvestedContactCard(
        email: "alex@acme.dev",
        displayName: "Alex Chen",
        jobTitle: "Staff Engineer",
        company: "Acme",
        phones: ["+1 415 555 0111"],
        sourceMessageId: "m1",
        sourceSubject: "Hi",
        extractedAtTs: 1_770_000_000,
        confidence: 0.88
    )

    let store1 = SignatureHarvesterStore(userDefaults: defaults, isDemoMode: false)
    store1.upsertCachedCards([card])
    store1.markMerged(email: "ALEX@acme.dev")
    store1.markDismissed(email: "spam@acme.dev")

    let store2 = SignatureHarvesterStore(userDefaults: defaults, isDemoMode: false)
    #expect(store2.isMerged(email: "alex@acme.dev"))
    #expect(store2.isDismissed(email: "spam@acme.dev"))
    #expect(store2.cachedCard(for: "alex@acme.dev")?.jobTitle == "Staff Engineer")

    // Demo store must NOT read or mutate persisted UserDefaults
    let demoStore = SignatureHarvesterStore(userDefaults: defaults, isDemoMode: true)
    #expect(demoStore.isMerged(email: "alex@acme.dev") == false)
    #expect(demoStore.isDismissed(email: "spam@acme.dev") == false)
    #expect(demoStore.allCachedCards().isEmpty)

    demoStore.markMerged(email: "demo.only@example.com")
    demoStore.markDismissed(email: "demo.dismissed@example.com")

    let store3 = SignatureHarvesterStore(userDefaults: defaults, isDemoMode: false)
    #expect(store3.isMerged(email: "demo.only@example.com") == false)
    #expect(store3.isDismissed(email: "demo.dismissed@example.com") == false)
}

@Test func demoShowcaseCardsProvideFiveRichBilingualSamples() {
    let enCards = SignatureHarvesterEngine.demoShowcaseCards(nowTs: 1_770_000_000, localeCode: "en")
    let zhCards = SignatureHarvesterEngine.demoShowcaseCards(nowTs: 1_770_000_000, localeCode: "zh-Hans")

    #expect(enCards.count == 5)
    #expect(zhCards.count == 5)
    #expect(enCards.allSatisfy { $0.isDemoSample && $0.hasRichFields && !$0.phones.isEmpty })
    #expect(zhCards.allSatisfy { $0.isDemoSample && $0.hasRichFields && !$0.phones.isEmpty })
}

@Test func filterCardsSupportsAllModesAndSearchQuery() {
    var cards = SignatureHarvesterEngine.demoShowcaseCards(nowTs: 1_770_000_000, localeCode: "en")
    cards[0].isMerged = true
    cards[4].isDismissed = true

    #expect(SignatureHarvesterEngine.filterCards(cards, filter: .all, query: "").count == 4)
    #expect(SignatureHarvesterEngine.filterCards(cards, filter: .hasPhone, query: "").count == 4)
    #expect(SignatureHarvesterEngine.filterCards(cards, filter: .hasTitleOrCompany, query: "").count == 4)
    #expect(SignatureHarvesterEngine.filterCards(cards, filter: .newOrEnrichable, query: "").count == 3)
    #expect(SignatureHarvesterEngine.filterCards(cards, filter: .dismissed, query: "").count == 1)

    let byWeChat = SignatureHarvesterEngine.filterCards(cards, filter: .all, query: "elena_apex")
    #expect(byWeChat.map(\.email) == ["elena.vance@apexlabs.ai"])

    let byCity = SignatureHarvesterEngine.filterCards(cards, filter: .all, query: "london")
    #expect(byCity.map(\.email) == ["claire.oconnor@veritaslaw.llp"])
}

