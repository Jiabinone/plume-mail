import Foundation
import PlumeModels

/// Display mode for Subscription Hub (`Manage` governance vs. `Feed` calm reading stream).
public enum SubscriptionHubMode: String, CaseIterable, Identifiable, Sendable, Hashable {
    case manage
    case feed

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .manage: "subs_feed.mode.manage"
        case .feed: "subs_feed.mode.feed"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SubscriptionFeedL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Sort orderings available in the Newsletter Reading Feed.
public enum SubscriptionFeedSort: String, CaseIterable, Identifiable, Sendable, Hashable {
    case newest
    case sender

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .newest: "subs_feed.sort.newest"
        case .sender: "subs_feed.sort.sender"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SubscriptionFeedL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Body rendering mode for expanded newsletter cards in the Reading Feed.
public enum SubscriptionFeedBodyMode: String, CaseIterable, Identifiable, Sendable, Hashable {
    case cleanText
    case richHtml

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .cleanText: "subs_feed.body_mode.clean"
        case .richHtml: "subs_feed.body_mode.rich_html"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SubscriptionFeedL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Editorial newsletter issue card model rendered in the HEY-style single-column Reading Feed.
public struct SubscriptionFeedItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let accountId: String
    public let senderAddr: String
    public let senderName: String
    public let subject: String
    public let excerpt: String
    public let dateTs: Int64
    public var isRead: Bool
    public var isStarred: Bool
    public let estimatedReadingMinutes: Int
    public let hasUnsubscribeAction: Bool
    public let unsubscribeOneClick: Bool
    public let sourceSummary: MessageSummary

    public var date: Date {
        Date(timeIntervalSince1970: TimeInterval(dateTs))
    }

    public var monogram: String {
        let trimmed = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.first.map { String($0).uppercased() } ?? "@"
    }

    public init(
        id: String,
        accountId: String,
        senderAddr: String,
        senderName: String,
        subject: String,
        excerpt: String,
        dateTs: Int64,
        isRead: Bool,
        isStarred: Bool,
        estimatedReadingMinutes: Int,
        hasUnsubscribeAction: Bool,
        unsubscribeOneClick: Bool,
        sourceSummary: MessageSummary
    ) {
        self.id = id
        self.accountId = accountId
        self.senderAddr = senderAddr
        self.senderName = senderName
        self.subject = subject
        self.excerpt = excerpt
        self.dateTs = dateTs
        self.isRead = isRead
        self.isStarred = isStarred
        self.estimatedReadingMinutes = max(1, estimatedReadingMinutes)
        self.hasUnsubscribeAction = hasUnsubscribeAction
        self.unsubscribeOneClick = unsubscribeOneClick
        self.sourceSummary = sourceSummary
    }
}

/// Sender filter option derived from active Reading Feed issues.
public struct SubscriptionFeedSenderOption: Identifiable, Hashable, Sendable {
    public var id: String { normalizedAddr }
    public let normalizedAddr: String
    public let displayName: String
    public let issueCount: Int
    public let unreadCount: Int

    public init(
        normalizedAddr: String,
        displayName: String,
        issueCount: Int,
        unreadCount: Int
    ) {
        self.normalizedAddr = normalizedAddr
        self.displayName = displayName
        self.issueCount = issueCount
        self.unreadCount = unreadCount
    }
}

/// Aggregate reading progress across the active Reading Feed.
public struct SubscriptionFeedProgress: Equatable, Sendable {
    public let totalCount: Int
    public let readCount: Int
    public let unreadCount: Int

    public var ratio: Double {
        guard totalCount > 0 else { return 0.0 }
        return min(1.0, max(0.0, Double(readCount) / Double(totalCount)))
    }

    public var isAllCaughtUp: Bool {
        totalCount > 0 && unreadCount == 0
    }

    public init(totalCount: Int, readCount: Int) {
        let safeTotal = max(0, totalCount)
        let safeRead = min(safeTotal, max(0, readCount))
        self.totalCount = safeTotal
        self.readCount = safeRead
        self.unreadCount = safeTotal - safeRead
    }
}

/// Pure-Swift deterministic engine for building, filtering, sorting, and cleaning
/// the HEY-style Newsletter Reading Feed.
public enum SubscriptionFeedEngine {
    public static let defaultExcerptMaxLength: Int = 380

    private static let ignoredHtmlBlocksRegex = try! NSRegularExpression(
        pattern: #"<!--[\s\S]*?-->|<style\b[^>]*>[\s\S]*?</style>|<script\b[^>]*>[\s\S]*?</script>|<noscript\b[^>]*>[\s\S]*?</noscript>"#,
        options: [.caseInsensitive]
    )

