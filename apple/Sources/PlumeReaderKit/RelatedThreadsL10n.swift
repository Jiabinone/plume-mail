import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Local Related Conversations Radar card.
public enum RelatedThreadsL10n: Sendable {
    public static let enTable: [String: String] = [
        "related_threads.card.title": "Related",
        "related_threads.summary.count": "Related · %lld",
        "related_threads.action.collapse": "Collapse related threads",
        "related_threads.action.expand": "Expand related threads",
        "related_threads.action.search_all": "View all in Search",
        "related_threads.action.open_thread": "Open related conversation",
        "related_threads.reason.shared_topic": "Topic: %@",
        "related_threads.reason.same_domain": "Same Domain",
        "related_threads.reason.same_sender": "Same Sender",
        "related_threads.time.just_now": "Just now",
        "related_threads.time.minutes_ago": "%lldm ago",
        "related_threads.time.hours_ago": "%lldh ago",
        "related_threads.time.days_ago": "%lldd ago",
        "related_threads.accessibility.card_summary": "%lld related conversations",
        "related_threads.accessibility.strength": "Relevance %lld%%",
    ]

    public static let zhHansTable: [String: String] = [
        "related_threads.card.title": "相关会话",
        "related_threads.summary.count": "相关会话 · %lld",
        "related_threads.action.collapse": "收起相关会话",
        "related_threads.action.expand": "展开相关会话",
        "related_threads.action.search_all": "在搜索中查看全部",
        "related_threads.action.open_thread": "打开相关会话",
        "related_threads.reason.shared_topic": "主题：%@",
        "related_threads.reason.same_domain": "同域",
        "related_threads.reason.same_sender": "同发件人",
        "related_threads.time.just_now": "刚刚",
        "related_threads.time.minutes_ago": "%lld 分钟前",
        "related_threads.time.hours_ago": "%lld 小时前",
        "related_threads.time.days_ago": "%lld 天前",
        "related_threads.accessibility.card_summary": "%lld 封相关会话",
        "related_threads.accessibility.strength": "相关度 %lld%%",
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

    public static func reasonLabel(for reason: RelatedThreadReason, localeCode: String) -> String {
        switch reason {
        case .sharedReference(let token):
            return token.hasPrefix("#") ? token : "#\(token)"
        case .sharedTopic(let terms):
            let separator = localeCode.lowercased().hasPrefix("zh") ? "、" : ", "
            let joined = terms.prefix(2).joined(separator: separator)
            return format("related_threads.reason.shared_topic", localeCode: localeCode, joined)
        case .sameDomain:
            return string("related_threads.reason.same_domain", localeCode: localeCode)
        case .sameSender:
            return string("related_threads.reason.same_sender", localeCode: localeCode)
        }
    }

    public static func relativeTimeString(
        for date: Date,
        relativeTo now: Date = Date(),
        localeCode: String
    ) -> String {
        let delta = max(0, Int64(now.timeIntervalSince(date)))
        if delta < 60 {
            return string("related_threads.time.just_now", localeCode: localeCode)
        }
        let minutes = delta / 60
        if minutes < 60 {
            return format("related_threads.time.minutes_ago", localeCode: localeCode, minutes)
        }
        let hours = delta / 3600
        if hours < 24 {
            return format("related_threads.time.hours_ago", localeCode: localeCode, hours)
        }
        let days = delta / 86_400
        if days < 14 {
            return format("related_threads.time.days_ago", localeCode: localeCode, days)
        }
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en_US_POSIX")
        return PlumeDateFormatterPool.shared.string(
            from: date,
            localizedTemplate: isZh ? "MMMd日" : "MMM d",
            locale: locale
        )
    }
}
