import PlumeModels
import PlumeProductivityKit
import Testing

@Suite("Risk-aware reply chips")
struct RiskAwareReplyChipTests {
    @Test(arguments: [
        MessageSecurityReport(riskLevel: .caution),
        MessageSecurityReport(riskLevel: .high),
        MessageSecurityReport(riskLevel: .caution, appliedPolicy: .trusted),
        MessageSecurityReport(riskLevel: .high, appliedPolicy: .trusted),
        MessageSecurityReport(riskLevel: .none, appliedPolicy: .suspicious),
        MessageSecurityReport(riskLevel: .caution, appliedPolicy: .suspicious),
        MessageSecurityReport(riskLevel: .high, appliedPolicy: .suspicious),
        MessageSecurityReport(riskLevel: .none, appliedPolicy: .blocked),
        MessageSecurityReport(riskLevel: .caution, appliedPolicy: .blocked),
        MessageSecurityReport(riskLevel: .high, appliedPolicy: .blocked),
    ])
    func suppressesSuggestionsForRiskOrRestrictivePolicy(report: MessageSecurityReport) {
        let detail = makeDetail(security: report)
        let chips = SmartReplyChipEngine.suggestions(for: detail, selfEmail: nil, fallbackLocaleCode: "en")

        #expect(chips.isEmpty)
    }

    @Test(arguments: [
        MessageSecurityReport.empty,
        MessageSecurityReport(riskLevel: .none, appliedPolicy: .trusted),
    ])
    func keepsSuggestionsWhenNoRiskOrRestrictivePolicyIsReported(report: MessageSecurityReport) {
        let detail = makeDetail(security: report)
        let chips = SmartReplyChipEngine.suggestions(for: detail, selfEmail: nil, fallbackLocaleCode: "en")

        #expect(chips.count == 3)
    }

    private func makeDetail(security: MessageSecurityReport) -> MessageDetail {
        let body = "Could you confirm the meeting time?"
        let summary = MessageSummary(
            id: "work:INBOX:1",
            accountId: "work",
            folderPath: "INBOX",
            uid: 1,
            threadId: "t1",
            subject: "Project sync",
            from: EmailAddress(name: "Alex Chen", address: "alex@example.com"),
            to: [EmailAddress(name: "Jiabin", address: "jiabin@example.com")],
            dateTs: 1_767_100_000,
            snippet: body,
            isRead: true,
            isStarred: false,
            isDraft: false,
            hasAttachments: false,
            needsReply: false
        )
        return MessageDetail(summary: summary, cc: [], textBody: body, security: security)
    }
}