    private static let htmlBlockBreakRegex = try! NSRegularExpression(
        pattern: #"</(?:p|div|li|h[1-6]|tr|blockquote|section|article|header|footer)\s*>|<br\s*/?>"#,
        options: [.caseInsensitive]
    )

    private static let htmlTagRegex = try! NSRegularExpression(
        pattern: #"<[^>]+>"#,
        options: []
    )

    private static let replyHeaderRegex = try! NSRegularExpression(
        pattern: #"^(?:On .+ wrote:|在 .+ 写道[：:]|From:\s|Sent:\s|To:\s|Subject:\s|发件人[：:]|发送时间[：:]|主题[：:]|-{3,}\s*Original Message)"#,
        options: [.caseInsensitive]
    )

    private static let boilerplatePrefixes: [String] = [
        "unsubscribe",
        "click here to unsubscribe",
        "manage your preferences",
        "manage preferences",
        "update your preferences",
        "view this email in your browser",
        "view in browser",
        "read online",
        "you are receiving this email because",
        "you received this email because",
        "copyright ©",
        "all rights reserved",
        "powered by substack",
        "sent via revue",
        "取消订阅",
        "退订",
        "点此退订",
        "点击此处退订",
        "管理订阅偏好",
        "在浏览器中查看",
        "查看网页版",
        "您收到此邮件是因为",
    ]

    public static func normalizeAddress(_ address: String) -> String {
        SenderPreference.normalizedAddress(address)
    }

    /// Builds an ordered, deduplicated Reading Feed excluding unsubscribed senders.
    public static func buildFeed(
        messages: [MessageSummary],
        subscriptions: [SubscriptionSenderSummary],
        unreadOnly: Bool = false,
        senderFilter: String? = nil,
        sort: SubscriptionFeedSort = .newest,
        bodyTextById: [String: String] = [:]
    ) -> [SubscriptionFeedItem] {
        var subByAddr: [String: SubscriptionSenderSummary] = [:]
        for sub in subscriptions {
            let norm = normalizeAddress(sub.senderAddr)
            if !norm.isEmpty {
                subByAddr[norm] = sub
            }
        }

        let normalizedSenderFilter = senderFilter
            .map(normalizeAddress)
            .flatMap { $0.isEmpty ? nil : $0 }

        var seenIds: Set<String> = []
        var items: [SubscriptionFeedItem] = []

        for msg in messages {
            guard !msg.id.isEmpty, seenIds.insert(msg.id).inserted else { continue }
            guard !msg.isDraft, !msg.isMuted else { continue }
            let lowerFolder = msg.folderPath.lowercased()
            if lowerFolder == "trash" || lowerFolder == "spam" || lowerFolder == "junk" {
                continue
            }

            let normAddr = normalizeAddress(msg.from.address)
            if let sub = subByAddr[normAddr], sub.isUnsubscribed {
                continue
            }

            if let filter = normalizedSenderFilter, normAddr != filter {
                continue
            }
            if unreadOnly && msg.isRead {
                continue
            }

            let matchedSub = subByAddr[normAddr]
            let resolvedSenderName: String = {
                let rawName = msg.from.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !rawName.isEmpty { return rawName }
                if let sub = matchedSub {
                    return sub.displayName
                }
                return msg.from.address
            }()

            let cleanedFullBody = bodyTextById[msg.id].map { cleanBodyText($0) }
            let rawPreviewSource = msg.snippet.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? (cleanedFullBody ?? "")
                : msg.snippet
            let excerpt = cleanExcerpt(rawPreviewSource)

            let readingBasis = [
                msg.subject,
                (cleanedFullBody?.isEmpty == false ? cleanedFullBody! : excerpt),
            ]
            .filter { !$0.isEmpty }
            .joined(separator: " ")

            let minutes = estimateReadingMinutes(for: readingBasis)

            items.append(
                SubscriptionFeedItem(
                    id: msg.id,
                    accountId: msg.accountId,
                    senderAddr: normAddr.isEmpty ? msg.from.address : normAddr,
                    senderName: resolvedSenderName,
                    subject: msg.subject,
                    excerpt: excerpt,
                    dateTs: msg.dateTs,
                    isRead: msg.isRead,
                    isStarred: msg.isStarred,
                    estimatedReadingMinutes: minutes,
                    hasUnsubscribeAction: msg.hasUnsubscribeAction || (matchedSub?.hasUnsubscribeAction ?? false),
                    unsubscribeOneClick: msg.unsubscribeOneClick || (matchedSub?.unsubscribeOneClick ?? false),
                    sourceSummary: msg
                )
            )
        }

        return items.sorted { lhs, rhs in
            compare(lhs, rhs, sort: sort)
        }
    }

