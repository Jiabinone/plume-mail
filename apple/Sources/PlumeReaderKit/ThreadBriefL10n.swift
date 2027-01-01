import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// zero-token Thread Decisions, Open Questions & Commitments Brief.
public enum ThreadBriefL10n: Sendable {
    public static let enTable: [String: String] = [
        "thread.brief.trigger.title": "Brief",
        "thread.brief.trigger.help": "Open local thread decisions, open questions, and commitments brief",
        "thread.brief.sheet.title": "Thread Executive Brief",
        "thread.brief.sheet.subtitle": "100% local zero-token extraction across this conversation",
        "thread.brief.sheet.demo_badge": "Demo Sample",
        "thread.brief.sheet.close": "Close",
        "thread.brief.sheet.copy_brief": "Copy Brief",
        "thread.brief.sheet.copied_brief": "Copied",
        "thread.brief.sheet.copy_brief_help": "Copy Markdown executive brief with deep links to clipboard",
        "thread.brief.kpi.messages": "%lld messages",
        "thread.brief.kpi.participants": "%lld people",
        "thread.brief.kpi.span_hours": "%lldh span",
        "thread.brief.kpi.span_under_hour": "<1h span",
        "thread.brief.kpi.ball_in_court": "Latest: %@",
        "thread.brief.tab.overview": "Overview",
        "thread.brief.tab.decisions": "Decisions",
        "thread.brief.tab.questions": "Questions",
        "thread.brief.tab.commitments": "Commitments",
        "thread.brief.section.pulse": "Participant Pulse",
        "thread.brief.section.decisions": "Key Decisions",
        "thread.brief.section.questions": "Questions & Requests",
        "thread.brief.section.commitments": "Commitments & Amounts",
        "thread.brief.section.deadlines": "Deadlines & Milestones",
        "thread.brief.section.amounts": "Amounts & Commercial Terms",
        "thread.brief.section.view_all": "View All (%lld)",
        "thread.brief.questions.filter_all": "All (%lld)",
        "thread.brief.questions.filter_open_only": "Open Only (%lld)",
        "thread.brief.question.status.open": "Open",
        "thread.brief.question.status.answered": "Replied by %@",
        "thread.brief.question.status.answered_generic": "Likely Answered",
        "thread.brief.pulse.last_sender": "Latest Sender",
        "thread.brief.pulse.messages_count": "%lld msgs",
        "thread.brief.pulse.avg_reply_prefix": "Avg reply %@",
        "thread.brief.pulse.no_reply_gap": "Opening turn",
        "thread.brief.duration.minutes": "%lldm",
        "thread.brief.duration.hours": "%lldh",
        "thread.brief.duration.days": "%lldd",
        "thread.brief.item.jump": "Jump to Message",
        "thread.brief.item.copy": "Copy",
        "thread.brief.item.copied": "Copied",
        "thread.brief.empty.overview": "No structured decisions, questions, or commitments detected in this thread yet.",
        "thread.brief.empty.decisions": "No explicit decisions or approvals found in this thread.",
        "thread.brief.empty.questions": "No pending questions or requests detected.",
        "thread.brief.empty.questions_open_only": "All detected questions have subsequent replies from other participants.",
        "thread.brief.empty.commitments": "No explicit deadlines or monetary amounts detected.",
        "thread.brief.md.title": "Thread Executive Brief",
        "thread.brief.md.untitled": "(No Subject)",
        "thread.brief.md.stats": "%lld messages · %lld participants · %lldh span · Latest: %@",
        "thread.brief.md.decisions": "Decisions",
        "thread.brief.md.questions": "Questions",
        "thread.brief.md.deadlines": "Deadlines",
        "thread.brief.md.amounts": "Amounts",
        "thread.brief.md.participants": "Participant Pulse",
        "thread.brief.md.answered_note": "replied by %@",
        "thread.brief.md.open_note": "open",
        "thread.brief.md.none": "_None detected_",
    ]

