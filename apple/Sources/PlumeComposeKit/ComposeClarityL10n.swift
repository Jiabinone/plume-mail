import Foundation
import PlumeModels

public enum ComposeClarityL10n: Sendable {
    public static let enTable: [String: String] = [
        "compose.clarity.pill.empty": "Coach",
        "compose.clarity.pill.crisp": "~%@ · Crisp",
        "compose.clarity.pill.attention": "~%@ · Review",
        "compose.clarity.pill.blocker": "~%@ · Check",
        "compose.clarity.pill.help": "Open Compose Clarity & Reading Coach",
        "compose.clarity.pill.accessibility": "Clarity and reading coach",

        "compose.clarity.duration.seconds": "%llds",
        "compose.clarity.duration.minutes": "%lldm",
        "compose.clarity.duration.minutes_seconds": "%lldm %llds",

        "compose.clarity.popover.title": "Clarity & Reading Coach",
        "compose.clarity.grade.empty": "Draft",
        "compose.clarity.grade.crisp": "Crisp",
        "compose.clarity.grade.attention": "Needs Review",
        "compose.clarity.grade.blocker": "Action Needed",

        "compose.clarity.metric.read_time": "Read time",
        "compose.clarity.metric.words": "Words",
        "compose.clarity.metric.cjk": "CJK chars",
        "compose.clarity.metric.paragraphs": "Paragraphs",

        "compose.clarity.subject.title": "Mobile Subject Preview",
        "compose.clarity.subject.empty_placeholder": "No subject yet",
        "compose.clarity.subject.counter": "%lld / 45",
        "compose.clarity.subject.fit.empty": "Empty",
        "compose.clarity.subject.fit.concise": "Ideal fit",
        "compose.clarity.subject.fit.moderate": "May wrap",
        "compose.clarity.subject.fit.too_long": "Will clip",

        "compose.clarity.empty.hint": "Start typing to see bilingual reading time, mobile subject fit, and clarity checks.",
        "compose.clarity.crisp.title": "Looks great — easy to scan",
        "compose.clarity.crisp.subtitle": "Concise subject, clean paragraph breaks, and no leftover placeholders.",

        "compose.clarity.finding.unresolved_placeholder.title": "Unresolved placeholders (%lld)",
        "compose.clarity.finding.unresolved_placeholder.hint": "Replace or remove %@ before sending.",
        "compose.clarity.finding.dense_paragraph.title": "Dense paragraphs (%lld)",
        "compose.clarity.finding.dense_paragraph.hint": "Paragraphs over 85 words or 180 CJK chars are harder to scan on mobile.",
        "compose.clarity.finding.long_subject.title": "Long subject (%lld chars)",
        "compose.clarity.finding.long_subject.hint": "Keep subjects under 45–68 chars so key info isn't clipped in inbox lists.",
        "compose.clarity.finding.excessive_emphasis.title": "Heavy emphasis detected",
        "compose.clarity.finding.excessive_emphasis.hint": "Repeated exclamation marks or ALL-CAPS runs can read as shouting.",

        "compose.clarity.action.break_paragraphs": "Break Long Paragraphs",
        "compose.clarity.action.break_paragraphs_help": "Split dense paragraphs at sentence boundaries while keeping your signature and lists intact",
        "compose.clarity.action.undo_break": "Undo Split",
        "compose.clarity.action.undo_applied": "Paragraphs split safely",
        "compose.clarity.footer.local_badge": "100% local · zero latency",
    ]