    /// Computes read/unread progress counts for a feed item slice.
    public static func progress(for items: [SubscriptionFeedItem]) -> SubscriptionFeedProgress {
        let readCount = items.reduce(0) { $0 + ($1.isRead ? 1 : 0) }
        return SubscriptionFeedProgress(totalCount: items.count, readCount: readCount)
    }

    /// Extracts unique sender filter options sorted by unread count descending, then name.
    public static func senderOptions(from items: [SubscriptionFeedItem]) -> [SubscriptionFeedSenderOption] {
        struct Bucket {
            var displayName: String
            var total: Int
            var unread: Int
        }
        var buckets: [String: Bucket] = [:]
        for item in items {
            let norm = normalizeAddress(item.senderAddr)
            guard !norm.isEmpty else { continue }
            var bucket = buckets[norm] ?? Bucket(displayName: item.senderName, total: 0, unread: 0)
            if bucket.displayName.isEmpty && !item.senderName.isEmpty {
                bucket.displayName = item.senderName
            }
            bucket.total += 1
            if !item.isRead {
                bucket.unread += 1
            }
            buckets[norm] = bucket
        }

        return buckets
            .map { addr, bucket in
                SubscriptionFeedSenderOption(
                    normalizedAddr: addr,
                    displayName: bucket.displayName.isEmpty ? addr : bucket.displayName,
                    issueCount: bucket.total,
                    unreadCount: bucket.unread
                )
            }
            .sorted { lhs, rhs in
                if lhs.unreadCount != rhs.unreadCount {
                    return lhs.unreadCount > rhs.unreadCount
                }
                let cmp = lhs.displayName.localizedStandardCompare(rhs.displayName)
                if cmp != .orderedSame {
                    return cmp == .orderedAscending
                }
                return lhs.normalizedAddr < rhs.normalizedAddr
            }
    }

    /// Estimates reading time in whole minutes (`>= 1`) supporting mixed Latin and CJK text.
    public static func estimateReadingMinutes(for text: String) -> Int {
        let counts = ReaderOutlineExtractor.countWordsAndCjkChars(in: text)
        let equivalentWords = Double(counts.wordCount)
            + Double(counts.cjkCharCount) * (ReaderOutlineExtractor.latinWordsPerMinute / ReaderOutlineExtractor.cjkCharsPerMinute)
        let rawMinutes = equivalentWords / ReaderOutlineExtractor.latinWordsPerMinute
        return max(1, Int(rawMinutes.rounded()))
    }

    /// Localized reading time label (e.g., `2 min read` / `约 2 分钟`).
    public static func formattedReadingTime(minutes: Int, localeCode: String) -> String {
        SubscriptionFeedL10n.formatted(
            "subs_feed.reading_time.minutes",
            localeCode: localeCode,
            Int64(max(1, minutes))
        )
    }

    /// Strips newsletter footer boilerplate and quoted reply chains, preserving readable paragraphs.
    public static func cleanBodyText(_ rawText: String) -> String {
        let normalizedNewlines = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        var keptLines: [String] = []
        for rawLine in normalizedNewlines.components(separatedBy: "\n") {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix(">") {
                continue
            }
            if isReplyHeader(trimmed) {
                break
            }
            if isBoilerplateLine(trimmed) {
                continue
            }
            keptLines.append(trimmed)
        }

        // Collapse runs of blank lines to at most one empty line between paragraphs.
        var paragraphs: [String] = []
        var previousWasEmpty = true
        for line in keptLines {
            if line.isEmpty {
                if !previousWasEmpty {
                    paragraphs.append("")
                    previousWasEmpty = true
                }
            } else {
                paragraphs.append(line)
                previousWasEmpty = false
            }
        }
        while paragraphs.last == "" {
            paragraphs.removeLast()
        }
        return paragraphs.joined(separator: "\n")
    }

    /// Produces a clean, compact editorial preview excerpt without footer clutter.
    public static func cleanExcerpt(_ rawText: String, maxLength: Int = defaultExcerptMaxLength) -> String {
        let cleaned = cleanBodyText(rawText)
        let collapsed = cleaned
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        guard maxLength > 1, collapsed.count > maxLength else {
            return collapsed
        }

        let cutoffIndex = collapsed.index(collapsed.startIndex, offsetBy: maxLength - 1)
        let prefix = collapsed[..<cutoffIndex]
        if let lastSpace = prefix.lastIndex(of: " "),
           collapsed.distance(from: prefix.startIndex, to: lastSpace) > maxLength / 2 {
            return String(prefix[..<lastSpace]).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
        }
        return String(prefix).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }

