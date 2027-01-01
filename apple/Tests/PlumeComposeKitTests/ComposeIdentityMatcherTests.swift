import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

@Suite("ComposeIdentityMatcher")
struct ComposeIdentityMatcherTests {
    private func makeAccount(
        id: String,
        displayName: String,
        address: String,
        color: AccountColor = .blue,
        enabled: Bool = true
    ) -> AccountInfo {
        AccountInfo(
            id: id,
            displayName: displayName,
            email: EmailAddress(name: displayName, address: address),
            color: color,
            protocolType: .imapSmtp,
            enabled: enabled,
            state: .idle,
            unreadCount: 0
        )
    }

    @Test("Recommends corporate account when personal From composes to corporate recipient")
    func personalToWorkMismatchRecommendsWorkAccount() {
        let accounts = [
            makeAccount(id: "gmail", displayName: "Personal Gmail", address: "alex@gmail.com", color: .blue),
            makeAccount(id: "work", displayName: "Work", address: "alex@studio.example.com", color: .indigo),
        ]

        let eval = ComposeIdentityMatcher.evaluate(
            ComposeIdentityInput(
                currentAccountId: "gmail",
                to: "team@studio.example.com",
                accounts: accounts
            )
        )

        #expect(eval.recommendation?.accountId == "work")
        #expect(eval.recommendation?.displayName == "Work")
        #expect(eval.recommendation?.emailAddress == "alex@studio.example.com")
        #expect(eval.recommendation?.matchedDomain == "studio.example.com")
        #expect(eval.recommendation?.matchedRecipientCount == 1)
        #expect(eval.audience == nil)
        #expect(eval.dismissKey != nil)
    }

