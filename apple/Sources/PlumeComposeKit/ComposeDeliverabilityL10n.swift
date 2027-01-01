import Foundation
import PlumeModels

public enum ComposeDeliverabilityL10n: Sendable {
    public static let enTable: [String: String] = [
        "compose.deliverability.pill.clean": "%lld · Clean",
        "compose.deliverability.pill.caution": "%lld · Caution",
        "compose.deliverability.pill.risky": "%lld · Risky",
        "compose.deliverability.pill.help": "Open Deliverability & Spam-Risk Radar",
        "compose.deliverability.pill.accessibility": "Deliverability radar",

        "compose.deliverability.popover.title": "Deliverability Radar",
        "compose.deliverability.popover.score_summary": "%lld / 100",
        "compose.deliverability.popover.signals_count": "%lld signals",
        "compose.deliverability.popover.zero_signals": "0 risk signals",

        "compose.deliverability.grade.empty": "Draft",
        "compose.deliverability.grade.clean": "Inbox Safe",
        "compose.deliverability.grade.caution": "Needs Review",
        "compose.deliverability.grade.risky": "Spam Risk",

        "compose.deliverability.clean.title": "Meets major inbox deliverability standards",
        "compose.deliverability.clean.subtitle": "No high-risk subject phrasing, suspicious links, or spam triggers detected.",

        "compose.deliverability.signal.subject_all_caps.title": "All-caps subject line",
        "compose.deliverability.signal.subject_all_caps.explanation": "Subjects written mostly in uppercase letters strongly trigger Gmail and Outlook spam filters.",
        "compose.deliverability.signal.subject_all_caps.suggestion": "Use natural sentence case while keeping standard acronyms like API or Q4.",

        "compose.deliverability.signal.subject_symbols.title": "Repeated symbols in subject (%lld)",
        "compose.deliverability.signal.subject_symbols.explanation": "Consecutive exclamation marks, question marks, or currency symbols look promotional.",
        "compose.deliverability.signal.subject_symbols.suggestion": "Trim repeated punctuation down to at most one mark.",

        "compose.deliverability.signal.subject_keywords.title": "Spam-trigger phrases in subject (%lld)",
        "compose.deliverability.signal.subject_keywords.explanation": "High-pressure promotional or financial trigger phrases in the subject hurt inbox placement.",
        "compose.deliverability.signal.subject_keywords.suggestion": "Replace generic urgency or promotional words with concrete topic details.",

        "compose.deliverability.signal.body_keywords.title": "Promotional trigger words in body (%lld)",
        "compose.deliverability.signal.body_keywords.explanation": "Multiple spam-associated phrases in the message body raise filtering scores.",
        "compose.deliverability.signal.body_keywords.suggestion": "Rewrite flagged phrases in plain, factual language.",

        "compose.deliverability.signal.shortener_url.title": "Public URL shortener detected (%lld)",
        "compose.deliverability.signal.shortener_url.explanation": "Shortened links obscure the final destination and are commonly penalized by corporate filters.",
        "compose.deliverability.signal.shortener_url.suggestion": "Use the full canonical HTTPS URL on your own domain.",

        "compose.deliverability.signal.raw_ip_url.title": "Raw IP address link (%lld)",
        "compose.deliverability.signal.raw_ip_url.explanation": "Links pointing directly to an IP address instead of a domain are treated as high phishing risk.",
        "compose.deliverability.signal.raw_ip_url.suggestion": "Replace the IP URL with a verified HTTPS domain.",

        "compose.deliverability.signal.disguised_link.title": "Mismatched Markdown link target (%lld)",
        "compose.deliverability.signal.disguised_link.explanation": "Anchor text displays a different domain than the actual link target, which triggers phishing guards.",
        "compose.deliverability.signal.disguised_link.suggestion": "Use descriptive plain text as the link label or match the target domain.",

        "compose.deliverability.signal.risky_tld_url.title": "High-risk free TLD link (%lld)",
        "compose.deliverability.signal.risky_tld_url.explanation": "Links ending in .xyz, .top, .click, .zip, or .tk carry elevated spam-filter suspicion.",
        "compose.deliverability.signal.risky_tld_url.suggestion": "Link to a primary brand domain (.com, .org, .io, etc.) when possible.",

        "compose.deliverability.signal.excessive_links.title": "High link density (%lld links)",
        "compose.deliverability.signal.excessive_links.explanation": "Too many URLs inside a very short email resemble automated blast campaigns.",
        "compose.deliverability.signal.excessive_links.suggestion": "Keep only essential links or add brief context for each one.",

        "compose.deliverability.signal.link_only_body.title": "Link-only or minimal context",
        "compose.deliverability.signal.link_only_body.explanation": "Sending a URL with almost no explanatory prose often lands in spam or quarantine.",
        "compose.deliverability.signal.link_only_body.suggestion": "Add 1–2 sentences explaining why you are sharing the link.",

        "compose.deliverability.signal.symbol_cluster.title": "Repeated symbol or emoji cluster (%lld)",
        "compose.deliverability.signal.symbol_cluster.explanation": "Runs of 4+ consecutive emphasis marks or emojis resemble bulk marketing copy.",
        "compose.deliverability.signal.symbol_cluster.suggestion": "Reduce symbol clusters to keep the tone calm and trustworthy.",

        "compose.deliverability.action.fix_subject": "Normalize Subject",
        "compose.deliverability.action.fix_subject_help": "Collapse repeated punctuation, trim whitespace, and convert ALL-CAPS subjects to sentence case",
        "compose.deliverability.action.undo_subject": "Undo",
        "compose.deliverability.action.subject_fixed": "Subject normalized",
        "compose.deliverability.action.demo_sample": "Load Risky Demo",
        "compose.deliverability.action.demo_sample_help": "Insert a sample draft with spam-risk signals for live testing",
        "compose.deliverability.footer.local_badge": "100% local heuristic · zero upload",
    ]

