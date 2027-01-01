import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

@Suite("Smart Reply Chips")
struct SmartReplyChipsTests {
    private func makeDetail(
        id: String = "work:INBOX:1",
        folderPath: String = "INBOX",
        subject: String = "Project update",
        fromName: String? = "Alex Chen",
        fromAddress: String = "alex@example.com",
        to: [EmailAddress] = [EmailAddress(name: "Jiabin", address: "jiabin@studio.example.com")],
        textBody: String = "Let me know what you think.",
        snippet: String = "",
        isDraft: Bool = false,
        hasAttachments: Bool = false,
        otpCode: String? = nil,
        category: MailCategory = .primary,
        attachments: [AttachmentMeta] = [],
        calendarInvites: [CalendarInvite] = []
    ) -> MessageDetail {
        let summary = MessageSummary(
            id: id,
            accountId: "work",
            folderPath: folderPath,
            uid: 1,
            threadId: "t1",
            subject: subject,
            from: EmailAddress(name: fromName, address: fromAddress),
            to: to,
            dateTs: 1_767_100_000,
            snippet: snippet.isEmpty ? textBody : snippet,
            isRead: false,
            isStarred: false,
            isDraft: isDraft,
            hasAttachments: hasAttachments || !attachments.isEmpty,
            needsReply: false,
            otpCode: otpCode,
            category: category
        )
        return MessageDetail(
            summary: summary,
            cc: [],
            textBody: textBody,
            attachments: attachments,
            calendarInvites: calendarInvites
        )
    }

    // MARK: - Slice 1: L10n Parity & Suppression

    @Test func smartReplyL10nEnAndZhParity() {
        let enKeys = Set(SmartReplyChipsL10n.enTable.keys)
        let zhKeys = Set(SmartReplyChipsL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(!enKeys.isEmpty)
        #expect(enKeys.contains("quick_reply.smart_chips.accessibility_group"))
        #expect(enKeys.contains("quick_reply.smart_chips.insert_hint"))

        for key in enKeys {
            let enVal = SmartReplyChipsL10n.enTable[key]!
            let zhVal = SmartReplyChipsL10n.zhHansTable[key]!
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty EN for \(key)")
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty ZH for \(key)")
        }
    }

    @Test func suppressesAutomatedOtpNewslettersPromotionsDraftsSentTrashAndSelf() {
        // Automated senders
        for addr in [
            "noreply@github.com",
            "no-reply@accounts.google.com",
            "donotreply@bank.example.com",
            "mailer-daemon@mx.example.com",
            "notifications@linear.app",
        ] {
            let detail = makeDetail(fromName: "System", fromAddress: addr)
            #expect(SmartReplyChipEngine.shouldSuppress(detail: detail, selfEmail: "jiabin@studio.example.com"), "Expected suppress for \(addr)")
        }

        // OTP message
        let otp = makeDetail(fromName: "阿里云安全中心", fromAddress: "security@notice.aliyun.com", otpCode: "739204")
        #expect(SmartReplyChipEngine.shouldSuppress(detail: otp, selfEmail: "jiabin@studio.example.com"))

        // Newsletters & Promotions
        let newsletter = makeDetail(fromName: "Crafting Systems", fromAddress: "editor@craftingsystems.dev", category: .newsletters)
        #expect(SmartReplyChipEngine.shouldSuppress(detail: newsletter, selfEmail: nil))

        let promo = makeDetail(fromName: "Atelier Goods", fromAddress: "deals@ateliergoods.io", category: .promotions)
        #expect(SmartReplyChipEngine.shouldSuppress(detail: promo, selfEmail: nil))

        // Drafts & Sent / Trash folders
        #expect(SmartReplyChipEngine.shouldSuppress(detail: makeDetail(isDraft: true), selfEmail: nil))
        #expect(SmartReplyChipEngine.shouldSuppress(detail: makeDetail(folderPath: "Sent"), selfEmail: nil))
        #expect(SmartReplyChipEngine.shouldSuppress(detail: makeDetail(folderPath: "[Gmail]/Sent Mail"), selfEmail: nil))
        #expect(SmartReplyChipEngine.shouldSuppress(detail: makeDetail(folderPath: "Trash"), selfEmail: nil))
        #expect(SmartReplyChipEngine.shouldSuppress(detail: makeDetail(folderPath: "Deleted Messages"), selfEmail: nil))

        // Self-sent
        let selfSent = makeDetail(fromName: "Jiabin", fromAddress: "JIABIN@studio.example.com")
        #expect(SmartReplyChipEngine.shouldSuppress(detail: selfSent, selfEmail: "jiabin@studio.example.com"))

        // Normal human email and calendar invite are NOT suppressed
        let human = makeDetail(fromName: "Alex Chen", fromAddress: "alex.chen@gmail.com")
        #expect(!SmartReplyChipEngine.shouldSuppress(detail: human, selfEmail: "jiabin@studio.example.com"))

        let calendar = makeDetail(fromName: "Lin Zhiyao (Calendar)", fromAddress: "calendar@calendar.example.com", category: .updates)
        #expect(!SmartReplyChipEngine.shouldSuppress(detail: calendar, selfEmail: "jiabin@studio.example.com"))
    }

    // MARK: - Slice 2: Language Detection

    @Test func detectsEnglishAndChineseLanguages() {
        #expect(SmartReplyChipEngine.detectLanguage(subject: "Project sync", body: "Can we meet tomorrow?") == .en)
        #expect(SmartReplyChipEngine.detectLanguage(subject: "周末徒步确认", body: "周六上午 9 点出发来得及吗？") == .zh)
        #expect(
            SmartReplyChipEngine.detectLanguage(
                subject: "邀请：Q1 产品架构评审会 / Q1 Architecture Review",
                body: "Hi Jiabin, 邀请你参加评审会。"
            ) == .zh
        )
        // Single stray CJK char inside English email stays EN
        #expect(SmartReplyChipEngine.detectLanguage(subject: "Q1 Review", body: "See note 人 from team.") == .en)
        // Pure short CJK reply detects ZH
        #expect(SmartReplyChipEngine.detectLanguage(subject: "", body: "好") == .zh)
    }