    public static let zhHansTable: [String: String] = [
        "thread.brief.trigger.title": "简报",
        "thread.brief.trigger.help": "打开本地会话决策、待定问题与承诺简报",
        "thread.brief.sheet.title": "会话决策与问题简报",
        "thread.brief.sheet.subtitle": "100% 本地零 Token 提取，汇总当前邮件往来关键结论",
        "thread.brief.sheet.demo_badge": "演示样本",
        "thread.brief.sheet.close": "关闭",
        "thread.brief.sheet.copy_brief": "复制纪要",
        "thread.brief.sheet.copied_brief": "已复制",
        "thread.brief.sheet.copy_brief_help": "复制含邮件深度链接的 Markdown 决策纪要",
        "thread.brief.kpi.messages": "%lld 封邮件",
        "thread.brief.kpi.participants": "%lld 位参与者",
        "thread.brief.kpi.span_hours": "跨度 %lld 小时",
        "thread.brief.kpi.span_under_hour": "跨度 <1 小时",
        "thread.brief.kpi.ball_in_court": "最新发言: %@",
        "thread.brief.tab.overview": "概览",
        "thread.brief.tab.decisions": "决策",
        "thread.brief.tab.questions": "问题",
        "thread.brief.tab.commitments": "承诺与金额",
        "thread.brief.section.pulse": "参与者脉搏",
        "thread.brief.section.decisions": "已敲定决策",
        "thread.brief.section.questions": "待定问题与请求",
        "thread.brief.section.commitments": "承诺与金额",
        "thread.brief.section.deadlines": "截止日期与节点",
        "thread.brief.section.amounts": "金额与商务数字",
        "thread.brief.section.view_all": "查看全部 (%lld)",
        "thread.brief.questions.filter_all": "全部 (%lld)",
        "thread.brief.questions.filter_open_only": "仅待答 (%lld)",
        "thread.brief.question.status.open": "待答复",
        "thread.brief.question.status.answered": "%@ 已后续回复",
        "thread.brief.question.status.answered_generic": "可能已答复",
        "thread.brief.pulse.last_sender": "最新发言",
        "thread.brief.pulse.messages_count": "%lld 封",
        "thread.brief.pulse.avg_reply_prefix": "均复 %@",
        "thread.brief.pulse.no_reply_gap": "发起首封",
        "thread.brief.duration.minutes": "%lld 分钟",
        "thread.brief.duration.hours": "%lld 小时",
        "thread.brief.duration.days": "%lld 天",
        "thread.brief.item.jump": "跳转原邮件",
        "thread.brief.item.copy": "复制",
        "thread.brief.item.copied": "已复制",
        "thread.brief.empty.overview": "当前会话暂未识别到明确的决策、问题或承诺信息。",
        "thread.brief.empty.decisions": "当前会话未检测到明确的拍板或确认结论。",
        "thread.brief.empty.questions": "当前会话未检测到待定问题或请求。",
        "thread.brief.empty.questions_open_only": "所有识别到的问题均已有其他参与者后续回复。",
        "thread.brief.empty.commitments": "当前会话未检测到明确的截止日期或金额承诺。",
        "thread.brief.md.title": "会话决策与问题简报",
        "thread.brief.md.untitled": "(无主题)",
        "thread.brief.md.stats": "%lld 封邮件 · %lld 位参与者 · 跨度 %lld 小时 · 最新发言: %@",
        "thread.brief.md.decisions": "已敲定决策",
        "thread.brief.md.questions": "待定问题",
        "thread.brief.md.deadlines": "截止时间",
        "thread.brief.md.amounts": "金额与条款",
        "thread.brief.md.participants": "参与者响应脉搏",
        "thread.brief.md.answered_note": "%@ 已后续回复",
        "thread.brief.md.open_note": "待答复",
        "thread.brief.md.none": "_暂无_",
    ]

    public static var allKeys: [String] {
        Array(enTable.keys).sorted()
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func formatted(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, arguments: args)
    }

    public static func formatDuration(seconds: Int64, localeCode: String) -> String {
        let clamped = max(60, seconds)
        if clamped < 3600 {
            let mins = max(1, clamped / 60)
            return formatted("thread.brief.duration.minutes", localeCode: localeCode, mins)
        } else if clamped < 86400 {
            let hours = max(1, clamped / 3600)
            return formatted("thread.brief.duration.hours", localeCode: localeCode, hours)
        } else {
            let days = max(1, clamped / 86400)
            return formatted("thread.brief.duration.days", localeCode: localeCode, days)
        }
    }
}