    public static let zhHansTable: [String: String] = [
        "compose.clarity.pill.empty": "篇幅教练",
        "compose.clarity.pill.crisp": "约 %@ · 清晰",
        "compose.clarity.pill.attention": "约 %@ · 可优化",
        "compose.clarity.pill.blocker": "约 %@ · 待处理",
        "compose.clarity.pill.help": "打开写信可读性与篇幅实时教练",
        "compose.clarity.pill.accessibility": "可读性与篇幅实时教练",

        "compose.clarity.duration.seconds": "%lld 秒",
        "compose.clarity.duration.minutes": "%lld 分钟",
        "compose.clarity.duration.minutes_seconds": "%lld 分 %lld 秒",

        "compose.clarity.popover.title": "可读性与篇幅教练",
        "compose.clarity.grade.empty": "待书写",
        "compose.clarity.grade.crisp": "清晰易读",
        "compose.clarity.grade.attention": "建议精简",
        "compose.clarity.grade.blocker": "待处理",

        "compose.clarity.metric.read_time": "预计阅读",
        "compose.clarity.metric.words": "英文词数",
        "compose.clarity.metric.cjk": "中文字符",
        "compose.clarity.metric.paragraphs": "段落数",

        "compose.clarity.subject.title": "移动端主题预览",
        "compose.clarity.subject.empty_placeholder": "暂未填写邮件主题",
        "compose.clarity.subject.counter": "%lld / 45",
        "compose.clarity.subject.fit.empty": "未填写",
        "compose.clarity.subject.fit.concise": "长度适中",
        "compose.clarity.subject.fit.moderate": "略长",
        "compose.clarity.subject.fit.too_long": "将被截断",

        "compose.clarity.empty.hint": "开始输入正文，即可实时估算阅读时长、预览移动端主题截断并检查占位符与长段落。",
        "compose.clarity.crisp.title": "结构清晰，易于快速阅读",
        "compose.clarity.crisp.subtitle": "主题精炼、段落节奏良好，且未发现遗留占位符。",

        "compose.clarity.finding.unresolved_placeholder.title": "检测到未替换占位符（%lld 处）",
        "compose.clarity.finding.unresolved_placeholder.hint": "发送前请替换或删除 %@ 等占位符。",
        "compose.clarity.finding.dense_paragraph.title": "存在过密长段落（%lld 段）",
        "compose.clarity.finding.dense_paragraph.hint": "单段超过 85 个英文词或 180 个中文字符，建议拆分为短段以便移动端扫读。",
        "compose.clarity.finding.long_subject.title": "主题过长（%lld 字符）",
        "compose.clarity.finding.long_subject.hint": "建议控制在 45–68 字符以内，避免在手机通知和邮件列表中被截断。",
        "compose.clarity.finding.excessive_emphasis.title": "检测到过多强调符号或全大写",
        "compose.clarity.finding.excessive_emphasis.hint": "连续感叹号或长串全大写词易显得生硬，也可能影响观感。",

        "compose.clarity.action.break_paragraphs": "一键拆分长段落",
        "compose.clarity.action.break_paragraphs_help": "在句末自动拆分为易读短段，完整保留签名、代码块与列表",
        "compose.clarity.action.undo_break": "撤销拆分",
        "compose.clarity.action.undo_applied": "已智能拆分长段落",
        "compose.clarity.footer.local_badge": "纯本地分析 · 零延迟",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        if let en = enTable[key] {
            return en
        }
        return key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    public static func formattedDuration(seconds: Int, localeCode: String) -> String {
        let clamped = max(0, seconds)
        if clamped < 60 {
            return format("compose.clarity.duration.seconds", localeCode: localeCode, Int64(clamped))
        }
        let minutes = clamped / 60
        let remSeconds = clamped % 60
        if remSeconds == 0 {
            return format("compose.clarity.duration.minutes", localeCode: localeCode, Int64(minutes))
        }
        return format(
            "compose.clarity.duration.minutes_seconds",
            localeCode: localeCode,
            Int64(minutes),
            Int64(remSeconds)
        )
    }

    public static func pillLabel(for report: ComposeClarityReport, localeCode: String) -> String {
        if report.grade == .empty {
            return string("compose.clarity.pill.empty", localeCode: localeCode)
        }
        let duration = formattedDuration(seconds: report.estimatedReadSeconds, localeCode: localeCode)
        switch report.grade {
        case .empty:
            return string("compose.clarity.pill.empty", localeCode: localeCode)
        case .crisp:
            return format("compose.clarity.pill.crisp", localeCode: localeCode, duration)
        case .attention:
            return format("compose.clarity.pill.attention", localeCode: localeCode, duration)
        case .blocker:
            return format("compose.clarity.pill.blocker", localeCode: localeCode, duration)
        }
    }

    public static func gradeLabel(for grade: ComposeClarityGrade, localeCode: String) -> String {
        switch grade {
        case .empty: string("compose.clarity.grade.empty", localeCode: localeCode)
        case .crisp: string("compose.clarity.grade.crisp", localeCode: localeCode)
        case .attention: string("compose.clarity.grade.attention", localeCode: localeCode)
        case .blocker: string("compose.clarity.grade.blocker", localeCode: localeCode)
        }
    }

    public static func subjectFitLabel(for fit: ComposeSubjectFit, localeCode: String) -> String {
        switch fit {
        case .empty: string("compose.clarity.subject.fit.empty", localeCode: localeCode)
        case .concise: string("compose.clarity.subject.fit.concise", localeCode: localeCode)
        case .moderate: string("compose.clarity.subject.fit.moderate", localeCode: localeCode)
        case .tooLong: string("compose.clarity.subject.fit.too_long", localeCode: localeCode)
        }
    }

    public static func findingTitle(for finding: ComposeClarityFinding, localeCode: String) -> String {
        switch finding.kind {
        case .unresolvedPlaceholder:
            format("compose.clarity.finding.unresolved_placeholder.title", localeCode: localeCode, Int64(finding.matchCount))
        case .denseParagraph:
            format("compose.clarity.finding.dense_paragraph.title", localeCode: localeCode, Int64(finding.matchCount))
        case .longSubject:
            format("compose.clarity.finding.long_subject.title", localeCode: localeCode, Int64(finding.matchCount))
        case .excessiveEmphasis:
            string("compose.clarity.finding.excessive_emphasis.title", localeCode: localeCode)
        }
    }

    public static func findingHint(for finding: ComposeClarityFinding, localeCode: String) -> String {
        switch finding.kind {
        case .unresolvedPlaceholder:
            let sample = finding.detailTokens.isEmpty ? "[TODO]" : finding.detailTokens.joined(separator: ", ")
            return format("compose.clarity.finding.unresolved_placeholder.hint", localeCode: localeCode, sample)
        case .denseParagraph:
            return string("compose.clarity.finding.dense_paragraph.hint", localeCode: localeCode)
        case .longSubject:
            return string("compose.clarity.finding.long_subject.hint", localeCode: localeCode)
        case .excessiveEmphasis:
            return string("compose.clarity.finding.excessive_emphasis.hint", localeCode: localeCode)
        }
    }
}
