import Foundation
import PlumeModels

public enum ScreenerSenderIntent: String, Codable, Sendable, Hashable, CaseIterable, Identifiable {
    case personal
    case newsletterBulk = "newsletter_bulk"
    case automatedNoReply = "automated_no_reply"
    case receiptBilling = "receipt_billing"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .personal:
            return "person.fill"
        case .newsletterBulk:
            return "newspaper.fill"
        case .automatedNoReply:
            return "gearshape.fill"
        case .receiptBilling:
            return "doc.text.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .personal:
            return ScreenerBatchL10n.string("screener2.intent.personal", localeCode: localeCode)
        case .newsletterBulk:
            return ScreenerBatchL10n.string("screener2.intent.newsletter_bulk", localeCode: localeCode)
        case .automatedNoReply:
            return ScreenerBatchL10n.string("screener2.intent.automated_no_reply", localeCode: localeCode)
        case .receiptBilling:
            return ScreenerBatchL10n.string("screener2.intent.receipt_billing", localeCode: localeCode)
        }
    }
}

public enum ScreenerPendingFilter: String, Sendable, Hashable, CaseIterable, Identifiable {
    case all
    case multiSenderDomains = "multi_sender_domains"
    case bulkOrAutomated = "bulk_or_automated"
    case personal

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .all:
            return ScreenerBatchL10n.string("screener2.filter.all", localeCode: localeCode)
        case .multiSenderDomains:
            return ScreenerBatchL10n.string("screener2.filter.multi_sender", localeCode: localeCode)
        case .bulkOrAutomated:
            return ScreenerBatchL10n.string("screener2.filter.bulk_automated", localeCode: localeCode)
        case .personal:
            return ScreenerBatchL10n.string("screener2.filter.personal", localeCode: localeCode)
        }
    }
}

public enum ScreenerViewMode: String, Sendable, Hashable, CaseIterable, Identifiable {
    case groupedByDomain = "grouped_by_domain"
    case flat

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .groupedByDomain:
            return "square.stack.3d.up.fill"
        case .flat:
            return "list.bullet"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .groupedByDomain:
            return ScreenerBatchL10n.string("screener2.view_mode.grouped", localeCode: localeCode)
        case .flat:
            return ScreenerBatchL10n.string("screener2.view_mode.flat", localeCode: localeCode)
        }
    }
}

public struct ScreenerDomainGroup: Sendable, Equatable, Identifiable {
    public let id: String
    public let domain: String
    public let isConsumerDomain: Bool
    public let candidates: [ScreenerCandidate]
    public let totalMessageCount: Int
    public let dominantIntent: ScreenerSenderIntent

    public init(
        id: String,
        domain: String,
        isConsumerDomain: Bool,
        candidates: [ScreenerCandidate],
        totalMessageCount: Int,
        dominantIntent: ScreenerSenderIntent
    ) {
        self.id = id
        self.domain = domain
        self.isConsumerDomain = isConsumerDomain
        self.candidates = candidates
        self.totalMessageCount = totalMessageCount
        self.dominantIntent = dominantIntent
    }

    public var canBatchByDomain: Bool {
        !isConsumerDomain && !candidates.isEmpty
    }
}

public enum ScreenerBatchEngine {
    public static let consumerDomains: Set<String> = [
        "gmail.com", "googlemail.com",
        "icloud.com", "me.com", "mac.com",
        "outlook.com", "hotmail.com", "live.com", "msn.com",
        "yahoo.com", "yahoo.co.jp", "yahoo.co.uk", "ymail.com",
        "aol.com",
        "proton.me", "protonmail.com", "pm.me",
        "fastmail.com", "hey.com", "zoho.com",
        "gmx.com", "gmx.de", "mail.com",
        "tutanota.com", "tuta.io",
        "qq.com", "vip.qq.com", "foxmail.com",
        "163.com", "vip.163.com", "126.com", "vip.126.com", "yeah.net",
        "sina.com", "sina.cn", "sohu.com", "aliyun.com",
        "139.com", "189.cn", "wo.cn",
    ]

    private static let receiptBillingLocalTokens: Set<String> = [
        "billing", "invoice", "invoices", "receipt", "receipts",
        "payment", "payments", "order", "orders", "shipping",
        "accounting", "finance", "checkout",
    ]

    private static let receiptBillingTextKeywords: [String] = [
        "invoice", "receipt", "payment", "billing", "order confirmation",
        "shipping notification", "shipment", "your order", "charged",
        "transaction", "账单", "发票", "收据", "付款", "订单", "扣款", "支付",
    ]

    private static let newsletterBulkLocalTokens: Set<String> = [
        "newsletter", "newsletters", "digest", "marketing", "promo",
        "promotions", "offers", "offer", "deals", "deal", "campaign",
        "campaigns", "editorial", "editor", "weekly", "daily", "news",
        "bulletin", "announce", "announcements", "community",
    ]

