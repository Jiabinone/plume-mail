import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// Outbound Link Inspector & Clean-Copy Drawer UI.
public enum MessageLinkInspectorL10n: Sendable {
    public static let enTable: [String: String] = [
        "link_inspector.pill.links_singular": "%lld link",
        "link_inspector.pill.links_plural": "%lld links",
        "link_inspector.pill.help": "Inspect outbound links and copy clean URLs",
        "link_inspector.pill.accessibility": "Outbound link inspector",
        "link_inspector.popover.title": "Outbound Links",
        "link_inspector.popover.stats.total_singular": "%lld link",
        "link_inspector.popover.stats.total_plural": "%lld links",
        "link_inspector.popover.stats.domains": "%lld domains",
        "link_inspector.popover.stats.risky": "%lld risky",
        "link_inspector.popover.stats.stripped": "%lld trackers stripped",
        "link_inspector.action.copy_all_md": "Copy All (MD)",
        "link_inspector.action.copied": "Copied",
        "link_inspector.action.copy_clean": "Copy Clean",
        "link_inspector.action.open": "Open",
        "link_inspector.filter.all": "All (%lld)",
        "link_inspector.filter.risky": "Risky (%lld)",
        "link_inspector.filter.tracked": "Tracked (%lld)",
        "link_inspector.reason.mismatched_host": "Mismatched Host",
        "link_inspector.reason.punycode": "Punycode Host",
        "link_inspector.reason.shortener": "Shortener",
        "link_inspector.reason.insecure_http": "Insecure HTTP",
        "link_inspector.badge.trackers_stripped": "−%lld trackers",
        "link_inspector.badge.tracker_stripped_singular": "−1 tracker",
        "link_inspector.badge.occurrences": "×%lld",
        "link_inspector.empty.filtered": "No links match the selected filter",
        "link_inspector.footer.local_note": "Local audit only · Tracking parameters stripped before copy or open",
        "link_inspector.markdown.header": "## Outbound Links — %@",
        "link_inspector.markdown.header_untitled": "## Outbound Links",
        "link_inspector.markdown.summary": "- **Total**: %lld · **Risky**: %lld · **Trackers stripped**: %lld",
        "link_inspector.markdown.tag_high_risk": "HIGH RISK",
        "link_inspector.markdown.tag_caution": "Caution",
    ]

    public static let zhHansTable: [String: String] = [
        "link_inspector.pill.links_singular": "%lld 个外链",
        "link_inspector.pill.links_plural": "%lld 个外链",
        "link_inspector.pill.help": "审计邮件外链并一键复制净化链接",
        "link_inspector.pill.accessibility": "外链安全审计",
        "link_inspector.popover.title": "外链安全审计",
        "link_inspector.popover.stats.total_singular": "%lld 个外链",
        "link_inspector.popover.stats.total_plural": "%lld 个外链",
        "link_inspector.popover.stats.domains": "%lld 个域名",
        "link_inspector.popover.stats.risky": "%lld 个风险",
        "link_inspector.popover.stats.stripped": "已剥离 %lld 个追踪参数",
        "link_inspector.action.copy_all_md": "全部复制 (MD)",
        "link_inspector.action.copied": "已复制",
        "link_inspector.action.copy_clean": "复制净化",
        "link_inspector.action.open": "打开",
        "link_inspector.filter.all": "全部 (%lld)",
        "link_inspector.filter.risky": "风险 (%lld)",
        "link_inspector.filter.tracked": "含追踪 (%lld)",
        "link_inspector.reason.mismatched_host": "域名伪装",
        "link_inspector.reason.punycode": "Punycode 域名",
        "link_inspector.reason.shortener": "短链接跳转",
        "link_inspector.reason.insecure_http": "明文 HTTP",
        "link_inspector.badge.trackers_stripped": "−%lld 追踪参数",
        "link_inspector.badge.tracker_stripped_singular": "−1 追踪参数",
        "link_inspector.badge.occurrences": "×%lld",
        "link_inspector.empty.filtered": "当前筛选条件下没有匹配的外链",
        "link_inspector.footer.local_note": "纯本地离线审计 · 复制或打开前已自动剥离追踪参数",
        "link_inspector.markdown.header": "## 外链审计清单 — %@",
        "link_inspector.markdown.header_untitled": "## 外链审计清单",
        "link_inspector.markdown.summary": "- **总计**: %lld · **风险**: %lld · **已剥离追踪参数**: %lld",
        "link_inspector.markdown.tag_high_risk": "高风险",
        "link_inspector.markdown.tag_caution": "需留意",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }

    public static func pillLabel(count: Int, localeCode: String) -> String {
        let key = count == 1
            ? "link_inspector.pill.links_singular"
            : "link_inspector.pill.links_plural"
        return format(key, localeCode: localeCode, Int64(count))
    }

    public static func trackersBadge(count: Int, localeCode: String) -> String {
        if count == 1 {
            return string("link_inspector.badge.tracker_stripped_singular", localeCode: localeCode)
        }
        return format("link_inspector.badge.trackers_stripped", localeCode: localeCode, Int64(count))
    }

    public static func reasonLabel(for reason: OutboundLinkRiskReason, localeCode: String) -> String {
        switch reason {
        case .mismatchedDisplayHost:
            return string("link_inspector.reason.mismatched_host", localeCode: localeCode)
        case .punycodeHost:
            return string("link_inspector.reason.punycode", localeCode: localeCode)
        case .urlShortener:
            return string("link_inspector.reason.shortener", localeCode: localeCode)
        case .insecureHttp:
            return string("link_inspector.reason.insecure_http", localeCode: localeCode)
        }
    }
}
