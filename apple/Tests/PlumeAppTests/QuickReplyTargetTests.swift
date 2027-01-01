import Testing
import PlumeModels
import PlumeComposeKit
import PlumeAppCore
@testable import PlumeApp

@Suite("Quick reply target presentation")
struct QuickReplyTargetTests {
    @Test func quickReplyTargetUsesResolvedRecipientsForSentMessages() {
        let detail = makeDetail(
            from: EmailAddress(name: "Jiabin", address: "jiabin@example.com"),
            to: [EmailAddress(name: "Lin Zhiyao", address: "lin@example.com")]
        )
        let plan = QuickReplyHelper.buildPlan(
            detail: detail,
            selfEmail: "jiabin@example.com",
            replyAll: false,
            body: ""
        )

        let presentation = QuickReplyTargetPresentation(plan: plan, security: detail.security)
        #expect(presentation.summary == "Lin Zhiyao")
        #expect(presentation.helperText(toPrefix: "To", ccPrefix: "Cc") == "To: Lin Zhiyao <lin@example.com>")
    }

    @Test func quickReplyTargetIncludesReplyAllAddressesAndCount() {
        let detail = makeDetail(
            from: EmailAddress(name: "Lin", address: "lin@example.com"),
            to: [EmailAddress(name: "Me", address: "jiabin@example.com"), EmailAddress(name: "Sam", address: "sam@example.com")],
            cc: [EmailAddress(name: "Sam", address: "sam.alt@example.com")]
        )
        let plan = QuickReplyHelper.buildPlan(
            detail: detail,
            selfEmail: "jiabin@example.com",
            replyAll: true,
            body: ""
        )

        let presentation = QuickReplyTargetPresentation(plan: plan, security: detail.security)
        #expect(presentation.summary == "Lin +2")
        #expect(presentation.toSummary == "Lin")
        #expect(presentation.ccSummary == "Sam, Sam")
        #expect(presentation.helperText(toPrefix: "To", ccPrefix: "Cc") == "To: Lin <lin@example.com> · Cc: Sam <sam@example.com>, Sam <sam.alt@example.com>")
    }

    @Test func quickReplyTargetOmitsSummaryWhenPlanHasNoRecipients() {
        let detail = makeDetail(from: EmailAddress(name: "", address: ""), to: [])
        let plan = QuickReplyHelper.buildPlan(
            detail: detail,
            selfEmail: nil,
            replyAll: false,
            body: ""
        )

        let presentation = QuickReplyTargetPresentation(plan: plan, security: detail.security)
        #expect(presentation.summary == nil)
        #expect(presentation.helperText(toPrefix: "To", ccPrefix: "Cc") == nil)
    }

    @Test(arguments: [
        MessageSecurityReport(replyTo: "elsewhere@example.org", riskLevel: .high),
        MessageSecurityReport(riskLevel: .caution, appliedPolicy: .trusted),
        MessageSecurityReport(appliedPolicy: .suspicious),
        MessageSecurityReport(appliedPolicy: .blocked),
    ])
    func flaggedRepliesShowTheActualPlanInsteadOfTrustingDisplayNames(report: MessageSecurityReport) {
        let plan = QuickReplyPlan(
            to: [EmailAddress(name: "Billing", address: "notice@real.example")],
            cc: [EmailAddress(name: "Billing", address: "team@other.example")],
            subject: "Invoice"
        )
        let presentation = QuickReplyTargetPresentation(plan: plan, security: report)
        #expect(presentation.summary == "notice@real.example +1")
        #expect(presentation.toSummary == "notice@real.example")
        #expect(presentation.ccSummary == "team@other.example")
        #expect(presentation.helperText(toPrefix: "收件人", ccPrefix: "抄送") ==
            "收件人: notice@real.example · 抄送: team@other.example")
    }

    @Test @MainActor func openingComposeTransfersTheDraftAndOnlyTheChosenRecipients() {
        let detail = makeDetail(
            from: EmailAddress(name: "Lin", address: "lin@example.com"),
            to: [],
            cc: [EmailAddress(name: "Product", address: "product@example.com")]
        )
        let body = "I will review this today."
        for replyAll in [true, false] {
            let store = AppStore()
            store.quickReplyDrafts[detail.summary.id] = body
            store.quickReplyDrafts["other"] = "Keep this draft."
            store.expandQuickReplyToCompose(detail: detail, replyAll: replyAll, body: body)

            #expect(store.composeState.to == "lin@example.com")
            #expect(store.composeState.cc == (replyAll ? "product@example.com" : ""))
            #expect(store.composeState.body.hasPrefix(body))
            #expect(store.quickReplyDrafts[detail.summary.id] == nil)
            #expect(store.quickReplyDrafts["other"] == "Keep this draft.")
        }
    }
}

private func makeDetail(
    from: EmailAddress,
    to: [EmailAddress],
    cc: [EmailAddress] = []
) -> MessageDetail {
    let summary = MessageSummary(
        id: "quick-reply-target-test",
        accountId: "test-account",
        folderPath: "Sent",
        uid: 1,
        threadId: "quick-reply-target-thread",
        subject: "Status",
        from: from,
        to: to,
        dateTs: 0,
        snippet: "",
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false
    )
    return MessageDetail(summary: summary, cc: cc, textBody: "")
}