    // MARK: - Slice 3: Intent Classification & Chip Suggestions

    @Test func classifiesAllFiveIntentsInPriorityOrder() {
        // 1. Calendar Invite (.ics / CalendarInvite / invite keywords)
        let icsInvite = makeDetail(
            subject: "Team Sync",
            textBody: "Please join.",
            attachments: [
                AttachmentMeta(partId: "0", filename: "invite.ics", contentType: "text/calendar", sizeBytes: 128, contentId: nil, isInline: false)
            ]
        )
        #expect(SmartReplyChipEngine.detectIntent(detail: icsInvite) == .calendarInvite)

        let modelInvite = makeDetail(
            subject: "Weekly Review",
            textBody: "Agenda attached.",
            calendarInvites: [CalendarInvite(uid: "evt-1", summary: "Weekly Review", startRaw: "20260101T100000Z")]
        )
        #expect(SmartReplyChipEngine.detectIntent(detail: modelInvite) == .calendarInvite)

        // 2. Scheduling
        let schedulingZh = makeDetail(
            subject: "周末徒步 + 咖啡路线确认",
            textBody: "周六上午 9 点出发来得及吗？"
        )
        #expect(SmartReplyChipEngine.detectIntent(detail: schedulingZh) == .scheduling)

        let schedulingEn = makeDetail(
            subject: "Coffee next week",
            textBody: "Are you free on Tuesday afternoon, or should we reschedule?"
        )
        #expect(SmartReplyChipEngine.detectIntent(detail: schedulingEn) == .scheduling)

        // 3. Document Review (even if text has a deadline like "今天下午 4 点前确认")
        let docReviewZh = makeDetail(
            subject: "Re: Plume macOS 原生客户端视觉与交互定稿评审",
            textBody: "附件是更新后的图标规范与快捷键对照表，方便的话今天下午 4 点前回复确认一下？",
            attachments: [
                AttachmentMeta(partId: "0", filename: "Checklist.txt", contentType: "text/plain", sizeBytes: 512, contentId: nil, isInline: false)
            ]
        )
        #expect(SmartReplyChipEngine.detectIntent(detail: docReviewZh) == .documentReview)

        let docReviewEn = makeDetail(
            subject: "Q1 Renewal Quote",
            textBody: "Please review the attached invoice before Friday.",
            hasAttachments: true
        )
        #expect(SmartReplyChipEngine.detectIntent(detail: docReviewEn) == .documentReview)

        // 4. Question or Approval (URL query ? should NOT falsely trigger, real ? should)
        let questionEn = makeDetail(
            subject: "Release checklist",
            textBody: "Could you confirm the target build number?"
        )
        #expect(SmartReplyChipEngine.detectIntent(detail: questionEn) == .questionOrApproval)

        let urlOnlyBody = makeDetail(
            subject: "Notes",
            textBody: "Here is the link https://example.com/page?tab=overview&v=2 for your reference."
        )
        #expect(SmartReplyChipEngine.detectIntent(detail: urlOnlyBody) == .generalFollowUp)

        // 5. General Follow-Up fallback
        let general = makeDetail(
            subject: "Friday deployment complete",
            textBody: "Everything rolled out smoothly with zero errors."
        )
        #expect(SmartReplyChipEngine.detectIntent(detail: general) == .generalFollowUp)
    }

