import Foundation
import PlumeModels

/// Self-contained EN / zh-Hans localization table for the Compose Outbound Link Privacy Sanitizer.
public enum OutboundLinkSanitizerL10n: Sendable {
    public static let enTable: [String: String] = [
        "compose.link_sanitizer.bar.accessibility": "Outbound link privacy sanitizer",
        "compose.link_sanitizer.summary.tracked_singular": "1 tracking link",
        "compose.link_sanitizer.summary.tracked_plural": "%lld tracking links",
        "compose.link_sanitizer.summary.http_count": "%lld http",
        "compose.link_sanitizer.summary.punycode_count": "%lld punycode",
        "compose.link_sanitizer.summary.long_count": "%lld long",

        "compose.link_sanitizer.action.clean_all": "Clean All",
        "compose.link_sanitizer.action.clean_all_help": "Strip tracking parameters from all URLs in this draft",
        "compose.link_sanitizer.action.inspect": "Inspect",
        "compose.link_sanitizer.action.inspect_help": "Inspect flagged outbound URLs and configure auto-clean on send",

        "compose.link_sanitizer.undo.cleaned_singular": "Cleaned 1 link (%lld tracking params removed)",
        "compose.link_sanitizer.undo.cleaned_plural": "Cleaned %lld links (%lld tracking params removed)",
        "compose.link_sanitizer.undo.action": "Undo",
        "compose.link_sanitizer.undo.dismiss": "Dismiss",

        "compose.link_sanitizer.popover.title": "Outbound Link Privacy",
        "compose.link_sanitizer.popover.subtitle": "%lld flagged · %lld tracking params",
        "compose.link_sanitizer.popover.auto_clean_title": "Auto-clean tracking params on send",
        "compose.link_sanitizer.popover.auto_clean_subtitle": "Strips utm_*, fbclid, gclid, si before sending",
        "compose.link_sanitizer.popover.demo_isolated": "Demo session (in-memory only)",

        "compose.link_sanitizer.risk.tracking": "Tracking · %lld",
        "compose.link_sanitizer.risk.insecure_http": "Insecure HTTP",
        "compose.link_sanitizer.risk.punycode": "Punycode",
        "compose.link_sanitizer.risk.excessive_length": "Long URL",

        "compose.link_sanitizer.item.occurrences": "×%lld",
        "compose.link_sanitizer.item.before": "Original",
        "compose.link_sanitizer.item.after": "Cleaned",
        "compose.link_sanitizer.item.more_params": "+%lld",

        "compose.link_sanitizer.action.clean_one": "Clean",
        "compose.link_sanitizer.action.copy_clean": "Copy Clean",
        "compose.link_sanitizer.action.copied": "Copied",
        "compose.link_sanitizer.action.make_markdown": "Make Markdown",

        "compose.link_sanitizer.footer.local_badge": "100% local · zero network lookup",
        "compose.link_sanitizer.action.demo_sample": "Load Demo",
    ]

    public static let zhHansTable: [String: String] = [
        "compose.link_sanitizer.bar.accessibility": "出站链接隐私净化器",
        "compose.link_sanitizer.summary.tracked_singular": "1 条追踪链接",
        "compose.link_sanitizer.summary.tracked_plural": "%lld 条追踪链接",
        "compose.link_sanitizer.summary.http_count": "%lld 条明文 http",
        "compose.link_sanitizer.summary.punycode_count": "%lld 条 Punycode",
        "compose.link_sanitizer.summary.long_count": "%lld 条超长链接",

        "compose.link_sanitizer.action.clean_all": "一键净化",
        "compose.link_sanitizer.action.clean_all_help": "移除草稿中所有链接的追踪参数",
        "compose.link_sanitizer.action.inspect": "详情",
        "compose.link_sanitizer.action.inspect_help": "查看出站链接详情并设置发送时自动净化",

        "compose.link_sanitizer.undo.cleaned_singular": "已净化 1 条链接（移除 %lld 个追踪参数）",
        "compose.link_sanitizer.undo.cleaned_plural": "已净化 %lld 条链接（移除 %lld 个追踪参数）",
        "compose.link_sanitizer.undo.action": "撤销",
        "compose.link_sanitizer.undo.dismiss": "关闭",

        "compose.link_sanitizer.popover.title": "出站链接隐私净化",
        "compose.link_sanitizer.popover.subtitle": "%lld 条提示 · %lld 个追踪参数",
        "compose.link_sanitizer.popover.auto_clean_title": "发送时自动净化追踪参数",
        "compose.link_sanitizer.popover.auto_clean_subtitle": "发送前自动剔除 utm_*、fbclid、gclid、si 等追踪参数",
        "compose.link_sanitizer.popover.demo_isolated": "演示模式（仅内存生效）",

        "compose.link_sanitizer.risk.tracking": "追踪参数 · %lld",
        "compose.link_sanitizer.risk.insecure_http": "明文 HTTP",
        "compose.link_sanitizer.risk.punycode": "Punycode 域名",
        "compose.link_sanitizer.risk.excessive_length": "超长链接",

        "compose.link_sanitizer.item.occurrences": "×%lld",
        "compose.link_sanitizer.item.before": "原链接",
        "compose.link_sanitizer.item.after": "净化后",
        "compose.link_sanitizer.item.more_params": "+%lld",

        "compose.link_sanitizer.action.clean_one": "净化",
        "compose.link_sanitizer.action.copy_clean": "复制净链",
        "compose.link_sanitizer.action.copied": "已复制",
        "compose.link_sanitizer.action.make_markdown": "转为 Markdown",

        "compose.link_sanitizer.footer.local_badge": "100% 本地检测 · 零网络请求",
        "compose.link_sanitizer.action.demo_sample": "载入演示",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    public static func pillSummary(
        for report: OutboundLinkAuditReport,
        localeCode: String
    ) -> String {
        let separator = AppLanguage.from(code: localeCode) == .zhHans ? " · " : " · "
        var parts: [String] = []
        if report.trackedCount == 1 {
            parts.append(string("compose.link_sanitizer.summary.tracked_singular", localeCode: localeCode))
        } else if report.trackedCount > 1 {
            parts.append(format("compose.link_sanitizer.summary.tracked_plural", localeCode: localeCode, Int64(report.trackedCount)))
        }
        if report.insecureCount > 0 {
            parts.append(format("compose.link_sanitizer.summary.http_count", localeCode: localeCode, Int64(report.insecureCount)))
        }
        if report.punycodeCount > 0 {
            parts.append(format("compose.link_sanitizer.summary.punycode_count", localeCode: localeCode, Int64(report.punycodeCount)))
        }
        if report.excessiveLengthCount > 0 {
            parts.append(format("compose.link_sanitizer.summary.long_count", localeCode: localeCode, Int64(report.excessiveLengthCount)))
        }
        return parts.joined(separator: separator)
    }

    public static func undoSummary(
        cleanedLinks: Int,
        removedParams: Int,
        localeCode: String
    ) -> String {
        if cleanedLinks == 1 {
            return format("compose.link_sanitizer.undo.cleaned_singular", localeCode: localeCode, Int64(removedParams))
        }
        return format(
            "compose.link_sanitizer.undo.cleaned_plural",
            localeCode: localeCode,
            Int64(cleanedLinks),
            Int64(removedParams)
        )
    }
}