    private static let newsletterBulkTextKeywords: [String] = [
        "unsubscribe", "newsletter", "weekly digest", "daily digest",
        "issue #", "special offer", "% off", "flash sale", "limited time",
        "订阅", "周刊", "通讯", "退订", "限时", "优惠", "促销", "特惠", "折扣",
    ]

    private static let automatedNoReplyLocalTokens: Set<String> = [
        "noreply", "donotreply", "notifications", "notification", "notify",
        "updates", "update", "alerts", "alert", "mailer", "daemon", "bot",
        "system", "automated", "auto", "security", "bounce", "service",
        "notice", "notices",
    ]

    private static let automatedNoReplyLocalSubstrings: [String] = [
        "noreply", "no-reply", "no_reply", "donotreply", "do-not-reply",
        "do_not_reply", "mailer-daemon", "support-bot",
    ]

    private static let automatedNoReplyTextKeywords: [String] = [
        "do not reply", "no-reply", "automated message", "verification code",
        "security alert", "password reset", "sign-in", "login alert",
        "系统通知", "自动发送", "请勿回复", "安全提醒", "验证码",
    ]

    private static let dominantIntentPriority: [ScreenerSenderIntent] = [
        .newsletterBulk,
        .automatedNoReply,
        .receiptBilling,
        .personal,
    ]

    public static func classifyIntent(for candidate: ScreenerCandidate) -> ScreenerSenderIntent {
        let localPart = extractLocalPart(from: candidate.senderAddress)
        let localTokens = tokenizeLocalPart(localPart)
        let textBlob = "\(candidate.latestSubject) \(candidate.latestSnippet)".lowercased()

        if !localTokens.isDisjoint(with: receiptBillingLocalTokens)
            || containsAny(textBlob, keywords: receiptBillingTextKeywords)
        {
            return .receiptBilling
        }

        if !localTokens.isDisjoint(with: newsletterBulkLocalTokens)
            || containsAny(textBlob, keywords: newsletterBulkTextKeywords)
        {
            return .newsletterBulk
        }

        if !localTokens.isDisjoint(with: automatedNoReplyLocalTokens)
            || containsAny(localPart, keywords: automatedNoReplyLocalSubstrings)
            || containsAny(textBlob, keywords: automatedNoReplyTextKeywords)
        {
            return .automatedNoReply
        }

        return .personal
    }

    public static func normalizedDomain(for candidate: ScreenerCandidate) -> String {
        let explicit = candidate.domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !explicit.isEmpty {
            return explicit
        }
        return extractDomain(from: candidate.senderAddress)
    }

    public static func isConsumerDomain(_ domain: String) -> Bool {
        let normalized = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return normalized.isEmpty || consumerDomains.contains(normalized)
    }

    public static func filter(
        candidates: [ScreenerCandidate],
        filter: ScreenerPendingFilter,
        searchQuery: String
    ) -> [ScreenerCandidate] {
        let multiSenderDomainSet: Set<String> = if filter == .multiSenderDomains {
            multiSenderCorporateDomains(in: candidates)
        } else {
            []
        }

        let queryTokens = tokenizeSearchQuery(searchQuery)

        return candidates.filter { candidate in
            switch filter {
            case .all:
                break
            case .multiSenderDomains:
                let domain = normalizedDomain(for: candidate)
                guard !isConsumerDomain(domain), multiSenderDomainSet.contains(domain) else {
                    return false
                }
            case .bulkOrAutomated:
                let intent = classifyIntent(for: candidate)
                guard intent == .newsletterBulk || intent == .automatedNoReply else {
                    return false
                }
            case .personal:
                guard classifyIntent(for: candidate) == .personal else {
                    return false
                }
            }

            guard !queryTokens.isEmpty else { return true }
            let domain = normalizedDomain(for: candidate)
            let searchable = [
                candidate.resolvedDisplayName,
                candidate.senderAddress,
                domain,
                candidate.latestSubject,
                candidate.latestSnippet,
            ]
            .joined(separator: " ")
            .lowercased()

            return queryTokens.allSatisfy { searchable.contains($0) }
        }
    }