    @Test func generatesThreeDistinctLocalizedChipsAndRespectsSuppression() {
        let suppressed = makeDetail(fromAddress: "noreply@github.com", otpCode: "482910")
        #expect(SmartReplyChipEngine.suggestions(for: suppressed, selfEmail: nil, fallbackLocaleCode: "en").isEmpty)

        let zhDetail = makeDetail(
            subject: "周末徒步 + 咖啡路线确认",
            fromName: "林知遥",
            fromAddress: "zhiyao@studio.example.com",
            textBody: "周六上午 9 点出发来得及吗？"
        )
        let zhChips = SmartReplyChipEngine.suggestions(for: zhDetail, selfEmail: "jiabin@studio.example.com", fallbackLocaleCode: "en")
        #expect(zhChips.count == 3)
        #expect(Set(zhChips.map(\.id)).count == 3)
        #expect(Set(zhChips.map(\.label)).count == 3)
        #expect(Set(zhChips.map(\.body)).count == 3)
        #expect(zhChips.allSatisfy { $0.intent == .scheduling && !$0.icon.isEmpty })
        #expect(zhChips.allSatisfy { $0.body.contains("林知遥") })

        let enDetail = makeDetail(
            subject: "Contract check",
            fromName: "Alex Chen",
            fromAddress: "alex@example.com",
            textBody: "Could you please review the attached contract?",
            hasAttachments: true
        )
        let enChips = SmartReplyChipEngine.suggestions(for: enDetail, selfEmail: "jiabin@studio.example.com", fallbackLocaleCode: "zh-Hans")
        #expect(enChips.count == 3)
        #expect(Set(enChips.map(\.label)).count == 3)
        #expect(enChips.allSatisfy { $0.intent == .documentReview && $0.body.hasPrefix("Hi Alex,") })

        // Empty subject & body falls back to fallbackLocaleCode
        let emptyContent = makeDetail(subject: "", fromName: nil, textBody: "", snippet: "")
        let fallbackZh = SmartReplyChipEngine.suggestions(for: emptyContent, selfEmail: nil, fallbackLocaleCode: "zh-Hans")
        #expect(fallbackZh.count == 3)
        #expect(fallbackZh[0].intent == .generalFollowUp)
        #expect(fallbackZh[0].label == SmartReplyChipsL10n.string("quick_reply.smart_chips.general_follow_up.1.label", localeCode: "zh-Hans"))
    }

    @Test func stripsKnownServiceSuffixesInParenthesesForHumanGreeting() {
        let calOrganizerEn = makeDetail(
            subject: "Invitation: Architecture Review",
            fromName: "Lin Zhiyao (Calendar)",
            fromAddress: "calendar@calendar.example.com",
            textBody: "Please join us for the architecture review."
        )
        let enChips = SmartReplyChipEngine.suggestions(for: calOrganizerEn, selfEmail: nil, fallbackLocaleCode: "en")
        #expect(enChips.count == 3)
        #expect(enChips.allSatisfy { $0.body.hasPrefix("Hi Lin,\n") })

        let feishuOrganizerZh = makeDetail(
            subject: "邀请：Q1 路线评审会",
            fromName: "林知遥（飞书日历）",
            fromAddress: "zhiyao@studio.example.com",
            textBody: "请确认是否参加本次评审会。"
        )
        let zhChips = SmartReplyChipEngine.suggestions(for: feishuOrganizerZh, selfEmail: nil, fallbackLocaleCode: "zh-Hans")
        #expect(zhChips.count == 3)
        #expect(zhChips.allSatisfy { $0.body.hasPrefix("林知遥你好，\n") })

        let viaNotion = makeDetail(
            subject: "Doc feedback",
            fromName: "Alex Chen (via Notion)",
            fromAddress: "alex@example.com",
            textBody: "Could you review the updated spec?"
        )
        let notionChips = SmartReplyChipEngine.suggestions(for: viaNotion, selfEmail: nil, fallbackLocaleCode: "en")
        #expect(notionChips.count == 3)
        #expect(notionChips.allSatisfy { $0.body.hasPrefix("Hi Alex,\n") })

        // Machine / team account with service suffix must still suppress personalized greeting
        let teamAccount = makeDetail(
            subject: "Weekly Standup",
            fromName: "Support Team (Calendar)",
            fromAddress: "calendar@company.example.com",
            textBody: "Meeting invite for weekly standup."
        )
        let teamChips = SmartReplyChipEngine.suggestions(for: teamAccount, selfEmail: nil, fallbackLocaleCode: "en")
        #expect(teamChips.count == 3)
        #expect(teamChips.allSatisfy { !$0.body.hasPrefix("Hi ") })

        // Unknown parenthesized suffix remains conservative (no greeting)
        let unknownParen = makeDetail(
            subject: "Quarterly invoice",
            fromName: "ACME Corp (Billing)",
            fromAddress: "accounts@acme.example.com",
            textBody: "Please review the attached invoice."
        )
        let unknownChips = SmartReplyChipEngine.suggestions(for: unknownParen, selfEmail: nil, fallbackLocaleCode: "en")
        #expect(unknownChips.count == 3)
        #expect(unknownChips.allSatisfy { !$0.body.hasPrefix("Hi ") })
    }
}
