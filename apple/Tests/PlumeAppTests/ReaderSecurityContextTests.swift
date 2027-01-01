import AppKit
import PlumeAppCore
import PlumeModels
import SwiftUI
import Testing
@testable import PlumeApp

@Suite("阅读器安全上下文")
struct ReaderSecurityContextTests {
    @Test func highRiskAndTrustPolicyAreBothAnnounced() {
        let context = ReaderSecurityContext(
            report: MessageSecurityReport(
                riskLevel: .high, appliedPolicy: .trusted, policyDomain: "example.com"
            ),
            localeCode: "en"
        )

        #expect(context.shieldTitle == "Security Shield")
        #expect(context.shieldValue == "High Phishing or Spoofing Risk · Policy: Trusted (example.com)")
        #expect(context.shieldHelp == "Security Shield\nHigh Phishing or Spoofing Risk\nPolicy: Trusted (example.com)")
    }

    @Test func cautionUsesLocalizedWarningAndPolicy() {
        let context = ReaderSecurityContext(
            report: MessageSecurityReport(
                riskLevel: .caution, appliedPolicy: .suspicious, policyDomain: "example.com"
            ),
            localeCode: "zh-Hans"
        )

        #expect(context.shieldTitle == "安全护盾")
        #expect(context.shieldValue == "请注意核实此发件人 · 策略：可疑（example.com）")
        #expect(context.shieldHelp == "安全护盾\n请注意核实此发件人\n策略：可疑（example.com）")
    }

    @Test func missingRiskOnlyAnnouncesInformationThatExists() {
        let empty = ReaderSecurityContext(report: .empty, localeCode: "en")
        #expect(empty.shieldValue.isEmpty)
        #expect(empty.shieldHelp == "Security Shield")

        let policyOnly = ReaderSecurityContext(
            report: MessageSecurityReport(appliedPolicy: .blocked, policyDomain: "example.com"),
            localeCode: "en"
        )
        #expect(policyOnly.shieldValue == "Policy: Blocked (example.com)")
    }

    @Test(arguments: ["en", "zh-Hans"])
    @MainActor func warningWithPolicyAndAllAuthenticationResultsWrapsAtNarrowWidth(locale: String) {
        var report = MessageSecurityReport(
            riskLevel: .high,
            appliedPolicy: .suspicious,
            policyDomain: "billing-notifications.customer-portal-verification.example.com"
        )
        let policyOnly = bannerSize(report: report, locale: locale, width: 175)
        report.auth = EmailAuthResults(spf: .pass, dkim: .fail, dmarc: .softfail)
        let narrow = bannerSize(report: report, locale: locale, width: 175)
        let wide = bannerSize(report: report, locale: locale, width: 600)

        #expect(narrow.height > policyOnly.height + 25)
        #expect(narrow.height > wide.height + 20)
    }

    @Test(arguments: ["en", "zh-Hans"])
    @MainActor func severalWarningsStillLeaveRoomForTheSenderAndBody(locale: String) {
        let reasons: [SecuritySignalKind] = [
            .dmarcFail, .spfFail, .dkimFail, .displayNameSpoof, .replyToMismatch,
            .punycodeOrHomograph, .mismatchedLinks
        ]
        let report = MessageSecurityReport(
            auth: EmailAuthResults(spf: .fail, dkim: .fail, dmarc: .fail),
            replyTo: "billing@unrelated.example", riskLevel: .high,
            signals: reasons.map { SecuritySignal(kind: $0, severity: .high, detail: "demo.example") }
        )
        let size = bannerSize(report: report, locale: locale, width: 386)
        #expect(size.height <= 190)
        #expect(size.height > 60)
    }

    @Test func onlyAnExactFailureBadgeCanReplaceARepeatedReason() {
        let auth = EmailAuthResults(spf: .softfail, dkim: .fail, dmarc: .none)
        #expect(ReaderSecurityContext.isShownByAuthentication(.dkimFail, auth: auth))
        #expect(!ReaderSecurityContext.isShownByAuthentication(.spfFail, auth: auth))
        #expect(!ReaderSecurityContext.isShownByAuthentication(.dmarcFail, auth: auth))
        #expect(!ReaderSecurityContext.isShownByAuthentication(.displayNameSpoof, auth: auth))
        for reason in SecuritySignalKind.allCases {
            let en = ReaderSecurityContext.reason(reason, localeCode: "en")
            let zh = ReaderSecurityContext.reason(reason, localeCode: "zh-Hans")
            #expect(!en.isEmpty && !zh.isEmpty && en != zh)
        }
    }

    @MainActor
    private func bannerSize(report: MessageSecurityReport, locale: String, width: CGFloat) -> CGSize {
        let summary = MessageSummary(
            id: "security-context", accountId: "demo", folderPath: "INBOX", uid: 1,
            messageIdHeader: "<security-context@example.com>", threadId: "security-context",
            subject: "Payment request",
            from: EmailAddress(name: "Billing", address: "billing@example.com"),
            to: [], dateTs: 1_735_276_800, snippet: "",
            isRead: false, isStarred: false, isDraft: false, hasAttachments: false, needsReply: false
        )
        let detail = MessageDetail(
            summary: summary, cc: [], inReplyTo: nil, references: [],
            textBody: "", htmlBody: nil, security: report
        )
        let store = AppStore()
        store.launchLanguageOverride = AppLanguage.from(code: locale)
        let banner = MessageDetailView(store: store).securityWarningBanner(detail).frame(width: width)
        let host = NSHostingView(rootView: banner)
        host.layoutSubtreeIfNeeded()
        return host.fittingSize
    }
}
