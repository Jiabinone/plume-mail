import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// instant context-aware Smart Reply Chips in the Quick Reply Bar.
public enum SmartReplyChipsL10n: Sendable {
    public static let enTable: [String: String] = [
        "quick_reply.smart_chips.accessibility_group": "Suggested quick replies",
        "quick_reply.smart_chips.insert_hint": "Click to fill quick reply",

        // Calendar Invite
        "quick_reply.smart_chips.calendar_invite.1.label": "I'll be there",
        "quick_reply.smart_chips.calendar_invite.1.body": "Sounds good — I'll be there. Thanks for the invite!",
        "quick_reply.smart_chips.calendar_invite.2.label": "Might join late",
        "quick_reply.smart_chips.calendar_invite.2.body": "Thanks for the invite! I may join a few minutes late.",
        "quick_reply.smart_chips.calendar_invite.3.label": "Propose another time",
        "quick_reply.smart_chips.calendar_invite.3.body": "Thanks for setting this up. I have a conflict at that time — could we move it to another slot?",

        // Scheduling
        "quick_reply.smart_chips.scheduling.1.label": "That time works",
        "quick_reply.smart_chips.scheduling.1.body": "That time works great for me. Let's lock it in!",
        "quick_reply.smart_chips.scheduling.2.label": "Share other slots",
        "quick_reply.smart_chips.scheduling.2.body": "Could we look at a couple of alternative times? Let me know what else works on your end.",
        "quick_reply.smart_chips.scheduling.3.label": "Check & confirm",
        "quick_reply.smart_chips.scheduling.3.body": "Let me check my calendar and confirm with you shortly.",

        // Document Review
        "quick_reply.smart_chips.document_review.1.label": "Will review today",
        "quick_reply.smart_chips.document_review.1.body": "Thanks for sharing! I'll review this and follow up with feedback today.",
        "quick_reply.smart_chips.document_review.2.label": "Looks good to me",
        "quick_reply.smart_chips.document_review.2.body": "Thanks for sending this over — everything looks good on my end.",
        "quick_reply.smart_chips.document_review.3.label": "Need more time",
        "quick_reply.smart_chips.document_review.3.body": "Got it, thanks! I need a bit more time to go through the details and will circle back soon.",

        // Question or Approval
        "quick_reply.smart_chips.question_or_approval.1.label": "Confirmed, go ahead",
        "quick_reply.smart_chips.question_or_approval.1.body": "Confirmed — looks good to proceed!",
        "quick_reply.smart_chips.question_or_approval.2.label": "Checking & will reply",
        "quick_reply.smart_chips.question_or_approval.2.body": "Thanks for reaching out — I'm checking on this now and will follow up shortly.",
        "quick_reply.smart_chips.question_or_approval.3.label": "Let's discuss details",
        "quick_reply.smart_chips.question_or_approval.3.body": "Thanks for flagging this. Let's sync briefly on a couple of details before finalizing.",

        // General Follow-Up
        "quick_reply.smart_chips.general_follow_up.1.label": "Got it, thanks!",
        "quick_reply.smart_chips.general_follow_up.1.body": "Got it, thank you for the update!",
        "quick_reply.smart_chips.general_follow_up.2.label": "Will follow up",
        "quick_reply.smart_chips.general_follow_up.2.body": "Thanks for the note! I'll follow up with you soon.",
        "quick_reply.smart_chips.general_follow_up.3.label": "Sounds good",
        "quick_reply.smart_chips.general_follow_up.3.body": "Sounds good to me — thanks!",
    ]

    public static let zhHansTable: [String: String] = [
        "quick_reply.smart_chips.accessibility_group": "智能快捷回复建议",
        "quick_reply.smart_chips.insert_hint": "点击即可填入快速回复框",

        // Calendar Invite
        "quick_reply.smart_chips.calendar_invite.1.label": "准时参加",
        "quick_reply.smart_chips.calendar_invite.1.body": "好的，我会准时参加，谢谢邀请！",
        "quick_reply.smart_chips.calendar_invite.2.label": "可能会晚几分钟",
        "quick_reply.smart_chips.calendar_invite.2.body": "收到邀请！我可能会晚几分钟加入，会尽快赶上。",
        "quick_reply.smart_chips.calendar_invite.3.label": "另约时间",
        "quick_reply.smart_chips.calendar_invite.3.body": "感谢安排！不过这个时间我刚好有冲突，方便改到其他时段吗？",

        // Scheduling
        "quick_reply.smart_chips.scheduling.1.label": "这个时间可以",
        "quick_reply.smart_chips.scheduling.1.body": "这个时间对我很合适，就这么定吧！",
        "quick_reply.smart_chips.scheduling.2.label": "换个时间看看",
        "quick_reply.smart_chips.scheduling.2.body": "方便看下其他备选时间吗？你看哪几个时段合适？",
        "quick_reply.smart_chips.scheduling.3.label": "核对日程后回复",
        "quick_reply.smart_chips.scheduling.3.body": "我核对一下日程，稍后很快回复你。",

        // Document Review
        "quick_reply.smart_chips.document_review.1.label": "收到，今天内审阅",
        "quick_reply.smart_chips.document_review.1.body": "收到！我今天内仔细审阅后给你反馈。",
        "quick_reply.smart_chips.document_review.2.label": "整体没问题",
        "quick_reply.smart_chips.document_review.2.body": "看过了，整体方案和细节都没问题，可以推进。",
        "quick_reply.smart_chips.document_review.3.label": "需要时间细看",
        "quick_reply.smart_chips.document_review.3.body": "已收到！我需要一点时间仔细看下细节，看完尽快回复你。",

        // Question or Approval
        "quick_reply.smart_chips.question_or_approval.1.label": "确认同意，请推进",
        "quick_reply.smart_chips.question_or_approval.1.body": "确认没问题，同意按这个方案推进！",
        "quick_reply.smart_chips.question_or_approval.2.label": "确认后尽快回复",
        "quick_reply.smart_chips.question_or_approval.2.body": "收到你的消息，我确认一下细节后马上回复你。",
        "quick_reply.smart_chips.question_or_approval.3.label": "聊聊细节再定",
        "quick_reply.smart_chips.question_or_approval.3.body": "收到，这几个细节我们简单对齐一下再敲定吧。",

        // General Follow-Up
        "quick_reply.smart_chips.general_follow_up.1.label": "收到，谢谢！",
        "quick_reply.smart_chips.general_follow_up.1.body": "收到，感谢同步！",
        "quick_reply.smart_chips.general_follow_up.2.label": "收到，稍后跟进",
        "quick_reply.smart_chips.general_follow_up.2.body": "谢谢告知，我稍后跟进处理并回复你。",
        "quick_reply.smart_chips.general_follow_up.3.label": "好的，没问题",
        "quick_reply.smart_chips.general_follow_up.3.body": "好的，没问题，谢谢！",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }
}