    /// Extracts readable plain text from sanitized/raw HTML when `textBody` is empty.
    public static func plainTextFromHtml(_ html: String) -> String {
        var working = html
        let fullRange = NSRange(working.startIndex..<working.endIndex, in: working)
        working = ignoredHtmlBlocksRegex.stringByReplacingMatches(in: working, options: [], range: fullRange, withTemplate: " ")
        let breakRange = NSRange(working.startIndex..<working.endIndex, in: working)
        working = htmlBlockBreakRegex.stringByReplacingMatches(in: working, options: [], range: breakRange, withTemplate: "\n")
        let tagRange = NSRange(working.startIndex..<working.endIndex, in: working)
        working = htmlTagRegex.stringByReplacingMatches(in: working, options: [], range: tagRange, withTemplate: "")
        working = working
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&mdash;", with: "—")
            .replacingOccurrences(of: "&ndash;", with: "–")
        let collapsedLines = working
            .components(separatedBy: .newlines)
            .map { line in
                line.replacingOccurrences(of: #"[ \t]{2,}"#, with: " ", options: .regularExpression)
            }
            .joined(separator: "\n")
        return cleanBodyText(collapsedLines)
    }

    /// Resolves non-empty HTML suitable for inline rich rendering, preferring `sanitizedHtml`
    /// and filtering out pure whitespace or empty tag-only markup.
    public static func resolvedRichHtml(sanitizedHtml: String?, rawHtml: String?) -> String? {
        for candidate in [sanitizedHtml, rawHtml] {
            guard let candidate else { continue }
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if hasMeaningfulHtmlContent(trimmed) {
                return trimmed
            }
        }
        return nil
    }

    /// Returns `true` when either `sanitizedHtml` or `rawHtml` contains renderable rich HTML content.
    public static func hasRichHtmlBody(sanitizedHtml: String?, rawHtml: String?) -> Bool {
        resolvedRichHtml(sanitizedHtml: sanitizedHtml, rawHtml: rawHtml) != nil
    }

    private static func hasMeaningfulHtmlContent(_ html: String) -> Bool {
        var working = html
        let fullRange = NSRange(working.startIndex..<working.endIndex, in: working)
        working = ignoredHtmlBlocksRegex.stringByReplacingMatches(in: working, options: [], range: fullRange, withTemplate: "")
        let tagRange = NSRange(working.startIndex..<working.endIndex, in: working)
        working = htmlTagRegex.stringByReplacingMatches(in: working, options: [], range: tagRange, withTemplate: "")
        let plain = working
            .replacingOccurrences(of: "&nbsp;", with: " ", options: .caseInsensitive)
            .replacingOccurrences(of: "&#160;", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return !plain.isEmpty
    }

    private static func isReplyHeader(_ line: String) -> Bool {
        guard !line.isEmpty else { return false }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        return replyHeaderRegex.firstMatch(in: line, options: [], range: range) != nil
    }

    private static func isBoilerplateLine(_ line: String) -> Bool {
        guard !line.isEmpty else { return false }
        if line == "---" || line == "___" || line == "***" {
            return true
        }
        let lower = line.lowercased()
        if boilerplatePrefixes.contains(where: { lower.hasPrefix($0) }) {
            return true
        }
        if lower.contains("unsubscribe") && line.count <= 140 {
            return true
        }
        if (lower.contains("退订") || lower.contains("取消订阅")) && line.count <= 80 {
            return true
        }
        if (lower.contains("view in browser") || lower.contains("在浏览器中查看")) && line.count <= 100 {
            return true
        }
        return false
    }

    private static func compare(
        _ lhs: SubscriptionFeedItem,
        _ rhs: SubscriptionFeedItem,
        sort: SubscriptionFeedSort
    ) -> Bool {
        switch sort {
        case .newest:
            if lhs.dateTs != rhs.dateTs {
                return lhs.dateTs > rhs.dateTs
            }
            return lhs.id < rhs.id
        case .sender:
            let order = lhs.senderName.localizedStandardCompare(rhs.senderName)
            if order != .orderedSame {
                return order == .orderedAscending
            }
            if lhs.dateTs != rhs.dateTs {
                return lhs.dateTs > rhs.dateTs
            }
            return lhs.id < rhs.id
        }
    }
}