    public static let zhHansTable: [String: String] = [
        "compose.deliverability.pill.clean": "%lld · 送达良好",
        "compose.deliverability.pill.caution": "%lld · 需留意",
        "compose.deliverability.pill.risky": "%lld · 高风险",
        "compose.deliverability.pill.help": "打开写信投递可达性与反垃圾风险雷达",
        "compose.deliverability.pill.accessibility": "投递可达性风险雷达",

        "compose.deliverability.popover.title": "投递可达性雷达",
        "compose.deliverability.popover.score_summary": "%lld / 100",
        "compose.deliverability.popover.signals_count": "命中 %lld 项信号",
        "compose.deliverability.popover.zero_signals": "0 项风险信号",

        "compose.deliverability.grade.empty": "待检测",
        "compose.deliverability.grade.clean": "送达良好",
        "compose.deliverability.grade.caution": "建议优化",
        "compose.deliverability.grade.risky": "垃圾箱风险",

        "compose.deliverability.clean.title": "符合主流邮箱送达规范",
        "compose.deliverability.clean.subtitle": "未检测到高风险主题词、可疑链接或垃圾邮件特征，可放心发送。",

        "compose.deliverability.signal.subject_all_caps.title": "主题全大写字母占比过高",
        "compose.deliverability.signal.subject_all_caps.explanation": "拉丁字母大量使用全大写容易被 Gmail、Outlook 等网关判定为垃圾或强营销邮件。",
        "compose.deliverability.signal.subject_all_caps.suggestion": "建议改为自然句首大写，并保留 API、Q4 等常规缩略词。",

        "compose.deliverability.signal.subject_symbols.title": "主题包含连续强调符号（%lld 处）",
        "compose.deliverability.signal.subject_symbols.explanation": "连续感叹号、问号或货币符号会显著提高反垃圾评分。",
        "compose.deliverability.signal.subject_symbols.suggestion": "将连续标点收敛为单个符号或直接去除。",

        "compose.deliverability.signal.subject_keywords.title": "主题命中高危促发词（%lld 项）",
        "compose.deliverability.signal.subject_keywords.explanation": "主题中出现促销、催促或资金类触发词会直接拉低收件箱进箱率。",
        "compose.deliverability.signal.subject_keywords.suggestion": "替换为具体的业务主题说明，避免空泛营销话术。",

        "compose.deliverability.signal.body_keywords.title": "正文命中反垃圾促发词（%lld 项）",
        "compose.deliverability.signal.body_keywords.explanation": "正文中出现多个营销或诱导点击短语，容易触发内容过滤器扣分。",
        "compose.deliverability.signal.body_keywords.suggestion": "改用平实、客观的商务表达描述核心信息。",

        "compose.deliverability.signal.shortener_url.title": "检测到公开短链服务（%lld 处）",
        "compose.deliverability.signal.shortener_url.explanation": "短链会隐藏真实跳转目标，企业邮件安全网关普遍将其视为高风险特征。",
        "compose.deliverability.signal.shortener_url.suggestion": "请改为完整、可信的品牌官方 HTTPS 链接。",

        "compose.deliverability.signal.raw_ip_url.title": "检测到裸 IP 地址链接（%lld 处）",
        "compose.deliverability.signal.raw_ip_url.explanation": "直接使用 IP 地址而非域名发起访问极易被拦截为钓鱼邮件。",
        "compose.deliverability.signal.raw_ip_url.suggestion": "请替换为已配置证书的正式域名链接。",

        "compose.deliverability.signal.disguised_link.title": "Markdown 链接锚文本伪装（%lld 处）",
        "compose.deliverability.signal.disguised_link.explanation": "链接显示的域名与实际跳转域名不一致，会直接触发钓鱼防护拦截。",
        "compose.deliverability.signal.disguised_link.suggestion": "请使用普通文字作为链接文本，或确保展示域名与目标域名一致。",

        "compose.deliverability.signal.risky_tld_url.title": "高风险免费域名后缀（%lld 处）",
        "compose.deliverability.signal.risky_tld_url.explanation": ".xyz、.top、.click、.zip、.tk 等后缀在反垃圾规则中权重偏高。",
        "compose.deliverability.signal.risky_tld_url.suggestion": "优先使用 .com、.org、.io 等主域名链接。",

        "compose.deliverability.signal.excessive_links.title": "短正文内链接密度过高（%lld 个）",
        "compose.deliverability.signal.excessive_links.explanation": "简短正文中包含过多外链，与群发广告邮件特征高度相似。",
        "compose.deliverability.signal.excessive_links.suggestion": "精简非必要链接，或为每条链接补充说明文字。",

        "compose.deliverability.signal.link_only_body.title": "纯链接或缺少正文上下文",
        "compose.deliverability.signal.link_only_body.explanation": "仅发送链接而缺少有效说明文字，极易进入垃圾箱或安全隔离区。",
        "compose.deliverability.signal.link_only_body.suggestion": "补充 1–2 句背景说明，帮助收件方与网关确认意图。",

        "compose.deliverability.signal.symbol_cluster.title": "连续符号或表情堆积（%lld 处）",
        "compose.deliverability.signal.symbol_cluster.explanation": "连续 4 个及以上情绪符号或强调标点容易显得像批量营销文案。",
        "compose.deliverability.signal.symbol_cluster.suggestion": "适当减少连续符号堆积，保持克制可信的沟通语气。",

        "compose.deliverability.action.fix_subject": "一键规范主题",
        "compose.deliverability.action.fix_subject_help": "收敛连续感叹号/问号、清理多余空白并将全大写英文主题转为自然句首大写",
        "compose.deliverability.action.undo_subject": "撤销",
        "compose.deliverability.action.subject_fixed": "已规范邮件主题",
        "compose.deliverability.action.demo_sample": "载入风险示例",
        "compose.deliverability.action.demo_sample_help": "填入包含典型反垃圾风险信号的演示草稿",
        "compose.deliverability.footer.local_badge": "纯本地启发式评分 · 零外发",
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

    public static func pillLabel(
        for report: ComposeDeliverabilityReport,
        localeCode: String,
        compact: Bool = false
    ) -> String {
        if compact {
            return "\(report.score)"
        }
        switch report.grade {
        case .empty:
            return "\(report.score)"
        case .clean:
            return format("compose.deliverability.pill.clean", localeCode: localeCode, Int64(report.score))
        case .caution:
            return format("compose.deliverability.pill.caution", localeCode: localeCode, Int64(report.score))
        case .risky:
            return format("compose.deliverability.pill.risky", localeCode: localeCode, Int64(report.score))
        }
    }

    public static func gradeLabel(for grade: ComposeDeliverabilityGrade, localeCode: String) -> String {
        switch grade {
        case .empty: string("compose.deliverability.grade.empty", localeCode: localeCode)
        case .clean: string("compose.deliverability.grade.clean", localeCode: localeCode)
        case .caution: string("compose.deliverability.grade.caution", localeCode: localeCode)
        case .risky: string("compose.deliverability.grade.risky", localeCode: localeCode)
        }
    }

    public static func signalTitle(for signal: ComposeDeliverabilitySignal, localeCode: String) -> String {
        switch signal.kind {
        case .subjectAllCaps:
            string("compose.deliverability.signal.subject_all_caps.title", localeCode: localeCode)
        case .subjectExcessiveSymbols:
            format("compose.deliverability.signal.subject_symbols.title", localeCode: localeCode, Int64(signal.matchCount))
        case .subjectSpamKeywords:
            format("compose.deliverability.signal.subject_keywords.title", localeCode: localeCode, Int64(signal.matchCount))
        case .bodySpamKeywords:
            format("compose.deliverability.signal.body_keywords.title", localeCode: localeCode, Int64(signal.matchCount))
        case .shortenerUrl:
            format("compose.deliverability.signal.shortener_url.title", localeCode: localeCode, Int64(signal.matchCount))
        case .rawIpUrl:
            format("compose.deliverability.signal.raw_ip_url.title", localeCode: localeCode, Int64(signal.matchCount))
        case .disguisedMarkdownLink:
            format("compose.deliverability.signal.disguised_link.title", localeCode: localeCode, Int64(signal.matchCount))
        case .riskyTldUrl:
            format("compose.deliverability.signal.risky_tld_url.title", localeCode: localeCode, Int64(signal.matchCount))
        case .excessiveLinks:
            format("compose.deliverability.signal.excessive_links.title", localeCode: localeCode, Int64(signal.matchCount))
        case .linkOnlyBody:
            string("compose.deliverability.signal.link_only_body.title", localeCode: localeCode)
        case .excessiveSymbolCluster:
            format("compose.deliverability.signal.symbol_cluster.title", localeCode: localeCode, Int64(signal.matchCount))
        }
    }

    public static func signalExplanation(for signal: ComposeDeliverabilitySignal, localeCode: String) -> String {
        switch signal.kind {
        case .subjectAllCaps:
            string("compose.deliverability.signal.subject_all_caps.explanation", localeCode: localeCode)
        case .subjectExcessiveSymbols:
            string("compose.deliverability.signal.subject_symbols.explanation", localeCode: localeCode)
        case .subjectSpamKeywords:
            string("compose.deliverability.signal.subject_keywords.explanation", localeCode: localeCode)
        case .bodySpamKeywords:
            string("compose.deliverability.signal.body_keywords.explanation", localeCode: localeCode)
        case .shortenerUrl:
            string("compose.deliverability.signal.shortener_url.explanation", localeCode: localeCode)
        case .rawIpUrl:
            string("compose.deliverability.signal.raw_ip_url.explanation", localeCode: localeCode)
        case .disguisedMarkdownLink:
            string("compose.deliverability.signal.disguised_link.explanation", localeCode: localeCode)
        case .riskyTldUrl:
            string("compose.deliverability.signal.risky_tld_url.explanation", localeCode: localeCode)
        case .excessiveLinks:
            string("compose.deliverability.signal.excessive_links.explanation", localeCode: localeCode)
        case .linkOnlyBody:
            string("compose.deliverability.signal.link_only_body.explanation", localeCode: localeCode)
        case .excessiveSymbolCluster:
            string("compose.deliverability.signal.symbol_cluster.explanation", localeCode: localeCode)
        }
    }

    public static func signalSuggestion(for signal: ComposeDeliverabilitySignal, localeCode: String) -> String {
        switch signal.kind {
        case .subjectAllCaps:
            string("compose.deliverability.signal.subject_all_caps.suggestion", localeCode: localeCode)
        case .subjectExcessiveSymbols:
            string("compose.deliverability.signal.subject_symbols.suggestion", localeCode: localeCode)
        case .subjectSpamKeywords:
            string("compose.deliverability.signal.subject_keywords.suggestion", localeCode: localeCode)
        case .bodySpamKeywords:
            string("compose.deliverability.signal.body_keywords.suggestion", localeCode: localeCode)
        case .shortenerUrl:
            string("compose.deliverability.signal.shortener_url.suggestion", localeCode: localeCode)
        case .rawIpUrl:
            string("compose.deliverability.signal.raw_ip_url.suggestion", localeCode: localeCode)
        case .disguisedMarkdownLink:
            string("compose.deliverability.signal.disguised_link.suggestion", localeCode: localeCode)
        case .riskyTldUrl:
            string("compose.deliverability.signal.risky_tld_url.suggestion", localeCode: localeCode)
        case .excessiveLinks:
            string("compose.deliverability.signal.excessive_links.suggestion", localeCode: localeCode)
        case .linkOnlyBody:
            string("compose.deliverability.signal.link_only_body.suggestion", localeCode: localeCode)
        case .excessiveSymbolCluster:
            string("compose.deliverability.signal.symbol_cluster.suggestion", localeCode: localeCode)
        }
    }
}
