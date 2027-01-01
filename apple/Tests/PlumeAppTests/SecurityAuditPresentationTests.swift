import PlumeModels
import PlumePrivacyUI
import Testing

struct SecurityAuditPresentationTests {
    @Test func highRiskCountRefersToMessagesInsteadOfFindings() {
        #expect(SecurityAuditL10n.highRiskMailCount(1, localeCode: "en") == "1 high-risk email")
        #expect(SecurityAuditL10n.highRiskMailCount(3, localeCode: "en") == "3 high-risk emails")
        #expect(SecurityAuditL10n.highRiskMailCount(1, localeCode: "zh-Hans") == "高危邮件 1 封")
    }

    @Test func groupsSameMessageAndKeepsEveryFindingInOrder() throws {
        let dmarc = finding(category: "dmarc_fail", detail: "DMARC rejected the sender.")
        let spf = finding(.medium, category: "spf_fail", detail: "SPF rejected the sending host.")
        let dkim = finding(.medium, category: "dkim_fail", detail: "DKIM verification failed.")

        let presentation = SecurityAuditPresentation(report: report([dmarc, spf, dkim]), severity: nil)
        #expect(presentation.groups.count == 1)
        let group = try #require(presentation.groups.first)
        #expect(group.subject == "Account notice")
        #expect(group.openMessageID == "mail-1")
        #expect(group.findings == [dmarc, spf, dkim])
        #expect(presentation.findingCount == 3)
        #expect(presentation.identifiedMessageCount == 1)
    }

    @Test func missingMessageIDsStaySeparateAndCannotOpen() {
        let findings = [
            finding(category: "dmarc_fail", messageID: nil),
            finding(category: "spf_fail", messageID: " \n "),
            finding(category: "dkim_fail", messageID: nil),
        ]

        let presentation = SecurityAuditPresentation(report: report(findings), severity: nil)
        #expect(presentation.groups.map(\.findings) == findings.map { [$0] })
        #expect(presentation.groups.allSatisfy { $0.openMessageID == nil })
        #expect(presentation.identifiedMessageCount == 0)
        #expect(Set(presentation.groups.map(\.id)).count == 3)
    }

    @Test func conflictingMetadataKeepsIndependentActionsAndFirstAppearanceOrder() {
        let initial = finding(category: "dmarc_fail")
        let domainConflict = finding(category: "spf_fail", domain: "other.example")
        let senderConflict = finding(category: "dkim_fail", sender: "other@sender.example")
        let subjectConflict = finding(category: "domain_blocked", subject: "Other notice")
        let missingSender = finding(category: "high_risk_message", sender: "")
        let missingSenderAgain = finding(category: "domain_suspicious", sender: "")
        let otherMessage = finding(category: "spf_fail", messageID: "mail-2")
        let matching = finding(.medium, category: "reply_to_mismatch")

        let presentation = SecurityAuditPresentation(
            report: report([
                initial, domainConflict, senderConflict, subjectConflict, missingSender,
                missingSenderAgain, otherMessage, matching,
            ]),
            severity: nil
        )
        #expect(presentation.groups.map(\.findings) == [
            [initial, matching], [domainConflict], [senderConflict], [subjectConflict],
            [missingSender], [missingSenderAgain], [otherMessage],
        ])
        #expect(presentation.groups.map(\.remediationDomain) == [
            "sender.example", "other.example", "sender.example", "sender.example",
            "sender.example", "sender.example", "sender.example",
        ])
        #expect(presentation.groups.map { $0.isRemediationBusy(in: ["other.example"]) } == [
            false, true, false, false, false, false, false,
        ])
        #expect(presentation.groups.last?.openMessageID == "mail-2")
        #expect(presentation.identifiedMessageCount == 2)
    }

    @Test func unresolvedDomainsKeepSeparateFindingsWithoutPolicyTargets() {
        let first = finding(category: "dmarc_fail", sender: "", domain: nil)
        let second = finding(category: "spf_fail", sender: "", domain: nil)
        let presentation = SecurityAuditPresentation(report: report([first, second]), severity: nil)

        #expect(presentation.groups.map(\.findings) == [[first], [second]])
        #expect(presentation.groups.allSatisfy { $0.remediationDomain == nil })
        #expect(presentation.groups.allSatisfy { !$0.isRemediationBusy(in: ["sender.example"]) })
        #expect(presentation.groups.allSatisfy { $0.openMessageID == "mail-1" })
    }

    @Test func filtersFindingsBeforeGroupingAndCountsVisibleMessagesSeparately() {
        let dmarc = finding(category: "dmarc_fail")
        let punycode = finding(category: "punycode_homograph")
        let spf = finding(.medium, category: "spf_fail")
        let other = finding(.medium, category: "dkim_fail", messageID: "mail-2")
        let audit = report([dmarc, punycode, spf, other])

        let high = SecurityAuditPresentation(report: audit, severity: .high)
        #expect(high.groups.map(\.findings) == [[dmarc, punycode]])
        #expect(high.findingCount == 2)
        #expect(high.identifiedMessageCount == 1)

        let medium = SecurityAuditPresentation(report: audit, severity: .medium)
        #expect(medium.groups.map(\.findings) == [[spf], [other]])
        #expect(medium.findingCount == 2)
        #expect(medium.identifiedMessageCount == 2)

        let low = SecurityAuditPresentation(report: audit, severity: .low)
        #expect(low.groups.isEmpty)
        #expect(low.findingCount == 0)
        #expect(low.identifiedMessageCount == 0)
    }

    private func finding(
        _ severity: SecurityAuditSeverity = .high,
        category: String,
        messageID: String? = "mail-1",
        sender: String = "alert@sender.example",
        domain: String? = "sender.example",
        subject: String? = "Account notice",
        detail: String = "Finding evidence"
    ) -> SecurityAuditFinding {
        SecurityAuditFinding(
            severity: severity, category: category, messageId: messageID,
            subject: subject, senderAddr: sender, domain: domain, detail: detail, dateTs: 100
        )
    }

    private func report(_ findings: [SecurityAuditFinding]) -> SecurityAuditReport {
        SecurityAuditReport(grade: .d, score: 50, generatedAtTs: 100, summary: .empty, findings: findings)
    }
}