    public static func groupByDomain(candidates: [ScreenerCandidate]) -> [ScreenerDomainGroup] {
        var buckets: [String: (domain: String, isConsumer: Bool, items: [ScreenerCandidate])] = [:]

        for candidate in candidates {
            let domain = normalizedDomain(for: candidate)
            let isConsumer = isConsumerDomain(domain)
            let key = isConsumer
                ? "personal:\(normalizedAddress(candidate.senderAddress))"
                : domain

            if var existing = buckets[key] {
                existing.items.append(candidate)
                buckets[key] = existing
            } else {
                buckets[key] = (domain: domain, isConsumer: isConsumer, items: [candidate])
            }
        }

        let groups = buckets.map { key, bucket in
            let sortedCandidates = bucket.items.sorted { lhs, rhs in
                if lhs.latestReceivedAt != rhs.latestReceivedAt {
                    return lhs.latestReceivedAt > rhs.latestReceivedAt
                }
                if lhs.messageCount != rhs.messageCount {
                    return lhs.messageCount > rhs.messageCount
                }
                return lhs.senderAddress.localizedCaseInsensitiveCompare(rhs.senderAddress) == .orderedAscending
            }

            let totalMessages = sortedCandidates.reduce(0) { sum, candidate in
                sum + Int(clamping: candidate.messageCount)
            }

            return ScreenerDomainGroup(
                id: key,
                domain: bucket.domain,
                isConsumerDomain: bucket.isConsumer,
                candidates: sortedCandidates,
                totalMessageCount: totalMessages,
                dominantIntent: resolveDominantIntent(for: sortedCandidates)
            )
        }

        return groups.sorted { lhs, rhs in
            if lhs.candidates.count != rhs.candidates.count {
                return lhs.candidates.count > rhs.candidates.count
            }
            if lhs.totalMessageCount != rhs.totalMessageCount {
                return lhs.totalMessageCount > rhs.totalMessageCount
            }
            if lhs.domain != rhs.domain {
                return lhs.domain < rhs.domain
            }
            return lhs.id < rhs.id
        }
    }

    public static func bulkFeedCandidates(from candidates: [ScreenerCandidate]) -> [ScreenerCandidate] {
        candidates.filter { candidate in
            let intent = classifyIntent(for: candidate)
            return intent == .newsletterBulk || intent == .automatedNoReply
        }
    }

    public static func filterDecisions(
        _ decisions: [ScreenerDecisionRecord],
        searchQuery: String
    ) -> [ScreenerDecisionRecord] {
        let queryTokens = tokenizeSearchQuery(searchQuery)
        guard !queryTokens.isEmpty else { return decisions }

        return decisions.filter { record in
            let domain = extractDomain(from: record.senderAddress)
            let searchable = [
                record.resolvedDisplayName,
                record.senderAddress,
                domain,
            ]
            .joined(separator: " ")
            .lowercased()
            return queryTokens.allSatisfy { searchable.contains($0) }
        }
    }

    private static func multiSenderCorporateDomains(in candidates: [ScreenerCandidate]) -> Set<String> {
        var counts: [String: Int] = [:]
        for candidate in candidates {
            let domain = normalizedDomain(for: candidate)
            guard !isConsumerDomain(domain) else { continue }
            counts[domain, default: 0] += 1
        }
        return Set(counts.compactMap { domain, count in count >= 2 ? domain : nil })
    }

    private static func resolveDominantIntent(for candidates: [ScreenerCandidate]) -> ScreenerSenderIntent {
        var stats: [ScreenerSenderIntent: (count: Int, messages: Int)] = [:]
        for candidate in candidates {
            let intent = classifyIntent(for: candidate)
            var current = stats[intent] ?? (0, 0)
            current.count += 1
            current.messages += Int(clamping: candidate.messageCount)
            stats[intent] = current
        }

        return dominantIntentPriority.max { lhs, rhs in
            let l = stats[lhs] ?? (0, 0)
            let r = stats[rhs] ?? (0, 0)
            if l.count != r.count { return l.count < r.count }
            if l.messages != r.messages { return l.messages < r.messages }
            let lRank = dominantIntentPriority.firstIndex(of: lhs) ?? Int.max
            let rRank = dominantIntentPriority.firstIndex(of: rhs) ?? Int.max
            return lRank > rRank
        } ?? .personal
    }

    private static func normalizedAddress(_ address: String) -> String {
        address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func extractLocalPart(from address: String) -> String {
        let trimmed = normalizedAddress(address)
        guard let atIdx = trimmed.firstIndex(of: "@") else { return trimmed }
        return String(trimmed[..<atIdx])
    }

    private static func extractDomain(from address: String) -> String {
        let trimmed = normalizedAddress(address)
        guard let atIdx = trimmed.firstIndex(of: "@") else { return "" }
        let afterAt = trimmed.index(after: atIdx)
        return String(trimmed[afterAt...])
    }

    private static func tokenizeLocalPart(_ localPart: String) -> Set<String> {
        let parts = localPart.split { ch in
            !(ch.isASCII && (ch.isLetter || ch.isNumber))
        }
        return Set(parts.map(String.init))
    }

    private static func tokenizeSearchQuery(_ query: String) -> [String] {
        query
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
    }

    private static func containsAny(_ text: String, keywords: [String]) -> Bool {
        keywords.contains { text.contains($0) }
    }
}
