import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// Compose Smart Quote Trimmer & Disclaimer Cleaner.
public enum ComposeQuoteCleanerL10n: Sendable {
    public static let enTable: [String: String] = [
        "quote_cleaner.toolbar.button": "Clean Quotes",
        "quote_cleaner.toolbar.help": "Trim deep nested quotes and strip disclaimers from quoted replies",
        "quote_cleaner.toolbar.accessibility": "Quote trimmer and disclaimer cleaner",

        "quote_cleaner.popover.title": "Quote & Disclaimer Cleaner",
        "quote_cleaner.popover.local_badge": "Boundary-safe · Local",
        "quote_cleaner.popover.reset": "Reset",

        "quote_cleaner.options.title": "Cleanup Rules",
        "quote_cleaner.options.trim_deep_quotes": "Trim deep nested quotes",
        "quote_cleaner.options.max_depth": "Keep quote depth",
        "quote_cleaner.options.depth_fmt": "%lld",
        "quote_cleaner.options.omission_marker": "Insert omission note",
        "quote_cleaner.options.strip_disclaimers": "Strip legal disclaimers",
        "quote_cleaner.options.strip_mobile_footers": "Strip mobile client footers",
        "quote_cleaner.options.collapse_blank_lines": "Collapse 3+ blank lines",

        "quote_cleaner.kpi.savings_fmt": "%lld lines · %lld chars",
        "quote_cleaner.kpi.findings_fmt": "%lld blocks",
        "quote_cleaner.kpi.boundary_protected": "Reply text above the quote boundary stays untouched",

        "quote_cleaner.empty.no_quote_title": "No quoted reply detected",
        "quote_cleaner.empty.no_quote_hint": "Reply to a thread (On ... wrote:, -----Original Message-----, or > quotes) to trim clutter safely.",
        "quote_cleaner.empty.already_clean_title": "Quoted thread is already clean",
        "quote_cleaner.empty.already_clean_hint": "No deep quote pyramids, legal disclaimers, mobile footers, or excess blank lines matched.",

        "quote_cleaner.finding.deep_quote": "Deep Quotes",
        "quote_cleaner.finding.legal_disclaimer": "Legal Disclaimer",
        "quote_cleaner.finding.mobile_footer": "Mobile Footer",
        "quote_cleaner.finding.excess_blank_lines": "Blank Lines",
        "quote_cleaner.finding.line_single_fmt": "L%lld",
        "quote_cleaner.finding.line_range_fmt": "L%lld–%lld",
        "quote_cleaner.finding.removed_lines_fmt": "-%lld lines",
        "quote_cleaner.finding.blank_preview_fmt": "%lld consecutive blank lines collapsed to 1",

        "quote_cleaner.action.apply": "Apply Cleanup",
        "quote_cleaner.action.undo": "Undo Last Cleanup",
        "quote_cleaner.action.undo_unavailable_hint": "Draft edited after cleanup",
        "quote_cleaner.action.load_demo": "Load Sample Thread",
        "quote_cleaner.action.load_demo_help": "Populate a noisy reply thread to test quote trimming and disclaimer cleanup",

        "quote_cleaner.omission.single": "[1 deeper quote line omitted]",
        "quote_cleaner.omission.plural_fmt": "[%lld deeper quote lines omitted]",
    ]

    public static let zhHansTable: [String: String] = [
        "quote_cleaner.toolbar.button": "清理引用",
        "quote_cleaner.toolbar.help": "裁剪深层嵌套引用并移除回复引用区中的免责声明与客户端签名",
        "quote_cleaner.toolbar.accessibility": "智能引用层级裁剪与免责声明净化器",

        "quote_cleaner.popover.title": "引用裁剪与免责声明净化",
        "quote_cleaner.popover.local_badge": "仅处理引用区 · 本地",
        "quote_cleaner.popover.reset": "重置默认",

        "quote_cleaner.options.title": "净化规则",
        "quote_cleaner.options.trim_deep_quotes": "裁剪深层嵌套引用",
        "quote_cleaner.options.max_depth": "保留引用层级",
        "quote_cleaner.options.depth_fmt": "%lld 层",
        "quote_cleaner.options.omission_marker": "插入已省略提示",
        "quote_cleaner.options.strip_disclaimers": "移除保密与免责声明",
        "quote_cleaner.options.strip_mobile_footers": "移除客户端签名尾巴",
        "quote_cleaner.options.collapse_blank_lines": "合并 3 行以上空行",

        "quote_cleaner.kpi.savings_fmt": "精简 %lld 行 · %lld 字符",
        "quote_cleaner.kpi.findings_fmt": "%lld 处可清理",
        "quote_cleaner.kpi.boundary_protected": "引用分隔线上方的回复正文将被完整保留",

        "quote_cleaner.empty.no_quote_title": "未检测到回复引用区",
        "quote_cleaner.empty.no_quote_hint": "当正文包含回复引用（如「在 ... 写道：」「-----原始邮件-----」或「>」引用）时，可在此安全裁剪冗余内容。",
        "quote_cleaner.empty.already_clean_title": "引用区已足够精简",
        "quote_cleaner.empty.already_clean_hint": "按当前规则未发现可清理的深层引用、保密声明、客户端尾巴或多余空行。",

        "quote_cleaner.finding.deep_quote": "深层引用",
        "quote_cleaner.finding.legal_disclaimer": "保密/免责声明",
        "quote_cleaner.finding.mobile_footer": "客户端签名",
        "quote_cleaner.finding.excess_blank_lines": "多余空行",
        "quote_cleaner.finding.line_single_fmt": "第 %lld 行",
        "quote_cleaner.finding.line_range_fmt": "第 %lld–%lld 行",
        "quote_cleaner.finding.removed_lines_fmt": "-%lld 行",
        "quote_cleaner.finding.blank_preview_fmt": "%lld 行连续空行合并为 1 行",

        "quote_cleaner.action.apply": "一键净化",
        "quote_cleaner.action.undo": "撤销上次净化",
        "quote_cleaner.action.undo_unavailable_hint": "净化后已编辑正文",
        "quote_cleaner.action.load_demo": "载入演示长线程",
        "quote_cleaner.action.load_demo_help": "填充包含深层引用、中英文保密声明与手机签名的演示回复邮件",

        "quote_cleaner.omission.single": "[已省略 1 行深层引用]",
        "quote_cleaner.omission.plural_fmt": "[已省略 %lld 行深层引用]",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }

    public static func findingKindTitle(_ kind: QuoteCleanupFindingKind, localeCode: String) -> String {
        switch kind {
        case .deepQuote:
            return string("quote_cleaner.finding.deep_quote", localeCode: localeCode)
        case .legalDisclaimer:
            return string("quote_cleaner.finding.legal_disclaimer", localeCode: localeCode)
        case .mobileFooter:
            return string("quote_cleaner.finding.mobile_footer", localeCode: localeCode)
        case .excessBlankLines:
            return string("quote_cleaner.finding.excess_blank_lines", localeCode: localeCode)
        }
    }

    public static func omissionNote(omittedLineCount: Int, localeCode: String) -> String {
        if omittedLineCount <= 1 {
            return string("quote_cleaner.omission.single", localeCode: localeCode)
        }
        return format("quote_cleaner.omission.plural_fmt", localeCode: localeCode, Int64(omittedLineCount))
    }
}