    @Test("Parses RFC 5322 quoted display names across To/Cc/Bcc and deduplicates case-insensitively")
    func rfc5322ExtractionAndDeduplication() {
        let accounts = [
            makeAccount(id: "gmail", displayName: "Gmail", address: "alex@gmail.com"),
            makeAccount(id: "work", displayName: "Work", address: "alex@studio.example.com"),
        ]

        let eval = ComposeIdentityMatcher.evaluate(
            ComposeIdentityInput(
                currentAccountId: "gmail",
                to: #""Doe, Jane" <JANE@Studio.Example.Com>; team@studio.example.com"#,
                cc: "Jane <jane@studio.example.com>, Bob <bob@partner.org>",
                bcc: "Ops <ops@studio.example.com>; invalid-token",
                accounts: accounts
            )
        )

        #expect(eval.recipientAddresses == [
            "jane@studio.example.com",
            "team@studio.example.com",
            "bob@partner.org",
            "ops@studio.example.com",
        ])
        #expect(eval.recipientDomains == ["partner.org", "studio.example.com"])
        #expect(eval.recommendation?.accountId == "work")
        #expect(eval.recommendation?.matchedRecipientCount == 3)
    }

    @Test("Tie-breaks recommendation by matched recipient count then account order")
    func tieBreakingByCountThenAccountOrder() {
        let acctWork = makeAccount(id: "work", displayName: "Work", address: "alex@studio.example.com")
        let acctClient = makeAccount(id: "client", displayName: "Client", address: "alex@client.io")
        let acctGmail = makeAccount(id: "gmail", displayName: "Gmail", address: "alex@gmail.com")

        // Higher recipient count wins regardless of account order
        let countWins = ComposeIdentityMatcher.evaluate(
            ComposeIdentityInput(
                currentAccountId: "gmail",
                to: "one@studio.example.com, a@client.io, b@client.io",
                accounts: [acctGmail, acctWork, acctClient]
            )
        )
        #expect(countWins.recommendation?.accountId == "client")
        #expect(countWins.recommendation?.matchedRecipientCount == 2)

        // Equal recipient count breaks tie by earlier account order
        let orderWins = ComposeIdentityMatcher.evaluate(
            ComposeIdentityInput(
                currentAccountId: "gmail",
                to: "a@client.io, b@studio.example.com",
                accounts: [acctGmail, acctWork, acctClient]
            )
        )
        #expect(orderWins.recommendation?.accountId == "work")
        #expect(orderWins.recommendation?.matchedRecipientCount == 1)
    }

    @Test("Ignores disabled candidate accounts")
    func ignoresDisabledAccounts() {
        let accounts = [
            makeAccount(id: "gmail", displayName: "Gmail", address: "alex@gmail.com"),
            makeAccount(id: "work", displayName: "Work", address: "alex@studio.example.com", enabled: false),
        ]

        let eval = ComposeIdentityMatcher.evaluate(
            ComposeIdentityInput(
                currentAccountId: "gmail",
                to: "team@studio.example.com",
                accounts: accounts
            )
        )

        #expect(eval.recommendation == nil)
        #expect(eval.dismissKey == nil)
    }

    @Test("Suppresses switch recommendation when current From already matches a corporate recipient domain")
    func noRecommendationWhenCurrentFromAlreadyMatches() {
        let accounts = [
            makeAccount(id: "work", displayName: "Work", address: "alex@studio.example.com"),
            makeAccount(id: "partner", displayName: "Partner", address: "alex@partner.org"),
        ]

        let eval = ComposeIdentityMatcher.evaluate(
            ComposeIdentityInput(
                currentAccountId: "work",
                to: "colleague@studio.example.com, vendor@partner.org",
                accounts: accounts
            )
        )

        #expect(eval.recommendation == nil)
        #expect(eval.dismissKey == nil)
        #expect(eval.audience?.internalDomain == "studio.example.com")
        #expect(eval.audience?.internalCount == 1)
        #expect(eval.audience?.externalCount == 1)
        #expect(eval.audience?.externalDomains == ["partner.org"])
    }

    @Test("Stays completely silent for freemail-to-freemail emails")
    func freemailToFreemailSilence() {
        let accounts = [
            makeAccount(id: "gmail", displayName: "Gmail", address: "alex@gmail.com"),
            makeAccount(id: "icloud", displayName: "iCloud", address: "alex@icloud.com"),
            makeAccount(id: "work", displayName: "Work", address: "alex@studio.example.com"),
        ]

        let recipients = [
            "friend@gmail.com",
            "alt@googlemail.com",
            "family@icloud.com",
            "legacy@me.com",
            "desk@outlook.com",
            "chat@hotmail.com",
            "xbox@live.com",
            "news@yahoo.com",
            "dev@qq.com",
            "mail@163.com",
            "net@126.com",
            "sec@proton.me",
            "pgp@protonmail.com",
            "fm@fastmail.com",
        ].joined(separator: ", ")

        let eval = ComposeIdentityMatcher.evaluate(
            ComposeIdentityInput(
                currentAccountId: "gmail",
                to: recipients,
                accounts: accounts
            )
        )

        #expect(eval.recommendation == nil)
        #expect(eval.audience == nil)
        #expect(eval.dismissKey == nil)
    }

    @Test("Corporate internal-only email produces no external audience warning")
    func corporateInternalOnlySilence() {
        let accounts = [
            makeAccount(id: "work", displayName: "Work", address: "alex@studio.example.com"),
        ]

        let eval = ComposeIdentityMatcher.evaluate(
            ComposeIdentityInput(
                currentAccountId: "work",
                to: "alice@studio.example.com",
                cc: "bob@studio.example.com",
                accounts: accounts
            )
        )

        #expect(eval.recommendation == nil)
        #expect(eval.audience == nil)
    }

    @Test("Computes corporate external audience breakdown with sorted unique external domains")
    func corporateExternalAudienceBreakdown() {
        let accounts = [
            makeAccount(id: "work", displayName: "Work", address: "alex@studio.example.com"),
        ]

        let eval = ComposeIdentityMatcher.evaluate(
            ComposeIdentityInput(
                currentAccountId: "work",
                to: "team@studio.example.com, alice@zeta.io, bob@acme.com",
                cc: "carol@acme.com",
                bcc: "dave@gmail.com",
                accounts: accounts
            )
        )

        #expect(eval.recommendation == nil)
        let audience = try! #require(eval.audience)
        #expect(audience.internalDomain == "studio.example.com")
        #expect(audience.internalCount == 1)
        #expect(audience.externalCount == 4)
        #expect(audience.externalDomains == ["acme.com", "gmail.com", "zeta.io"])
        #expect(audience.recipientCount(forExternalDomain: "acme.com") == 2)
        #expect(audience.recipientCount(forExternalDomain: "zeta.io") == 1)
    }

    @Test("Dismiss key is deterministic, order-independent on domains, and sensitive to From/domain changes")
    func dismissKeyStabilityAndSensitivity() {
        let accounts = [
            makeAccount(id: "gmail", displayName: "Gmail", address: "alex@gmail.com"),
            makeAccount(id: "icloud", displayName: "iCloud", address: "alex@icloud.com"),
            makeAccount(id: "work", displayName: "Work", address: "alex@studio.example.com"),
        ]

        let eval1 = ComposeIdentityMatcher.evaluate(
            ComposeIdentityInput(
                currentAccountId: "gmail",
                to: "b@partner.org, a@studio.example.com",
                accounts: accounts
            )
        )
        let eval2 = ComposeIdentityMatcher.evaluate(
            ComposeIdentityInput(
                currentAccountId: "gmail",
                to: "a@studio.example.com",
                cc: "c@studio.example.com, b@partner.org",
                accounts: accounts
            )
        )
        let evalDifferentFrom = ComposeIdentityMatcher.evaluate(
            ComposeIdentityInput(
                currentAccountId: "icloud",
                to: "a@studio.example.com, b@partner.org",
                accounts: accounts
            )
        )
        let evalAddedDomain = ComposeIdentityMatcher.evaluate(
            ComposeIdentityInput(
                currentAccountId: "gmail",
                to: "a@studio.example.com, b@partner.org, d@other.dev",
                accounts: accounts
            )
        )

        #expect(eval1.dismissKey != nil)
        #expect(eval1.dismissKey == eval2.dismissKey)
        #expect(eval1.dismissKey != evalDifferentFrom.dismissKey)
        #expect(eval1.dismissKey != evalAddedDomain.dismissKey)
    }

    @Test("Handles empty inputs and falls back to first account when currentAccountId is empty")
    func emptyAndFallbackInputs() {
        let accounts = [
            makeAccount(id: "gmail", displayName: "Gmail", address: "alex@gmail.com"),
            makeAccount(id: "work", displayName: "Work", address: "alex@studio.example.com"),
        ]

        let emptyRecipients = ComposeIdentityMatcher.evaluate(
            ComposeIdentityInput(currentAccountId: "gmail", to: "   ", accounts: accounts)
        )
        #expect(emptyRecipients.recipientAddresses.isEmpty)
        #expect(emptyRecipients.recommendation == nil)
        #expect(emptyRecipients.audience == nil)
        #expect(emptyRecipients.dismissKey == nil)

        let emptyAccounts = ComposeIdentityMatcher.evaluate(
            ComposeIdentityInput(currentAccountId: "gmail", to: "team@studio.example.com", accounts: [])
        )
        #expect(emptyAccounts.recommendation == nil)
        #expect(emptyAccounts.audience == nil)

        let emptyCurrentId = ComposeIdentityMatcher.evaluate(
            ComposeIdentityInput(currentAccountId: "", to: "team@studio.example.com", accounts: accounts)
        )
        #expect(emptyCurrentId.currentAccount?.id == "gmail")
        #expect(emptyCurrentId.recommendation?.accountId == "work")
    }

    @Test("ComposeIdentityMatcherL10n has 100% EN and ZH-Hans key and format-placeholder parity")
    func l10nParityAndFormatting() {
        let enKeys = Set(ComposeIdentityMatcherL10n.enTable.keys)
        let zhKeys = Set(ComposeIdentityMatcherL10n.zhHansTable.keys)

        #expect(!enKeys.isEmpty)
        #expect(enKeys == zhKeys)
        #expect(ComposeIdentityMatcherL10n.allKeys == enKeys)

        for key in enKeys.sorted() {
            let enVal = ComposeIdentityMatcherL10n.enTable[key] ?? ""
            let zhVal = ComposeIdentityMatcherL10n.zhHansTable[key] ?? ""
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(extractFormatSpecifiers(enVal) == extractFormatSpecifiers(zhVal))
        }

        let promptEn = ComposeIdentityMatcherL10n.format(
            "compose.identity.banner.prompt",
            localeCode: "en",
            "studio.example.com",
            "Work"
        )
        let promptZh = ComposeIdentityMatcherL10n.format(
            "compose.identity.banner.prompt",
            localeCode: "zh-Hans",
            "studio.example.com",
            "Work"
        )
        #expect(promptEn.contains("@studio.example.com"))
        #expect(promptEn.contains("Work"))
        #expect(promptZh.contains("@studio.example.com"))
        #expect(promptZh.contains("Work"))
        #expect(promptEn != promptZh)

        let breakdown = AudienceDomainBreakdown(
            internalDomain: "studio.example.com",
            internalCount: 1,
            externalCount: 2,
            internalRecipients: ["a@studio.example.com"],
            externalRecipients: ["b@acme.com", "c@partner.org"],
            externalDomains: ["acme.com", "partner.org"]
        )
        let pillEn = ComposeIdentityMatcherL10n.audiencePillLabel(breakdown, localeCode: "en")
        let pillZh = ComposeIdentityMatcherL10n.audiencePillLabel(breakdown, localeCode: "zh-Hans")
        #expect(pillEn.contains("1"))
        #expect(pillEn.contains("2"))
        #expect(pillZh.contains("1"))
        #expect(pillZh.contains("2"))
        #expect(pillEn != pillZh)
    }

    private func extractFormatSpecifiers(_ template: String) -> [String] {
        let pattern = #"%([0-9]+\$)?(lld|ld|d|@|f)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(template.startIndex..<template.endIndex, in: template)
        return regex.matches(in: template, range: range).compactMap { match in
            Range(match.range, in: template).map { String(template[$0]) }
        }
    }
}
